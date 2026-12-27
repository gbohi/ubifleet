// lib/features/main_shell.dart

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/services/hors_ligne.dart';
import '../shared/providers/auth_provider.dart';
import '../shared/providers/donnees_provider.dart';
import '../shared/providers/envois_provider.dart';
import '../shared/theme/app_theme.dart';
import 'accueil/accueil_screen.dart';
import 'carburant/carburant_screen.dart';
import 'entretien/entretien_screen.dart';
import 'envois/envois_screen.dart';
import 'releves/releves_screen.dart';
import 'sinistres/sinistres_screen.dart';

/// Navigation principale : barre du bas à 5 onglets (maquettes).
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _onglet = 0;
  Timer? _minuteur;
  late final EnvoisProvider _envois;

  /// Sans réseau ou avec des saisies en attente : nouvel essai régulier
  static const _intervalle = Duration(seconds: 45);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _envois = context.read<EnvoisProvider>();
    final donnees = context.read<DonneesProvider>();
    _envois.surEnvoi = donnees.saisieEnregistree;
    // Véhicule habituel, compteurs et listes paramétrables ; file d'attente du compte
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      donnees.charger();
      final compte = context.read<AuthProvider>().user?.id;
      if (compte != null) _envois.ouvrir(compte);
    });
    _minuteur = Timer.periodic(_intervalle, (_) => _reessayer());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minuteur?.cancel();
    _envois.surEnvoi = null;
    _envois.fermer();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reessayer();
  }

  void _reessayer() {
    if (!mounted) return;
    if (horsLigne.deconnecte) {
      // Une réponse du serveur relance aussi l'envoi des saisies en attente
      context.read<DonneesProvider>().charger();
    } else if (_envois.enAttente > 0) {
      _envois.synchroniser();
    }
  }

  void _ouvrir(int onglet) => setState(() => _onglet = onglet);

  @override
  Widget build(BuildContext context) {
    final ecrans = [
      AccueilScreen(ouvrirOnglet: _ouvrir),
      const RelevesScreen(),
      const CarburantScreen(),
      const SinistresScreen(),
      const EntretienScreen(),
    ];

    final bandeau = _BandeauReseau.visible(context.watch<HorsLigne>(), context.watch<EnvoisProvider>());
    return Scaffold(
      body: Column(children: [
        if (bandeau) const _BandeauReseau(),
        Expanded(
          // Le bandeau occupe déjà le haut de l'écran (barre d'état)
          // Le contexte est celui d'au-dessus du Scaffold : sans removeBottom, la
          // marge de la barre système revenait sous le menu du bas (bande vide)
          child: MediaQuery.removePadding(
            context: context,
            removeTop: bandeau,
            removeBottom: true,
            child: IndexedStack(index: _onglet, children: ecrans),
          ),
        ),
      ]),
      // Ombre douce au-dessus du menu : le contenu qui défile s'arrête net
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Color(0x1413294B), blurRadius: 12, offset: Offset(0, -2))],
        ),
        child: NavigationBar(
        selectedIndex: _onglet,
        onDestinationSelected: _ouvrir,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.speed_rounded), label: 'Km'),
          NavigationDestination(icon: Icon(Icons.local_gas_station_outlined), selectedIcon: Icon(Icons.local_gas_station_rounded), label: 'Carburant'),
          NavigationDestination(icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield_rounded), label: 'Sinistres'),
          NavigationDestination(icon: Icon(Icons.build_outlined), selectedIcon: Icon(Icons.build_rounded), label: 'Entretien'),
        ],
        ),
      ),
    );
  }
}

/// Bandeau en haut de l'écran : hors ligne, saisies en attente ou refusées.
class _BandeauReseau extends StatelessWidget {
  const _BandeauReseau();

  static bool visible(HorsLigne reseau, EnvoisProvider envois) =>
      reseau.deconnecte || envois.enAttente > 0 || envois.refuses > 0;

  @override
  Widget build(BuildContext context) {
    final reseau = context.watch<HorsLigne>();
    final envois = context.watch<EnvoisProvider>();
    final attente = envois.enAttente, refuses = envois.refuses;

    String pluriel(int n, String mot) => '$n $mot${n > 1 ? 's' : ''}';
    final textes = [
      if (reseau.deconnecte) reseau.autorise ? 'Hors ligne' : 'Pas de réseau',
      if (attente > 0) '${pluriel(attente, 'saisie')} en attente',
      if (refuses > 0) '${pluriel(refuses, 'saisie')} refusée${refuses > 1 ? 's' : ''}',
    ];
    final couleur = refuses > 0 ? AppColors.rouge : (reseau.deconnecte ? AppColors.marine : AppColors.orangeTexte);
    return Material(
      color: couleur,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: attente + refuses > 0 ? () => ouvrirEnvois(context) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Icon(reseau.deconnecte ? Icons.wifi_off_rounded : Icons.cloud_upload_rounded,
                  size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(textes.join(' · '),
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              if (envois.synchronisation)
                const SizedBox(
                    width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              else if (attente + refuses > 0)
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}
