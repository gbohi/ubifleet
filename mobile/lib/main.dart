// lib/main.dart
//
// Socle repris d'UbiFood : démarrage, restauration de session,
// écran hors ligne, connexion, navigation principale.

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/services/hors_ligne.dart';
import 'core/services/notification_service.dart';
import 'features/auth/choix_mot_de_passe_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/main_shell.dart';
import 'features/splash/splash_screen.dart';
import 'firebase_options.dart';
import 'shared/providers/auth_provider.dart';
import 'shared/providers/donnees_provider.dart';
import 'shared/providers/envois_provider.dart';
import 'shared/theme/app_theme.dart';

/// Navigation sans contexte (ouverture depuis une notification)
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  // Réglage du mode hors ligne gardé lors de la dernière connexion
  try {
    await horsLigne.charger();
  } catch (_) {}

  // Firebase et les notifications ne bloquent jamais le démarrage
  // (projet pas encore configuré, services Google absents, réseau lent…)
  if (DefaultFirebaseOptions.estConfigure) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 10));
      await notificationService.init().timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('⚠️ Notifications indisponibles : $e');
    }
  }

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
  ));
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(const UbiFleetApp());
}

class UbiFleetApp extends StatelessWidget {
  /// false dans les tests (polices non téléchargées)
  final bool polices;
  const UbiFleetApp({super.key, this.polices = true});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => DonneesProvider()),
        ChangeNotifierProvider.value(value: horsLigne),
        ChangeNotifierProvider(create: (_) => EnvoisProvider()),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'UbiFleet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(polices: polices),
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const _AuthGate(),
      ),
    );
  }
}

// ── Portail : splash → hors ligne / connexion / application ───
class _AuthGate extends StatefulWidget {
  const _AuthGate();
  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _verification = true;
  bool _horsLigne = false;

  @override
  void initState() {
    super.initState();
    _verifierSession();
  }

  Future<void> _verifierSession() async {
    // Quoi qu'il arrive, le splash laisse la place à la connexion
    var etat = EtatSession.deconnecte;
    try {
      final resultats = await Future.wait([
        context.read<AuthProvider>().restoreSession(),
        Future.delayed(const Duration(milliseconds: 1200)),
      ]).timeout(const Duration(seconds: 60));
      etat = resultats[0] as EtatSession;
    } catch (e) {
      debugPrint('⚠️ Restauration de session impossible : $e');
    }
    if (etat == EtatSession.connecte &&
        !horsLigne.deconnecte &&
        mounted &&
        !context.read<AuthProvider>().doitChangerMdp) {
      notificationService.registerTokenAfterLogin();
    }
    if (!mounted) return;
    setState(() {
      _verification = false;
      _horsLigne = etat == EtatSession.horsLigne;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_verification) return const SplashScreen();
    if (_horsLigne) {
      return _HorsLigneScreen(onReessayer: () {
        setState(() {
          _verification = true;
          _horsLigne = false;
        });
        _verifierSession();
      });
    }
    return Consumer<AuthProvider>(
      builder: (_, auth, _) {
        // Déconnexion : fermer les écrans ouverts par-dessus
        if (!auth.isLoggedIn) {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => navigatorKey.currentState?.popUntil((r) => r.isFirst));
        }
        if (!auth.isLoggedIn) return const LoginScreen();
        // Mot de passe provisoire : à remplacer avant tout le reste
        return auth.doitChangerMdp
            ? const ChoixMotDePasseScreen()
            : const MainShell();
      },
    );
  }
}

/// Serveur injoignable au démarrage alors qu'une session existe :
/// on propose de réessayer au lieu de déconnecter l'utilisateur.
class _HorsLigneScreen extends StatelessWidget {
  final VoidCallback onReessayer;
  const _HorsLigneScreen({required this.onReessayer});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded,
                  size: 56, color: AppColors.texteSecondaire),
              const SizedBox(height: 16),
              const Text('Serveur injoignable',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                  'Vérifiez votre connexion internet puis réessayez. '
                  'Vous restez connecté.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.texteSecondaire)),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onReessayer,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
