// lib/core/services/lecture_texte.dart
//
// Reconnaissance du texte d'une photo, sur le téléphone (Google ML Kit) :
// rien n'est envoyé ailleurs, fonctionne sans réseau.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../lecture/lecture_photos.dart';

abstract class LecteurTexte {
  /// Lignes de texte de la photo, de haut en bas ; vide si rien n'est lu.
  Future<List<String>> lignes(String chemin);
}

class LecteurMlKit implements LecteurTexte {
  @override
  Future<List<String>> lignes(String chemin) async {
    if (kIsWeb) return const [];
    final reconnaissance = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final texte = await reconnaissance.processImage(InputImage.fromFilePath(chemin));
      return regrouperEnLignes([
        for (final bloc in texte.blocks)
          for (final l in bloc.lines)
            FragmentTexte(l.text, gauche: l.boundingBox.left, haut: l.boundingBox.top, bas: l.boundingBox.bottom),
      ]);
    } catch (_) {
      // Lecture impossible (photo, appareil) : le chauffeur saisit à la main
      return const [];
    } finally {
      reconnaissance.close();
    }
  }
}

/// Remplaçable dans les tests
LecteurTexte lecteurTexte = LecteurMlKit();
