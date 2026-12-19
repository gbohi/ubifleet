// lib/firebase_options.dart
//
// À REMPLACER : UbiFleet n'a pas encore son projet Firebase.
// Une fois le projet créé (console Firebase), générer ce fichier avec :
//   dart pub global activate flutterfire_cli
//   flutterfire configure
// En attendant, Firebase n'est pas initialisé et les notifications push
// sont désactivées ; le reste de l'application fonctionne normalement.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  /// false tant que `flutterfire configure` n'a pas été lancé
  static const estConfigure = false;

  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      "Firebase n'est pas encore configuré pour UbiFleet "
      '(lancer flutterfire configure).',
    );
  }
}
