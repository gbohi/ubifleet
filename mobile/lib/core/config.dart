// lib/core/config.dart
//
// Adresse du serveur UbiFleet. Par défaut : le serveur de production.
// Pour un autre serveur, sans modifier le code :
//   flutter run --dart-define=SERVEUR_URL=http://192.168.1.20:8000

class AppConfig {
  /// URL du serveur (sans slash final)
  static const serverUrl = String.fromEnvironment(
    'SERVEUR_URL',
    defaultValue: 'http://13.49.85.244',
  );

  /// Base des appels à l'API Django REST
  static const apiBaseUrl = '$serverUrl/api/v1';

  /// Connexion et renouvellement du jeton JWT
  static const loginUrl = '$apiBaseUrl/auth/login/';
  static const refreshUrl = '$apiBaseUrl/auth/token/refresh/';
}
