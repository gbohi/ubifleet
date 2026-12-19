// lib/features/splash/splash_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../core/widgets/logo_ubi.dart';
import '../../shared/theme/app_theme.dart';

/// Écran affiché pendant la restauration de la session.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.marine,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SignatureUbiFleet(tuile: 84),
          SizedBox(height: 36),
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: AppColors.vertUbi,
                semanticsLabel: 'Chargement'),
          ),
        ]),
      ),
    );
  }
}
