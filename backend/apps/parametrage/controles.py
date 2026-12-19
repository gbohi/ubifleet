"""Contrôles partagés autour des tournées."""
from rest_framework import serializers


def controler_tournee_vehicule(tournee, vehicule, champ='tournee'):
    """Une tournée appartient à une agence : seul un véhicule de cette agence peut l'effectuer
    (le même code de tournée peut exister dans plusieurs agences)."""
    if not tournee or not vehicule:
        return
    if tournee.agence_id and vehicule.agence_id and tournee.agence_id != vehicule.agence_id:
        raise serializers.ValidationError({champ: (
            f"La tournée {tournee.code} appartient à l'agence {tournee.agence}, alors que le véhicule "
            f"{vehicule.immatriculation} est rattaché à l'agence {vehicule.agence}. "
            "Choisissez une tournée de l'agence du véhicule.")})
