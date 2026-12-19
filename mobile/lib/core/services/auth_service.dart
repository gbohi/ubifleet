// lib/core/services/auth_service.dart

import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../config.dart';
import '../../shared/models/utilisateur.dart';

class AuthService {
  /// Connexion : enregistre les jetons puis renvoie le profil.
  ///
  /// Le serveur identifie aujourd'hui l'utilisateur par son e-mail ;
  /// la connexion par matricule sera ajoutée côté serveur (même champ).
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
    if (user is Map<String, dynamic>) return AuthUser.fromJson(user);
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
    return AuthUser.fromJson(res.data as Map<String, dynamic>);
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
  }
}

final authService = AuthService();
