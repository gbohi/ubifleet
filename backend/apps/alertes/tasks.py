"""UbiFleet — Génération d'alertes (Celery + appel direct)"""

import datetime
from django.utils import timezone


PRIORITE_PAR_NIVEAU = {
    'attention': 'normale',
    'urgent':    'haute',
    'depasse':   'critique',
}


def _signaler(niveau_echeance, cible, type_alerte, defaults):
    """Crée / met à jour l'alerte active d'une échéance, avec la priorité
    correspondant à son niveau (attention, urgent, dépassé)."""
    from apps.alertes.models import Alerte
    defaults = {**defaults, 'priorite': PRIORITE_PAR_NIVEAU[niveau_echeance],
                'statut': Alerte.Statut.ACTIVE}
    Alerte.objects.update_or_create(
        **cible, type_alerte=type_alerte,
        statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE],
        defaults=defaults,
    )


def _check_documents():
    """
    Documents véhicule (assurance, CT, carte de transport, vignette) : alerte
    selon les seuils de chaque échéance (Paramètres › Échéances). Seul le
    document le plus récent de chaque type compte pour un véhicule.
    Appelable directement (sans Celery) et via @shared_task.
    """
    from apps.vehicules.models import DocumentVehicule, TypeDocumentVehicule
    from apps.alertes.models import Alerte
    from apps.parametrage.echeances import DEPASSE, OK, NC, niveau, tous_les_seuils

    today  = timezone.now().date()
    seuils = tous_les_seuils()

    # Code document → (type alerte « expire bientôt », type « expiré », libellé)
    CODE_MAP = {
        TypeDocumentVehicule.CODE_ASSURANCE:       (Alerte.TypeAlerte.ASSURANCE_EXPIRATION,
                                                    Alerte.TypeAlerte.ASSURANCE_EXPIREE,
                                                    'Assurance'),
        TypeDocumentVehicule.CODE_CT:              (Alerte.TypeAlerte.CT_EXPIRATION,
                                                    Alerte.TypeAlerte.CT_EXPIREE,
                                                    'Contrôle technique'),
        TypeDocumentVehicule.CODE_CARTE_TRANSPORT: ('carte_transport_exp',
                                                    'carte_transport_expiree',
                                                    'Carte de transport'),
        TypeDocumentVehicule.CODE_VIGNETTE:        ('vignette_exp',
                                                    'vignette_expiree',
                                                    'Vignette'),
    }

    # Échéance la plus lointaine par (véhicule, type) ; l'assurance tient
    # compte aussi des contrats (Sinistres & Assurances).
    from apps.vehicules.assurance import fins_assurance
    from apps.vehicules.models import Vehicule
    derniers = {}
    for doc in (DocumentVehicule.objects
                .filter(date_expiration__isnull=False, type_document__code__in=CODE_MAP,
                        vehicule__is_active=True)
                .select_related('vehicule', 'vehicule__agence', 'type_document')):
        k = (doc.vehicule_id, doc.type_document.code)
        if k not in derniers or doc.date_expiration > derniers[k][0]:
            derniers[k] = (doc.date_expiration, doc.vehicule)
    fins = fins_assurance()
    vehicules = {v.id: v for v in Vehicule.objects.filter(id__in=fins, is_active=True).select_related('agence')}
    for vid, fin in fins.items():
        if vid in vehicules:
            derniers[(vid, TypeDocumentVehicule.CODE_ASSURANCE)] = (fin, vehicules[vid])

    for (_, code), (date_expiration, v) in derniers.items():
        type_exp, type_expire, label = CODE_MAP[code]
        jours = (date_expiration - today).days
        niv   = niveau(jours, *seuils[code])
        if niv in (OK, NC):
            # Échéance renouvelée : l'alerte éventuelle n'a plus lieu d'être
            Alerte.objects.filter(vehicule=v, type_alerte__in=[type_exp, type_expire],
                                  statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE]).update(
                statut=Alerte.Statut.TRAITEE, date_traitement=timezone.now(),
                notes_traitement='Échéance renouvelée.')
            continue
        if niv == DEPASSE:
            _signaler(niv, {'vehicule': v}, type_expire, {
                'titre':   f'{label} EXPIRÉ — {v.immatriculation}',
                'message': (f"Le document « {label} » du véhicule {v.immatriculation} "
                            f"a expiré le {date_expiration:%d/%m/%Y}. Renouvellement urgent requis."),
                'agence': v.agence, 'date_echeance': date_expiration,
            })
        else:
            _signaler(niv, {'vehicule': v}, type_exp, {
                'titre':   f'{label} expire J-{jours} — {v.immatriculation}',
                'message': (f"Le document « {label} » du véhicule {v.immatriculation} "
                            f"expire le {date_expiration:%d/%m/%Y} (dans {jours} jour(s))."),
                'agence': v.agence, 'date_echeance': date_expiration,
            })


def _check_vehicule_km():
    """Révision : alerte dès le seuil urgent (km restants), critique une
    fois le kilométrage de révision dépassé."""
    from apps.vehicules.models import Vehicule
    from apps.alertes.models import Alerte
    from apps.parametrage.echeances import URGENT, DEPASSE, niveau, seuils

    attention, urgent = seuils('revision')
    for v in Vehicule.objects.filter(is_active=True, kilometrage_revision__gt=0).select_related('agence'):
        restant = v.kilometrage_revision - v.kilometrage_actuel
        niv = niveau(restant, attention, urgent)
        if niv not in (URGENT, DEPASSE):
            continue
        message = (
            f'Le véhicule {v.immatriculation} a dépassé son kilométrage de révision '
            f'({v.kilometrage_actuel} km / prévu {v.kilometrage_revision} km).'
            if niv == DEPASSE else
            f'Révision du véhicule {v.immatriculation} dans {restant} km '
            f'({v.kilometrage_actuel} km / prévu {v.kilometrage_revision} km).'
        )
        _signaler(niv, {'vehicule': v}, Alerte.TypeAlerte.REVISION_DUE, {
            'titre': f'Révision {"dépassée" if niv == DEPASSE else "à prévoir"} — {v.immatriculation}',
            'message': message, 'agence': v.agence,
        })


def _check_pneus():
    """Pneus en service : une alerte par pneu dès le seuil « attention » avant le
    kilométrage de remplacement prévu (priorité normale, haute à l'urgent, critique
    une fois dépassé). Les alertes des pneus qui ne sont plus concernés (changés,
    km de remplacement repoussé…) sont fermées."""
    from apps.entretien.models import SuiviPneus
    from apps.alertes.models import Alerte
    from apps.parametrage.echeances import ATTENTION, URGENT, DEPASSE, niveau, seuils

    attention, urgent = seuils('pneus')
    signales = []
    for p in (SuiviPneus.objects
              .filter(statut='en_service', kilometrage_remplacement__isnull=False,
                      vehicule__is_active=True)
              .select_related('vehicule', 'vehicule__agence')):
        v = p.vehicule
        restant = p.kilometrage_remplacement - v.kilometrage_actuel
        niv = niveau(restant, attention, urgent)
        if niv not in (ATTENTION, URGENT, DEPASSE):
            continue
        signales.append(p.id)
        pos = p.get_position_display()
        if niv == DEPASSE:
            titre = f'Pneu à changer (dépassé de {-restant} km) — {v.immatriculation} ({pos})'
        else:
            titre = f'Pneu à changer dans {restant} km — {v.immatriculation} ({pos})'
        _signaler(niv, {'vehicule': v, 'pneu': p}, Alerte.TypeAlerte.PNEU_USURE, {
            'titre': titre,
            'message': (f'Pneu {pos} du véhicule {v.immatriculation}'
                        f'{" (" + p.marque + ")" if p.marque else ""} : monté à {p.kilometrage_montage} km, '
                        f'remplacement prévu à {p.kilometrage_remplacement} km, '
                        f'véhicule à {v.kilometrage_actuel} km.'),
            'agence': v.agence,
        })
    fermer_alertes_pneus(exclure=signales)


def fermer_alertes_pneus(pneus=None, exclure=None, note="Fermée automatiquement : le pneu n'est plus à changer."):
    """Ferme les alertes « pneu à changer » ouvertes : celles des pneus donnés, ou
    toutes sauf celles des pneus exclus (et les anciennes alertes sans pneu)."""
    from apps.alertes.models import Alerte
    qs = Alerte.objects.filter(type_alerte=Alerte.TypeAlerte.PNEU_USURE,
                               statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE])
    if pneus is not None:
        qs = qs.filter(pneu__in=pneus)
    if exclure is not None:
        qs = qs.exclude(pneu__in=exclure)
    return qs.update(statut=Alerte.Statut.TRAITEE, date_traitement=timezone.now(), notes_traitement=note)


def _check_permis():
    """Permis des chauffeurs actifs, selon l'échéance « Permis de conduire »."""
    from apps.chauffeurs.models import Chauffeur
    from apps.alertes.models import Alerte
    from apps.parametrage.echeances import DEPASSE, OK, NC, niveau, seuils

    today = timezone.now().date()
    attention, urgent = seuils('permis')
    for c in Chauffeur.objects.filter(
        date_expiration_permis__isnull=False,
        date_expiration_permis__lte=today + datetime.timedelta(days=attention),
        statut=Chauffeur.Statut.ACTIF,
    ).select_related('agence'):
        jours = (c.date_expiration_permis - today).days
        niv = niveau(jours, attention, urgent)
        if niv in (OK, NC):
            continue
        expire = niv == DEPASSE
        _signaler(niv, {'chauffeur': c},
                  Alerte.TypeAlerte.PERMIS_EXPIRE if expire else Alerte.TypeAlerte.PERMIS_EXPIRATION, {
            'titre': (f'Permis EXPIRÉ — {c.nom_complet}' if expire
                      else f'Permis expire J-{jours} — {c.nom_complet}'),
            'message': (f"Le permis du chauffeur {c.nom_complet} ({c.matricule}) "
                        f"{'a expiré' if expire else 'expire'} le {c.date_expiration_permis}."),
            'agence': c.agence, 'date_echeance': c.date_expiration_permis,
        })


def _check_documents_chauffeurs(chauffeur=None):
    """Visite médicale et contrat de travail des chauffeurs en poste (onglet
    Documents) : échéance sur la date d'expiration du document le plus récent
    de chaque type (Paramètres › Échéances). L'alerte se clôture d'elle-même
    quand le document est renouvelé, supprimé ou le chauffeur parti."""
    from apps.alertes.models import Alerte
    from apps.chauffeurs.models import Chauffeur, DocumentChauffeur
    from apps.parametrage.echeances import DEPASSE, OK, NC, niveau, seuils

    T = Alerte.TypeAlerte
    TYPES = {
        'visite_medicale': (T.VISITE_MEDICALE_EXPIRATION, T.VISITE_MEDICALE_EXPIREE, 'Visite médicale'),
        'contrat':         (T.CONTRAT_EXPIRATION, T.CONTRAT_EXPIRE, 'Contrat de travail'),
    }
    today = timezone.localdate()
    docs = (DocumentChauffeur.objects
            .filter(type_document__in=TYPES, date_expiration__isnull=False)
            .exclude(chauffeur__statut=Chauffeur.Statut.DEPART)
            .select_related('chauffeur', 'chauffeur__agence'))
    if chauffeur is not None:
        docs = docs.filter(chauffeur=chauffeur)
    # Document le plus récent (expiration la plus lointaine) par (chauffeur, type)
    derniers = {}
    for d in docs:
        k = (d.chauffeur_id, d.type_document)
        if k not in derniers or d.date_expiration > derniers[k].date_expiration:
            derniers[k] = d

    signalees = set()
    for (_, code), d in derniers.items():
        type_exp, type_expire, label = TYPES[code]
        jours = (d.date_expiration - today).days
        niv = niveau(jours, *seuils(code))
        if niv in (OK, NC):
            continue
        c = d.chauffeur
        expire = niv == DEPASSE
        type_alerte = type_expire if expire else type_exp
        # Une seule alerte ouverte par chauffeur et document : l'autre type se clôture
        Alerte.objects.filter(chauffeur=c, type_alerte=type_exp if expire else type_expire,
                              statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE]).update(
            statut=Alerte.Statut.TRAITEE, date_traitement=timezone.now(),
            notes_traitement="Remplacée par l'alerte de l'échéance suivante.")
        _signaler(niv, {'chauffeur': c}, type_alerte, {
            'titre': (f'{label} EXPIRÉ(E) — {c.nom_complet}' if expire
                      else f'{label} expire J-{jours} — {c.nom_complet}'),
            'message': (f"{label} du chauffeur {c.nom_complet} ({c.matricule}) "
                        + (f"expiré(e) depuis le {d.date_expiration:%d/%m/%Y}." if expire
                           else f"expire le {d.date_expiration:%d/%m/%Y} (dans {jours} jour(s)).")
                        + " Ajoutez le document renouvelé dans l'onglet Documents de la fiche du chauffeur."),
            'agence': c.agence, 'date_echeance': d.date_expiration,
        })
        signalees.add((c.pk, type_alerte))

    # Alertes devenues sans objet : document renouvelé, supprimé, ou chauffeur parti
    ouvertes = Alerte.objects.filter(
        type_alerte__in=[t for paire in TYPES.values() for t in paire[:2]],
        statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE])
    if chauffeur is not None:
        ouvertes = ouvertes.filter(chauffeur=chauffeur)
    for a in ouvertes:
        if (a.chauffeur_id, a.type_alerte) not in signalees:
            a.statut = Alerte.Statut.TRAITEE
            a.date_traitement = timezone.now()
            a.notes_traitement = "Clôturée automatiquement : document renouvelé ou retiré, ou chauffeur parti."
            a.save(update_fields=['statut', 'date_traitement', 'notes_traitement', 'updated_at'])


def _check_tournees_ouvertes():
    """Tournée effectuée ouverte depuis plus de N jours (Paramètres › Seuils) :
    alerte « Tournée non clôturée » ; clôturée d'office quand la tournée ne
    l'est plus (clôturée, annulée ou supprimée)."""
    from apps.alertes.models import Alerte
    from apps.carburant.models import TourneeEffectuee
    from apps.parametrage.echeances import tournee_ouverte_max_jours

    today = timezone.localdate()
    limite = today - datetime.timedelta(days=tournee_ouverte_max_jours())
    ouvertes = (TourneeEffectuee.objects
                .filter(statut=TourneeEffectuee.Statut.EN_COURS, date_debut__lt=limite)
                .select_related('tournee', 'vehicule', 'agence'))
    signalees = set()
    for te in ouvertes:
        jours = (today - te.date_debut).days
        signalees.add(te.pk)
        Alerte.objects.update_or_create(
            tournee_effectuee=te, type_alerte=Alerte.TypeAlerte.TOURNEE_OUVERTE,
            statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE],
            defaults={
                'titre': f'Tournée non clôturée — {te.vehicule.immatriculation} ({te.tournee.code} {te.agence.code})',
                'message': (f"La tournée {te.tournee.code} — {te.tournee.libelle} (n° {te.numero}) du véhicule "
                            f"{te.vehicule.immatriculation} est ouverte depuis le {te.date_debut:%d/%m/%Y} "
                            f"({jours} jours). Clôturez-la avec le KM retour, ou annulez-la si elle a été "
                            "ouverte par erreur."),
                'priorite': Alerte.Priorite.NORMALE, 'statut': Alerte.Statut.ACTIVE,
                'vehicule': te.vehicule, 'chauffeur': te.chauffeur, 'agence': te.agence,
            },
        )
    (Alerte.objects.filter(type_alerte=Alerte.TypeAlerte.TOURNEE_OUVERTE,
                           statut__in=[Alerte.Statut.ACTIVE, Alerte.Statut.LUE])
     .exclude(tournee_effectuee__in=signalees)
     .update(statut=Alerte.Statut.TRAITEE, date_traitement=timezone.now(),
             notes_traitement="Clôturée automatiquement : la tournée n'est plus en cours."))


def run_all_checks_sync():
    """Exécution synchrone — appelée depuis la view sans Celery."""
    _check_tournees_ouvertes()
    _check_documents()
    _check_vehicule_km()
    _check_pneus()
    _check_permis()
    _check_documents_chauffeurs()


# ── Wrappers Celery (optionnels si Celery est installé) ──────────────
try:
    from celery import shared_task

    @shared_task
    def check_documents_alerts():
        _check_documents()

    @shared_task
    def check_vehicule_alerts(vehicule_id=None):
        _check_vehicule_km()

    @shared_task
    def check_permis_alerts():
        _check_permis()
        _check_documents_chauffeurs()

    @shared_task
    def check_pneus_alerts():
        _check_pneus()

    @shared_task
    def check_tournees_ouvertes():
        _check_tournees_ouvertes()

    @shared_task
    def run_all_checks():
        run_all_checks_sync()

except ImportError:
    pass
