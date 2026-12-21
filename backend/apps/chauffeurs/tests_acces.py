"""UbiFleet — Tests de l'accès des chauffeurs à l'application mobile."""

from django.core.cache import cache
from rest_framework.test import APIClient, APITestCase

from apps.accounts.models import User
from apps.core.testing import UtilisateursMixin
from .models import Chauffeur

URL = '/api/v1/chauffeurs/'


class AccesMobileTests(UtilisateursMixin, APITestCase):

    @classmethod
    def setUpTestData(cls):
        super().setUpTestData()
        cls.c = Chauffeur.objects.create(matricule='CH-7', nom='Kone', prenom='Ali', agence=cls.agence_a,
                                         telephone='0700000000')

    def setUp(self):
        # Les connexions sont limitées par minute (cache partagé entre les tests)
        cache.clear()
        self.addCleanup(cache.clear)
        self.client.force_authenticate(self.gestionnaire)

    def connexion(self, identifiant, mdp):
        return APIClient().post('/api/v1/auth/login/', {'email': identifiant, 'password': mdp}, format='json')

    def test_creation_connexion_et_mot_de_passe_provisoire(self):
        r = self.client.post(f'{URL}{self.c.id}/acces/')
        self.assertEqual(r.status_code, 201, r.data)
        mdp = r.data['mot_de_passe']
        self.assertEqual((r.data['identifiant'], len(mdp)), ('CH-7', 8))
        self.c.refresh_from_db()
        u = self.c.user
        self.assertEqual((u.role.code, u.agence, u.first_name, u.last_name, u.telephone),
                         ('chauffeur', self.agence_a, 'Ali', 'Kone', '0700000000'))
        self.assertTrue(u.email.endswith('@chauffeurs.ubifleet'))   # pas d'e-mail sur la fiche
        self.assertTrue(u.doit_changer_mdp)
        # Deuxième création refusée ; l'état apparaît sur la fiche
        self.assertEqual(self.client.post(f'{URL}{self.c.id}/acces/').status_code, 400)
        etat = self.client.get(f'{URL}{self.c.id}/').data['acces_mobile']
        self.assertEqual((etat['identifiant'], etat['actif'], etat['doit_changer_mdp']), ('CH-7', True, True))

        # Connexion par matricule (casse indifférente)
        r = self.connexion('ch-7', mdp)
        self.assertEqual(r.status_code, 200, r.data)
        self.assertTrue(r.data['user']['doit_changer_mdp'])
        api = APIClient()
        api.credentials(HTTP_AUTHORIZATION=f"Bearer {r.data['access']}")
        # Tant que le mot de passe est provisoire : seul le profil et le changement passent
        bloque = api.get('/api/v1/mobile/accueil/')
        self.assertEqual(bloque.status_code, 403)
        self.assertEqual(bloque.json()['code'], 'mot_de_passe_provisoire')
        self.assertEqual(api.get('/api/v1/auth/me/').status_code, 200)
        # Mot de passe trop simple refusé, identique refusé
        self.assertEqual(api.put('/api/v1/auth/me/password/', {'new_password': '1234'}, format='json').status_code, 400)
        self.assertEqual(api.put('/api/v1/auth/me/password/', {'new_password': mdp}, format='json').status_code, 400)
        # Sans l'ancien : accepté juste après la connexion provisoire
        r = api.put('/api/v1/auth/me/password/', {'new_password': 'Route-Bouake-2027'}, format='json')
        self.assertEqual(r.status_code, 200, r.data)
        u.refresh_from_db()
        self.assertFalse(u.doit_changer_mdp)
        self.assertEqual(api.get('/api/v1/mobile/accueil/').status_code, 200)
        # Ensuite l'ancien mot de passe redevient obligatoire
        self.assertEqual(api.put('/api/v1/auth/me/password/', {'new_password': 'Autre-Route-2028'},
                                 format='json').status_code, 400)
        self.assertEqual(self.connexion('CH-7', 'Route-Bouake-2027').status_code, 200)

    def test_email_de_la_fiche_et_compte_existant_relie(self):
        c2 = Chauffeur.objects.create(matricule='CH-8', nom='Traore', prenom='Awa', agence=self.agence_a,
                                      email='Awa@Exemple.ci')
        self.assertEqual(self.client.post(f'{URL}{c2.id}/acces/').status_code, 201)
        c2.refresh_from_db()
        self.assertEqual(c2.user.email, 'awa@exemple.ci')
        # E-mail déjà pris par un autre compte → adresse interne
        c3 = Chauffeur.objects.create(matricule='CH-9', nom='Bamba', prenom='Ible', agence=self.agence_a,
                                      email=self.operateur.email)
        self.client.post(f'{URL}{c3.id}/acces/')
        c3.refresh_from_db()
        self.assertEqual(c3.user.email, 'ch-9@chauffeurs.ubifleet')
        # Compte déjà créé dans Utilisateurs avec ce matricule, non relié : il est rattaché
        ancien = User.objects.create_user(email='yao@test.ci', username='yao', password='x',
                                          role=self.roles['chauffeur'], matricule='CH-10')
        c4 = Chauffeur.objects.create(matricule='CH-10', nom='Yao', prenom='Koffi', agence=self.agence_a)
        r = self.client.post(f'{URL}{c4.id}/acces/')
        self.assertEqual(r.status_code, 201, r.data)
        c4.refresh_from_db()
        self.assertEqual(c4.user, ancien)
        self.assertEqual(self.connexion('CH-10', r.data['mot_de_passe']).status_code, 200)

    def test_synchronisation_avec_la_fiche(self):
        self.client.post(f'{URL}{self.c.id}/acces/')
        self.c.refresh_from_db()
        u = self.c.user
        # Nom et agence recopiés
        r = self.client.patch(f'{URL}{self.c.id}/', {'nom': 'Koné', 'telephone': '0101010101'}, format='json')
        self.assertEqual(r.status_code, 200, r.data)
        u.refresh_from_db()
        self.assertEqual((u.last_name, u.telephone), ('Koné', '0101010101'))
        # Suspension → accès coupé ; retour actif → accès rétabli
        self.client.patch(f'{URL}{self.c.id}/', {'statut': 'suspendu'}, format='json')
        u.refresh_from_db()
        self.assertFalse(u.is_active)
        self.assertEqual(self.client.post(f'{URL}{self.c.id}/acces/activer/', {'actif': True},
                                          format='json').status_code, 400)
        self.client.patch(f'{URL}{self.c.id}/', {'statut': 'actif'}, format='json')
        u.refresh_from_db()
        self.assertTrue(u.is_active)
        # Désactivation à la main : un autre enregistrement de la fiche ne la réactive pas
        r = self.client.post(f'{URL}{self.c.id}/acces/activer/', {'actif': False}, format='json')
        self.assertEqual((r.status_code, r.data['acces_mobile']['actif']), (200, False))
        self.client.patch(f'{URL}{self.c.id}/', {'notes': 'RAS'}, format='json')
        u.refresh_from_db()
        self.assertFalse(u.is_active)
        self.client.post(f'{URL}{self.c.id}/acces/activer/', {'actif': True}, format='json')
        # Archivage (départ) → accès coupé, compte conservé
        self.client.force_authenticate(self.responsable_flotte)
        self.assertEqual(self.client.delete(f'{URL}{self.c.id}/').status_code, 200)
        u.refresh_from_db()
        self.assertFalse(u.is_active)
        self.assertEqual(self.connexion('CH-7', 'peu-importe').status_code, 401)

    def test_reinitialisation(self):
        mdp1 = self.client.post(f'{URL}{self.c.id}/acces/').data['mot_de_passe']
        r = self.client.post(f'{URL}{self.c.id}/acces/reinitialiser/')
        self.assertEqual(r.status_code, 200, r.data)
        self.assertNotEqual(r.data['mot_de_passe'], mdp1)
        self.assertEqual(self.connexion('CH-7', mdp1).status_code, 401)
        self.assertEqual(self.connexion('CH-7', r.data['mot_de_passe']).status_code, 200)
        sans = Chauffeur.objects.create(matricule='CH-11', nom='N', prenom='P', agence=self.agence_a)
        self.assertEqual(self.client.post(f'{URL}{sans.id}/acces/reinitialiser/').status_code, 400)

    def test_lot_filtre_et_agence(self):
        Chauffeur.objects.create(matricule='CH-20', nom='A', prenom='A', agence=self.agence_a)
        Chauffeur.objects.create(matricule='CH-21', nom='B', prenom='B', agence=self.agence_a, statut='suspendu')
        Chauffeur.objects.create(matricule='CH-22', nom='C', prenom='C', agence=self.agence_b)
        r = self.client.post(f'{URL}acces_lot/', {}, format='json')
        self.assertEqual(r.status_code, 200, r.data)
        # Agence A seulement, sans les suspendus
        self.assertEqual(sorted(f['matricule'] for f in r.data['fiches']), ['CH-20', 'CH-7'])
        self.assertTrue(all(f['mot_de_passe'] for f in r.data['fiches']))
        self.assertEqual(self.client.post(f'{URL}acces_lot/', {}, format='json').data['fiches'], [])
        noms = lambda q: sorted(c['matricule'] for c in self.client.get(f'{URL}?acces={q}').data['results'])
        self.assertEqual(noms('avec'), ['CH-20', 'CH-7'])
        self.assertEqual(noms('sans'), ['CH-21'])

    def test_droits(self):
        self.client.force_authenticate(self.operateur)
        self.assertEqual(self.client.post(f'{URL}{self.c.id}/acces/').status_code, 403)
        # Gestionnaire d'une autre agence : la fiche lui est invisible
        self.client.force_authenticate(self.creer_utilisateur('gest_b', 'gestionnaire', self.agence_b))
        self.assertEqual(self.client.post(f'{URL}{self.c.id}/acces/').status_code, 404)
        self.assertEqual(self.client.post(f'{URL}acces_lot/', {}, format='json').data['fiches'], [])
