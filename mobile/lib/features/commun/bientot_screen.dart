// lib/features/commun/bientot_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../shared/theme/app_theme.dart';

/// Onglet dont l'écran n'est pas encore développé (voir les maquettes).
class BientotScreen extends StatelessWidget {
  final String titre;
  final IconData icone;
  final String description;
  const BientotScreen(
      {super.key,
      required this.titre,
      required this.icone,
      required this.description});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre,
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
          const Spacer(),
          Center(
            child: Column(children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                    color: AppColors.marineClair, shape: BoxShape.circle),
                child: Icon(icone, color: AppColors.marine, size: 34),
              ),
              const SizedBox(height: 16),
              const Text('Bientôt disponible',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.texteSecondaire, height: 1.4)),
            ]),
          ),
          const Spacer(flex: 2),
        ]),
      ),
    );
  }
}
