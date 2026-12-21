"""UbiFleet — Accounts Views"""

from rest_framework import generics, status, viewsets, filters
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework_simplejwt.views import TokenObtainPairView
from rest_framework_simplejwt.tokens import RefreshToken
from django.utils.module_loading import import_string
from apps.core.referentiels import SuppressionProtegeeMixin
from django_filters.rest_framework import DjangoFilterBackend

from .models import User, Agence, Role, PermissionRole
from .serializers import (
    UserSerializer, UserCreateSerializer, UserUpdateSerializer,
    AgenceSerializer, ChangePasswordSerializer, RoleSerializer,
    UbiFleetTokenObtainSerializer, ResetProfileSerializer,
    PermissionRoleSerializer,
)
from .permissions import (
    IsSuperAdmin, IsAdminOrReadOnly, CanManageUsers, IsFleetManager, RoleBasedPermission,
    can_manage_user, NIVEAU_SUPER_ADMIN,
)
from apps.core.agences import (
    MESSAGE_AUTRE_AGENCE, agence_pour_creation, controler_agence,
    filtrer_par_agence, voit_toutes_agences,
)


def lier_fiche_chauffeur(compte):
    """Matricule du compte = matricule d'une fiche chauffeur sans compte :
    la fiche est rattachée au compte (saisies de l'application mobile)."""
    if not compte.matricule:
        return
    from apps.chauffeurs.models import Chauffeur
    Chauffeur.objects.filter(matricule__iexact=compte.matricule, user__isnull=True).update(user=compte)


class LoginView(TokenObtainPairView):
    permission_classes = [AllowAny]
    serializer_class   = UbiFleetTokenObtainSerializer
    # 10 tentatives par minute et par adresse IP (THROTTLE_CONNEXION)
    throttle_classes   = [ScopedRateThrottle]
    throttle_scope     = 'connexion'


class LogoutView(generics.GenericAPIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        try:
            token = RefreshToken(request.data.get('refresh'))
            token.blacklist()
            return Response({'detail': 'Déconnexion réussie.'})
        except Exception:
            return Response({'detail': 'Token invalide.'}, status=400)


class MeView(generics.RetrieveAPIView):
    """Lecture seule : la mise à jour du profil passe par /me/profile/,
    qui n'expose ni le rôle ni le statut actif (anti auto-promotion)."""
    serializer_class   = UserSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user


class ChangePasswordView(generics.UpdateAPIView):
    serializer_class   = ChangePasswordSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user

    def update(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = self.get_object()
        user.set_password(serializer.validated_data['new_password'])
        user.doit_changer_mdp = False
        user.save()
        return Response({'detail': 'Mot de passe modifié avec succès.'})


class ResetProfileView(generics.UpdateAPIView):
    serializer_class   = ResetProfileSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user

    def update(self, request, *args, **kwargs):
        instance = self.get_object()
        serializer = self.get_serializer(instance, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response({
            'detail': 'Profil mis à jour.',
            'user': UserSerializer(instance).data
        })


class RoleViewSet(viewsets.ModelViewSet):
    """CRUD des rôles — niveau 8 (DG) minimum pour modifier."""
    queryset           = Role.objects.annotate_nb_users() if hasattr(Role.objects, 'annotate_nb_users') else Role.objects.all()
    module   = 'roles'
    serializer_class   = RoleSerializer
    permission_classes = [IsAuthenticated]
    filter_backends    = [filters.SearchFilter, filters.OrderingFilter]
    search_fields      = ['nom', 'code', 'description']
    ordering_fields    = ['niveau', 'nom', 'created_at']

    def get_queryset(self):
        return Role.objects.all().order_by('-niveau', 'nom')

    def get_permissions(self):
        if self.action in ['list', 'retrieve']:
            return [IsAuthenticated()]
        return [IsSuperAdmin()]

    def destroy(self, request, *args, **kwargs):
        role = self.get_object()
        if role.is_system:
            return Response(
                {'detail': "Ce rôle système ne peut pas être supprimé."},
                status=status.HTTP_400_BAD_REQUEST
            )
        if role.utilisateurs.exists():
            return Response(
                {'detail': f"Ce rôle est attribué à {role.utilisateurs.count()} utilisateur(s). "
                           "Réaffectez-les avant de supprimer ce rôle."},
                status=status.HTTP_400_BAD_REQUEST
            )
        return super().destroy(request, *args, **kwargs)


class UserViewSet(viewsets.ModelViewSet):
    queryset = User.objects.select_related('agence', 'role').order_by('-date_joined')

    def get_queryset(self):
        # Un gestionnaire rattaché à une agence ne voit que ses utilisateurs
        return filtrer_par_agence(super().get_queryset(), self.request.user)

    def perform_create(self, serializer):
        user = self.request.user
        compte = serializer.save(agence=agence_pour_creation(user, serializer.validated_data.get('agence')))
        lier_fiche_chauffeur(compte)

    def perform_update(self, serializer):
        user = self.request.user
        cible = serializer.instance
        data = serializer.validated_data
        # Rattaché à une agence : impossible de passer un compte en
        # « Toutes les agences » (agence vide) ou dans une autre agence.
        if not voit_toutes_agences(user) and 'agence' in data and data['agence'] is None:
            raise PermissionDenied(MESSAGE_AUTRE_AGENCE)
        if cible.pk == user.pk:
            if 'role' in data and data['role'] != cible.role:
                raise PermissionDenied("Vous ne pouvez pas modifier votre propre rôle.")
            if data.get('is_active') is False:
                raise PermissionDenied("Vous ne pouvez pas désactiver votre propre compte.")
        perd_super_admin = (data.get('is_active') is False
                            or ('role' in data and (data['role'] is None or data['role'].niveau < NIVEAU_SUPER_ADMIN)))
        if perd_super_admin and self._dernier_super_admin(cible):
            raise PermissionDenied("C'est le dernier super administrateur actif : il doit le rester.")
        controler_agence(user, data)
        lier_fiche_chauffeur(serializer.save())

    def perform_destroy(self, instance):
        if instance.pk == self.request.user.pk:
            raise PermissionDenied("Vous ne pouvez pas supprimer votre propre compte.")
        if self._dernier_super_admin(instance):
            raise PermissionDenied("C'est le dernier super administrateur actif : il ne peut pas être supprimé.")
        instance.delete()
    module   = 'users'
    # Réglable dans Administration › Permissions ; par défaut responsable
    # flotte, suppression réservée au super administrateur.
    permission_classes = [RoleBasedPermission]
    role_map = {
        'list': 'responsable_flotte', 'retrieve': 'responsable_flotte',
        'create': 'responsable_flotte', 'update': 'responsable_flotte',
        'partial_update': 'responsable_flotte', 'toggle_active': 'responsable_flotte',
        'reset_password': 'responsable_flotte', 'destroy': 'super_admin',
    }
    filter_backends  = [DjangoFilterBackend, filters.SearchFilter, filters.OrderingFilter]
    filterset_fields = ['role', 'agence', 'is_active']
    search_fields    = ['email', 'first_name', 'last_name', 'username']
    ordering_fields  = ['date_joined', 'last_name', 'last_login']

    @staticmethod
    def _dernier_super_admin(user):
        """Vrai si `user` est le seul super administrateur actif."""
        if not user.is_active or user.role_niveau < NIVEAU_SUPER_ADMIN:
            return False
        return not User.objects.filter(is_active=True, role__niveau__gte=NIVEAU_SUPER_ADMIN) \
                               .exclude(pk=user.pk).exists()

    def get_object(self):
        """Interdit de modifier un compte de niveau égal ou supérieur au sien
        (hors super admin), pour empêcher toute prise de contrôle."""
        user = super().get_object()
        if self.action not in ('retrieve',) and not can_manage_user(self.request.user, user):
            raise PermissionDenied(
                "Vous ne pouvez pas agir sur un compte de niveau égal ou supérieur au vôtre."
            )
        return user

    def get_serializer_class(self):
        if self.action == 'create':
            return UserCreateSerializer
        if self.action in ('update', 'partial_update'):
            return UserUpdateSerializer
        return UserSerializer

    @action(detail=True, methods=['post'])
    def toggle_active(self, request, pk=None):
        user = self.get_object()
        if user == request.user:
            return Response({'detail': 'Vous ne pouvez pas vous désactiver vous-même.'}, status=400)
        if user.is_active and self._dernier_super_admin(user):
            return Response({'detail': "C'est le dernier super administrateur actif : il doit le rester."}, status=400)
        user.is_active = not user.is_active
        user.save()
        return Response({'detail': f"Utilisateur {'activé' if user.is_active else 'désactivé'}.", 'is_active': user.is_active})

    @action(detail=True, methods=['post'])
    def reset_password(self, request, pk=None):
        user = self.get_object()
        pwd  = request.data.get('new_password') or ''
        from django.contrib.auth.password_validation import validate_password
        from django.core.exceptions import ValidationError as DjangoValidationError
        try:
            validate_password(pwd, user)
        except DjangoValidationError as e:
            return Response({'detail': ' '.join(e.messages)}, status=400)
        user.set_password(pwd)
        user.save()
        return Response({'detail': 'Mot de passe réinitialisé.'})


class AgenceViewSet(SuppressionProtegeeMixin, viewsets.ModelViewSet):
    """Lecture pour tous (listes déroulantes). Un utilisateur rattaché à une
    agence ne voit et ne peut modifier que la sienne, et ne peut pas en créer."""
    module             = 'agences'
    queryset           = Agence.objects.filter(is_active=True)
    serializer_class   = AgenceSerializer
    # Lecture pour tous (listes déroulantes) ; écriture réglable dans
    # Administration › Permissions, gestionnaire par défaut.
    permission_classes = [RoleBasedPermission]
    role_map = {
        'list': 'chauffeur', 'retrieve': 'chauffeur',
        'create': 'gestionnaire', 'update': 'gestionnaire',
        'partial_update': 'gestionnaire', 'destroy': 'gestionnaire',
    }
    filter_backends    = [filters.SearchFilter]
    search_fields      = ['nom', 'code', 'ville']
    relations_utilisation = [('vehicules', 'véhicule(s)'), ('utilisateurs', 'utilisateur(s)')]

    def get_queryset(self):
        # Rattaché à une agence : seule la sienne apparaît (listes, filtres)
        return filtrer_par_agence(super().get_queryset(), self.request.user, 'pk')

    def _verifier_modifiable(self, agence=None):
        user = self.request.user
        if voit_toutes_agences(user):
            return
        if agence is None or agence.pk != user.agence_id:
            raise PermissionDenied(MESSAGE_AUTRE_AGENCE)

    def perform_create(self, serializer):
        self._verifier_modifiable()
        serializer.save()

    def perform_update(self, serializer):
        self._verifier_modifiable(serializer.instance)
        serializer.save()

    def perform_destroy(self, instance):
        self._verifier_modifiable(instance)
        instance.delete()


class PermissionRoleViewSet(viewsets.ModelViewSet):
    """CRUD des permissions — super_admin uniquement."""
    queryset           = PermissionRole.objects.select_related('role').all().order_by('role__niveau', 'module', 'action')
    module   = 'permissions'
    serializer_class   = PermissionRoleSerializer
    permission_classes = [IsSuperAdmin]
    filterset_fields   = ['role', 'module', 'action', 'autorise']

    def perform_create(self, serializer):
        from apps.accounts.permission_cache import invalidate
        serializer.save(); invalidate()

    def perform_update(self, serializer):
        from apps.accounts.permission_cache import invalidate
        serializer.save(); invalidate()

    def perform_destroy(self, instance):
        from apps.accounts.permission_cache import invalidate
        instance.delete(); invalidate()


def _actions_module(module):
    libelles = dict(PermissionRole.ACTIONS)
    return [{'value': a, 'label': PermissionRole.LIBELLES_MODULE.get((module, a), libelles.get(a, a))}
            for a in PermissionRole.MODULE_ACTIONS.get(module, [])]


class PermissionMetaView(generics.GenericAPIView):
    """Rôles, modules, actions par module et droits effectifs de chaque rôle :
    {role_id: {module: {action: {autorise, regle}}}} (regle = règle enregistrée,
    sinon valeur par défaut issue du niveau du rôle)."""
    permission_classes = [IsSuperAdmin]

    def get(self, request):
        from .droits import autorise_par_defaut
        roles = list(Role.objects.filter(is_active=True).order_by('-niveau'))
        regles = {(str(p.role_id), p.module, p.action): p.autorise for p in PermissionRole.objects.all()}
        modules = [m for m, _ in PermissionRole.MODULES]
        effectifs = {}
        for role in roles:
            rid = str(role.id)
            effectifs[rid] = {}
            for module in modules:
                effectifs[rid][module] = {}
                for action in PermissionRole.MODULE_ACTIONS.get(module, []):
                    defaut = autorise_par_defaut(role, module, action)
                    regle = None if role.niveau >= NIVEAU_SUPER_ADMIN else regles.get((rid, module, action))
                    effectifs[rid][module][action] = {
                        'autorise': defaut if regle is None else regle,
                        'defaut': defaut,
                        'regle': regle is not None,
                    }
        return Response({
            'roles':   RoleSerializer(roles, many=True).data,
            'modules': [{'value': v, 'label': l} for v, l in PermissionRole.MODULES],
            'actions': [{'value': v, 'label': l} for v, l in PermissionRole.ACTIONS],
            'module_actions': {m: _actions_module(m) for m in modules},
            'effectifs': effectifs,
        })


class PermissionBulkView(generics.GenericAPIView):
    """Enregistre des droits : une valeur égale au droit par défaut supprime
    la règle (le rôle suit alors son niveau), sinon la règle est créée."""
    permission_classes = [IsSuperAdmin]

    def post(self, request):
        from django.db import transaction
        from apps.accounts.permission_cache import invalidate
        from .droits import autorise_par_defaut
        items = request.data if isinstance(request.data, list) else []
        roles = {str(r.id): r for r in Role.objects.filter(pk__in=[
            i.get('role') for i in items if isinstance(i, dict) and i.get('role')])}
        erreurs = []
        for i in items:
            if not isinstance(i, dict) or str(i.get('role')) not in roles:
                erreurs.append('rôle inconnu'); continue
            if i.get('action') not in PermissionRole.MODULE_ACTIONS.get(i.get('module'), []):
                erreurs.append(f"{i.get('module')} / {i.get('action')} : action inconnue")
            if not isinstance(i.get('autorise'), bool):
                erreurs.append('valeur « autorise » manquante')
            if roles.get(str(i.get('role'))) and roles[str(i['role'])].niveau >= NIVEAU_SUPER_ADMIN:
                erreurs.append("le super administrateur a tous les droits")
        if erreurs or not items:
            return Response({'detail': 'Permissions non enregistrées : ' + (', '.join(sorted(set(erreurs))) or 'aucune modification') + '.'},
                            status=400)
        with transaction.atomic():
            for i in items:
                role = roles[str(i['role'])]
                if i['autorise'] == autorise_par_defaut(role, i['module'], i['action']):
                    PermissionRole.objects.filter(role=role, module=i['module'], action=i['action']).delete()
                else:
                    PermissionRole.objects.update_or_create(
                        role=role, module=i['module'], action=i['action'],
                        defaults={'autorise': i['autorise']})
        invalidate()
        return Response({'detail': f'{len(items)} permission(s) mise(s) à jour.'})


class PermissionResetView(generics.GenericAPIView):
    """Rétablit les droits par défaut d'un rôle (supprime ses règles)."""
    permission_classes = [IsSuperAdmin]

    def post(self, request):
        from apps.accounts.permission_cache import invalidate
        role = Role.objects.filter(pk=request.data.get('role')).first() if request.data.get('role') else None
        if role is None:
            return Response({'detail': 'Rôle introuvable.'}, status=400)
        nb, _ = PermissionRole.objects.filter(role=role).delete()
        invalidate()
        return Response({'detail': f'Droits par défaut rétablis pour « {role.nom} » ({nb} règle(s) supprimée(s)).'})


# Écrans de l'interface → (vue API qui les alimente, action). Le droit
# d'accès est évalué avec les permissions réelles de la vue (y compris les
# règles PermissionRole en base), pour que le menu reflète exactement ce que
# l'API autorise.
ACCES_ECRANS = {
    'dashboard':             ('apps.rapports.views.DashboardDGView', None),
    'vehicules':             ('apps.vehicules.views.VehiculeViewSet', 'list'),
    'releves_km':            ('apps.vehicules.views.ReleveKilometrageViewSet', 'list'),
    'releves_hors_delai':    ('apps.vehicules.views.ReleveKilometrageViewSet', 'saisie_hors_delai'),
    'carburant':             ('apps.carburant.views.PleinViewSet', 'list'),
    'carburant_hors_delai':  ('apps.carburant.views.PleinViewSet', 'saisie_hors_delai'),
    'tournee_cloturer':      ('apps.carburant.views.TourneeEffectueeViewSet', 'cloturer'),
    'tournee_rouvrir':       ('apps.carburant.views.TourneeEffectueeViewSet', 'rouvrir'),
    'tournee_annuler':       ('apps.carburant.views.TourneeEffectueeViewSet', 'annuler'),
    'restitution_mensuelle': ('apps.vehicules.views.ConsommationKmView', 'list'),
    'transactions_total':    ('apps.total_import.views.TransactionCarburantViewSet', 'list'),
    'entretien':             ('apps.entretien.views.InterventionViewSet', 'list'),
    'etat_parc':             ('apps.vehicules.views.VehiculeViewSet', 'etat_parc'),
    'sinistres':             ('apps.sinistres.views.SinistreViewSet', 'list'),
    'budget':                ('apps.budget.views.BudgetViewSet', 'list'),
    'grand_livre':           ('apps.grand_livre.views.LigneGrandLivreViewSet', 'list'),
    'chauffeurs':            ('apps.chauffeurs.views.ChauffeurViewSet', 'list'),
    'demandes':              ('apps.demandes.views.DemandeViewSet', 'list'),
    'controle':              ('apps.controle.views.FicheControleViewSet', 'list'),
    'rapports':              ('apps.rapports.views.RapportCarburantView', None),
    'alertes':               ('apps.alertes.views.AlerteViewSet', 'list'),
    'alertes_generer':       ('apps.alertes.views.AlerteViewSet', 'generer'),
    'faits_marquants':       ('apps.faits_marquants.views.FaitMarquantViewSet', 'list'),
    'faits_marquants_ecriture': ('apps.faits_marquants.views.FaitMarquantViewSet', 'create'),
    'faits_marquants_suppression': ('apps.faits_marquants.views.FaitMarquantViewSet', 'destroy'),
    'utilisateurs':          ('apps.accounts.views.UserViewSet', 'list'),
    'roles':                 ('apps.accounts.views.RoleViewSet', 'create'),
    'permissions':           ('apps.accounts.views.PermissionRoleViewSet', 'list'),
    'parametres':            ('apps.parametrage.views.ParametreViewSet', 'bulk_update'),
    # Droits d'écriture affinés dans la page Paramètres
    'referentiels_ecriture': ('apps.parametrage.views.MarqueVehiculeViewSet', 'create'),
    'circuits_ecriture':     ('apps.demandes.views.TypeDemandeViewSet', 'create'),
    'elements_controle_ecriture': ('apps.controle.views.ElementControleViewSet', 'create'),
}


def peut_acceder(request, chemin_vue, action):
    view = import_string(chemin_vue)()
    view.request, view.args, view.kwargs, view.format_kwarg = request, (), {}, None
    view.action = action
    return all(p.has_permission(request, view) for p in view.get_permissions())


class MesAccesView(generics.GenericAPIView):
    """Écrans accessibles à l'utilisateur connecté : {cle: bool}."""
    permission_classes = [IsAuthenticated]

    def get(self, request):
        return Response({
            cle: peut_acceder(request, chemin, action)
            for cle, (chemin, action) in ACCES_ECRANS.items()
        })
