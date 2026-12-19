"""Durée de vie par défaut d'un pneu (km), réglable dans Paramètres › Seuils."""

from django.db import migrations


def creer(apps, schema_editor):
    Parametre = apps.get_model('parametrage', 'Parametre')
    Parametre.objects.get_or_create(cle='pneus_duree_vie_km', defaults={
        'valeur': '40000', 'type_valeur': 'int', 'categorie': 'alertes',
        'description': "Durée de vie par défaut d'un pneu (km) : km de remplacement proposé au montage"})


class Migration(migrations.Migration):

    dependencies = [('parametrage', '0013_tournee_code_par_agence')]

    operations = [migrations.RunPython(creer, migrations.RunPython.noop)]
