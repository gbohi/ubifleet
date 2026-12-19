// lib/features/main_shell.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../shared/providers/donnees_provider.dart';
import 'accueil/accueil_screen.dart';
import 'carburant/carburant_screen.dart';
import 'entretien/entretien_screen.dart';
import 'releves/releves_screen.dart';
import 'sinistres/sinistres_screen.dart';

/// Navigation principale : barre du bas à 5 onglets (maquettes).
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _onglet = 0;

  @override
  void initState() {
    super.initState();
    // Véhicule habituel, compteurs et listes paramétrables
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DonneesProvider>().charger();
    });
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

    return Scaffold(
      body: IndexedStack(index: _onglet, children: ecrans),
      bottomNavigationBar: NavigationBar(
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
    );
  }
}
