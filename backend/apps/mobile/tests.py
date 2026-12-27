"""UbiFleet — Tests de l'API mobile et de la connexion par matricule."""

import datetime
import io
import json
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITestCase

from apps.alertes.models import Alerte
from apps.carburant.models import PleinsCarburant, PrixCarburant, TourneeEffectuee
from apps.chauffeurs.models import Chauffeur
from apps.controle.models import ElementControle, FicheControle
from apps.parametrage.models import Tournee
from apps.core.testing import UtilisateursMixin
from apps.entretien.models import Intervention
from apps.sinistres.models import Sinistre
from apps.vehicules.models import ReleveKilometrage, Vehicule

MEDIA = tempfile.mkdtemp()
URL = '/api/v1/mobile/'


def png(nom='p.png'):
    from PIL import Image
    buf = io.BytesIO()
    Image.new('RGB', (10, 10), 'red').save(buf, 'PNG')
    return SimpleUploadedFile(nom, buf.getvalue(), content_type='image/png')


class ConnexionMatriculeTests(UtilisateursMixin, APITestCase):

    def test_connexion_email_ou_matricule(self):
        c = Chauffeur.objects.create(matricule='CH-77', nom='Kone', prenom='Ali', agence=self.agence_a,
                                     user=self.chauffeur)
        for identifiant in ('chauffeur@test.ci', 'CH-77', 'ch-77'):
            r = self.client.post('/api/v1/auth/login/', {'email': identifiant, 'password': 'Motdepasse!2026'})
            self.assertEqual(r.status_code, 200, (identifiant, r.data))
            self.assertEqual(r.data['user']['email'], 'chauffeur@test.ci')
        # Matricule porté par le compte lui-même (sans fiche chauffeur)
        self.operateur.matricule = 'OP-1'
        self.operateur.save()
        r = self.client.post('/api/v1/auth/login/', {'email': 'OP-1', 'password': 'Motdepasse!2026'})
        self.assertEqual(r.status_code, 200)
        r = self.client.post('/api/v1/auth/login/', {'email': 'CH-77', 'password': 'mauvais'})
        self.assertEqual(r.status_code, 401)
        r = self.client.post('/api/v1/auth/login/', {'email': 'INCONNU', 'password': 'Motdepasse!2026'})
        self.assertEqual(r.status_code, 401)
        self.assertTrue(c.pk)

    def test_matricule_unique_a_la_saisie_du_compte(self):
        Chauffeur.objects.create(matricule='CH-9', nom='A', prenom='B', agence=self.agence_a, user=self.chauffeur)
        self.client.force_authenticate(self.super_admin)
        r = self.client.patch(f'/api/v1/auth/users/{self.operateur.id}/', {'matricule': 'ch-9'})
        self.assertEqual(r.status_code, 400)
        r = self.client.patch(f'/api/v1/auth/users/{self.operateur.id}/', {'matricule': ' op-2 '})
        self.assertEqual(r.status_code, 200, r.data)
        self.operateur.refresh_from_db()
        self.assertEqual(self.operateur.matricule, 'OP-2')
        r = self.client.patch(f'/api/v1/auth/users/{self.operateur.id}/', {'matricule': ''})
        self.assertIsNone(User_matricule(self.operateur))


class LienFicheChauffeurTests(UtilisateursMixin, APITestCase):

    def test_matricule_du_compte_relie_la_fiche(self):
        c = Chauffeur.objects.create(matricule='CH-55', nom='Kone', prenom='Awa', agence=self.agence_a)
        self.client.force_authenticate(self.super_admin)
        r = self.client.patch(f'/api/v1/auth/users/{self.chauffeur.id}/', {'matricule': 'ch-55'})
        self.assertEqual(r.status_code, 200, r.data)
        c.refresh_from_db()
        self.assertEqual(c.user, self.chauffeur)
        # Connexion par matricule et saisies au nom de la fiche
        r = self.client.post('/api/v1/auth/login/', {'email': 'CH-55', 'password': 'Motdepasse!2026'})
        self.assertEqual(r.status_code, 200)
        self.client.force_authenticate(self.chauffeur)
        self.assertEqual(self.client.get('/api/v1/mobile/accueil/').data['chauffeur']['matricule'], 'CH-55')


def User_matricule(u):
    u.refresh_from_db()
    return u.matricule


@override_settings(MEDIA_ROOT=MEDIA)
class ApiMobileTests(UtilisateursMixin, APITestCase):

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    @classmethod
    def setUpTestData(cls):
        super().setUpTestData()
        cls.c = Chauffeur.objects.create(matricule='CH-1', nom='Kone', prenom='Ali', agence=cls.agence_a,
                                         user=cls.chauffeur)
        cls.v = Vehicule.objects.create(immatriculation='4521 JK 01', agence=cls.agence_a, annee=2020,
                                        kilometrage_actuel=1000, type_carburant='gasoil',
                                        chauffeur_attitré=cls.c)
        cls.v2 = Vehicule.objects.create(immatriculation='1111 AB 01', agence=cls.agence_a, annee=2021)
        cls.vb = Vehicule.objects.create(immatriculation='9999 ZZ 01', agence=cls.agence_b, annee=2021)
        PrixCarburant.objects.create(type_carburant='gasoil', prix=700, date_effet=datetime.date(2020, 1, 1))

    def setUp(self):
        self.client.force_authenticate(self.chauffeur)
        self.aujourdhui = timezone.localdate()

    def test_accueil_vehicules_referentiels(self):
        r = self.client.get(URL + 'accueil/')
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.data['chauffeur']['matricule'], 'CH-1')
        self.assertEqual(r.data['vehicule']['immatriculation'], '4521 JK 01')
        r = self.client.get(URL + 'vehicules/', {'search': '01'})
        self.assertEqual([v['immatriculation'] for v in r.data], ['1111 AB 01', '4521 JK 01'])
        r = self.client.get(URL + f'vehicules/{self.v.id}/contexte/')
        self.assertEqual((r.data['prix_litre'], r.data['tournee_en_cours']), ('700.00', None))
        self.assertEqual(self.client.get(URL + f'vehicules/{self.vb.id}/contexte/').status_code, 404)
        r = self.client.get(URL + 'referentiels/')
        self.assertIn('releve', [t['code'] for t in r.data['types_releve']])
        self.assertIn('course', [t['code'] for t in r.data['types_prise']])

    def test_accueil_historique_dernier_releve_et_suivies(self):
        r = self.client.get(URL + 'accueil/')
        self.assertEqual((r.data['historique'], r.data['suivies'], r.data['dernier_releve'],
                          r.data['dernier_controle']), ([], [], None, None))
        r = self.client.post(URL + 'releves-km/', {
            'vehicule': str(self.v.id), 'kilometrage': 1080, 'date_releve': str(self.aujourdhui),
            'heure_releve': '07:30', 'type_mouvement': 'releve', 'photo_tableau_bord': png()}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        r = self.client.post(URL + 'signalements/', {
            'vehicule': str(self.v.id), 'constate_le': timezone.now().isoformat(),
            'zone_probleme': 'freins', 'etat_roulage': 'a_voir',
            'description': 'Ça grince quand je freine'}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        # Saisie d'un autre : absente de mon historique
        ReleveKilometrage.objects.create(vehicule=self.v2, kilometrage=10, date_releve=self.aujourdhui,
                                         created_by=self.gestionnaire)
        r = self.client.get(URL + 'accueil/')
        self.assertEqual(r.data['dernier_releve'], str(self.aujourdhui))
        h = r.data['historique']
        self.assertEqual(sorted(l['type'] for l in h), ['releves', 'signalements'])
        releve = next(l for l in h if l['type'] == 'releves')
        self.assertEqual((releve['titre'], releve['resume'], releve['ton']),
                         ('Relevé de kilométrage', '1\u202f080 km · 4521 JK 01', ''))
        probleme = next(l for l in h if l['type'] == 'signalements')
        self.assertEqual((probleme['titre'], probleme['statut'], probleme['statut_display'], probleme['ton']),
                         ('Problème · Freins', 'planifie', 'Planifié', 'bleu'))
        self.assertIn('Ça grince quand je freine', probleme['resume'])
        # Suivi par la cloche : le problème (statut changé par le gestionnaire), pas le relevé
        self.assertEqual([l['id'] for l in r.data['suivies']], [probleme['id']])
        Intervention.objects.filter(pk=probleme['id']).update(statut='en_cours')
        r = self.client.get(URL + 'accueil/')
        self.assertEqual(r.data['suivies'][0]['statut_display'], 'En cours')
        # Écran « Historique » : limite respectée
        r = self.client.get(URL + 'historique/', {'limite': 1})
        self.assertEqual(len(r.data), 1)
        self.assertEqual(len(self.client.get(URL + 'historique/', {'limite': 'x'}).data), 2)

    def test_releve_mes_saisies_seulement(self):
        r = self.client.post(URL + 'releves-km/', {
            'vehicule': str(self.v.id), 'kilometrage': 1080, 'date_releve': str(self.aujourdhui),
            'heure_releve': '07:30', 'type_mouvement': 'releve', 'photo_tableau_bord': png()}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        releve = ReleveKilometrage.objects.get(pk=r.data['id'])
        self.assertEqual((releve.chauffeur, releve.created_by), (self.c, self.chauffeur))
        self.v.refresh_from_db()
        self.assertEqual(self.v.kilometrage_actuel, 1080)
        # Relevé d'un autre : invisible
        ReleveKilometrage.objects.create(vehicule=self.v2, kilometrage=10, date_releve=self.aujourdhui,
                                         created_by=self.gestionnaire)
        r = self.client.get(URL + 'releves-km/')
        self.assertEqual(r.data['count'], 1)
        # Kilométrage en baisse refusé ; véhicule d'une autre agence refusé
        r = self.client.post(URL + 'releves-km/', {
            'vehicule': str(self.v.id), 'kilometrage': 900, 'date_releve': str(self.aujourdhui),
            'heure_releve': '08:00', 'type_mouvement': 'releve'})
        self.assertEqual(r.status_code, 400)
        r = self.client.post(URL + 'releves-km/', {
            'vehicule': str(self.vb.id), 'kilometrage': 10, 'date_releve': str(self.aujourdhui),
            'heure_releve': '08:00', 'type_mouvement': 'releve'})
        self.assertIn(r.status_code, (400, 403))
        # Ni modification ni suppression depuis l'application
        self.assertEqual(self.client.delete(URL + f'releves-km/{releve.id}/').status_code, 405)

    def test_prise_prix_impose(self):
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '09:00', 'volume_litres': '20', 'kilometrage_releve': 1100,
            'prix_litre': '1', 'montant_fcfa': '5', 'mode_paiement': 'especes'})
        self.assertEqual(r.status_code, 201, r.data)
        p = PleinsCarburant.objects.get(pk=r.data['id'])
        self.assertEqual((p.prix_litre, p.montant_fcfa, p.mode_paiement, p.chauffeur),
                         (700, 14000, 'especes', self.c))
        # Pas de prix configuré pour ce carburant : refus explicite
        PrixCarburant.objects.exclude(type_carburant='gasoil').delete()
        self.v2.type_carburant = 'essence'
        self.v2.save()
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v2.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '09:00', 'volume_litres': '20', 'kilometrage_releve': 100})
        self.assertEqual(r.status_code, 400)
        self.assertIn('prix_litre', r.data)

    def test_derniere_prise_le_chauffeur_cloture_sa_tournee(self):
        t = Tournee.objects.create(code='05A', libelle='Yopougon nord', agence=self.agence_a)

        def prise(km, heure, **extra):
            return self.client.post(URL + 'prises/', {
                'vehicule': str(self.v.id), 'type_mouvement': 'tournee', 'tournee': str(t.id),
                'date_plein': str(self.aujourdhui), 'heure_plein': heure, 'volume_litres': '20',
                'kilometrage_releve': km, **extra}, format='multipart')

        r = prise(1100, '08:00')
        self.assertEqual((r.status_code, r.data['tournee_effectuee_statut']), (201, 'en_cours'), r.data)
        # Le chauffeur n'a pas le droit de clôturer sur le web, mais clôture à sa dernière prise
        r = prise(1250, '15:30', cloturer_tournee='true', commentaire_tournee='Route barrée')
        self.assertEqual((r.status_code, r.data['tournee_effectuee_statut']), (201, 'cloturee'), r.data)
        te = TourneeEffectuee.objects.get(tournee=t)
        self.assertEqual((te.km_retour, te.commentaire, te.cloturee_par), (1250, 'Route barrée', self.chauffeur))
        self.assertEqual(PleinsCarburant.objects.filter(tournee_effectuee=te).count(), 2)
        # Prise suivante : nouvelle tournée
        r = prise(1300, '17:00')
        self.assertEqual((r.status_code, r.data['tournee_effectuee_statut']), (201, 'en_cours'))
        self.assertEqual(TourneeEffectuee.objects.filter(tournee=t).count(), 2)
        # Sans effet hors tournée
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v2.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '18:00', 'volume_litres': '10', 'kilometrage_releve': 10,
            'cloturer_tournee': 'true'}, format='multipart')
        self.assertEqual((r.status_code, r.data['tournee_effectuee']), (201, None))

    def test_prise_lue_sur_photos_ecarts_et_alerte(self):
        lecture = {
            'ticket': {'date': str(self.aujourdhui), 'heure': '11:12', 'quantite': '33.93',
                       'prix_unitaire': '905', 'total': '30707', 'numero': '7941/8027',
                       'produit': 'essence', 'immatriculation': 'AA 565 SX', 'champ_inconnu': 'x'},
            'compteur': {'kilometrage': 1250, 'plaque': '4521 JK O1'},
        }
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '11:12', 'volume_litres': '35', 'kilometrage_releve': 1300,
            'bon_carburant': '7941/8027', 'lecture_photos': json.dumps(lecture),
            'photo_bon': png('ticket.png'), 'photo_tableau_bord': png('tdb.png')}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        p = PleinsCarburant.objects.get(pk=r.data['id'])
        self.assertTrue(p.photo_bon and p.photo_tableau_bord)
        self.assertNotIn('champ_inconnu', p.lecture_photos['ticket'])
        codes = [e['code'] for e in p.controles_photos]
        # Prix différent du parc, litres et compteur corrigés, gasoil attendu,
        # immatriculation du ticket ; la plaque « O1 » lue pour « 01 » est acceptée
        self.assertEqual(codes, ['prix_different', 'volume_corrige', 'km_corrige',
                                 'carburant_different', 'immatriculation'])
        self.assertEqual(r.data['controles_photos'], p.controles_photos)
        alerte = Alerte.objects.get(type_alerte='plein_anomalie', vehicule=self.v)
        self.assertIn('905', alerte.message)
        # Même ticket présenté une seconde fois : signalé
        lecture['ticket'].update(quantite='20', prix_unitaire='700', total='14000', produit='gasoil',
                                 immatriculation='')
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '12:00', 'volume_litres': '20', 'kilometrage_releve': 1400,
            'lecture_photos': json.dumps({'ticket': lecture['ticket']})}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual([e['code'] for e in r.data['controles_photos']], ['ticket_deja_utilise'])
        # Sans lecture (saisie manuelle) : rien à contrôler
        r = self.client.post(URL + 'prises/', {
            'vehicule': str(self.v.id), 'type_mouvement': 'course', 'date_plein': str(self.aujourdhui),
            'heure_plein': '13:00', 'volume_litres': '10', 'kilometrage_releve': 1500})
        self.assertEqual(r.data['controles_photos'], [])

    def test_sinistre_avec_fichiers(self):
        r = self.client.post(URL + 'sinistres/', {
            'vehicule': str(self.v.id), 'type_sinistre': 'accident', 'date_sinistre': str(self.aujourdhui),
            'heure_sinistre': '07:40', 'blesses': 'true', 'latitude': '5.320000', 'longitude': '-4.016000',
            'lieu': 'Plateau', 'description': 'Choc arrière',
            'fichiers': [png('avant.png'), SimpleUploadedFile('constat.pdf', b'%PDF-1.4 x', 'application/pdf')]},
            format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        s = Sinistre.objects.get(pk=r.data['id'])
        self.assertEqual((s.chauffeur, s.blesses, str(s.heure_sinistre)), (self.c, True, '07:40:00'))
        self.assertEqual(sorted(s.pièces_jointes.values_list('type_document', flat=True)), ['autre', 'photo'])
        # Fichier refusé : rien n'est créé
        avant = Sinistre.objects.count()
        r = self.client.post(URL + 'sinistres/', {
            'vehicule': str(self.v.id), 'type_sinistre': 'accident', 'date_sinistre': str(self.aujourdhui),
            'description': 'x', 'fichiers': [SimpleUploadedFile('x.exe', b'MZ', 'application/octet-stream')]},
            format='multipart')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(Sinistre.objects.count(), avant)

    def test_signalement(self):
        r = self.client.post(URL + 'signalements/', {
            'vehicule': str(self.v.id), 'constate_le': timezone.now().isoformat(),
            'zone_probleme': 'freins', 'etat_roulage': 'immobilise',
            'description': 'Ça grince quand je freine', 'fichiers': [png()]}, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        i = Intervention.objects.get(pk=r.data['id'])
        self.assertEqual((i.priorite, i.statut, i.signale_par, i.type_intervention.nom, i.documents.count()),
                         ('critique', 'planifie', self.c, 'Signalement chauffeur', 1))
        # Détail : photos jointes renvoyées pour l'écran de détail du mobile
        d = self.client.get(URL + f'signalements/{i.id}/')
        self.assertEqual(d.status_code, 200)
        self.assertEqual(len(d.data['photos']), 1)
        self.assertTrue(d.data['photos'][0]['url'].startswith('http'))
        r = self.client.post(URL + 'signalements/', {'vehicule': str(self.v.id)})
        self.assertEqual(r.status_code, 400)
        self.assertEqual(self.client.get(URL + 'signalements/').data['count'], 1)

    def test_sans_fiche_chauffeur_droits_du_role(self):
        # Comptable : lecture de ses saisies, mais pas de déclaration de sinistre (droit web absent)
        self.client.force_authenticate(self.comptable)
        self.assertEqual(self.client.get(URL + 'sinistres/').status_code, 200)
        r = self.client.post(URL + 'sinistres/', {
            'vehicule': str(self.v.id), 'type_sinistre': 'accident', 'date_sinistre': str(self.aujourdhui),
            'description': 'x'})
        self.assertEqual(r.status_code, 403)
        # Gestionnaire : autorisé par son rôle, sinistre sans chauffeur
        self.client.force_authenticate(self.gestionnaire)
        r = self.client.post(URL + 'sinistres/', {
            'vehicule': str(self.v.id), 'type_sinistre': 'accident', 'date_sinistre': str(self.aujourdhui),
            'description': 'x'})
        self.assertEqual(r.status_code, 201, r.data)
        self.assertIsNone(Sinistre.objects.get(pk=r.data['id']).chauffeur)

    def test_controle_envoye_et_valide(self):
        ElementControle.objects.update(actif=False)
        phares = ElementControle.objects.create(nom='Phares', categorie='eclairage', obligatoire=True)
        stop = ElementControle.objects.create(nom='Feux stop', categorie='eclairage')
        donnees = {
            'vehicule': str(self.v.id), 'type_controle': 'depart', 'kilometrage': 1000,
            'date_heure': timezone.now().isoformat(),
            'points': json.dumps([
                {'element': phares.id, 'statut': 'conforme'},
                {'element': stop.id, 'statut': 'non_conforme', 'gravite': 'bloquant', 'remarque': 'HS'}]),
            'photo_avant': png('avant.png'),
        }
        r = self.client.post(URL + 'controles/', donnees, format='multipart')
        self.assertEqual(r.status_code, 201, r.data)
        f = FicheControle.objects.get(pk=r.data['id'])
        self.assertEqual((f.chauffeur, f.statut_global, f.photos.count(), f.points.count()),
                         (self.c, 'non_conforme', 1, 2))
        self.assertIsNotNone(f.validee_le)
        # Détail : points et photos
        d = self.client.get(URL + f'controles/{f.id}/')
        self.assertEqual(d.status_code, 200)
        self.assertEqual((len(d.data['points']), len(d.data['photos'])), (2, 1))
        self.assertTrue(Alerte.objects.filter(vehicule=self.v, priorite='critique').exists())
        # Point obligatoire manquant : refus, rien n'est créé
        donnees['points'] = json.dumps([{'element': stop.id, 'statut': 'conforme'}])
        donnees.pop('photo_avant')
        r = self.client.post(URL + 'controles/', donnees, format='multipart')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(FicheControle.objects.count(), 1)

    # ── Mode hors ligne ─────────────────────────────────────────────────

    def _prise(self, km, date=None, **entetes):
        return self.client.post(URL + 'prises/', {
            'vehicule': str(self.v.id), 'type_mouvement': 'course', 'date_plein': str(date or self.aujourdhui),
            'heure_plein': '09:00', 'volume_litres': '20', 'kilometrage_releve': km}, **entetes)

    def test_config_hors_ligne_dans_accueil_et_reglage_web(self):
        from apps.parametrage.models import Parametre
        r = self.client.get(URL + 'accueil/')
        self.assertEqual(r.data['config'], {'hors_ligne': False, 'hors_ligne_jours': 3})
        # Réglage depuis la page Paramètres du web
        self.client.force_authenticate(self.super_admin)
        r = self.client.post('/api/v1/parametrage/bulk_update/', [
            {'cle': 'mobile_hors_ligne', 'valeur': 1}, {'cle': 'mobile_hors_ligne_jours', 'valeur': 5}],
            format='json')
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(Parametre.objects.get(cle='mobile_hors_ligne').categorie, 'general')
        for item in ({'cle': 'mobile_hors_ligne', 'valeur': 2}, {'cle': 'mobile_hors_ligne_jours', 'valeur': 0},
                     {'cle': 'mobile_hors_ligne_jours', 'valeur': 31}):
            r = self.client.post('/api/v1/parametrage/bulk_update/', [item], format='json')
            self.assertEqual(r.status_code, 400, item)
        self.client.force_authenticate(self.chauffeur)
        r = self.client.get(URL + 'accueil/')
        self.assertEqual(r.data['config'], {'hors_ligne': True, 'hors_ligne_jours': 5})
        # Données pour travailler sans réseau : tous les véhicules, prix du jour
        r = self.client.get(URL + 'vehicules/', {'tous': '1'})
        self.assertEqual([(v['immatriculation'], v['type_carburant']) for v in r.data],
                         [('1111 AB 01', 'diesel'), ('4521 JK 01', 'gasoil')])
        self.assertEqual(self.client.get(URL + 'referentiels/').data['prix_carburant']['gasoil'], '700.00')

    def test_meme_envoi_recu_deux_fois_une_seule_saisie(self):
        import uuid
        cle = str(uuid.uuid4())
        r1 = self._prise(1100, HTTP_X_CLE_ENVOI=cle)
        self.assertEqual(r1.status_code, 201, r1.data)
        r2 = self._prise(1100, HTTP_X_CLE_ENVOI=cle)
        self.assertEqual((r2.status_code, r2.data['id'], r2['X-Deja-Recu']), (200, r1.data['id'], '1'))
        self.assertEqual(PleinsCarburant.objects.count(), 1)
        # Clé d'un autre compte : jamais la saisie d'autrui
        self.client.force_authenticate(self.gestionnaire)
        r3 = self._prise(1200, HTTP_X_CLE_ENVOI=cle)
        self.assertNotEqual(r3.status_code, 200)
        self.assertEqual(PleinsCarburant.objects.count(), 1)
        self.client.force_authenticate(self.chauffeur)
        self.assertEqual(self._prise(1100, HTTP_X_CLE_ENVOI='pas-une-cle').status_code, 400)

    def test_saisie_hors_ligne_fenetre_a_la_date_du_telephone(self):
        from apps.parametrage.models import Parametre
        Parametre.objects.create(cle='fenetre_saisie_carburant_jours', valeur='1', type_valeur='int')
        hier = self.aujourdhui - datetime.timedelta(days=1)
        # Sans date de saisie : hier est hors fenêtre
        self.assertEqual(self._prise(1100, hier).status_code, 400)
        # Saisie faite hier sur le téléphone, envoyée aujourd'hui : acceptée
        saisie_le = (timezone.now() - datetime.timedelta(days=1)).isoformat()
        r = self._prise(1100, hier, HTTP_X_SAISIE_LE=saisie_le)
        self.assertEqual(r.status_code, 201, r.data)
        # Au-delà du délai du mode hors ligne (3 jours par défaut) : fenêtre normale
        avant = (timezone.now() - datetime.timedelta(days=4)).isoformat()
        r = self._prise(1150, self.aujourdhui - datetime.timedelta(days=4), HTTP_X_SAISIE_LE=avant)
        self.assertEqual(r.status_code, 400)
