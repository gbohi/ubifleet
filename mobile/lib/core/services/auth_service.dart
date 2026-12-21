// lib/core/services/auth_service.dart

import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../config.dart';
import 'mobile_service.dart' show prefixeCache;
import 'stockage_local.dart';
import '../../shared/models/utilisateur.dart';

class AuthService {
  /// Connexion : enregistre les jetons puis renvoie le profil.
  ///
  /// L'identifiant est l'e-mail ou le matricule (même champ côté serveur).
  Future<AuthUser> login(String identifiant, String motDePasse) async {
    final res = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    )).post(AppConfig.loginUrl, data: {
      'email': identifiant,
      'password': motDePasse,
    });
    await apiClient.saveTokens(
      res.data['access'] as String,
      res.data['refresh'] as String,
    );
    final user = res.data['user'];
    if (user is Map<String, dynamic>) {
      await _garderProfil(user);
      return AuthUser.fromJson(user);
    }
    try {
      return await me();
    } catch (_) {
      // Profil illisible : pas de demi-connexion au prochain lancement
      await apiClient.clearTokens();
      rethrow;
    }
  }

  Future<AuthUser> me() async {
    final res = await apiClient.get('/auth/me/');
    final data = res.data as Map<String, dynamic>;
    await _garderProfil(data);
    return AuthUser.fromJson(data);
  }

  /// Remplace le mot de passe provisoire (l'ancien n'est pas redemandé
  /// juste après la connexion) puis recharge le profil (null si le
  /// rechargement échoue : le mot de passe est changé quand même).
  Future<AuthUser?> choisirMotDePasse(String nouveau) async {
    await apiClient.put('/auth/me/password/',
        data: {'old_password': '', 'new_password': nouveau});
    try {
      return await me();
    } catch (_) {
      return null;
    }
  }

  /// Profil gardé pour ouvrir l'application sans réseau (mode hors ligne)
  static const _profil = '${prefixeCache}profil';

  Future<void> _garderProfil(Map<String, dynamic> data) async {
    try {
      await stockageLocal.ecrire(_profil, data);
    } catch (_) {}
  }

  Future<AuthUser?> profilGarde() async {
    final data = await stockageLocal.lire(_profil);
    return data is Map ? AuthUser.fromJson(Map<String, dynamic>.from(data)) : null;
  }

  Future<bool> isLoggedIn() => apiClient.hasToken();

  /// Révoque le refresh token côté serveur puis efface les jetons locaux.
  Future<void> logout() async {
    try {
      final refresh = await apiClient.getRefreshToken();
      if (refresh != null) {
        // Hors ligne : on n'attend pas plus de 5 s pour déconnecter
        await apiClient.post('/auth/logout/',
            data: {'refresh': refresh}).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Hors ligne ou session déjà expirée : la déconnexion locale suffit.
    }
    await apiClient.logout();
    // Données de l'agence gardées sur le téléphone ; les saisies en attente
    // restent (rattachées au compte, envoyées à sa prochaine connexion).
    try {
      await stockageLocal.supprimerPrefixe(prefixeCache);
    } catch (_) {}
  }
}

final authService = AuthService();
