"""UbiFleet — Tests de sécurité des comptes (escalade de privilèges)."""

from django.test import TestCase
from django.urls import reverse
from rest_framework.test import APITestCase

from apps.parametrage.models import Parametre
from .models import PermissionRole, Role, User


class SecuriteComptesTests(APITestCase):

    @classmethod
    def setUpTestData(cls):
        cls.role_admin = Role.objects.create(code='super_admin', nom='Super admin', niveau=10)
        cls.role_dg = Role.objects.create(code='dg', nom='DG', niveau=8)
        cls.role_flotte = Role.objects.create(code='responsable_flotte', nom='Resp. flotte', niveau=6)
        cls.role_gest = Role.objects.create(code='gestionnaire', nom='Gestionnaire', niveau=4)
        cls.role_chauffeur = Role.objects.create(code='chauffeur', nom='Chauffeur', niveau=1)

        cls.admin = cls._user('admin', cls.role_admin)
        cls.dg = cls._user('dg', cls.role_dg)
        cls.flotte = cls._user('flotte', cls.role_flotte)
        cls.gest = cls._user('gest', cls.role_gest)
        cls.chauffeur = cls._user('chauffeur', cls.role_chauffeur)

    @staticmethod
    def _user(nom, role):
        return User.objects.create_user(
            email=f'{nom}@test.ci', username=nom, password='Motdepasse!2026',
            first_name=nom, last_name='Test', role=role,
        )

    # ── /auth/me/ ─────────────────────────────────────────────────────
    def test_me_ne_permet_pas_de_changer_son_role(self):
        self.client.force_authenticate(self.chauffeur)
        url = reverse('me')
        for method in (self.client.patch, self.client.put):
            resp = method(url, {'role': str(self.role_admin.id)}, format='json')
            self.assertEqual(resp.status_code, 405)
        self.chauffeur.refresh_from_db()
        self.assertEqual(self.chauffeur.role, self.role_chauffeur)

    def test_me_lecture_ok(self):
        self.client.force_authenticate(self.chauffeur)
        resp = self.client.get(reverse('me'))
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.data['email'], 'chauffeur@test.ci')

    def test_profil_ignore_le_role(self):
        self.client.force_authenticate(self.chauffeur)
        resp = self.client.patch(
            reverse('reset_profile'),
            {'first_name': 'Nouveau', 'role': str(self.role_admin.id), 'is_active': False},
            format='json',
        )
        self.assertEqual(resp.status_code, 200)
        self.chauffeur.refresh_from_db()
        self.assertEqual(self.chauffeur.first_name, 'Nouveau')
        self.assertEqual(self.chauffeur.role, self.role_chauffeur)
        self.assertTrue(self.chauffeur.is_active)

    # ── /auth/users/ ──────────────────────────────────────────────────
    def test_flotte_ne_peut_pas_se_promouvoir(self):
        self.client.force_authenticate(self.flotte)
        resp = self.client.patch(
            reverse('user-detail', args=[self.flotte.id]),
            {'role': str(self.role_admin.id)}, format='json',
        )
        self.assertEqual(resp.status_code, 403)
        self.flotte.refresh_from_db()
        self.assertEqual(self.flotte.role, self.role_flotte)

    def test_flotte_ne_peut_pas_promouvoir_un_subordonne_au_dessus(self):
        self.client.force_authenticate(self.flotte)
        for role in (self.role_admin, self.role_dg, self.role_flotte):
            resp = self.client.patch(
                reverse('user-detail', args=[self.gest.id]),
                {'role': str(role.id)}, format='json',
            )
            self.assertEqual(resp.status_code, 400, role.code)
        self.gest.refresh_from_db()
        self.assertEqual(self.gest.role, self.role_gest)

    def test_flotte_peut_gerer_un_subordonne(self):
        self.client.force_authenticate(self.flotte)
        resp = self.client.patch(
            reverse('user-detail', args=[self.chauffeur.id]),
            {'role': str(self.role_gest.id)}, format='json',
        )
        self.assertEqual(resp.status_code, 200)
        self.chauffeur.refresh_from_db()
        self.assertEqual(self.chauffeur.role, self.role_gest)

    def test_flotte_ne_peut_pas_creer_un_super_admin(self):
        self.client.force_authenticate(self.flotte)
        resp = self.client.post(reverse('user-list'), {
            'email': 'pirate@test.ci', 'username': 'pirate',
            'first_name': 'P', 'last_name': 'P',
            'password': 'Motdepasse!2026', 'password2': 'Motdepasse!2026',
            'role': str(self.role_admin.id),
        }, format='json')
        self.assertEqual(resp.status_code, 400)
        self.assertFalse(User.objects.filter(email='pirate@test.ci').exists())

    def test_flotte_ne_peut_pas_reinitialiser_le_mdp_du_super_admin(self):
        self.client.force_authenticate(self.flotte)
        resp = self.client.post(
            reverse('user-reset-password', args=[self.admin.id]),
            {'new_password': 'Piratage!2026'}, format='json',
        )
        self.assertEqual(resp.status_code, 403)
        self.admin.refresh_from_db()
        self.assertTrue(self.admin.check_password('Motdepasse!2026'))

    def test_flotte_ne_peut_pas_desactiver_un_superieur(self):
        self.client.force_authenticate(self.flotte)
        resp = self.client.post(reverse('user-toggle-active', args=[self.dg.id]))
        self.assertEqual(resp.status_code, 403)
        self.dg.refresh_from_db()
        self.assertTrue(self.dg.is_active)

    def test_dg_peut_reinitialiser_un_subordonne(self):
        self.client.force_authenticate(self.dg)
        resp = self.client.post(
            reverse('user-reset-password', args=[self.flotte.id]),
            {'new_password': 'Nouveau!2026'}, format='json',
        )
        self.assertEqual(resp.status_code, 200)

    def test_super_admin_peut_tout_attribuer(self):
        self.client.force_authenticate(self.admin)
        resp = self.client.patch(
            reverse('user-detail', args=[self.dg.id]),
            {'role': str(self.role_admin.id)}, format='json',
        )
        self.assertEqual(resp.status_code, 200)

    def test_gestionnaire_ne_gere_pas_les_utilisateurs(self):
        self.client.force_authenticate(self.gest)
        resp = self.client.patch(
            reverse('user-detail', args=[self.chauffeur.id]),
            {'role': str(self.role_gest.id)}, format='json',
        )
        self.assertEqual(resp.status_code, 403)

    # ── /parametrage/bulk_update/ ─────────────────────────────────────
    def test_bulk_update_parametres_refuse_sous_niveau_6(self):
        Parametre.objects.update_or_create(cle='echeance_ct_attention', defaults={'valeur': '30'})
        self.client.force_authenticate(self.gest)
        resp = self.client.post('/api/v1/parametrage/bulk_update/',
                                [{'cle': 'echeance_ct_attention', 'valeur': '1'}], format='json')
        self.assertEqual(resp.status_code, 403)
        self.assertEqual(Parametre.objects.get(cle='echeance_ct_attention').valeur, '30')

    def test_bulk_update_parametres_ok_pour_flotte(self):
        Parametre.objects.update_or_create(cle='echeance_ct_attention', defaults={'valeur': '30'})
        self.client.force_authenticate(self.flotte)
        resp = self.client.post('/api/v1/parametrage/bulk_update/',
                                [{'cle': 'echeance_ct_attention', 'valeur': '15'}], format='json')
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(Parametre.objects.get(cle='echeance_ct_attention').valeur, '15')


class MesAccesTests(APITestCase):
    """L'endpoint /auth/me/acces/ reflète les permissions réelles de l'API."""

    @classmethod
    def setUpTestData(cls):
        from apps.core.testing import NIVEAUX_ROLES
        cls.roles = {c: Role.objects.create(code=c, nom=c, niveau=n) for c, n in NIVEAUX_ROLES.items()}

    def acces(self, code_role):
        from apps.accounts.permission_cache import invalidate
        invalidate()
        user = User.objects.create_user(
            email=f'{code_role}@acces.ci', username=f'acces_{code_role}', password='Motdepasse!2026',
            first_name='A', last_name='B', role=self.roles[code_role],
        )
        self.client.force_authenticate(user)
        resp = self.client.get(reverse('mes_acces'))
        self.assertEqual(resp.status_code, 200)
        return resp.data

    def test_chauffeur(self):
        a = self.acces('chauffeur')
        self.assertTrue(a['dashboard'] and a['demandes'] and a['alertes'])
        self.assertFalse(a['vehicules'] or a['utilisateurs'] or a['parametres'] or a['alertes_generer'])

    def test_responsable_flotte(self):
        a = self.acces('responsable_flotte')
        self.assertTrue(a['vehicules'] and a['utilisateurs'] and a['parametres'] and a['alertes_generer'])
        self.assertFalse(a['roles'] or a['permissions'])

    def test_super_admin_voit_tout(self):
        self.assertTrue(all(self.acces('super_admin').values()))

    def test_regle_db_prise_en_compte(self):
        from .models import PermissionRole
        PermissionRole.objects.create(role=self.roles['chauffeur'], module='vehicules',
                                      action='list', autorise=True)
        self.assertTrue(self.acces('chauffeur')['vehicules'])


from apps.core.testing import UtilisateursMixin


class AdministrationTests(UtilisateursMixin, APITestCase):
    """Garde-fous des comptes, rôles système et matrice des permissions."""

    def test_garde_fous_comptes(self):
        self.client.force_authenticate(self.super_admin)
        url = f'/api/v1/auth/users/{self.super_admin.id}/'
        # Dernier super admin : ni rétrogradé, ni désactivé, ni supprimé ; pas de suppression de soi
        r = self.client.patch(url, {'role': str(self.roles['dg'].id)}, format='json')
        self.assertEqual(r.status_code, 403)
        self.assertEqual(self.client.delete(url).status_code, 403)
        # Création : e-mail en minuscules, unique sans casse, identifiant dérivé
        data = {'email': 'Nouveau@Test.ci', 'first_name': 'N', 'last_name': 'U', 'password': 'Motdepasse!2026',
                'password2': 'Motdepasse!2026', 'role': str(self.roles['operateur'].id)}
        r = self.client.post('/api/v1/auth/users/', data, format='json')
        self.assertEqual(r.status_code, 201, r.data)
        u = User.objects.get(email='nouveau@test.ci')
        self.assertEqual(u.username, 'nouveau')
        self.assertEqual(self.client.post('/api/v1/auth/users/', {**data, 'email': 'NOUVEAU@test.ci'}, format='json').status_code, 400)
        # Mot de passe faible refusé à la réinitialisation
        r = self.client.post(f'/api/v1/auth/users/{u.id}/reset_password/', {'new_password': '12345678'}, format='json')
        self.assertEqual(r.status_code, 400)

    def test_roles_systeme(self):
        self.client.force_authenticate(self.super_admin)
        r = self.client.patch(f"/api/v1/auth/roles/{self.roles['dg'].id}/", {'niveau': 3}, format='json')
        self.assertEqual(r.status_code, 400)
        r = self.client.post('/api/v1/auth/roles/', {'code': 'chef', 'nom': 'Chef', 'niveau': 10}, format='json')
        self.assertEqual(r.status_code, 400)

    def test_matrice_effective_et_regles(self):
        self.client.force_authenticate(self.super_admin)
        op = str(self.roles['operateur'].id)
        meta = self.client.get('/api/v1/auth/permissions/meta/').data
        # Sans règle : droit par défaut du niveau (opérateur consulte les véhicules, ne les supprime pas)
        self.assertEqual(meta['effectifs'][op]['vehicules']['list'], {'autorise': True, 'defaut': True, 'regle': False})
        self.assertFalse(meta['effectifs'][op]['vehicules']['destroy']['autorise'])
        self.assertNotIn('roles', meta['module_actions'])
        # Écart au défaut : règle créée ; retour au défaut : règle supprimée
        bulk = '/api/v1/auth/permissions/bulk/'
        self.client.post(bulk, [{'role': op, 'module': 'vehicules', 'action': 'destroy', 'autorise': True}], format='json')
        self.assertTrue(PermissionRole.objects.filter(role_id=op, module='vehicules', action='destroy').exists())
        self.client.post(bulk, [{'role': op, 'module': 'vehicules', 'action': 'destroy', 'autorise': False}], format='json')
        self.assertFalse(PermissionRole.objects.filter(role_id=op, module='vehicules', action='destroy').exists())
        r = self.client.post(bulk, [{'role': op, 'module': 'vehicules', 'action': 'inconnue', 'autorise': True}], format='json')
        self.assertEqual(r.status_code, 400)
        # Les règles « utilisateurs » sont désormais appliquées par l'API
        self.client.post(bulk, [{'role': op, 'module': 'users', 'action': 'list', 'autorise': True}], format='json')
        self.client.force_authenticate(self.operateur)
        self.assertEqual(self.client.get('/api/v1/auth/users/').status_code, 200)
        self.client.force_authenticate(self.super_admin)
        self.client.post('/api/v1/auth/permissions/reinitialiser/', {'role': op}, format='json')
        self.client.force_authenticate(self.operateur)
        self.assertEqual(self.client.get('/api/v1/auth/users/').status_code, 403)


class CommandesInitialisationTests(TestCase):
    """init_permissions (ancien nom) = alias de init_roles."""

    def test_init_permissions_alias_de_init_roles(self):
        from io import StringIO
        from django.core.management import call_command
        sortie = StringIO()
        call_command('init_permissions', stdout=sortie)
        self.assertIn('remplacée par init_roles', sortie.getvalue())
        attendu = set(PermissionRole.objects.values_list('role__code', 'module', 'action', 'autorise'))
        self.assertTrue(Role.objects.filter(code='chauffeur').exists())
        self.assertGreater(len(attendu), 50)
        # Relancer init_roles ne change rien : même liste, même résultat
        call_command('init_roles', '--reset', stdout=StringIO())
        self.assertEqual(attendu, set(PermissionRole.objects.values_list('role__code', 'module', 'action', 'autorise')))
        # Les options sont transmises
        call_command('init_permissions', '--reset', stdout=StringIO())
        self.assertEqual(len(attendu), PermissionRole.objects.count())
