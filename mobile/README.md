# UbiFleet mobile

Application Flutter des chauffeurs : relevés km, prises de carburant, sinistres, signalements et contrôle véhicule.

Écrans :

- **Accueil** : véhicule du jour, activité du mois, contrôle véhicule mis en avant, raccourcis de saisie.
- **Relevés km**, **Carburant**, **Sinistres**, **Entretien** (problèmes signalés) : liste de mes saisies et formulaire.
- **Contrôle véhicule** : points du référentiel par catégorie, gravité des anomalies, photos des 4 côtés.

L'application appelle l'API `/api/v1/mobile/` : le serveur ne renvoie que les saisies de l'utilisateur connecté, impose son nom de chauffeur et le prix du litre en vigueur. Le véhicule se choisit par son immatriculation, avec recherche à la frappe.

Connexion : e-mail ou matricule. Un compte est relié à sa fiche chauffeur quand on saisit le matricule du chauffeur sur le compte (Administration › Utilisateurs).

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

- **HTTPS** : le HTTP en clair est autorisé temporairement pour 10.30.2.118 (`android/app/src/main/res/xml/network_security_config.xml` et `NSAllowsLocalNetworking` dans `ios/Runner/Info.plist`). À retirer dès que le serveur est en HTTPS.
- **Jeton de notification** : l'appli envoie le jeton à `/appareils/`, qui n'existe pas encore côté backend (l'échec est ignoré).
- **Hors ligne** : une saisie faite sans réseau n'est pas encore mise en attente ; l'application affiche l'erreur et le chauffeur doit renvoyer.
