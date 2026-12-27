// Écrans de saisie : valeurs par défaut, contrôles avant envoi, données envoyées.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ubifleet/core/format.dart';
import 'package:ubifleet/core/services/hors_ligne.dart';
import 'package:ubifleet/core/services/lecture_texte.dart';
import 'package:ubifleet/core/services/mobile_service.dart';
import 'package:ubifleet/core/services/stockage_local.dart';
import 'package:ubifleet/features/carburant/carburant_screen.dart';
import 'package:ubifleet/features/controle/controle_screen.dart';
import 'package:ubifleet/features/entretien/entretien_screen.dart';
import 'package:ubifleet/features/releves/releves_screen.dart';
import 'package:ubifleet/features/sinistres/sinistres_screen.dart';
import 'package:ubifleet/shared/models/mobile.dart';
import 'package:ubifleet/shared/providers/donnees_provider.dart';
import 'package:ubifleet/shared/providers/envois_provider.dart';
import 'package:ubifleet/shared/theme/app_theme.dart';
import 'package:ubifleet/shared/widgets/formulaire.dart';

import 'faux_service.dart';
import 'textes_photos.dart';

late FauxService service;
late EnvoisProvider envois;

/// Écran de saisie ouvert par-dessus une page vide (comme dans l'application)
Future<void> ouvrir(WidgetTester tester, Widget ecran) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final donnees = DonneesProvider(service);
  await donnees.charger();
  envois = EnvoisProvider(service)..surEnvoi = donnees.saisieEnregistree;
  await envois.ouvrir('compte-1');
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: donnees),
      ChangeNotifierProvider.value(value: envois),
      ChangeNotifierProvider.value(value: horsLigne),
    ],
    child: MaterialApp(
      theme: AppTheme.light(polices: false),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => ecran)),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
}

/// Fait défiler la liste jusqu'à l'élément (les éléments hors écran ne sont pas construits)
Future<void> atteindre(WidgetTester tester, Finder f) async {
  final liste = find.byType(Scrollable).first;
  if (f.evaluate().isEmpty) {
    try {
      await tester.scrollUntilVisible(f, 250, scrollable: liste, maxScrolls: 30);
    } on StateError {
      await tester.scrollUntilVisible(f, -250, scrollable: liste, maxScrolls: 60);
    }
  }
}

Future<void> toucher(WidgetTester tester, Finder f) async {
  await atteindre(tester, f);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR', null));
  setUp(() {
    mobileService = service = FauxService();
    stockageLocal = StockageMemoire();
    horsLigne.definirPourTest();
  });

  Future<void> saisir(WidgetTester tester, String indication, String texte) async {
    final f = find.widgetWithText(TextField, indication);
    await atteindre(tester, f);
    await tester.enterText(f, texte);
    await tester.pump();
  }

  testWidgets('prise de carburant : 4 étapes, prix imposé, montant calculé, rien de prix envoyé', (tester) async {
    await ouvrir(tester, const PriseSaisieScreen());
    // Étape 1 : photos (facultatives) puis véhicule
    expect(find.text('Étape 1 sur 4 · Photos'), findsOneWidget);
    expect(find.text('4521 JK 01'), findsOneWidget); // véhicule habituel
    await toucher(tester, find.text('Continuer sans photo'));

    // Étape 2 : la prise
    expect(find.text('Étape 2 sur 4 · La prise'), findsOneWidget);
    await atteindre(tester, find.text(fcfa(700)));
    expect(find.text(fcfa(700)), findsOneWidget); // prix grisé
    await saisir(tester, 'Dernier : ${nombre(128450)}', '128600');
    await saisir(tester, 'Ex. 30', '20');
    await atteindre(tester, find.text('Montant payé'));
    expect(find.text(fcfa(14000)), findsOneWidget);
    await toucher(tester, find.text('Espèces'));
    // « Tournée » choisi par défaut : la tournée est exigée avant le récapitulatif
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Choisissez la tournée.'), findsOneWidget);
    expect(find.text('Étape 2 sur 4 · La prise'), findsOneWidget);
    await toucher(tester, find.text('Course'));
    await toucher(tester, find.text('Suivant'));

    // Étape 3 : station, n° du ticket et commentaire (facultatifs)
    expect(find.text('Étape 3 sur 4 · Station et ticket'), findsOneWidget);
    expect(find.text('Choisir la station'), findsOneWidget);
    await saisir(tester, 'Ex. pompe en panne, prise partielle', 'Pompe 3');
    await toucher(tester, find.text('Voir le récapitulatif'));

    // Étape 4 : récapitulatif, retour possible sur une ligne
    expect(find.text('Étape 4 sur 4 · Récapitulatif'), findsOneWidget);
    expect(find.text('Pompe 3'), findsOneWidget);
    expect(find.text(fcfa(14000)), findsOneWidget);
    expect(find.text('Espèces'), findsOneWidget);
    expect(find.text(km(128600)), findsOneWidget);
    expect(find.text('aucune'), findsOneWidget); // photos
    expect(find.text('À vérifier'), findsNothing);
    await toucher(tester, find.text('Pompe 3'));
    expect(find.text('Étape 3 sur 4 · Station et ticket'), findsOneWidget);
    await toucher(tester, find.text('Voir le récapitulatif'));
    await toucher(tester, find.text(km(128600)));
    expect(find.text('Étape 2 sur 4 · La prise'), findsOneWidget);
    await toucher(tester, find.text('Suivant'));
    await toucher(tester, find.text('Voir le récapitulatif'));
    expect(service.envois, isEmpty);

    await toucher(tester, find.text('Enregistrer la prise'));
    expect(service.envois, hasLength(1));
    final c = service.envois.single.champs;
    expect(c['volume_litres'], '20.00');
    expect(c['kilometrage_releve'], '128600');
    expect(c['mode_paiement'], 'especes');
    expect(c['type_mouvement'], 'course');
    expect(c['notes'], 'Pompe 3');
    expect(c.containsKey('prix_litre'), isFalse);
    expect(find.text('ouvrir'), findsOneWidget); // écran refermé
  });

  testWidgets('prise de carburant : retour arrière d\'une étape sans rien perdre', (tester) async {
    await ouvrir(tester, const PriseSaisieScreen());
    await toucher(tester, find.text('Continuer sans photo'));
    await saisir(tester, 'Ex. 30', '20');
    await toucher(tester, find.bySemanticsLabel('Étape précédente'));
    expect(find.text('Étape 1 sur 4 · Photos'), findsOneWidget);
    await toucher(tester, find.text('Continuer sans photo'));
    await atteindre(tester, find.text('Montant payé'));
    expect(find.text(fcfa(14000)), findsOneWidget);
  });

  testWidgets('prise de carburant : ticket et compteur lus sur les photos', (tester) async {
    final dossier = Directory.systemTemp.createTempSync('photos');
    addTearDown(() {
      photoPourTest = null;
      lecteurTexte = LecteurMlKit();
      dossier.deleteSync(recursive: true);
    });
    var n = 0;
    photoPourTest = () async {
      final f = File('${dossier.path}/photo${n++}.png')..writeAsBytesSync(pngVide);
      return f.path;
    };
    lecteurTexte = FauxLecteur([ticketTotal, tableauDeBord]);
    await ouvrir(tester, const PriseSaisieScreen());

    await toucher(tester, find.text('Ticket'));
    await toucher(tester, find.text('Tableau de bord'));
    expect(find.text('${litres(33.93)} · ${fcfa(30707)} · 24/12/2026 11:12'), findsOneWidget);
    expect(find.text(km(158949)), findsOneWidget);
    // Plaque du tableau de bord : véhicule du parc choisi à la place du véhicule habituel
    expect(find.text('AB 211 JL'), findsOneWidget);
    expect(find.text('4521 JK 01'), findsNothing);
    expect(find.text('Lu sur la photo : vérifiez.'), findsOneWidget);
    await toucher(tester, find.text('Suivant'));

    // Champs remplis par la lecture
    expect(find.text('Lu sur la photo : vérifiez.'), findsWidgets);
    await toucher(tester, find.text('Course'));
    await toucher(tester, find.text('Suivant'));
    await toucher(tester, find.text('Voir le récapitulatif'));

    // Incohérences en tête du récapitulatif, sans bloquer
    expect(find.text('À vérifier'), findsOneWidget);
    expect(find.textContaining("de l'essence, mais ce véhicule roule au gasoil"), findsOneWidget);
    expect(find.textContaining('AA 565 SX'), findsOneWidget);
    expect(find.textContaining('${fcfa(905)} le litre'), findsOneWidget);
    expect(find.text('ticket et tableau de bord'), findsOneWidget);

    await toucher(tester, find.text('Enregistrer la prise'));
    final e = service.envois.single;
    expect(e.champs['vehicule'], 'v2');
    expect(e.champs['volume_litres'], '33.93');
    expect(e.champs['kilometrage_releve'], '158949');
    expect(e.champs['station'], 's2');
    expect(e.champs['bon_carburant'], '7941/8027');
    expect(e.champs['date_plein'], '2026-12-24');
    expect(e.champs['heure_plein'], '11:12');
    final lecture = jsonDecode('${e.champs['lecture_photos']}') as Map;
    expect(lecture['ticket']['total'], 30707);
    expect(lecture['compteur'], {'kilometrage': 158949, 'plaque': 'AB 211 JL'});
    expect(e.fichiersUniques.keys, unorderedEquals(['photo_bon', 'photo_tableau_bord']));
  });

  testWidgets('prise de carburant en tournée : type imposé, dernière prise, tournée clôturée', (tester) async {
    service.tourneeEnCours = const TourneeEnCours(numero: 'T-1', tournee: 5, code: '05A', agenceCode: 'YOP');
    await ouvrir(tester, const PriseSaisieScreen());
    await toucher(tester, find.text('Continuer sans photo'));
    expect(find.textContaining('Tournée 05A · YOP en cours'), findsOneWidget);
    expect(find.text('Course'), findsNothing);

    // Dernière prise : le chauffeur clôture la tournée
    expect(find.text('Clôturer la tournée à l\'enregistrement'), findsOneWidget);
    await toucher(tester, find.text('Dernière prise de cette tournée'));
    expect(find.textContaining('compteur de cette prise comme KM retour'), findsOneWidget);
    await saisir(tester, 'Ex. route barrée, détour par Abobo', 'Route barrée');
    await saisir(tester, 'Dernier : ${nombre(128450)}', '128600');
    await saisir(tester, 'Ex. 30', '20');
    await toucher(tester, find.text('Suivant'));
    await toucher(tester, find.text('Voir le récapitulatif'));
    expect(find.text('Dernière prise : la tournée sera clôturée'), findsOneWidget);
    await toucher(tester, find.text('Enregistrer la prise'));
    final c = service.envois.single.champs;
    expect((c['type_mouvement'], c['tournee'], c['cloturer_tournee'], c['commentaire_tournee']),
        ('tournee', '5', 'true', 'Route barrée'));
  });

  testWidgets('prise hors tournée : pas de case « Dernière prise »', (tester) async {
    await ouvrir(tester, const PriseSaisieScreen());
    await toucher(tester, find.text('Continuer sans photo'));
    await toucher(tester, find.text('Course'));
    expect(find.text('Dernière prise de cette tournée'), findsNothing);
    await toucher(tester, find.text('Tournée'));
    expect(find.text('Dernière prise de cette tournée'), findsOneWidget);
  });

  testWidgets('relevé : compteur et véhicule lus sur la photo du tableau de bord', (tester) async {
    addTearDown(() {
      photoPourTest = null;
      lecteurTexte = LecteurMlKit();
    });
    final dossier = Directory.systemTemp.createTempSync('photos');
    addTearDown(() => dossier.deleteSync(recursive: true));
    photoPourTest = () async => (File('${dossier.path}/tdb.png')..writeAsBytesSync(pngVide)).path;
    lecteurTexte = FauxLecteur([tableauDeBord]);
    await ouvrir(tester, const ReleveSaisieScreen());
    expect(find.text('4521 JK 01'), findsOneWidget);

    await toucher(tester, find.text('Tableau de bord'));
    expect(find.text('${km(158949)} · plaque AB 211 JL'), findsOneWidget);
    expect(find.text('AB 211 JL'), findsOneWidget); // véhicule choisi d'après la plaque
    expect(find.text('Lu sur la photo : vérifiez.'), findsNWidgets(2)); // véhicule et compteur
    expect(find.textContaining('+949 km'), findsOneWidget);
    await toucher(tester, find.text('Enregistrer le relevé'));
    final e = service.envois.single;
    expect((e.champs['vehicule'], e.champs['kilometrage']), ('v2', '158949'));
    expect(e.fichiersUniques.keys, ['photo_tableau_bord']);
  });

  testWidgets('relevé : plaque lue hors du parc, véhicule gardé et signalé', (tester) async {
    addTearDown(() {
      photoPourTest = null;
      lecteurTexte = LecteurMlKit();
    });
    final dossier = Directory.systemTemp.createTempSync('photos');
    addTearDown(() => dossier.deleteSync(recursive: true));
    photoPourTest = () async => (File('${dossier.path}/tdb.png')..writeAsBytesSync(pngVide)).path;
    lecteurTexte = FauxLecteur([
      tableauDeBord.map((l) => l.replaceAll('AB211JL', 'ZZ999AA').replaceAll('AB 211 JL', 'ZZ 999 AA')).toList(),
    ]);
    await ouvrir(tester, const ReleveSaisieScreen());
    await toucher(tester, find.text('Tableau de bord'));
    expect(find.text('4521 JK 01'), findsOneWidget);
    expect(find.textContaining('et non 4521 JK 01 : vérifiez le véhicule'), findsOneWidget);
  });

  testWidgets('relevé : alerte si le compteur recule, tournée obligatoire', (tester) async {
    await ouvrir(tester, const ReleveSaisieScreen());
    await saisir(tester, 'Ex. 128 536', '128000');
    expect(find.textContaining('Inférieur au dernier compteur'), findsOneWidget);
    await saisir(tester, 'Ex. 128 536', '128536');
    expect(find.textContaining('+86 km'), findsOneWidget);

    await toucher(tester, find.text('Tournée'));
    await toucher(tester, find.text('Enregistrer le relevé'));
    expect(find.text('Choisissez la tournée.'), findsOneWidget);
    expect(service.envois, isEmpty);

    await toucher(tester, find.text('Choisir la tournée'));
    await toucher(tester, find.text('05A · YOP'));
    await toucher(tester, find.text('Enregistrer le relevé'));
    final c = service.envois.single.champs;
    expect((c['type_mouvement'], c['tournee'], c['kilometrage']), ('tournee', '5', '128536'));
  });

  testWidgets('entretien : statut affiché avec le libellé du serveur (le même que sur le web)', (tester) async {
    service.signalements = [
      {'id': 'i1', 'statut': 'en_cours', 'statut_display': 'En cours', 'vehicule_immat': '1111 AB 01',
       'zone_probleme_display': 'Freins', 'constate_le': '2026-12-20T08:00:00Z', 'description': 'Ça grince'},
    ];
    await ouvrir(tester, const EntretienScreen());
    expect(find.text('En cours'), findsOneWidget);
    expect(find.text('En réparation'), findsNothing);
  });

  testWidgets('sinistres : statut et type avec les libellés du serveur, comme sur le web', (tester) async {
    service.sinistres = [
      {'id': 's1', 'statut': 'reparation', 'statut_display': 'En réparation', 'type_sinistre': 'accrochage',
       'type_display': 'Accrochage', 'vehicule_immat': '1111 AB 01', 'numero_dossier': 'SIN-2026-0001',
       'date_sinistre': '2026-12-20', 'heure_sinistre': '08:00:00', 'responsabilite': ''},
    ];
    await ouvrir(tester, const SinistresScreen());
    expect(find.text('En réparation'), findsOneWidget);
    expect(find.text('Accrochage · 1111 AB 01'), findsOneWidget);
    await toucher(tester, find.text('Accrochage · 1111 AB 01'));
    await atteindre(tester, find.text('Non déterminée'));
    expect(find.text('Non déterminée'), findsOneWidget);
  });

  testWidgets('carburant : écarts des photos et hors délai affichés comme sur le web', (tester) async {
    service.prises = [
      {'id': 'p1', 'vehicule_immat': '1111 AB 01', 'date_plein': '2026-12-20', 'heure_plein': '08:00:00',
       'volume_litres': '33.93', 'montant_fcfa': '23751', 'mode_paiement_display': 'Carte carburant',
       'type_display': 'Course', 'statut_validation': 'en_attente', 'statut_display': 'En attente',
       'saisie_hors_delai': true, 'hors_delai_par_nom': 'Awa Koné', 'hors_delai_le': '2026-12-22T09:30:00',
       'controles_photos': [
         {'code': 'prix_different', 'message': 'Prix du litre sur le ticket : 905 F ; prix du parc : 700 F.'},
         {'code': 'km_corrige', 'message': 'Compteur lu sur la photo : 158 949 km ; enregistré : 48 300 km.'},
       ]},
    ];
    await ouvrir(tester, const CarburantScreen());
    expect(find.text('À vérifier (2)'), findsOneWidget);
    expect(find.text('Hors délai'), findsOneWidget);
    expect(find.text('Saisi hors délai'), findsNothing);
    await toucher(tester, find.text('1111 AB 01'));
    expect(find.text('À vérifier'), findsOneWidget);
    expect(find.textContaining('905 F ; prix du parc : 700 F'), findsOneWidget);
    expect(find.textContaining('le gestionnaire a été prévenu'), findsOneWidget);
    await atteindre(tester, find.text('Saisi ou corrigé hors délai par Awa Koné le 22/12/2026 à 09:30'));
    expect(find.text('Saisi ou corrigé hors délai par Awa Koné le 22/12/2026 à 09:30'), findsOneWidget);
  });

  testWidgets('relevé km : type du serveur, hors délai dans la liste et le détail', (tester) async {
    service.releveHorsDelai = true;
    await ouvrir(tester, const RelevesScreen());
    expect(find.textContaining('Relevé simple'), findsOneWidget);
    expect(find.text('Hors délai'), findsOneWidget);
    await toucher(tester, find.text('4521 JK 01'));
    expect(find.text('Hors délai'), findsNWidgets(2)); // étiquette et ligne du détail
    await atteindre(tester, find.text('Saisi ou corrigé hors délai par Awa Koné'));
    expect(find.text('Saisi ou corrigé hors délai par Awa Koné'), findsOneWidget);
  });

  testWidgets('signalement : champs requis puis envoi', (tester) async {
    await ouvrir(tester, const SignalementScreen());
    await toucher(tester, find.text('Envoyer au gestionnaire'));
    expect(find.text('Indiquez ce que ça concerne.'), findsOneWidget);

    await toucher(tester, find.text('Freins'));
    await toucher(tester, find.text('Non, le véhicule est immobilisé'));
    await tester.enterText(find.byType(TextField).first, 'Ça grince');
    await toucher(tester, find.text('Envoyer au gestionnaire'));
    final c = service.envois.single.champs;
    expect((c['zone_probleme'], c['etat_roulage'], c['description']), ('freins', 'immobilise', 'Ça grince'));
    expect(DateTime.parse(c['constate_le'] as String).isUtc, isTrue);
  });

  testWidgets('contrôle pas à pas : une catégorie par étape, récapitulatif, envoi', (tester) async {
    await ouvrir(tester, const ControleSaisieScreen());
    expect(find.text('Avant de commencer'), findsOneWidget);
    expect(find.textContaining('3 points à vérifier en 2 étapes'), findsOneWidget);

    // Étape 1 : Éclairage (ordre du référentiel), obligatoires exigés
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Étape 1 sur 2 · Éclairage'), findsOneWidget);
    expect(find.text('Pression et usure'), findsNothing); // une seule catégorie à l'écran
    await toucher(tester, find.text('Suivant'));
    expect(find.text('À vérifier : Phares avant.'), findsOneWidget);
    await toucher(tester, find.text('Tout est bon'));
    expect(find.text('2 sur 2 vérifiés · * obligatoire'), findsOneWidget);

    // Étape 2 : Pneumatiques, problème sans gravité refusé
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Étape 2 sur 2 · Pneumatiques'), findsOneWidget);
    await toucher(tester, find.byTooltip('Problème'));
    await toucher(tester, find.text('Voir le récapitulatif'));
    expect(find.textContaining('Indiquez la gravité'), findsOneWidget);
    await toucher(tester, find.text('Mineur'));

    // Retour arrière puis récapitulatif
    await toucher(tester, find.bySemanticsLabel('Étape précédente'));
    expect(find.text('Étape 1 sur 2 · Éclairage'), findsOneWidget);
    await toucher(tester, find.text('Suivant'));
    await toucher(tester, find.text('Voir le récapitulatif'));
    expect(find.text('Récapitulatif'), findsOneWidget);
    expect(find.text('1 anomalie signalée au gestionnaire.'), findsOneWidget);
    expect(find.textContaining('Pression et usure — Mineur'), findsOneWidget);

    await toucher(tester, find.text('Valider le contrôle'));
    final c = service.envois.single.champs;
    expect(c['kilometrage'], '128450'); // compteur prérempli
    final points = (jsonDecode(c['points'] as String) as List).cast<Map<String, dynamic>>();
    expect(points.firstWhere((p) => p['element'] == 3)['gravite'], 'mineur');
    expect(points.where((p) => p['statut'] == 'conforme'), hasLength(2));
  });

  group('mode hors ligne', () {
    Future<void> signaler(WidgetTester tester) async {
      await ouvrir(tester, const SignalementScreen());
      await toucher(tester, find.text('Freins'));
      await toucher(tester, find.text('Non, le véhicule est immobilisé'));
      await tester.enterText(find.byType(TextField).first, 'Ça grince');
      await toucher(tester, find.text('Envoyer au gestionnaire'));
    }

    testWidgets('désactivé sur le web : sans réseau, la saisie reste dans le formulaire', (tester) async {
      service.reponse = (_) => coupure();
      await signaler(tester);
      expect(find.textContaining('Vérifiez votre connexion'), findsOneWidget);
      expect(find.text('Envoyer au gestionnaire'), findsOneWidget); // formulaire toujours ouvert
      expect(envois.envois, isEmpty);
    });

    testWidgets('activé : gardée sur le téléphone, envoyée au retour du réseau avec la même clé',
        (tester) async {
      horsLigne.definirPourTest(autorise: true);
      service.reponse = (_) => coupure();
      await signaler(tester);
      expect(find.textContaining('Pas de réseau : saisie gardée'), findsOneWidget);
      expect(find.text('ouvrir'), findsOneWidget); // formulaire fermé
      final garde = envois.envois.single;
      expect((garde.titre, garde.etat, garde.champs['zone_probleme']), ('4521 JK 01', EtatEnvoi.attente, 'freins'));
      expect(horsLigne.deconnecte, isTrue);
      // Gardée sur le stockage du téléphone (redémarrage de l'application)
      final relue = EnvoisProvider(service);
      await relue.ouvrir('compte-1');
      expect(relue.envois.single.cle, garde.cle);
      // Un autre compte sur le même téléphone ne la voit pas
      final autre = EnvoisProvider(service);
      await autre.ouvrir('compte-2');
      expect(autre.envois, isEmpty);

      // En tête de la liste des signalements, en attente
      Navigator.of(tester.element(find.text('ouvrir')))
          .push(MaterialPageRoute(builder: (_) => const EntretienScreen()));
      await tester.pumpAndSettle();
      expect(find.text("En attente d'envoi"), findsOneWidget);
      expect(find.text('4521 JK 01'), findsOneWidget);

      // Retour du réseau : envoi automatique, même clé, date de la saisie d'origine
      service.reponse = null;
      horsLigne.signalerReseau(disponible: true);
      await tester.pumpAndSettle();
      expect(envois.envois, isEmpty);
      final envoye = service.envois.single;
      expect((envoye.cle, envoye.saisieLe), (garde.cle, garde.creeLe));
      expect(find.text("En attente d'envoi"), findsNothing);
    });

    testWidgets('refusée au retour du réseau : gardée avec le motif, puis supprimée', (tester) async {
      horsLigne.definirPourTest(autorise: true);
      service.reponse = (_) => coupure();
      await signaler(tester);
      service.reponse = (_) => refus('Véhicule d\u2019une autre agence.');
      await envois.synchroniser();
      final e = envois.envois.single;
      expect((e.etat, e.erreur), (EtatEnvoi.refuse, 'Véhicule d\u2019une autre agence.'));
      // Les refusées ne repartent pas toutes seules
      service.reponse = null;
      await envois.synchroniser();
      expect(envois.refuses, 1);
      await envois.supprimer(e);
      expect(envois.envois, isEmpty);
      expect(service.envois, isEmpty);
    });

    testWidgets('refus immédiat du serveur : jamais mis en attente', (tester) async {
      horsLigne.definirPourTest(autorise: true);
      service.reponse = (_) => refus('Kilométrage inférieur au dernier relevé.');
      await signaler(tester);
      expect(find.text('Kilométrage inférieur au dernier relevé.'), findsOneWidget);
      expect(envois.envois, isEmpty);
    });
  });
}
