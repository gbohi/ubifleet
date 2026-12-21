"""UbiFleet — Accès des chauffeurs à l'application mobile.

L'accès est un compte utilisateur (rôle « Chauffeur ») relié à la fiche :
- identifiant de connexion : le matricule de la fiche ;
- e-mail : celui de la fiche s'il est libre, sinon une adresse interne ;
- mot de passe provisoire, à changer à la première connexion.

La fiche reste la référence : nom, prénom, téléphone et agence sont
recopiés sur le compte à chaque enregistrement ; un départ ou une
suspension désactive l'accès, le retour en poste le réactive.
"""

import re
import secrets

from django.db import transaction

from apps.accounts.models import Role, User

# Sans caractères qu'on confond à la lecture (0/O, 1/l/I)
ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789'
LONGUEUR_MDP = 8
DOMAINE_INTERNE = 'chauffeurs.ubifleet'
STATUTS_SANS_ACCES = ('depart', 'suspendu')
MAX_LOT = 500


class AccesImpossible(Exception):
    """Message affichable tel quel."""


def generer_mdp():
    while True:
        mdp = ''.join(secrets.choice(ALPHABET) for _ in range(LONGUEUR_MDP))
        # Au moins une majuscule, une minuscule et un chiffre
        if re.search(r'[A-Z]', mdp) and re.search(r'[a-z]', mdp) and re.search(r'\d', mdp):
            return mdp


def role_chauffeur():
    role = Role.objects.filter(code='chauffeur', is_active=True).first()
    if role is None:
        raise AccesImpossible("Le rôle « Chauffeur » n'existe pas ou est désactivé (Paramètres → Rôles).")
    return role


def _email_libre(email, sauf=None):
    qs = User.objects.filter(email__iexact=email)
    if sauf is not None:
        qs = qs.exclude(pk=sauf.pk)
    return not qs.exists()


def email_pour(chauffeur, sauf=None):
    """E-mail de la fiche s'il est libre, sinon adresse interne (jamais affichée)."""
    if chauffeur.email and _email_libre(chauffeur.email.strip().lower(), sauf):
        return chauffeur.email.strip().lower()
    base = re.sub(r'[^a-z0-9._-]', '', chauffeur.matricule.lower()) or 'chauffeur'
    email, n = f'{base}@{DOMAINE_INTERNE}', 1
    while not _email_libre(email, sauf):
        n += 1
        email = f'{base}{n}@{DOMAINE_INTERNE}'
    return email


def _username_pour(chauffeur):
    base = (re.sub(r'[^\w.@+-]', '', chauffeur.matricule.lower()) or 'chauffeur')[:140]
    nom, n = base, 1
    while User.objects.filter(username=nom).exists():
        n += 1
        nom = f'{base}{n}'
    return nom


def etat(chauffeur):
    """Résumé pour l'écran : None si la fiche n'a pas d'accès."""
    u = chauffeur.user
    if u is None:
        return None
    return {
        'identifiant': chauffeur.matricule,
        'actif': u.is_active,
        'doit_changer_mdp': u.doit_changer_mdp,
        'derniere_connexion': u.last_login,
    }


def peut_avoir_acces(chauffeur):
    return chauffeur.statut not in STATUTS_SANS_ACCES


@transaction.atomic
def creer(chauffeur):
    """Crée (ou relie) le compte et renvoie le mot de passe provisoire.

    Un compte existant qui porte déjà ce matricule sans être relié à une
    fiche est rattaché (et reçoit un nouveau mot de passe provisoire)."""
    if chauffeur.user_id:
        raise AccesImpossible(f"{chauffeur.nom_complet} a déjà un accès : utilisez « Réinitialiser le mot de passe ».")
    if not peut_avoir_acces(chauffeur):
        raise AccesImpossible(f"{chauffeur.nom_complet} est « {chauffeur.get_statut_display()} » : "
                              "pas d'accès à l'application.")
    role = role_chauffeur()
    mdp = generer_mdp()
    compte = User.objects.filter(matricule__iexact=chauffeur.matricule, chauffeur_profil__isnull=True).first()
    if compte is None:
        compte = User(
            email=email_pour(chauffeur), username=_username_pour(chauffeur), role=role,
            first_name=chauffeur.prenom, last_name=chauffeur.nom,
            telephone=chauffeur.telephone or '', agence=chauffeur.agence,
        )
    compte.is_active = True
    compte.doit_changer_mdp = True
    compte.set_password(mdp)
    compte.save()
    chauffeur.user = compte
    chauffeur.save(update_fields=['user', 'updated_at'])
    return mdp


@transaction.atomic
def reinitialiser(chauffeur):
    """Nouveau mot de passe provisoire (l'accès doit exister)."""
    u = chauffeur.user
    if u is None:
        raise AccesImpossible(f"{chauffeur.nom_complet} n'a pas encore d'accès.")
    mdp = generer_mdp()
    u.set_password(mdp)
    u.doit_changer_mdp = True
    u.save(update_fields=['password', 'doit_changer_mdp'])
    _deconnecter(u)
    return mdp


def activer(chauffeur, actif):
    u = chauffeur.user
    if u is None:
        raise AccesImpossible(f"{chauffeur.nom_complet} n'a pas encore d'accès.")
    if actif and not peut_avoir_acces(chauffeur):
        raise AccesImpossible(f"{chauffeur.nom_complet} est « {chauffeur.get_statut_display()} » : "
                              "remettez-le en poste avant de réactiver son accès.")
    if u.is_active != actif:
        u.is_active = actif
        u.save(update_fields=['is_active'])
        if not actif:
            _deconnecter(u)


def _deconnecter(user):
    """Révoque les jetons de rafraîchissement : la session en cours s'arrête
    au plus tard à l'expiration du jeton d'accès (un compte désactivé est
    refusé tout de suite)."""
    try:
        from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken
    except ImportError:   # liste noire non installée
        return
    for jeton in OutstandingToken.objects.filter(user=user):
        BlacklistedToken.objects.get_or_create(token=jeton)


def synchroniser(chauffeur, ancien_statut=None):
    """Recopie la fiche sur le compte ; si le statut a changé, (dés)active l'accès."""
    u = chauffeur.user
    if u is None:
        return
    champs = {
        'first_name': chauffeur.prenom, 'last_name': chauffeur.nom,
        'telephone': chauffeur.telephone or '', 'agence_id': chauffeur.agence_id,
    }
    modifies = [k for k, v in champs.items() if getattr(u, k) != v]
    for k in modifies:
        setattr(u, k, champs[k])
    if ancien_statut is not None and ancien_statut != chauffeur.statut:
        actif = peut_avoir_acces(chauffeur)
        if u.is_active != actif:
            u.is_active = actif
            modifies.append('is_active')
    if modifies:
        u.save(update_fields=modifies)
        if 'is_active' in modifies and not u.is_active:
            _deconnecter(u)
