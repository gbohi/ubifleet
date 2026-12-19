// Écrans de saisie : valeurs par défaut, contrôles avant envoi, données envoyées.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ubifleet/core/format.dart';
import 'package:ubifleet/core/services/hors_ligne.dart';
import 'package:ubifleet/core/services/mobile_service.dart';
import 'package:ubifleet/core/services/stockage_local.dart';
import 'package:ubifleet/features/carburant/carburant_screen.dart';
import 'package:ubifleet/features/controle/controle_screen.dart';
import 'package:ubifleet/features/entretien/entretien_screen.dart';
import 'package:ubifleet/features/releves/releves_screen.dart';
import 'package:ubifleet/shared/models/mobile.dart';
import 'package:ubifleet/shared/providers/donnees_provider.dart';
import 'package:ubifleet/shared/providers/envois_provider.dart';
import 'package:ubifleet/shared/theme/app_theme.dart';

import 'faux_service.dart';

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

  testWidgets('prise de carburant : prix imposé, montant calculé, rien de prix envoyé', (tester) async {
    await ouvrir(tester, const PriseSaisieScreen());
    expect(find.text('4521 JK 01'), findsOneWidget); // véhicule habituel
    expect(find.text(fcfa(700)), findsOneWidget); // prix grisé

    await tester.enterText(find.widgetWithText(TextField, 'Dernier : ${nombre(128450)}'), '128600');
    await tester.enterText(find.widgetWithText(TextField, 'Ex. 30'), '20');
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Montant payé'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(fcfa(14000)), findsOneWidget);

    await toucher(tester, find.text('Espèces'));
    await toucher(tester, find.text('Enregistrer la prise'));
    expect(service.envois, hasLength(1));
    final c = service.envois.single.champs;
    expect(c['volume_litres'], '20.00');
    expect(c['kilometrage_releve'], '128600');
    expect(c['mode_paiement'], 'especes');
    expect(c['type_mouvement'], 'course');
    expect(c.containsKey('prix_litre'), isFalse);
    expect(find.text('ouvrir'), findsOneWidget); // écran refermé
  });

  testWidgets('prise de carburant en tournée : type imposé, tournée rattachée', (tester) async {
    service.tourneeEnCours = const TourneeEnCours(numero: 'T-1', tournee: 5, code: '05A', agenceCode: 'YOP');
    await ouvrir(tester, const PriseSaisieScreen());
    expect(find.textContaining('Tournée 05A · YOP en cours'), findsOneWidget);
    expect(find.text('Course'), findsNothing);
  });

  testWidgets('relevé : alerte si le compteur recule, tournée obligatoire', (tester) async {
    await ouvrir(tester, const ReleveSaisieScreen());
    await tester.enterText(find.widgetWithText(TextField, 'Ex. 128 536'), '128000');
    await tester.pump();
    expect(find.textContaining('Inférieur au dernier compteur'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Ex. 128 536'), '128536');
    await tester.pump();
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
