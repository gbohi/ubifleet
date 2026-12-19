// lib/features/splash/splash_screen.dart

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/logo_ubi.dart';
import '../../shared/theme/app_theme.dart';

/// Écran affiché pendant la restauration de la session.
///
/// Il prend le relais de l'écran de lancement natif (Android, iOS) : même
/// fond marine, même tuile de 84 points au centre exact de l'écran, puis
/// « UbiFleet » et le chargement apparaissent dessous, sans que rien ne bouge.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const _tuile = 84.0;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.marine,
      body: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            const TuileUbi(taille: _tuile),
            // Sous la tuile : « UbiFleet » puis le chargement (colonne d'environ 92 points)
            Transform.translate(
              offset: const Offset(0, _tuile / 2 + 32 + 46),
              child: AnimatedOpacity(
                opacity: _visible ? 1 : 0,
                duration: const Duration(milliseconds: 450),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Ubi',
                            style: TextStyle(color: Colors.white),
                          ),
                          TextSpan(
                            text: 'Fleet',
                            style: TextStyle(color: AppColors.vertUbi),
                          ),
                        ],
                      ),
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                    ),
                    SizedBox(height: 28),
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: AppColors.vertUbi,
                        semanticsLabel: 'Chargement',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
