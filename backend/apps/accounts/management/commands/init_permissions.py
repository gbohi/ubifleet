"""
Commande : python manage.py init_permissions

Ancien nom, conservé comme alias de « init_roles », qui crée les rôles
système et les permissions par défaut (liste unique, à jour). Les options
(--reset…) sont transmises telles quelles.
"""

from django.core.management import call_command
from django.core.management.base import BaseCommand

from .init_roles import Command as InitRoles


class Command(BaseCommand):
    help = "Alias de « init_roles » (rôles système et permissions par défaut)."

    def add_arguments(self, parser):
        InitRoles().add_arguments(parser)

    def handle(self, *args, **options):
        self.stdout.write(self.style.WARNING(
            "init_permissions est remplacée par init_roles : exécution de init_roles."))
        call_command('init_roles', stdout=self.stdout, stderr=self.stderr,
                     verbosity=options['verbosity'],
                     reset=options['reset'], roles_seulement=options['roles_seulement'])
