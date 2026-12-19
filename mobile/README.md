# UbiFleet mobile

Application Flutter des chauffeurs : relevés km, prises de carburant, sinistres, signalements et contrôle véhicule.

Ce dossier contient pour l'instant le **socle** (repris d'UbiFood) : client API avec JWT et rafraîchissement automatique, connexion et restauration de session, écran hors ligne, service de notifications, thème, logo, accueil et navigation à 5 onglets. Les écrans de saisie affichent « Bientôt disponible ».

## Prérequis

- Flutter 3.50 ou plus récent (Dart 3.14)
- Android Studio (SDK Android) et/ou Xcode pour iOS

## Lancer l'application

```bash
cd mobile
flutter pub get
flutter run --dart-define=SERVEUR_URL=http://10.30.2.118
```

`SERVEUR_URL` vaut `http://10.30.2.118` par défaut. L'API est appelée sur `$SERVEUR_URL/api/v1`.

## Tests

```bash
flutter analyze
flutter test
```

## Notifications (Firebase)

Les notifications sont désactivées tant que Firebase n'est pas configuré : `lib/firebase_options.dart` est un fichier provisoire. Pour les activer, créer un projet Firebase **propre à UbiFleet** (ne pas réutiliser celui d'UbiFood), puis :

```bash
flutterfire configure
```

Cela génère `lib/firebase_options.dart`, `android/app/google-services.json` et `ios/Runner/GoogleService-Info.plist`.

## Signature Android (release)

Créer `android/key.properties` (jamais commité) :

```
storePassword=...
keyPassword=...
keyAlias=...
storeFile=/chemin/vers/ubifleet.jks
```

Sans ce fichier, la version release est signée avec la clé de debug.

## À faire avant la mise en production

- **Connexion par matricule** : l'application envoie le matricule, mais le backend n'accepte aujourd'hui que l'e-mail. Il faut ajouter la connexion par matricule côté serveur.
- **HTTPS** : le HTTP en clair est autorisé temporairement pour 10.30.2.118 (`android/app/src/main/res/xml/network_security_config.xml` et `NSAllowsLocalNetworking` dans `ios/Runner/Info.plist`). À retirer dès que le serveur est en HTTPS.
- **Jeton de notification** : l'appli envoie le jeton à `/appareils/`, qui n'existe pas encore côté backend (l'échec est ignoré).
