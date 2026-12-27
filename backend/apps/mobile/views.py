"""UbiFleet — API de l'application mobile des chauffeurs.

Chaque saisie réutilise la vue du web (contrôles du kilométrage, fenêtre de
saisie, tournées, dépenses, alertes…) avec trois différences :
- tout utilisateur connecté peut saisir, sans droit « web » sur le module ;
- il ne voit que SES saisies (créées par lui ou à son nom de chauffeur) ;
- le chauffeur est celui de son compte, jamais choisi par l'application.
Le cloisonnement par agence s'applique comme sur le web (véhicules de son agence).
"""

import json
import uuid
from datetime import timedelta
from decimal import Decimal

from django.db import IntegrityError, transaction
from django.utils.dateparse import parse_datetime
from django.db.models import Q
from django.utils import timezone
from rest_framework import serializers, status, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from apps.carburant.models import PleinsCarburant, PrixCarburant, Station
from apps.carburant import controles_photos
from apps.carburant.serializers import PleinSerializer
from apps.carburant import tournees
from apps.carburant.tournees import en_cours
from apps.carburant.views import PleinViewSet
from apps.accounts.permissions import RoleBasedPermission
from apps.chauffeurs.models import Chauffeur
from apps.controle.models import ElementControle, FicheControle, PhotoControle, PointControleDetail
from apps.controle.serializers import FicheControleDetailSerializer
from apps.controle.views import FicheControleViewSet
from apps.core.agences import filtrer_par_agence, voit_toutes_agences
from apps.entretien.models import DocumentIntervention, Intervention, TypeIntervention
from apps.entretien.serializers import InterventionSerializer
from apps.entretien.views import InterventionViewSet
from apps.parametrage.fenetre_saisie import date_de_reference
from apps.parametrage.models import Tournee, TypeMouvement, TypeSinistre
from apps.sinistres.models import PieceJointeSinistre, Sinistre
from apps.sinistres.views import SinistreViewSet
from apps.vehicules.models import AffectationVehicule, ReleveKilometrage, Vehicule
from apps.vehicules.views import ReleveKilometrageViewSet

from . import historique as hist
from . import reglages
from .models import EnvoiMobile

NOM_TYPE_SIGNALEMENT = 'Signalement chauffeur'
PRIORITE_PAR_ETAT = {
    Intervention.EtatRoulage.OK: Intervention.Priorite.NORMALE,
    Intervention.EtatRoulage.A_VOIR: Intervention.Priorite.HAUTE,
    Intervention.EtatRoulage.IMMOBILISE: Intervention.Priorite.CRITIQUE,
}
MAX_FICHIERS = 10


def enregistrer_fichier(objet, exclure, cle='fichiers'):
    """Contrôle (extension, taille) puis enregistre une pièce jointe ; refus → erreur 400."""
    from django.core.exceptions import ValidationError as ErreurDjango
    try:
        objet.full_clean(exclude=exclure)
    except ErreurDjango as e:
        raise ValidationError({cle: [m for msgs in e.message_dict.values() for m in msgs]})
    objet.save()


def chauffeur_de(user):
    """Fiche chauffeur liée au compte (None si le compte n'en a pas)."""
    return Chauffeur.objects.filter(user=user).select_related('agence').first()


def vehicules_visibles(user):
    return filtrer_par_agence(Vehicule.objects.filter(is_active=True), user)


def _vehicule_court(v, complet=False):
    d = {'id': str(v.id), 'immatriculation': v.immatriculation,
         'kilometrage_actuel': v.kilometrage_actuel}
    if complet:
        d['type_carburant'] = v.type_carburant
    return d


def vehicule_habituel(user, chauffeur):
    """Véhicule proposé par défaut : attitré, sinon affectation en cours,
    sinon celui du dernier relevé saisi."""
    visibles = vehicules_visibles(user)
    if chauffeur:
        v = visibles.filter(chauffeur_attitré=chauffeur).first()
        if v:
            return v
        aff = (AffectationVehicule.objects.filter(chauffeur=chauffeur, date_fin__isnull=True,
                                                  vehicule__in=visibles)
               .select_related('vehicule').order_by('-date_debut').first())
        if aff:
            return aff.vehicule
    r = (ReleveKilometrage.objects.filter(created_by=user, vehicule__in=visibles)
         .select_related('vehicule').order_by('-date_releve', '-heure_releve', '-created_at').first())
    return r.vehicule if r else None


# ── Lecture : accueil, véhicules, référentiels ───────────────────────────

@api_view(['GET'])
@permission_classes([IsAuthenticated])
def accueil(request):
    user = request.user
    c = chauffeur_de(user)
    v = vehicule_habituel(user, c)
    debut_mois = timezone.localdate().replace(day=1)
    mes = Q(created_by=user) | (Q(chauffeur=c) if c else Q(pk__in=[]))
    return Response({
        'config': reglages.config(),
        'chauffeur': {'id': str(c.id), 'matricule': c.matricule, 'nom_complet': c.nom_complet} if c else None,
        'vehicule': _vehicule_court(v) if v else None,
        'compteurs': {
            'releves_mois': ReleveKilometrage.objects.filter(mes, date_releve__gte=debut_mois).count(),
            'prises_mois': PleinsCarburant.objects.filter(mes, date_plein__gte=debut_mois).count(),
            'sinistres_ouverts': Sinistre.objects.filter(mes).exclude(
                statut__in=[Sinistre.Statut.CLOS, Sinistre.Statut.INDEMNISE]).count(),
            'signalements_ouverts': Intervention.objects.filter(
                Q(created_by=user) | (Q(signale_par=c) if c else Q(pk__in=[])),
                statut__in=['planifie', 'en_cours', 'attente_piece']).count(),
        },
        'dernier_controle': hist.dernier_controle(user, c),
        'dernier_releve': hist.dernier_releve(user, c),
        'historique': hist.historique(user, c, 4),
        'suivies': hist.suivies(user, c),
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def historique(request):
    """Mes saisies récentes, tous types confondus (`?limite=`, 50 au plus)."""
    try:
        limite = min(max(int(request.query_params.get('limite', 30)), 1), 50)
    except ValueError:
        limite = 30
    return Response(hist.historique(request.user, chauffeur_de(request.user), limite))


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def vehicules(request):
    """Recherche d'un véhicule par immatriculation (30 résultats au plus).
    `?tous=1` : tous les véhicules visibles, pour la recherche sans réseau."""
    qs = vehicules_visibles(request.user)
    q = (request.query_params.get('search') or '').strip()
    if q:
        qs = qs.filter(immatriculation__icontains=q)
    tous = request.query_params.get('tous') == '1'
    qs = qs.order_by('immatriculation')
    return Response([_vehicule_court(v, complet=tous) for v in (qs[:5000] if tous else qs[:30])])


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def contexte_vehicule(request, pk):
    """Ce qu'il faut savoir avant une saisie : compteur, tournée en cours, prix du litre."""
    v = vehicules_visibles(request.user).filter(pk=pk).first()
    if v is None:
        return Response({'detail': "Véhicule introuvable ou d'une autre agence."}, status=404)
    te = en_cours(v)
    prix = PrixCarburant.en_vigueur(v.type_carburant, timezone.localdate())
    return Response({
        **_vehicule_court(v),
        'type_carburant': v.type_carburant,
        'prix_litre': str(prix.prix) if prix else None,
        'tournee_en_cours': {
            'numero': te.numero, 'tournee': te.tournee_id, 'code': te.tournee.code,
            'libelle': te.tournee.libelle, 'agence_code': te.agence.code if te.agence_id else None,
        } if te else None,
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def referentiels(request):
    user = request.user
    types = list(TypeMouvement.objects.filter(actif=True).order_by('ordre', 'libelle'))
    tournees = filtrer_par_agence(Tournee.objects.filter(actif=True).select_related('agence'), user)
    stations = Station.objects.filter(is_active=True)
    if not voit_toutes_agences(user):
        stations = stations.filter(Q(agence__isnull=True) | Q(agence_id=user.agence_id))
    elements = ElementControle.objects.filter(actif=True).order_by('categorie', 'ordre', 'nom')
    aujourdhui = timezone.localdate()
    carburants = set(PrixCarburant.objects.values_list('type_carburant', flat=True))
    prix = {t: PrixCarburant.en_vigueur(t, aujourdhui) for t in carburants}
    return Response({
        # Prix du jour par carburant : affiché sans réseau (le serveur l'impose à l'envoi)
        'prix_carburant': {t: str(p.prix) for t, p in prix.items() if p},
        'types_releve': [{'code': t.code, 'libelle': t.libelle} for t in types if t.pour_releves],
        'types_prise': [{'code': t.code, 'libelle': t.libelle} for t in types if t.pour_prises],
        'tournees': [{'id': t.id, 'code': t.code, 'libelle': t.libelle, 'agence_code': t.agence.code}
                     for t in tournees.order_by('code', 'agence__code')],
        'stations': [{'id': str(s.id), 'nom': s.nom, 'ville': s.ville} for s in stations.order_by('nom')],
        'types_sinistre': [{'code': t.code, 'libelle': t.libelle}
                           for t in TypeSinistre.objects.filter(actif=True)],
        'zones_probleme': [{'code': c, 'libelle': l} for c, l in Intervention.ZoneProbleme.choices],
        'etats_roulage': [{'code': c, 'libelle': l} for c, l in Intervention.EtatRoulage.choices],
        'types_controle': [{'code': c, 'libelle': l} for c, l in
                           FicheControle.TypeControle.choices],
        'elements_controle': [{'id': e.id, 'nom': e.nom, 'categorie': e.categorie,
                               'categorie_libelle': e.get_categorie_display(),
                               'obligatoire': e.obligatoire} for e in elements],
    })


# ── Saisies : mixin commun ───────────────────────────────────────────────

def _cle_envoi(request):
    brut = request.headers.get('X-Cle-Envoi')
    if not brut:
        return None
    try:
        return uuid.UUID(brut)
    except ValueError:
        raise ValidationError({'detail': "Clé d'envoi invalide."})


def _saisie_le(request):
    """Date de la saisie sur le téléphone (en-tête `X-Saisie-Le`, ISO 8601),
    retenue seulement dans le délai du mode hors ligne."""
    brut = request.headers.get('X-Saisie-Le')
    d = parse_datetime(brut) if brut else None
    if d is None:
        return None
    if timezone.is_naive(d):
        d = timezone.make_aware(d)
    maintenant = timezone.now()
    if d > maintenant + timedelta(minutes=5) or d < maintenant - timedelta(days=reglages.hors_ligne_jours()):
        return None
    return d


class MesSaisiesMixin:
    """À placer avant la vue du web. Liste, détail et création seulement.

    Création : les vues filles surchargent `creer` (et non `create`), qui
    s'exécute dans une transaction avec l'anti-doublon des envois mobiles."""
    http_method_names = ['get', 'post', 'head', 'options']
    champ_chauffeur = 'chauffeur'
    saisie = ''          # préfixe d'URL (renseigné par urls.py)

    def get_permissions(self):
        return [IsAuthenticated()]

    def check_permissions(self, request):
        # Sans passer par l'exception « auteur » des corrections du web
        for permission in self.get_permissions():
            if not permission.has_permission(request, self):
                self.permission_denied(request)
        # Création : un chauffeur (fiche liée au compte) saisit librement ;
        # un autre compte garde les droits de son rôle sur le module.
        if self.action == 'create' and chauffeur_de(request.user) is None \
                and not RoleBasedPermission().has_permission(request, self):
            self.permission_denied(request, message=(
                "Votre compte n'est relié à aucune fiche chauffeur et votre rôle ne permet pas cette saisie."))

    def get_queryset(self):
        user = self.request.user
        mes = Q(created_by=user)
        c = chauffeur_de(user)
        if c:
            mes |= Q(**{self.champ_chauffeur: c})
        return super().get_queryset().filter(mes)

    def perform_create(self, serializer):
        serializer.validated_data[self.champ_chauffeur] = chauffeur_de(self.request.user)
        super().perform_create(serializer)

    def _deja_recue(self, request, cle):
        envoi = EnvoiMobile.objects.filter(cle=cle, user=request.user).first()
        if envoi is None:
            return None
        obj = self.get_queryset().filter(pk=envoi.objet_id).first()
        if obj is None:
            return None
        if hasattr(self, 'serializer_detail'):
            data = self.serializer_detail(obj, context=self.get_serializer_context()).data
        else:
            data = self.get_serializer(obj).data
        return Response(data, status=status.HTTP_200_OK, headers={'X-Deja-Recu': '1'})

    def create(self, request, *args, **kwargs):
        cle = _cle_envoi(request)
        if cle:
            deja = self._deja_recue(request, cle)
            if deja is not None:
                return deja
            if EnvoiMobile.objects.filter(cle=cle).exists():
                raise ValidationError({'detail': "Clé d'envoi déjà utilisée."})
        saisie_le = _saisie_le(request)
        reference = timezone.localtime(saisie_le).date() if saisie_le else None
        try:
            with transaction.atomic(), date_de_reference(reference):
                reponse = self.creer(request, *args, **kwargs)
                if cle:
                    EnvoiMobile.objects.create(cle=cle, user=request.user, saisie=self.saisie,
                                               objet_id=reponse.data['id'], saisie_le=saisie_le)
        except IntegrityError:
            # Même saisie reçue deux fois en même temps : l'autre envoi l'a créée
            deja = self._deja_recue(request, cle) if cle else None
            if deja is None:
                raise
            return deja
        return reponse

    def creer(self, request, *args, **kwargs):
        return super().create(request, *args, **kwargs)

    @staticmethod
    def fichiers(request, cle='fichiers'):
        fichiers = request.FILES.getlist(cle)
        if len(fichiers) > MAX_FICHIERS:
            raise ValidationError({cle: f"{MAX_FICHIERS} fichiers au plus."})
        return fichiers


# ── Relevés kilométriques ────────────────────────────────────────────────

class MesRelevesViewSet(MesSaisiesMixin, ReleveKilometrageViewSet):
    pass


# ── Prises de carburant : prix du litre imposé ───────────────────────────

class PriseMobileSerializer(PleinSerializer):
    class Meta(PleinSerializer.Meta):
        read_only_fields = PleinSerializer.Meta.read_only_fields + ['prix_litre', 'montant_fcfa', 'agence']
        extra_kwargs = {}


class MesPrisesViewSet(MesSaisiesMixin, PleinViewSet):
    def get_serializer_class(self):
        return PriseMobileSerializer

    @transaction.atomic
    def perform_create(self, serializer):
        d = serializer.validated_data
        # Dernière prise de la tournée : le chauffeur la clôture lui-même (KM retour = compteur
        # de la prise), sans le droit « Clôturer une tournée » exigé sur le web.
        cloturer = d.pop('cloturer_tournee', False)
        commentaire = d.pop('commentaire_tournee', '')
        prix = PrixCarburant.en_vigueur(d['vehicule'].type_carburant, d['date_plein'])
        if prix is None:
            raise ValidationError({'prix_litre': (
                "Aucun prix du carburant n'est configuré pour ce véhicule à cette date. "
                "Prévenez votre gestionnaire de parc.")})
        d['prix_litre'] = prix.prix
        d['montant_fcfa'] = (prix.prix * d['volume_litres']).quantize(Decimal('0.01'))
        super().perform_create(serializer)
        # Lecture des photos faite sur le téléphone : gardée, comparée à la saisie
        plein = serializer.instance
        lecture = controles_photos.nettoyer(self.request.data.get('lecture_photos'))
        if lecture:
            plein.lecture_photos = lecture
            plein.controles_photos = controles_photos.verifier(plein, lecture)
            PleinsCarburant.objects.filter(pk=plein.pk).update(
                lecture_photos=plein.lecture_photos, controles_photos=plein.controles_photos)
            controles_photos.alerter(plein)
        if cloturer and plein.type_mouvement == TypeMouvement.CODE_TOURNEE:
            plein.refresh_from_db()
            te = plein.tournee_effectuee
            if te and te.statut == te.Statut.EN_COURS:
                tournees.cloturer(te, self.request.user, commentaire=commentaire.strip(),
                                  verifier_droit=False)
            serializer.instance = PleinsCarburant.objects.get(pk=plein.pk)


# ── Sinistres : déclaration avec photos et documents ─────────────────────

class MesSinistresViewSet(MesSaisiesMixin, SinistreViewSet):
    def creer(self, request, *args, **kwargs):
        fichiers = self.fichiers(request)
        reponse = super().creer(request, *args, **kwargs)
        sinistre = Sinistre.objects.get(pk=reponse.data['id'])
        for f in fichiers:
            image = (getattr(f, 'content_type', '') or '').startswith('image/')
            pj = PieceJointeSinistre(sinistre=sinistre, nom=f.name[:100], fichier=f,
                                     type_document='photo' if image else 'autre',
                                     created_by=request.user)
            enregistrer_fichier(pj, ['sinistre', 'created_by'])
        sinistre.refresh_from_db()
        return Response(self.get_serializer(sinistre).data, status=status.HTTP_201_CREATED)


# ── Signalement d'un problème (intervention d'entretien) ─────────────────

class SignalementSerializer(InterventionSerializer):
    # Photos jointes au signalement (affichées dans le détail sur le mobile)
    photos = serializers.SerializerMethodField()

    class Meta(InterventionSerializer.Meta):
        fields = InterventionSerializer.Meta.fields + ['photos']
        read_only_fields = InterventionSerializer.Meta.read_only_fields + [
            'type_intervention', 'date_planifiee', 'statut', 'priorite', 'prestataire',
            'date_debut', 'date_fin', 'prochain_km', 'cout_estime', 'cout_reel',
            'rapport_intervention', 'facture', 'bon_travail', 'kilometrage_intervention',
        ]

    def get_photos(self, obj):
        request = self.context.get('request')
        return [{'id': str(d.id), 'nom': d.nom,
                 'url': request.build_absolute_uri(d.fichier.url) if request else d.fichier.url}
                for d in obj.documents.all() if d.fichier]

    def validate(self, attrs):
        attrs = super().validate(attrs)
        manquants = {c: "Ce champ est obligatoire." for c in ('constate_le', 'zone_probleme', 'etat_roulage')
                     if not attrs.get(c)}
        if not (attrs.get('description') or '').strip():
            manquants['description'] = "Décrivez le problème en quelques mots."
        if manquants:
            raise serializers.ValidationError(manquants)
        if attrs['constate_le'] > timezone.now() + timedelta(minutes=5):
            raise serializers.ValidationError({'constate_le': "La date du constat ne peut pas être dans le futur."})
        return attrs


class MesSignalementsViewSet(MesSaisiesMixin, InterventionViewSet):
    champ_chauffeur = 'signale_par'

    def get_serializer_class(self):
        return SignalementSerializer

    def perform_create(self, serializer):
        d = serializer.validated_data
        type_signalement = (TypeIntervention.objects.filter(nom=NOM_TYPE_SIGNALEMENT).first()
                            or TypeIntervention.objects.create(nom=NOM_TYPE_SIGNALEMENT, categorie='curatif'))
        d.update({
            'type_intervention': type_signalement,
            'date_planifiee': timezone.localtime(d['constate_le']).date(),
            'statut': Intervention.Statut.PLANIFIE,
            'priorite': PRIORITE_PAR_ETAT[d['etat_roulage']],
            'kilometrage_intervention': d['vehicule'].kilometrage_actuel,
        })
        super().perform_create(serializer)

    def creer(self, request, *args, **kwargs):
        fichiers = self.fichiers(request)
        reponse = super().creer(request, *args, **kwargs)
        intervention = Intervention.objects.get(pk=reponse.data['id'])
        for f in fichiers:
            doc = DocumentIntervention(intervention=intervention, fichier=f, nom=f.name[:255],
                                       type_doc=DocumentIntervention.TypeDocument.AUTRE)
            enregistrer_fichier(doc, ['intervention'])
        return Response(self.get_serializer(intervention).data, status=status.HTTP_201_CREATED)


# ── Contrôle véhicule : fiche, points et photos en un seul envoi ─────────

TYPES_PHOTO = {c for c, _ in PhotoControle.TypePhoto.choices}


class MesControlesViewSet(MesSaisiesMixin, FicheControleViewSet):
    serializer_detail = FicheControleDetailSerializer

    def get_serializer_class(self):
        if self.action == 'retrieve':
            return FicheControleDetailSerializer
        return super().get_serializer_class()

    @staticmethod
    def _points(request):
        brut = request.data.get('points') or '[]'
        try:
            points = json.loads(brut) if isinstance(brut, str) else brut
            assert isinstance(points, list)
        except (ValueError, AssertionError):
            raise ValidationError({'points': "Liste des points illisible."})
        elements = {e.id: e for e in ElementControle.objects.filter(actif=True)}
        vus, propres = set(), []
        for p in points:
            try:
                element = elements[int(p.get('element'))]
            except (KeyError, TypeError, ValueError):
                raise ValidationError({'points': "Point de contrôle inconnu ou désactivé."})
            statut = p.get('statut')
            if statut not in {c for c, _ in PointControleDetail.Statut.choices}:
                raise ValidationError({'points': f"{element.nom} : statut invalide."})
            gravite = p.get('gravite') or None
            if statut == 'non_conforme' and gravite not in {c for c, _ in PointControleDetail.Gravite.choices}:
                raise ValidationError({'points': f"{element.nom} : indiquez la gravité du problème."})
            if element.id in vus:
                continue
            vus.add(element.id)
            propres.append((element, statut, gravite if statut == 'non_conforme' else None,
                            (p.get('remarque') or '').strip()[:1000]))
        manquants = [e.nom for e in elements.values() if e.obligatoire and e.id not in vus]
        if manquants:
            raise ValidationError({'points': "Points obligatoires non renseignés : " + ', '.join(manquants) + '.'})
        if not propres:
            raise ValidationError({'points': "Aucun point contrôlé."})
        return propres

    def creer(self, request, *args, **kwargs):
        points = self._points(request)
        photos = [(cle[len('photo_'):], f) for cle, f in request.FILES.items() if cle.startswith('photo_')]
        if len(photos) > MAX_FICHIERS:
            raise ValidationError({'photos': f"{MAX_FICHIERS} photos au plus."})
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        self.perform_create(serializer)
        fiche = serializer.instance
        PointControleDetail.objects.bulk_create([
            PointControleDetail(fiche=fiche, element=e, statut=s, gravite=g, remarque=r)
            for e, s, g, r in points])
        for type_photo, f in photos:
            photo = PhotoControle(fiche=fiche, image=f,
                                  type_photo=type_photo if type_photo in TYPES_PHOTO else 'autre')
            enregistrer_fichier(photo, ['fiche'], 'photos')
        # Envoyer = valider : statut global calculé, alerte si non-conformité grave
        fiche.statut_global = fiche.calculer_statut_global()
        fiche.validee_le = timezone.now()
        fiche.validee_par = request.user
        fiche.save()
        self._alerter_non_conformites(fiche)
        return Response(FicheControleDetailSerializer(fiche, context=self.get_serializer_context()).data,
                        status=status.HTTP_201_CREATED)
