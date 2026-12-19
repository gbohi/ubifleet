// lib/shared/providers/auth_provider.dart

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/hors_ligne.dart';
import '../../core/services/notification_service.dart';
import '../models/utilisateur.dart';

/// Résultat de la restauration de session au démarrage.
enum EtatSession { connecte, deconnecte, horsLigne }

class AuthProvider extends ChangeNotifier {
  AuthUser? _user;
  bool _loading = false;
  String? _error;

  AuthUser? get user => _user;
  bool get loading => _loading;
  String? get error => _error;
  bool get isLoggedIn => _user != null;

  /// Tests : session ouverte sans serveur
  @visibleForTesting
  set utilisateurPourTest(AuthUser? u) {
    _user = u;
    notifyListeners();
  }

  AuthProvider() {
    // Refresh token refusé par le serveur → retour à l'écran de connexion
    apiClient.onSessionExpiree = () {
      notificationService.oublierTokenLocal();
      if (_user != null) {
        _user = null;
        notifyListeners();
      }
    };
  }

  /// Au démarrage : si un jeton est stocké, recharge le profil.
  /// Hors ligne, les jetons sont conservés et l'écran propose de réessayer.
  Future<EtatSession> restoreSession() async {
    if (!await authService.isLoggedIn()) return EtatSession.deconnecte;
    try {
      _user = await authService.me();
      notifyListeners();
      return EtatSession.connecte;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        await authService.logout();
        return EtatSession.deconnecte;
      }
      return _sansReseau();
    } catch (_) {
      return _sansReseau();
    }
  }

  /// Serveur injoignable : avec le mode hors ligne, on ouvre l'application
  /// sur le profil gardé ; sinon l'écran propose de réessayer.
  Future<EtatSession> _sansReseau() async {
    horsLigne.signalerReseau(disponible: false);
    if (!horsLigne.autorise) return EtatSession.horsLigne;
    final garde = await authService.profilGarde();
    if (garde == null) return EtatSession.horsLigne;
    _user = garde;
    notifyListeners();
    return EtatSession.connecte;
  }

  Future<bool> login(String identifiant, String motDePasse) async {
    // Appui répété (bouton + touche « Entrée ») : une seule connexion
    if (_loading) return false;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _user = await authService.login(identifiant, motDePasse);
      // Sans attendre : l'envoi du jeton de notification ne bloque pas l'écran
      notificationService.registerTokenAfterLogin();
      return true;
    } catch (e) {
      _error = messageErreurConnexion(e);
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  bool _deconnexionEnCours = false;

  Future<void> logout() async {
    if (_deconnexionEnCours) return;
    _deconnexionEnCours = true;
    _loading = true;
    notifyListeners();
    try {
      // Jeton de notification supprimé AVANT la déconnexion (JWT encore valide)
      await notificationService.deleteToken();
      await authService.logout();
    } finally {
      _deconnexionEnCours = false;
      _loading = false;
      _error = null;
      _user = null;
      notifyListeners();
    }
  }
}

/// Message affiché sous le formulaire de connexion.
String messageErreurConnexion(Object e) {
  if (e is DioException) {
    final code = e.response?.statusCode;
    if (code == 401) return 'Identifiant ou mot de passe incorrect.';
    if (code == 429) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
  }
  return messageErreurApi(e) ?? 'Une erreur est survenue.';
}
