// lib/core/services/stockage_local.dart
//
// Petit stockage sur le téléphone pour le mode hors ligne : documents JSON
// (copies des données du serveur, saisies en attente) et copies des photos
// jointes aux saisies en attente (le cache d'image_picker peut être vidé
// par le système avant le retour du réseau).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

abstract class StockageLocal {
  Future<dynamic> lire(String nom);
  Future<void> ecrire(String nom, Object? valeur);
  Future<void> supprimer(String nom);

  /// Supprime tous les documents dont le nom commence par [prefixe].
  Future<void> supprimerPrefixe(String prefixe);

  /// Copie un fichier joint dans le dossier [dossier] ; renvoie son nouveau chemin.
  Future<String> garderFichier(String chemin, String dossier);
  Future<void> supprimerDossier(String dossier);
}

/// Stockage réel : un fichier JSON par document dans le dossier de l'application.
class StockageFichiers implements StockageLocal {
  Directory? _racine;

  Future<Directory> _dossier() async {
    if (_racine != null) return _racine!;
    final base = await getApplicationDocumentsDirectory();
    _racine = await Directory('${base.path}/hors_ligne').create(recursive: true);
    return _racine!;
  }

  Future<File> _fichier(String nom) async => File('${(await _dossier()).path}/$nom.json');

  @override
  Future<dynamic> lire(String nom) async {
    try {
      final f = await _fichier(nom);
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString());
    } catch (e) {
      debugPrint('⚠️ Lecture locale impossible ($nom) : $e');
      return null;
    }
  }

  @override
  Future<void> ecrire(String nom, Object? valeur) async {
    final f = await _fichier(nom);
    // Écriture puis renommage : jamais de document à moitié écrit
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(valeur), flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> supprimer(String nom) async {
    final f = await _fichier(nom);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> supprimerPrefixe(String prefixe) async {
    final d = await _dossier();
    await for (final e in d.list()) {
      final nom = e.uri.pathSegments.last;
      if (e is File && nom.startsWith(prefixe) && nom.endsWith('.json')) await e.delete();
    }
  }

  @override
  Future<String> garderFichier(String chemin, String dossier) async {
    final d = await Directory('${(await _dossier()).path}/fichiers/$dossier').create(recursive: true);
    final nom = chemin.split(RegExp(r'[/\\]')).last;
    final copie = await File(chemin).copy('${d.path}/$nom');
    return copie.path;
  }

  @override
  Future<void> supprimerDossier(String dossier) async {
    final d = Directory('${(await _dossier()).path}/fichiers/$dossier');
    if (await d.exists()) await d.delete(recursive: true);
  }
}

/// Tests : tout en mémoire, fichiers laissés où ils sont.
class StockageMemoire implements StockageLocal {
  final documents = <String, String>{};

  @override
  Future<dynamic> lire(String nom) async => documents.containsKey(nom) ? jsonDecode(documents[nom]!) : null;
  @override
  Future<void> ecrire(String nom, Object? valeur) async => documents[nom] = jsonEncode(valeur);
  @override
  Future<void> supprimer(String nom) async => documents.remove(nom);
  @override
  Future<void> supprimerPrefixe(String prefixe) async => documents.removeWhere((k, _) => k.startsWith(prefixe));
  @override
  Future<String> garderFichier(String chemin, String dossier) async => chemin;
  @override
  Future<void> supprimerDossier(String dossier) async {}
}

/// Remplaçable dans les tests
StockageLocal stockageLocal = StockageFichiers();
