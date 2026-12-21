"""UbiFleet — Authentification JWT.

Un compte qui a encore son mot de passe provisoire (accès créé depuis la
fiche chauffeur) ne peut que lire son profil et ses écrans, changer son mot de passe ou se
déconnecter : tout le reste est refusé (403, code « mot_de_passe_provisoire »).
"""

from rest_framework.exceptions import PermissionDenied
from rest_framework_simplejwt.authentication import JWTAuthentication

ROUTES_AUTORISEES = {'me', 'mes_acces', 'change_password', 'logout'}


CODE_PROVISOIRE = 'mot_de_passe_provisoire'


class MotDePasseProvisoire(PermissionDenied):
    default_code = CODE_PROVISOIRE

    def __init__(self):
        # Le code figure dans la réponse : le web et l'application ouvrent
        # alors l'écran « Choisissez votre mot de passe ».
        super().__init__({'detail': "Choisissez d'abord votre mot de passe personnel.", 'code': CODE_PROVISOIRE})


class UbiFleetJWTAuthentication(JWTAuthentication):
    def authenticate(self, request):
        resultat = super().authenticate(request)
        if resultat is not None and getattr(resultat[0], 'doit_changer_mdp', False):
            route = getattr(getattr(request, 'resolver_match', None), 'url_name', None)
            if route not in ROUTES_AUTORISEES:
                raise MotDePasseProvisoire()
        return resultat
