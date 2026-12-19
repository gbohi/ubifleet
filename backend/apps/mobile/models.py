"""UbiFleet — Envois de l'application mobile.

Chaque saisie envoyée par le téléphone porte une clé unique (en-tête
`X-Cle-Envoi`). Si le téléphone renvoie la même saisie (réseau coupé avant
d'avoir reçu la réponse), le serveur renvoie la saisie déjà créée au lieu
d'en créer une seconde.
"""

import uuid

from django.conf import settings
from django.db import models


class EnvoiMobile(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    cle = models.UUIDField(unique=True, verbose_name="Clé d'envoi")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                             related_name='envois_mobiles')
    saisie = models.CharField(max_length=30)
    objet_id = models.UUIDField()
    saisie_le = models.DateTimeField(null=True, blank=True,
                                     verbose_name="Saisie faite sur le téléphone le")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "Envoi de l'application mobile"
        verbose_name_plural = "Envois de l'application mobile"
        ordering = ['-created_at']

    def __str__(self):
        return f"{self.saisie} {self.objet_id} ({self.cle})"
