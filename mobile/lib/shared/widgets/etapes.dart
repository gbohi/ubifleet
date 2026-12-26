// lib/shared/widgets/etapes.dart
//
// Saisies pas à pas : barre de progression sous le titre, boutons du bas.

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Barre d'étapes sous le titre : segments + nom de l'étape.
class ProgressionEtapes extends StatelessWidget {
  final int etape;
  final int nbEtapes;
  final String titre;
  const ProgressionEtapes({super.key, required this.etape, required this.nbEtapes, required this.titre});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < nbEtapes; i++)
              Expanded(
                child: Container(
                  height: 5,
                  margin: EdgeInsets.only(right: i < nbEtapes - 1 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: i <= etape ? AppColors.vert : AppColors.bordure,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          titre,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.texteSecondaire),
        ),
      ],
    ),
  );
}

/// Boutons du bas : Précédent / Suivant (ou Valider).
class BarreEtapes extends StatelessWidget {
  final VoidCallback? precedent;
  final String libelle;
  final bool enCours;
  final VoidCallback onPressed;
  const BarreEtapes({
    super.key,
    required this.precedent,
    required this.libelle,
    required this.enCours,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          if (precedent != null) ...[
            SizedBox(
              width: 56,
              height: 56,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: enCours ? null : precedent,
                child: const Icon(Icons.arrow_back_rounded, semanticLabel: 'Étape précédente'),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.vert,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                onPressed: enCours ? null : onPressed,
                child: enCours
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(libelle),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
