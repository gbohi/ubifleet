"""UbiFleet — Réglages de l'application mobile (page Paramètres du web).

- `mobile_hors_ligne` (0/1) : l'application peut garder les saisies faites
  sans réseau et les envoyer d'elle-même au retour de la connexion.
- `mobile_hors_ligne_jours` : délai maximum entre la saisie sur le téléphone
  et son envoi. Dans ce délai, la fenêtre de saisie est appréciée à la date
  où la saisie a été faite sur le téléphone, pas à celle de l'envoi.
"""

CLE_HORS_LIGNE = 'mobile_hors_ligne'
CLE_HORS_LIGNE_JOURS = 'mobile_hors_ligne_jours'
JOURS_DEFAUT = 3
JOURS_MAX = 30


def hors_ligne_actif() -> bool:
    from apps.parametrage.models import Parametre
    try:
        return int(Parametre.get(CLE_HORS_LIGNE, 0) or 0) == 1
    except (TypeError, ValueError):
        return False


def hors_ligne_jours() -> int:
    from apps.parametrage.models import Parametre
    try:
        j = int(Parametre.get(CLE_HORS_LIGNE_JOURS, JOURS_DEFAUT) or JOURS_DEFAUT)
    except (TypeError, ValueError):
        j = JOURS_DEFAUT
    return min(max(j, 1), JOURS_MAX)


def config():
    return {'hors_ligne': hors_ligne_actif(), 'hors_ligne_jours': hors_ligne_jours()}
