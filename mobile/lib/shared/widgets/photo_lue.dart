// lib/shared/widgets/photo_lue.dart
//
// Photos dont le texte est lu sur le téléphone (ticket, tableau de bord) :
// vignette avec lecture en cours et résumé, indication « Lu sur la photo »,
// véhicule retrouvé à partir de la plaque lue.

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/lecture/lecture_photos.dart';
import '../../core/services/mobile_service.dart';
import '../models/mobile.dart';
import '../theme/app_theme.dart';
import 'formulaire.dart';

/// Véhicule du parc dont l'immatriculation est la plaque lue (à une confusion O/0, I/1… près).
Future<VehiculeCourt?> vehiculeDeLaPlaque(String plaque) async {
  final chiffres = RegExp(r'\d+').allMatches(plaque).map((m) => m[0]!).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (chiffres.isEmpty) return null;
  try {
    final candidats = await mobileService.vehicules(chiffres.first);
    for (final v in candidats) {
      if (memeImmatriculation(plaque, v.immatriculation)) return v;
    }
  } catch (_) {}
  return null;
}

/// Photo à lire : vignette, lecture en cours, résumé de ce qui a été lu.
class PhotoLue extends StatelessWidget {
  final String titre;
  final IconData icone;
  final String? chemin;
  final bool enCours;
  final String? resume;
  final ValueChanged<String?> onChanged;
  const PhotoLue({
    super.key,
    required this.titre,
    required this.icone,
    required this.chemin,
    required this.enCours,
    required this.resume,
    required this.onChanged,
  });

  Future<void> _prendre(BuildContext context) async {
    final p = await prendrePhoto(context);
    if (p != null) onChanged(p);
  }

  @override
  Widget build(BuildContext context) {
    final vignette = chemin == null
        ? Material(
            color: AppColors.vertClair,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _prendre(context),
              child: SizedBox(
                width: double.infinity,
                height: 150,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icone, color: AppColors.vert, size: 30),
                    const SizedBox(height: 6),
                    Text(
                      titre,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.vertTexte),
                    ),
                    const Text('Photographier', style: TextStyle(fontSize: 12, color: AppColors.texteSecondaire)),
                  ],
                ),
              ),
            ),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(chemin!), fit: BoxFit.cover),
                  if (enCours)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Lecture…',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Row(
                      children: [
                        _Rond(Icons.refresh_rounded, 'Reprendre', () => _prendre(context)),
                        const SizedBox(width: 6),
                        _Rond(Icons.delete_outline_rounded, 'Retirer', () => onChanged(null)),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      color: Colors.black54,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: Text(titre, style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        vignette,
        if (resume != null && !enCours)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(resume!, style: const TextStyle(fontSize: 12.5, color: AppColors.texteSecondaire, height: 1.3)),
          ),
      ],
    );
  }
}

class _Rond extends StatelessWidget {
  final IconData icone;
  final String info;
  final VoidCallback onTap;
  const _Rond(this.icone, this.info, this.onTap);

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black54,
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Tooltip(
        message: info,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icone, color: Colors.white, size: 18),
        ),
      ),
    ),
  );
}

/// Sous un champ rempli par la lecture d'une photo
class LuSurLaPhoto extends StatelessWidget {
  const LuSurLaPhoto({super.key});

  @override
  Widget build(BuildContext context) =>
      const Aide('Lu sur la photo : vérifiez.', icone: Icons.auto_awesome_rounded, couleur: AppColors.vertTexte);
}
