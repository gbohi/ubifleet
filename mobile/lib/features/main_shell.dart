// lib/features/main_shell.dart

import 'package:material_ui/material_ui.dart';
import 'accueil/accueil_screen.dart';
import 'commun/bientot_screen.dart';

/// Navigation principale : barre du bas à 5 onglets (maquettes).
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _onglet = 0;

  void _ouvrir(int onglet) => setState(() => _onglet = onglet);

  @override
  Widget build(BuildContext context) {
    final ecrans = [
      AccueilScreen(ouvrirOnglet: _ouvrir),
      const BientotScreen(
          titre: 'Mes relevés km',
          icone: Icons.speed_rounded,
          description: 'Relevés de départ et de retour, avec photo du compteur.'),
      const BientotScreen(
          titre: 'Mes prises de carburant',
          icone: Icons.local_gas_station_rounded,
          description: 'Prises du mois, ticket joint et consommation.'),
      const BientotScreen(
          titre: 'Sinistres',
          icone: Icons.shield_outlined,
          description: 'Déclaration en quelques gestes et suivi du dossier.'),
      const BientotScreen(
          titre: 'Entretien',
          icone: Icons.build_outlined,
          description: 'Échéances du véhicule et problèmes signalés.'),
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
