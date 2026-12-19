// lib/core/services/hors_ligne.dart
//
// Mode hors ligne, activé ou non depuis le web (Paramètres › Application
// mobile). Le réglage arrive avec l'accueil (/mobile/accueil/ → config) et
// reste sur le téléphone pour pouvoir démarrer sans réseau.

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'stockage_local.dart';

/// Pas de réponse exploitable du serveur : réseau coupé, serveur arrêté
/// ou passerelle en erreur. Une saisie refusée (400, 403…) n'en fait pas partie.
bool sansReseau(Object e) {
  if (e is! DioException) return false;
  if (e.type == DioExceptionType.cancel) return false;
  final code = e.response?.statusCode;
  return code == null || code == 502 || code == 503 || code == 504;
}

class HorsLigne extends ChangeNotifier {
  static const _nom = 'config_mobile';

  bool _autorise = false;
  int _jours = 3;
  bool _deconnecte = false;

  /// Le web autorise les saisies sans réseau
  bool get autorise => _autorise;

  /// Délai d'envoi accordé par le serveur (en jours)
  int get jours => _jours;

  /// Dernier échange avec le serveur sans réponse
  bool get deconnecte => _deconnecte;

  Future<void> charger() async {
    final c = await stockageLocal.lire(_nom);
    if (c is Map) _appliquer(c);
  }

  /// Réglage reçu du serveur (accueil)
  Future<void> configurer(Map config) async {
    final avant = (_autorise, _jours);
    _appliquer(config);
    if (avant != (_autorise, _jours)) notifyListeners();
    await stockageLocal.ecrire(_nom, {'hors_ligne': _autorise, 'hors_ligne_jours': _jours});
  }

  void _appliquer(Map c) {
    _autorise = c['hors_ligne'] == true;
    final j = c['hors_ligne_jours'];
    _jours = j is int && j > 0 ? j : 3;
  }

  void signalerReseau({required bool disponible}) {
    if (_deconnecte == !disponible) return;
    _deconnecte = !disponible;
    notifyListeners();
  }

  @visibleForTesting
  void definirPourTest({bool autorise = false, bool deconnecte = false, int jours = 3}) {
    _autorise = autorise;
    _deconnecte = deconnecte;
    _jours = jours;
    notifyListeners();
  }
}

final horsLigne = HorsLigne();
