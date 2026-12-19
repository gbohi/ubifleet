// lib/core/services/notification_service.dart
//
// Repris du socle UbiFood (Firebase Cloud Messaging) :
//   1. Initialiser Firebase Messaging et demander les permissions
//   2. Envoyer le jeton FCM au serveur après connexion
//   3. Afficher les notifications reçues quand l'application est ouverte
//
// Tant que Firebase n'est pas configuré pour UbiFleet (voir
// firebase_options.dart), le service reste inactif : chaque méthode
// publique ne fait rien.
//
// getToken/deleteToken sont dépréciés au profit de register() (inscription
// par identifiant Firebase, à activer dans l'application) : on garde
// l'API par jeton, toujours fonctionnelle, jusqu'à cette migration.
// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../firebase_options.dart';
import '../api/api_client.dart';

/// Messages reçus application en arrière-plan ou fermée : affichés par le
/// système (bloc « notification » du message). Fonction top-level obligatoire.
@pragma('vm:entry-point')
Future<void> _gestionnaireArrierePlan(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('🔔 [FCM arrière-plan] ${message.data['type']}');
}

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  /// true une fois Firebase initialisé ; sinon tout est ignoré
  bool _actif = false;
  bool get actif => _actif;

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static const canalAndroid = AndroidNotificationChannel(
    'ubifleet_alertes',
    'Alertes UbiFleet',
    description: 'Échéances, validations et messages du parc',
    importance: Importance.high,
  );

  /// Appelé quand l'utilisateur touche une notification
  void Function(Map<String, dynamic> donnees)? onMessageTap;

  /// À appeler après Firebase.initializeApp (voir main.dart).
  Future<void> init() async {
    FirebaseMessaging.onBackgroundMessage(_gestionnaireArrierePlan);
    await _fcm.requestPermission(alert: true, badge: true, sound: true);

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false, // déjà demandé via FCM
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (details) =>
          onMessageTap?.call(_lirePayload(details.payload)),
    );
    if (Platform.isAndroid) {
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(canalAndroid);
    }

    // Application ouverte : notification locale
    FirebaseMessaging.onMessage.listen(_afficher);
    // Application en arrière-plan : la notification touchée l'ouvre
    FirebaseMessaging.onMessageOpenedApp
        .listen((m) => onMessageTap?.call(m.data));
    // Application fermée, lancée par une notification
    final initial = await _fcm.getInitialMessage();
    if (initial != null) {
      Future.delayed(
          const Duration(seconds: 1), () => onMessageTap?.call(initial.data));
    }

    _fcm.onTokenRefresh.listen(_envoyerJeton);
    _actif = true;
    debugPrint('✅ Notifications initialisées');
  }

  Future<void> _afficher(RemoteMessage message) async {
    final titre = message.notification?.title ?? message.data['titre'];
    final texte = message.notification?.body ?? message.data['message'];
    if (titre == null && texte == null) return;
    await _local.show(
      id: message.hashCode & 0x7fffffff,
      title: titre?.toString(),
      body: texte?.toString(),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          canalAndroid.id,
          canalAndroid.name,
          channelDescription: canalAndroid.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
            presentAlert: true, presentBadge: true, presentSound: true),
      ),
      payload: jsonEncode(message.data),
    );
  }

  static Map<String, dynamic> _lirePayload(String? payload) {
    if (payload == null || payload.isEmpty) return {};
    try {
      final d = jsonDecode(payload);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return {};
  }

  /// Envoie le jeton FCM au serveur (après connexion ou restauration).
  Future<void> registerTokenAfterLogin() async {
    if (!_actif) return;
    try {
      if (Platform.isIOS && await _fcm.getAPNSToken() == null) return;
      final jeton = await _fcm.getToken();
      if (jeton != null) await _envoyerJeton(jeton);
    } catch (e) {
      debugPrint('⚠️ Jeton FCM indisponible : $e');
    }
  }

  Future<void> _envoyerJeton(String jeton) async {
    try {
      // Personne n'est connecté : l'appel finirait en 401
      if (!await apiClient.hasToken()) return;
      await apiClient.post('/appareils/', data: {
        'token': jeton,
        'platform': Platform.isAndroid ? 'android' : 'ios',
      });
    } catch (e) {
      // Route pas encore disponible côté serveur, ou hors ligne
      debugPrint('⚠️ Jeton FCM non envoyé : $e');
    }
  }

  /// Déconnexion : le serveur oublie l'appareil, puis le jeton local.
  Future<void> deleteToken() async {
    if (!_actif) return;
    try {
      final jeton = await _fcm.getToken().timeout(const Duration(seconds: 5));
      if (jeton != null) {
        await apiClient.delete('/appareils/supprimer/',
            params: {'token': jeton}).timeout(const Duration(seconds: 5));
      }
    } catch (e) {
      debugPrint('⚠️ Jeton FCM non supprimé côté serveur : $e');
    } finally {
      await oublierTokenLocal();
    }
  }

  /// Session expirée ou déconnexion : l'appareil ne reçoit plus rien.
  Future<void> oublierTokenLocal() async {
    if (!_actif) return;
    try {
      await _fcm.deleteToken().timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('⚠️ Suppression du jeton local impossible : $e');
    }
  }
}

final notificationService = NotificationService();
