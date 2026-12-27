"""UbiFleet — Historique du chauffeur pour l'accueil de l'application mobile.

Toutes ses saisies (relevés, prises, sinistres, problèmes signalés, contrôles)
fusionnées et triées de la plus récente à la plus ancienne, sous une forme
courte commune : type, titre, résumé, moment, statut et couleur du statut.
"""

from datetime import datetime, time, timedelta

from django.db.models import Q
from django.utils import timezone

from apps.carburant.models import PleinsCarburant
from apps.controle.models import FicheControle
from apps.entretien.models import Intervention
from apps.parametrage.models import TypeMouvement, TypeSinistre
from apps.sinistres.models import Sinistre
from apps.vehicules.models import ReleveKilometrage

# Couleur des statuts, comme les listes de l'application
TONS = {
    'prises': {'valide': 'vert', 'en_attente': 'bleu', 'anomalie': 'orange', 'rejete': 'rouge'},
    'sinistres': {'declare': 'bleu', 'en_instruction': 'orange', 'expertise': 'orange',
                  'reparation': 'orange', 'indemnise': 'vert', 'clos': 'gris', 'conteste': 'rouge'},
    'signalements': {'planifie': 'bleu', 'en_cours': 'orange', 'attente_piece': 'orange',
                     'termine': 'vert', 'annule': 'gris'},
    'controles': {'conforme': 'vert', 'non_conforme': 'rouge', 'partiel': 'orange', 'en_cours': 'bleu'},
}

# Saisies dont le gestionnaire fait évoluer le statut (cloche de l'accueil)
SUIVIES = ('prises', 'sinistres', 'signalements')


def _moment(d, h=None):
    """Date (et heure) de la saisie, en heure locale, sans fuseau."""
    if isinstance(d, datetime):
        return timezone.localtime(d).replace(tzinfo=None) if timezone.is_aware(d) else d
    return datetime.combine(d, h or time(0, 0))


def _nombre(v):
    """« 35.00 » → « 35 » ; « 33.93 » → « 33,93 »."""
    texte = f'{v:.2f}'.rstrip('0').rstrip('.')
    return texte.replace('.', ',')


def _milliers(n):
    return f'{int(n):,}'.replace(',', '\u202f')


def _ligne(type_, obj, titre, resume, moment, statut='', statut_display=''):
    return {
        'type': type_,
        'id': str(obj.id),
        'titre': titre,
        'resume': resume,
        'quand': _moment(*moment).isoformat(timespec='minutes'),
        'statut': statut,
        'statut_display': statut_display,
        'ton': TONS.get(type_, {}).get(statut, 'gris') if statut else '',
        'cree_le': obj.created_at.isoformat(),
        'modifie_le': (getattr(obj, 'updated_at', None) or obj.created_at).isoformat(),
    }


def _releves(mes, n):
    libelles = dict(TypeMouvement.objects.values_list('code', 'libelle'))
    for r in (ReleveKilometrage.objects.filter(mes).select_related('vehicule')
              .order_by('-date_releve', '-heure_releve', '-created_at')[:n]):
        titre = 'Relevé de kilométrage'
        if r.type_mouvement and r.type_mouvement != 'releve':
            titre = f"Relevé km · {libelles.get(r.type_mouvement) or r.type_mouvement}"
        yield _ligne('releves', r, titre, f'{_milliers(r.kilometrage)} km · {r.vehicule.immatriculation}',
                     (r.date_releve, r.heure_releve))


def _prises(mes, n):
    for p in (PleinsCarburant.objects.filter(mes).select_related('vehicule', 'station')
              .order_by('-date_plein', '-heure_plein', '-created_at')[:n]):
        morceaux = [f'{_nombre(p.volume_litres)} L']
        morceaux.append(p.station.nom if p.station_id else f'{_milliers(p.montant_fcfa)} F')
        yield _ligne('prises', p, 'Prise de carburant', ' · '.join(morceaux), (p.date_plein, p.heure_plein),
                     p.statut_validation, p.get_statut_validation_display())


def _sinistres(mes, n):
    libelles = dict(TypeSinistre.objects.values_list('code', 'libelle'))
    for s in (Sinistre.objects.filter(mes).select_related('vehicule')
              .order_by('-date_sinistre', '-heure_sinistre', '-created_at')[:n]):
        type_ = libelles.get(s.type_sinistre) or 'Sinistre'
        yield _ligne('sinistres', s, f'Sinistre · {type_}',
                     ' · '.join(x for x in (s.vehicule.immatriculation, (s.lieu or '').strip()) if x),
                     (s.date_sinistre, s.heure_sinistre), s.statut, s.get_statut_display())


def _signalements(mes, n):
    for i in Intervention.objects.filter(mes).select_related('vehicule').order_by('-created_at')[:n]:
        zone = i.get_zone_probleme_display() if i.zone_probleme else ''
        description = ' '.join((i.description or '').split())
        if len(description) > 60:
            description = description[:57].rstrip() + '…'
        yield _ligne('signalements', i, f'Problème · {zone}' if zone else 'Problème signalé',
                     ' · '.join(x for x in (i.vehicule.immatriculation, description) if x),
                     (i.constate_le or i.created_at,), i.statut, i.get_statut_display())


def _controles(mes, n):
    for f in FicheControle.objects.filter(mes).select_related('vehicule').order_by('-date_heure')[:n]:
        yield _ligne('controles', f, f'Contrôle · {f.get_type_controle_display()}',
                     f'{f.vehicule.immatriculation} · {_milliers(f.kilometrage)} km', (f.date_heure,),
                     f.statut_global, f.get_statut_global_display())


def filtres(user, chauffeur):
    """Filtre « mes saisies » de chaque type, comme les listes de l'application."""
    def mes(champ):
        q = Q(created_by=user)
        return q | Q(**{champ: chauffeur}) if chauffeur else q
    return {'releves': mes('chauffeur'), 'prises': mes('chauffeur'), 'sinistres': mes('chauffeur'),
            'signalements': mes('signale_par'), 'controles': mes('chauffeur')}


SOURCES = {'releves': _releves, 'prises': _prises, 'sinistres': _sinistres,
           'signalements': _signalements, 'controles': _controles}


def historique(user, chauffeur, limite=4):
    """Les `limite` saisies les plus récentes, tous types confondus."""
    f = filtres(user, chauffeur)
    lignes = [ligne for type_, source in SOURCES.items() for ligne in source(f[type_], limite)]
    lignes.sort(key=lambda l: (l['quand'], l['cree_le']), reverse=True)
    return lignes[:limite]


def suivies(user, chauffeur, jours=30, limite=50):
    """Saisies dont le statut a pu changer récemment (modifiées depuis `jours` jours) :
    l'application compare leur statut à celui qu'elle a déjà vu."""
    f = filtres(user, chauffeur)
    depuis = timezone.now() - timedelta(days=jours)
    modeles = {'prises': PleinsCarburant, 'sinistres': Sinistre, 'signalements': Intervention}
    lignes = []
    for type_ in SUIVIES:
        ids = list(modeles[type_].objects.filter(f[type_], updated_at__gte=depuis)
                   .order_by('-updated_at').values_list('id', flat=True)[:limite])
        if ids:
            lignes += SOURCES[type_](f[type_] & Q(id__in=ids), limite)
    lignes.sort(key=lambda l: l['modifie_le'], reverse=True)
    return lignes[:limite]


def dernier_controle(user, chauffeur):
    f = (FicheControle.objects.filter(filtres(user, chauffeur)['controles'])
         .order_by('-date_heure').first())
    if f is None:
        return None
    return {'id': str(f.id), 'date_heure': _moment(f.date_heure).isoformat(timespec='minutes'),
            'statut': f.statut_global, 'statut_display': f.get_statut_global_display()}


def dernier_releve(user, chauffeur):
    r = (ReleveKilometrage.objects.filter(filtres(user, chauffeur)['releves'])
         .order_by('-date_releve').values_list('date_releve', flat=True).first())
    return r.isoformat() if r else None
