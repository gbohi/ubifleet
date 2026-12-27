// lib/shared/theme/app_theme.dart
//
// Couleurs et typographie des maquettes UbiFleet (bleu marine + vert UBI).

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // ── Marque ────────────────────────────────────────────────
  static const marine = Color(0xFF13294B);
  static const marineFonce = Color(0xFF0B1A33);
  static const marineClair = Color(0xFFE7ECF4);
  static const vertUbi = Color(0xFF71BA7D); // vert du logo
  static const vert = Color(0xFF127A50); // boutons « Enregistrer »
  static const vertClair = Color(0xFFE3F3EA);
  static const vertTexte = Color(0xFF11643F);

  // ── États ─────────────────────────────────────────────────
  static const orange = Color(0xFFD97706);
  static const orangeClair = Color(0xFFFDF1DC);
  static const orangeTexte = Color(0xFF8A3D04);
  static const rouge = Color(0xFFB42318);
  static const rougeClair = Color(0xFFFDE8E6);

  // ── Fonds et textes ───────────────────────────────────────
  static const fond = Color(0xFFF5F3EE); // beige chaleureux
  static const fondAccueil = Color(0xFFF4F6FA); // accueil : gris clair et froid
  static const carte = Color(0xFFFFFFFF);
  static const bordure = Color(0xFFE4E0D7);
  static const texte = Color(0xFF1B2430);
  static const texteSecondaire = Color(0xFF5B6472);
  static const libelle = Color(0xFF3A4352);
}

class AppTheme {
  /// [polices] : false dans les tests (pas de téléchargement de police)
  static ThemeData light({bool polices = true}) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.marine,
        primary: AppColors.marine,
        secondary: AppColors.vert,
        surface: AppColors.carte,
        error: AppColors.rouge,
      ),
      scaffoldBackgroundColor: AppColors.fond,
    );
    final textes = base.textTheme.apply(
      bodyColor: AppColors.texte,
      displayColor: AppColors.texte,
    );
    final rayon = BorderRadius.circular(14);
    OutlineInputBorder bord(Color c, [double l = 1.5]) =>
        OutlineInputBorder(borderRadius: rayon, borderSide: BorderSide(color: c, width: l));

    return base.copyWith(
      textTheme: polices ? GoogleFonts.plusJakartaSansTextTheme(textes) : textes,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.fond,
        foregroundColor: AppColors.texte,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.carte,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: bord(AppColors.bordure),
        enabledBorder: bord(AppColors.bordure),
        focusedBorder: bord(AppColors.marine, 2),
        errorBorder: bord(AppColors.rouge),
        focusedErrorBorder: bord(AppColors.rouge, 2),
        hintStyle: const TextStyle(color: AppColors.texteSecondaire),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.marine,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.carte,
        indicatorColor: AppColors.marineClair,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((etats) => TextStyle(
              fontSize: 11,
              fontWeight: etats.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w600,
              color: etats.contains(WidgetState.selected)
                  ? AppColors.marine
                  : AppColors.texteSecondaire,
            )),
        iconTheme: WidgetStateProperty.resolveWith((etats) => IconThemeData(
              color: etats.contains(WidgetState.selected)
                  ? AppColors.marine
                  : AppColors.texteSecondaire,
            )),
      ),
    );
  }
}
