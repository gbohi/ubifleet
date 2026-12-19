"""UbiFleet — Tests Alertes"""

from django.test import TestCase
from .models import Alerte


class TestAlerte(TestCase):
    """Tests pour le modèle Alerte."""

    def test_creation_alerte(self):
        """Vérifie la création d'une alerte"""
        # Test nécessite agence et fixtures
        pass



from rest_framework.test import APITestCase
from apps.core.testing import UtilisateursMixin


class CentreAlertesTests(UtilisateursMixin, APITestCase):
    """Résumé « à traiter », filtres, tri par priorité, clôture."""

    def setUp(self):
        from .models import Alerte
        for prio, statut, titre in (('normale', 'active', 'N'), ('critique', 'lue', 'C'),
                                    ('haute', 'active', 'H'), ('haute', 'traitee', 'T')):
            Alerte.objects.create(type_alerte='revision_due', priorite=prio, statut=statut, titre=titre,
                                  message='m', agence=self.agence_a)
        Alerte.objects.create(type_alerte='vignette_exp', titre='Vignette AB-1', message='m', agence=self.agence_a)
        self.client.force_authenticate(self.responsable_flotte)

    def test_resume_et_liste(self):
        r = self.client.get('/api/v1/alertes/resume/').data
        self.assertEqual((r['total'], r['non_lues'], r['critiques'], r['hautes']), (4, 3, 1, 1))
        lst = self.client.get('/api/v1/alertes/', {'statut': 'a_traiter'}).data['results']
        # Priorité d'abord, puis la plus récente
        self.assertEqual([a['titre'] for a in lst], ['C', 'H', 'Vignette AB-1', 'N'])
        v = self.client.get('/api/v1/alertes/', {'search': 'vignette'}).data['results']
        self.assertEqual(v[0]['type_display'], 'Vignette expirant bientôt')
        types = {t['code'] for t in self.client.get('/api/v1/alertes/types/').data}
        self.assertIn('controle_non_conforme', types)

    def test_cloture_unique(self):
        from .models import Alerte
        a = Alerte.objects.get(titre='H')
        self.assertEqual(self.client.post(f'/api/v1/alertes/{a.id}/ignorer/').status_code, 200)
        self.assertEqual(self.client.post(f'/api/v1/alertes/{a.id}/traiter/').status_code, 400)
        a.refresh_from_db()
        self.assertEqual(a.traitee_par, self.responsable_flotte)


class AlertesPneusTests(UtilisateursMixin, APITestCase):
    """Durée de vie par défaut, alerte par pneu dès le seuil attention, fermeture au changement."""

    @classmethod
    def setUpTestData(cls):
        super().setUpTestData()
        from apps.vehicules.models import Vehicule
        cls.v = Vehicule.objects.create(immatriculation='PN-1', agence=cls.agence_a, annee=2020,
                                        kilometrage_actuel=60000, kilometrage_initial=60000)

    def pneu(self, position, **extra):
        self.client.force_authenticate(self.gestionnaire)
        r = self.client.post('/api/v1/entretien/pneus/', {
            'vehicule': str(self.v.id), 'position': position, 'date_montage': '2026-01-10',
            'kilometrage_montage': 60000, **extra}, format='json')
        self.assertEqual(r.status_code, 201, r.data)
        return r.data

    def alertes(self):
        from .models import Alerte
        return Alerte.objects.filter(type_alerte='pneu_usure', statut__in=['active', 'lue'])

    def test_duree_vie_alerte_par_pneu_et_fermeture(self):
        from .tasks import run_all_checks_sync
        ag = self.pneu('av_gauche')
        self.assertEqual(ag['kilometrage_remplacement'], 100000)           # 60 000 + 40 000 par défaut
        ad = self.pneu('av_droit', kilometrage_remplacement=99000)
        self.assertEqual(ad['kilometrage_remplacement'], 99000)            # saisi : conservé

        self.v.kilometrage_actuel = 85000; self.v.save(update_fields=['kilometrage_actuel'])
        run_all_checks_sync()
        self.assertEqual(self.alertes().count(), 0)                        # 15 000 / 14 000 km restants

        self.v.kilometrage_actuel = 98200; self.v.save(update_fields=['kilometrage_actuel'])
        run_all_checks_sync()
        prio = dict(self.alertes().values_list('pneu__position', 'priorite'))
        self.assertEqual(prio, {'av_gauche': 'normale', 'av_droit': 'normale'})  # 1 800 km / 800 km : attention

        self.v.kilometrage_actuel = 99600; self.v.save(update_fields=['kilometrage_actuel'])
        run_all_checks_sync()
        prio = dict(self.alertes().values_list('pneu__position', 'priorite'))
        self.assertEqual(prio, {'av_gauche': 'haute', 'av_droit': 'critique'})  # 400 km / dépassé
        self.assertEqual(self.alertes().count(), 2)

        # Pneu changé : son alerte se ferme aussitôt, l'autre reste
        r = self.client.patch(f"/api/v1/entretien/pneus/{ad['id']}/", {'statut': 'change'}, format='json')
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(list(self.alertes().values_list('pneu__position', flat=True)), ['av_gauche'])

    def test_km_remplacement_inferieur_au_montage_refuse(self):
        self.client.force_authenticate(self.gestionnaire)
        r = self.client.post('/api/v1/entretien/pneus/', {
            'vehicule': str(self.v.id), 'position': 'secours', 'date_montage': '2026-01-10',
            'kilometrage_montage': 60000, 'kilometrage_remplacement': 50000}, format='json')
        self.assertEqual(r.status_code, 400)
