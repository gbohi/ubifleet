"""UbiFleet — Contrôles d'une prise de carburant saisie depuis le mobile,
à partir de ce que le téléphone a lu sur les photos du ticket et du tableau
de bord.

Les écarts n'empêchent jamais l'enregistrement : ils sont gardés sur la prise
(`controles_photos`) et signalés au gestionnaire par une alerte.
"""

import datetime
import re
from decimal import Decimal, InvalidOperation

from django.db.models import Q

# Ce que le mobile peut envoyer (tout le reste est ignoré)
CHAMPS_TICKET = {
    'date': str, 'heure': str, 'quantite': Decimal, 'prix_unitaire': Decimal, 'total': Decimal,
    'numero': str, 'immatriculation': str, 'produit': str, 'station': str, 'mode_paiement': str,
    'kilometrage': int, 'marque': str,
}
CHAMPS_COMPTEUR = {'kilometrage': int, 'plaque': str}
PRODUITS = {'essence', 'gasoil'}
# Carburant du véhicule → produit attendu à la pompe
PRODUIT_ATTENDU = {'essence': 'essence', 'hybride': 'essence', 'diesel': 'gasoil', 'gasoil': 'gasoil'}


def _valeur(v, type_):
    if v is None or v == '':
        return None
    try:
        if type_ is Decimal:
            d = Decimal(str(v).replace(',', '.'))
            return d if d.is_finite() and Decimal('0') <= d < Decimal('100000000') else None
        if type_ is int:
            n = int(Decimal(str(v)))
            return n if 0 <= n < 10_000_000 else None
        return str(v).strip()[:120] or None
    except (InvalidOperation, ValueError, TypeError):
        return None


def nettoyer(brut):
    """Lecture envoyée par le mobile (dict ou JSON) → dict propre, sérialisable."""
    import json
    if isinstance(brut, str):
        try:
            brut = json.loads(brut) if brut.strip() else {}
        except ValueError:
            return {}
    if not isinstance(brut, dict):
        return {}
    propre = {}
    for partie, champs in (('ticket', CHAMPS_TICKET), ('compteur', CHAMPS_COMPTEUR)):
        source = brut.get(partie)
        if not isinstance(source, dict):
            continue
        d = {}
        for cle, type_ in champs.items():
            v = _valeur(source.get(cle), type_)
            if v is not None:
                d[cle] = str(v) if isinstance(v, Decimal) else v
        if d.get('produit') not in PRODUITS:
            d.pop('produit', None)
        if d:
            propre[partie] = d
    return propre


def _dec(v):
    return Decimal(v) if v is not None else None


def _nombre(d, decimales=2):
    texte = f"{d:,.{decimales}f}".replace(',', ' ').replace('.', ',')
    return texte[:-3] if texte.endswith(',00') else texte


# Confusions courantes de la lecture : on compare « à la lettre près »
_SOSIES = str.maketrans({'O': '0', 'Q': '0', 'D': '0', 'I': '1', 'L': '1', 'Z': '2', 'S': '5', 'B': '8', 'G': '6'})


def immat_normalisee(texte):
    return re.sub(r'[^A-Z0-9]', '', (texte or '').upper())


def meme_immatriculation(a, b):
    a, b = immat_normalisee(a), immat_normalisee(b)
    return bool(a) and bool(b) and a.translate(_SOSIES) == b.translate(_SOSIES)


def verifier(plein, lecture):
    """Écarts entre la lecture des photos et la prise enregistrée."""
    ecarts = []

    def ecart(code, message):
        ecarts.append({'code': code, 'message': message})

    t = lecture.get('ticket') or {}
    c = lecture.get('compteur') or {}
    quantite, prix, total = _dec(t.get('quantite')), _dec(t.get('prix_unitaire')), _dec(t.get('total'))

    if quantite and prix and total:
        attendu = quantite * prix
        if abs(attendu - total) > max(Decimal('5'), total * Decimal('0.01')):
            ecart('ticket_total', f"Ticket : {_nombre(quantite)} L × {_nombre(prix)} F = {_nombre(attendu, 0)} F, "
                                  f"mais le total lu est {_nombre(total, 0)} F.")
    if prix and plein.prix_litre and abs(prix - plein.prix_litre) >= Decimal('1'):
        ecart('prix_different', f"Prix du litre sur le ticket : {_nombre(prix)} F ; "
                                f"prix du parc : {_nombre(plein.prix_litre)} F.")
    if quantite and abs(quantite - plein.volume_litres) > Decimal('0.05'):
        ecart('volume_corrige', f"Litres lus sur le ticket : {_nombre(quantite)} L ; "
                                f"enregistrés : {_nombre(plein.volume_litres)} L.")
    km_lu = c.get('kilometrage')
    if km_lu and km_lu != plein.kilometrage_releve:
        ecart('km_corrige', f"Compteur lu sur la photo : {_nombre(Decimal(km_lu), 0)} km ; "
                            f"enregistré : {_nombre(Decimal(plein.kilometrage_releve), 0)} km.")
    attendu = PRODUIT_ATTENDU.get(plein.vehicule.type_carburant)
    if t.get('produit') and attendu and t['produit'] != attendu:
        roule = {'essence': "à l'essence", 'gasoil': 'au gasoil'}[attendu]
        ecart('carburant_different', f"Produit du ticket : {t['produit']} ; "
                                     f"le véhicule roule {roule}.")
    for source, immat in (('ticket', t.get('immatriculation')), ('tableau de bord', c.get('plaque'))):
        if immat and not meme_immatriculation(immat, plein.vehicule.immatriculation):
            ecart('immatriculation', f"Immatriculation lue sur le {source} : {immat} ; "
                                     f"véhicule saisi : {plein.vehicule.immatriculation}.")
    if t.get('date'):
        try:
            date_ticket = datetime.date.fromisoformat(t['date'])
        except ValueError:
            date_ticket = None
        if date_ticket and date_ticket != plein.date_plein:
            ecart('date_differente', f"Date du ticket : {date_ticket:%d/%m/%Y} ; "
                                     f"date enregistrée : {plein.date_plein:%d/%m/%Y}.")
    numero = t.get('numero')
    if numero:
        from .models import PleinsCarburant
        autre = (PleinsCarburant.objects.exclude(pk=plein.pk)
                 .filter(Q(lecture_photos__ticket__numero=numero) | Q(bon_carburant=numero))
                 .select_related('vehicule').order_by('-date_plein').first())
        if autre:
            ecart('ticket_deja_utilise', f"Ticket n° {numero} déjà utilisé pour la prise du "
                                         f"{autre.date_plein:%d/%m/%Y} ({autre.vehicule.immatriculation}).")
    return ecarts


def alerter(plein):
    """Alerte au gestionnaire quand la prise présente des écarts."""
    if not plein.controles_photos:
        return
    from apps.alertes.models import Alerte
    Alerte.objects.create(
        type_alerte=Alerte.TypeAlerte.PLEIN_ANOMALIE,
        priorite=Alerte.Priorite.HAUTE,
        titre=f"Prise de carburant à vérifier — {plein.vehicule.immatriculation}",
        message=(f"Prise du {plein.date_plein:%d/%m/%Y} ({_nombre(plein.volume_litres)} L) : "
                 + ' '.join(e['message'] for e in plein.controles_photos)),
        vehicule=plein.vehicule, chauffeur=plein.chauffeur, agence=plein.agence,
    )
