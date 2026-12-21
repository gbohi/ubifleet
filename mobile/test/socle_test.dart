import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ubifleet/core/api/api_client.dart';
import 'package:ubifleet/features/auth/choix_mot_de_passe_screen.dart';
import 'package:ubifleet/features/auth/login_screen.dart';
import 'package:ubifleet/features/main_shell.dart';
import 'package:ubifleet/shared/models/utilisateur.dart';
import 'package:ubifleet/core/services/hors_ligne.dart';
import 'package:ubifleet/core/services/mobile_service.dart';
import 'package:ubifleet/core/services/stockage_local.dart';
import 'package:ubifleet/shared/providers/envois_provider.dart';
import 'package:ubifleet/shared/providers/auth_provider.dart';
import 'package:ubifleet/shared/providers/donnees_provider.dart';
import 'package:ubifleet/shared/theme/app_theme.dart';

import 'faux_service.dart';

Widget _app(AuthProvider auth, Widget ecran) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => DonneesProvider()),
        ChangeNotifierProvider.value(value: horsLigne),
        ChangeNotifierProvider(create: (_) => EnvoisProvider()),
      ],
      child: MaterialApp(theme: AppTheme.light(polices: false), home: ecran),
    );

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR', null));
  setUp(() {
    mobileService = FauxService();
    stockageLocal = StockageMemoire();
    horsLigne.definirPourTest();
  });

  group('AuthUser.fromJson (réponse /auth/me/ de UbiFleet)', () {
    test('lit le profil, le rôle et l’agence', () {
      final u = AuthUser.fromJson({
        'id': 'a1b2',
        'email': 'k.yao@ubi.ci',
        'first_name': 'Koffi',
        'last_name': 'YAO',
        'telephone': '',
        'avatar': '/media/avatars/k.png',
        'role': 3,
        'role_detail': {'code': 'chauffeur', 'nom': 'Chauffeur'},
        'agence': 7,
        'agence_detail': {'nom': 'Yopougon', 'code': 'YOP'},
      });
      expect(u.nomComplet, 'Koffi YAO');
      expect(u.initiales, 'KY');
      expect(u.prenomAffiche, 'Koffi');
      expect(u.telephone, isNull);
      expect(u.avatarUrl, endsWith('/media/avatars/k.png'));
      expect(u.roleCode, 'chauffeur');
      expect(u.agenceNom, 'Yopougon');
      expect(u.agenceId, '7');
    });

    test('mot de passe provisoire', () {
      final u = AuthUser.fromJson({
        'id': 'c1', 'email': 'ch-7@chauffeurs.ubifleet', 'first_name': 'Ali',
        'doit_changer_mdp': true,
        'role_detail': {'code': 'chauffeur', 'nom': 'Chauffeur'},
      });
      expect(u.doitChangerMdp, isTrue);
      final apres = u.avecMotDePasseProvisoire(false);
      expect(apres.doitChangerMdp, isFalse);
      expect((apres.prenom, apres.roleCode), ('Ali', 'chauffeur'));
      expect(AuthUser.fromJson({'id': 1, 'email': 'x@y.ci'}).doitChangerMdp, isFalse);
    });

    test('sans nom ni agence', () {
      final u = AuthUser.fromJson({'id': 1, 'email': 'chef@ubi.ci'});
      expect(u.initiales, 'C');
      expect(u.prenomAffiche, 'chef');
      expect(u.agenceNom, isNull);
    });
  });

  group('Messages d’erreur', () {
    DioException erreur(int code, dynamic data) => DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response(
              requestOptions: RequestOptions(path: '/x'),
              statusCode: code,
              data: data),
        );

    test('401 à la connexion : message en français', () {
      expect(
          messageErreurConnexion(erreur(401,
              {'detail': 'No active account found with the given credentials'})),
          'Identifiant ou mot de passe incorrect.');
    });

    test('erreur de champ DRF', () {
      expect(messageErreurApi(erreur(400, {'kilometrage': ['Trop bas.']})),
          'Trop bas.');
    });

    test('réseau coupé', () {
      final e = DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.connectionError);
      expect(messageErreurApi(e), contains('Impossible de contacter'));
    });
  });

  testWidgets('premier mot de passe : longueur et confirmation contrôlées',
      (tester) async {
    final auth = AuthProvider()
      ..utilisateurPourTest = AuthUser.fromJson({
        'id': 'c1', 'email': 'a@b.ci', 'first_name': 'Ali', 'doit_changer_mdp': true,
      });
    await tester.pumpWidget(_app(auth, const ChoixMotDePasseScreen()));
    expect(find.text('Bienvenue Ali !'), findsOneWidget);
    final champs = find.byType(TextFormField);
    await tester.enterText(champs.at(0), 'court');
    await tester.tap(find.text('Enregistrer et continuer'));
    await tester.pump();
    expect(find.text('Au moins $longueurMinMotDePasse caractères'), findsWidgets);
    await tester.enterText(champs.at(0), 'Route-Bouake-2027');
    await tester.enterText(champs.at(1), 'Route-Bouake-2028');
    await tester.tap(find.text('Enregistrer et continuer'));
    await tester.pump();
    expect(find.text('Les deux mots de passe sont différents'), findsOneWidget);
    expect(find.text('Se déconnecter'), findsOneWidget);
  });

  testWidgets('connexion : champs obligatoires', (tester) async {
    await tester.pumpWidget(_app(AuthProvider(), const LoginScreen()));
    expect(find.text('Prêt pour la route ?'), findsOneWidget);
    expect(find.text('Matricule'), findsOneWidget);
    await tester.ensureVisible(find.text('Se connecter'));
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Le matricule est requis'), findsOneWidget);
    expect(find.text('Le mot de passe est requis'), findsOneWidget);
  });

  testWidgets('accueil : salutation, véhicule du jour et onglets', (tester) async {
    final auth = AuthProvider()
      ..utilisateurPourTest = const AuthUser(
          id: '1',
          email: 'k.yao@ubi.ci',
          prenom: 'Koffi',
          nom: 'YAO',
          roleNom: 'Chauffeur',
          agenceNom: 'Yopougon');
    await tester.pumpWidget(_app(auth, const MainShell()));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Koffi,'), findsOneWidget);
    expect(find.text('4521 JK 01'), findsOneWidget);
    expect(find.text('Contrôle véhicule'), findsOneWidget);

    // Onglet Km : la liste de mes relevés
    await tester.tap(find.text('Km'));
    await tester.pumpAndSettle();
    expect(find.text('Mes relevés km'), findsOneWidget);
    expect(find.textContaining('Relevé simple'), findsOneWidget);
  });
}
