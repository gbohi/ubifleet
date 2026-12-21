"""UbiFleet — Chauffeurs Views"""

import datetime
from rest_framework import viewsets, filters
from rest_framework.decorators import action
from rest_framework.response import Response
from apps.accounts.permissions import RoleBasedPermission
from apps.core.agences import (
    AgenceMixin, agence_effective, agence_pour_creation, controler_agence, filtrer_par_agence,
)
from django_filters.rest_framework import DjangoFilterBackend
from django.utils import timezone
from django.db.models import Sum, Count

from django.db import transaction
from django.db.models import Q
from rest_framework import status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser

from .models import Chauffeur, DocumentChauffeur
from .serializers import ChauffeurSerializer, DocumentChauffeurSerializer


class ChauffeurViewSet(viewsets.ModelViewSet):
    """
    CRUD chauffeurs.
    GET  /chauffeurs/permis_expirant/          — permis expirant dans 60 jours
    GET  /chauffeurs/{id}/historique_conduite/ — historique pleins + sinistres
    """
    serializer_class = ChauffeurSerializer

    module   = 'chauffeurs'
    role_map = {
        'list': 'operateur',
        'retrieve': 'operateur',
        'create': 'gestionnaire',
        'update': 'gestionnaire',
        'partial_update': 'gestionnaire',
        'destroy': 'responsable_flotte',
        'permis_expirant': 'operateur',
        'historique_conduite': 'operateur',
        'stats': 'operateur',
        'photo': 'gestionnaire',
        'import_excel': 'gestionnaire',
        # Accès à l'application mobile
        'acces': 'gestionnaire',
        'acces_reinitialiser': 'gestionnaire',
        'acces_activer': 'gestionnaire',
        'acces_lot': 'gestionnaire',
    }

    def get_permissions(self):
        return [RoleBasedPermission()]
    filter_backends = [DjangoFilterBackend, filters.SearchFilter, filters.OrderingFilter]
    filterset_fields = ['agence', 'statut']
    search_fields = ['nom', 'prenom', 'matricule', 'numero_permis']
    ordering_fields = ['nom', 'prenom', 'matricule', 'date_expiration_permis']
    ordering = ['nom', 'prenom']

    def get_queryset(self):
        qs = Chauffeur.objects.select_related('agence', 'user').prefetch_related('vehicule_attitré', 'documents')
        # ?en_poste=1 : sans les chauffeurs partis (statut « Départ »)
        if self.action == 'list' and self.request.query_params.get('en_poste'):
            qs = qs.exclude(statut=Chauffeur.Statut.DEPART)
        # ?acces=avec|sans|inactif : accès à l'application mobile
        acces = self.request.query_params.get('acces') if self.action == 'list' else None
        if acces == 'avec':
            qs = qs.filter(user__isnull=False, user__is_active=True)
        elif acces == 'inactif':
            qs = qs.filter(user__isnull=False, user__is_active=False)
        elif acces == 'sans':
            qs = qs.filter(user__isnull=True)
        return filtrer_par_agence(qs, self.request.user)

    def destroy(self, request, *args, **kwargs):
        """Archivage : statut « Départ », affectations en cours terminées (le
        véhicule n'a plus ce chauffeur attitré). L'historique (prises,
        sinistres, affectations passées, documents) est conservé."""
        from apps.vehicules.models import AffectationVehicule
        chauffeur = self.get_object()
        jour = timezone.localdate()
        with transaction.atomic():
            affectations = AffectationVehicule.objects.filter(chauffeur=chauffeur)
            affectations.filter(date_debut__gt=jour).delete()
            affectations.filter(Q(date_fin__isnull=True) | Q(date_fin__gt=jour)).update(date_fin=jour)
            # Fin d'affectation aujourd'hui : le véhicule n'a plus ce chauffeur dès maintenant
            from apps.vehicules.models import Vehicule
            Vehicule.objects.filter(chauffeur_attitré=chauffeur).update(chauffeur_attitré=None)
            chauffeur.statut = Chauffeur.Statut.DEPART
            chauffeur.save(update_fields=['statut', 'updated_at'])
            from apps.alertes.tasks import _check_documents_chauffeurs
            _check_documents_chauffeurs(chauffeur)   # ses alertes documents se clôturent
        return Response({'detail': f"{chauffeur.nom_complet} archivé (statut « Départ »)."}, status=status.HTTP_200_OK)

    @action(detail=False, methods=['get'])
    def stats(self, request):
        """Totaux de tout l'effectif filtré (pas seulement la page affichée)."""
        qs = self.filter_queryset(self.get_queryset()).order_by()
        jour = timezone.localdate()
        par_statut = dict(qs.values_list('statut').annotate(n=Count('id')))
        actifs = qs.exclude(statut=Chauffeur.Statut.DEPART)
        return Response({
            'total': qs.count(),
            'par_statut': {code: par_statut.get(code, 0) for code, _ in Chauffeur.Statut.choices},
            'assignes': actifs.filter(vehicule_attitré__isnull=False).distinct().count(),
            'permis_expires': actifs.filter(date_expiration_permis__lt=jour).count(),
            'permis_expirant': actifs.filter(date_expiration_permis__range=(jour, jour + datetime.timedelta(days=60))).count(),
            'documents_expires': DocumentChauffeur.objects.filter(chauffeur__in=actifs, date_expiration__lt=jour).count(),
        })

    @action(detail=True, methods=['post', 'delete'], parser_classes=[MultiPartParser, FormParser, JSONParser])
    def photo(self, request, pk=None):
        """POST (multipart, champ « photo ») : remplace la photo ; DELETE : la retire."""
        from django.core.exceptions import ValidationError as DjangoValidationError
        chauffeur = self.get_object()
        ancienne = chauffeur.photo.name if chauffeur.photo else None
        if request.method == 'DELETE':
            chauffeur.photo = None
        else:
            fichier = request.FILES.get('photo')
            if not fichier:
                return Response({'detail': 'Aucune photo fournie.'}, status=status.HTTP_400_BAD_REQUEST)
            try:
                for v in Chauffeur._meta.get_field('photo').validators:
                    v(fichier)
            except DjangoValidationError as e:
                return Response({'detail': ' '.join(e.messages)}, status=status.HTTP_400_BAD_REQUEST)
            chauffeur.photo = fichier
        chauffeur.save(update_fields=['photo', 'updated_at'])
        if ancienne and ancienne != (chauffeur.photo.name if chauffeur.photo else None):
            chauffeur.photo.storage.delete(ancienne)
        return Response(self.get_serializer(chauffeur).data)

    @action(detail=False, methods=['post'], parser_classes=[MultiPartParser, FormParser])
    def import_excel(self, request):
        """Import de chauffeurs (Excel, toutes les feuilles, ou CSV).

        Colonnes (1re ligne de chaque feuille, insensible à la casse) :
          obligatoires : matricule, nom, prenom, agence (code ou nom)
          facultatives : telephone, email, date_naissance, adresse, numero_permis,
                         categories_permis, date_obtention_permis, date_expiration_permis,
                         numero_chauffeur_total, notes
        Un matricule existant est mis à jour (seules les cellules renseignées)."""
        from apps.accounts.models import Agence
        from apps.core import tableur
        from apps.core.agences import voit_toutes_agences

        fichier = request.FILES.get('fichier')
        if not fichier:
            return Response({'detail': 'Aucun fichier fourni.'}, status=status.HTTP_400_BAD_REQUEST)
        try:
            lignes = tableur.lire_lignes(fichier)
        except tableur.FichierIllisible as e:
            return Response({'detail': f'Fichier illisible : {e}'}, status=status.HTTP_400_BAD_REQUEST)
        if not lignes:
            return Response({'detail': 'Le fichier ne contient aucune donnée.'}, status=status.HTTP_400_BAD_REQUEST)

        ALIAS = {
            'matricule': ('matricule',), 'nom': ('nom',), 'prenom': ('prenom', 'prénom', 'prenoms', 'prénoms'),
            'agence': ('agence', 'code_agence', 'agence_code'),
            'telephone': ('telephone', 'téléphone', 'tel', 'tél', 'contact'), 'email': ('email', 'e-mail', 'mail'),
            'date_naissance': ('date_naissance', 'date de naissance'), 'adresse': ('adresse',),
            'numero_permis': ('numero_permis', 'n° permis', 'permis', 'numéro permis', 'numero permis'),
            'categories_permis': ('categories_permis', 'catégorie', 'categorie', 'catégories', 'categories'),
            'date_obtention_permis': ('date_obtention_permis', 'date obtention'),
            'date_expiration_permis': ('date_expiration_permis', 'date expiration', 'expiration permis'),
            'numero_chauffeur_total': ('numero_chauffeur_total', 'n° chauffeur total', 'numero total'),
            'notes': ('notes', 'observations'),
        }
        DATES = ('date_naissance', 'date_obtention_permis', 'date_expiration_permis')

        agences = {}
        for a in filtrer_par_agence(Agence.objects.all(), request.user, 'pk'):
            agences[(a.code or '').strip().lower()] = a
            agences[(a.nom or '').strip().lower()] = a

        crees, maj, erreurs = 0, 0, []
        plusieurs = len({f for f, _, _ in lignes}) > 1
        for feuille, num, brut in lignes:
            ou = f'{feuille}, ligne {num}' if plusieurs else f'Ligne {num}'
            val = {}
            for champ, noms in ALIAS.items():
                for n in noms:
                    if n in brut:
                        val[champ] = brut[n]
                        break
            manquants = [c for c in ('matricule', 'nom', 'prenom', 'agence') if not tableur.texte(val.get(c))]
            if manquants:
                erreurs.append(f"{ou} : {', '.join(manquants)} manquant(s).")
                continue
            agence = agences.get(tableur.texte(val['agence']).lower())
            if agence is None:
                erreurs.append(f"{ou} : agence « {tableur.texte(val['agence'])} » introuvable.")
                continue
            if not voit_toutes_agences(request.user) and agence.pk != request.user.agence_id:
                erreurs.append(f"{ou} : import réservé à votre agence.")
                continue
            donnees, invalide = {'agence': agence.pk}, False
            for champ in ALIAS:
                if champ == 'agence' or champ not in val:
                    continue
                if champ in DATES:
                    try:
                        d = tableur.date(val[champ])
                    except ValueError as e:
                        erreurs.append(f'{ou} : {e}.')
                        invalide = True
                        break
                    if d:
                        donnees[champ] = d.isoformat()
                else:
                    t = tableur.texte(val[champ])
                    if t:
                        donnees[champ] = t
            if invalide:
                continue
            existant = Chauffeur.objects.filter(matricule__iexact=donnees['matricule'].strip()).first()
            if existant and not filtrer_par_agence(Chauffeur.objects.filter(pk=existant.pk), request.user).exists():
                erreurs.append(f"{ou} : le matricule {donnees['matricule']} appartient à un chauffeur d'une autre agence.")
                continue
            ser = ChauffeurSerializer(existant, data=donnees, partial=bool(existant), context={'request': request})
            if not ser.is_valid():
                msgs = '; '.join(f"{k} : {' '.join(map(str, v)) if isinstance(v, list) else v}"
                                 for k, v in ser.errors.items())
                erreurs.append(f'{ou} : {msgs}')
                continue
            try:
                with transaction.atomic():
                    if existant:
                        ser.save()
                        maj += 1
                    else:
                        ser.save(created_by=request.user)
                        crees += 1
            except Exception as e:
                erreurs.append(f'{ou} : {e}')

        return Response({
            'crees': crees, 'maj': maj, 'erreurs': erreurs[:100], 'nb_erreurs': len(erreurs),
            'detail': f'{crees} chauffeur(s) créé(s), {maj} mis à jour.',
        })

    def perform_create(self, serializer):
        user = self.request.user
        controler_agence(user, serializer.validated_data)
        serializer.save(created_by=user,
                        agence=agence_pour_creation(user, serializer.validated_data.get('agence')))

    def perform_update(self, serializer):
        controler_agence(self.request.user, serializer.validated_data)
        serializer.save()

    # ── Accès à l'application mobile ─────────────────────────────────
    def _fiche_acces(self, chauffeur, mdp):
        """Ce qu'on remet au chauffeur (le mot de passe n'est montré qu'ici)."""
        return {
            'chauffeur': str(chauffeur.id), 'matricule': chauffeur.matricule,
            'nom_complet': chauffeur.nom_complet,
            'agence_nom': chauffeur.agence.nom if chauffeur.agence_id else '',
            'identifiant': chauffeur.matricule, 'mot_de_passe': mdp,
        }

    def _controler_role(self, request):
        from apps.accounts.permissions import can_assign_role
        from . import acces
        role = acces.role_chauffeur()
        if not can_assign_role(request.user, role):
            raise acces.AccesImpossible("Votre rôle ne permet pas de créer des comptes chauffeur.")

    def _acces(self, fonction):
        from .acces import AccesImpossible
        try:
            return fonction()
        except AccesImpossible as e:
            return Response({'detail': str(e)}, status=status.HTTP_400_BAD_REQUEST)

    @action(detail=True, methods=['post'])
    def acces(self, request, pk=None):
        """Crée l'accès : renvoie l'identifiant et le mot de passe provisoire."""
        from . import acces
        chauffeur = self.get_object()

        def faire():
            self._controler_role(request)
            mdp = acces.creer(chauffeur)
            return Response({**self._fiche_acces(chauffeur, mdp), 'acces_mobile': acces.etat(chauffeur)},
                            status=status.HTTP_201_CREATED)
        return self._acces(faire)

    @action(detail=True, methods=['post'], url_path='acces/reinitialiser')
    def acces_reinitialiser(self, request, pk=None):
        from . import acces
        chauffeur = self.get_object()

        def faire():
            mdp = acces.reinitialiser(chauffeur)
            return Response({**self._fiche_acces(chauffeur, mdp), 'acces_mobile': acces.etat(chauffeur)})
        return self._acces(faire)

    @action(detail=True, methods=['post'], url_path='acces/activer')
    def acces_activer(self, request, pk=None):
        """Corps : {"actif": true|false}."""
        from . import acces
        chauffeur = self.get_object()
        actif = request.data.get('actif')
        if not isinstance(actif, bool):
            return Response({'detail': '« actif » doit valoir true ou false.'}, status=status.HTTP_400_BAD_REQUEST)

        def faire():
            acces.activer(chauffeur, actif)
            chauffeur.user.refresh_from_db()
            return Response({'acces_mobile': acces.etat(chauffeur),
                             'detail': 'Accès réactivé.' if actif else 'Accès désactivé.'})
        return self._acces(faire)

    @action(detail=False, methods=['post'])
    def acces_lot(self, request):
        """Crée les accès manquants des chauffeurs en poste (de l'agence de
        l'utilisateur). Corps facultatif : {"ids": [...]} pour se limiter à
        ces chauffeurs. Renvoie la feuille à remettre (identifiants et mots de
        passe provisoires, montrés une seule fois)."""
        from . import acces
        # Mêmes filtres que la liste (agence, recherche…)
        qs = self.filter_queryset(self.get_queryset()).filter(user__isnull=True)\
            .exclude(statut__in=acces.STATUTS_SANS_ACCES)
        ids = request.data.get('ids')
        if ids is not None:
            if not isinstance(ids, list):
                return Response({'detail': '« ids » doit être une liste.'}, status=status.HTTP_400_BAD_REQUEST)
            qs = qs.filter(pk__in=ids)
        qs = qs.order_by('agence__nom', 'nom', 'prenom')
        total = qs.count()
        if total > acces.MAX_LOT:
            return Response({'detail': f"{total} chauffeurs sans accès : faites-le par agence "
                                       f"({acces.MAX_LOT} au plus à la fois)."},
                            status=status.HTTP_400_BAD_REQUEST)
        try:
            self._controler_role(request)
        except acces.AccesImpossible as e:
            return Response({'detail': str(e)}, status=status.HTTP_400_BAD_REQUEST)
        fiches, erreurs = [], []
        for chauffeur in qs:
            try:
                fiches.append(self._fiche_acces(chauffeur, acces.creer(chauffeur)))
            except acces.AccesImpossible as e:
                erreurs.append(f'{chauffeur.matricule} : {e}')
        return Response({
            'fiches': fiches, 'erreurs': erreurs,
            'detail': f'{len(fiches)} accès créé(s).' if fiches else 'Aucun chauffeur sans accès.',
        })

    @action(detail=False, methods=['get'])
    def permis_expirant(self, request):
        """Chauffeurs dont le permis expire dans les 60 prochains jours."""
        horizon = timezone.now().date() + datetime.timedelta(days=60)
        qs = self.get_queryset().filter(
            date_expiration_permis__lte=horizon,
            date_expiration_permis__gte=timezone.now().date(),
            statut=Chauffeur.Statut.ACTIF
        ).order_by('date_expiration_permis')
        return Response(self.get_serializer(qs, many=True).data)

    @action(detail=True, methods=['get'])
    def historique_conduite(self, request, pk=None):
        """Historique des pleins et sinistres imputés au chauffeur."""
        chauffeur = self.get_object()
        from apps.carburant.models import PleinsCarburant
        from apps.sinistres.models import Sinistre

        pleins_stats = PleinsCarburant.objects.filter(chauffeur=chauffeur).aggregate(
            nb=Count('id'),
            total_litres=Sum('volume_litres'),
            total_montant=Sum('montant_fcfa')
        )
        # Consommation sur les véhicules conduits (12 derniers mois), vs leur référence
        import datetime
        from django.utils import timezone
        from apps.carburant.analyses import classement_chauffeurs
        prises = list(PleinsCarburant.objects.filter(
            chauffeur=chauffeur, date_plein__gte=timezone.localdate() - datetime.timedelta(days=365))
            .select_related('vehicule', 'chauffeur'))
        conso = classement_chauffeurs(prises)
        from apps.parametrage.models import TypeSinistre, libelles
        types = libelles(TypeSinistre)
        statuts = dict(Sinistre.Statut.choices)
        sinistres = [{**s, 'type_libelle': types.get(s['type_sinistre'], s['type_sinistre']),
                      'statut_libelle': statuts.get(s['statut'], s['statut'])}
                     for s in Sinistre.objects.filter(chauffeur=chauffeur).order_by('-date_sinistre').values(
                         'id', 'numero_dossier', 'type_sinistre', 'date_sinistre', 'statut', 'cout_reparation')]

        return Response({
            'chauffeur': self.get_serializer(chauffeur).data,
            'pleins': pleins_stats,
            'consommation_12_mois': conso[0] if conso else None,
            'sinistres': sinistres,
            'nb_sinistres': len(sinistres),
        })


class DocumentChauffeurViewSet(viewsets.ModelViewSet):
    """Documents des chauffeurs (?chauffeur=<id>) ; envoi en multipart (champ « fichier »)."""
    serializer_class = DocumentChauffeurSerializer
    parser_classes = [MultiPartParser, FormParser, JSONParser]
    module   = 'chauffeurs'
    role_map = {'list': 'operateur', 'retrieve': 'operateur', 'create': 'gestionnaire',
                'update': 'gestionnaire', 'partial_update': 'gestionnaire', 'destroy': 'gestionnaire'}
    filter_backends = [DjangoFilterBackend]
    filterset_fields = ['chauffeur', 'type_document']
    pagination_class = None

    def get_permissions(self):
        return [RoleBasedPermission()]

    def get_queryset(self):
        qs = DocumentChauffeur.objects.select_related('chauffeur', 'created_by').order_by('-created_at')
        return filtrer_par_agence(qs, self.request.user, 'chauffeur__agence')

    def _controler(self, chauffeur):
        """Le chauffeur doit être visible par l'utilisateur (même agence)."""
        from rest_framework.exceptions import PermissionDenied
        if not filtrer_par_agence(Chauffeur.objects.filter(pk=chauffeur.pk), self.request.user).exists():
            raise PermissionDenied("Ce chauffeur n'est pas de votre agence.")

    @staticmethod
    def _echeances(chauffeur):
        """Alertes visite médicale / contrat du chauffeur mises à jour aussitôt."""
        from apps.alertes.tasks import _check_documents_chauffeurs
        _check_documents_chauffeurs(chauffeur)

    def perform_create(self, serializer):
        self._controler(serializer.validated_data['chauffeur'])
        doc = serializer.save(created_by=self.request.user)
        self._echeances(doc.chauffeur)

    def perform_update(self, serializer):
        ancien = serializer.instance.fichier.name
        doc = serializer.save()
        if 'fichier' in serializer.validated_data and ancien and ancien != doc.fichier.name:
            doc.fichier.storage.delete(ancien)
        self._echeances(doc.chauffeur)

    def perform_destroy(self, instance):
        nom, chauffeur = instance.fichier.name, instance.chauffeur
        instance.delete()
        if nom:
            instance.fichier.storage.delete(nom)
        self._echeances(chauffeur)
