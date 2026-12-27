# UbiFleet mobile

Application Flutter des chauffeurs : relevés km, prises de carburant, sinistres, signalements et contrôle véhicule.

Écrans :

- **Accueil** : véhicule du jour, activité du mois, contrôle véhicule mis en avant, raccourcis de saisie.
- **Relevés km**, **Carburant**, **Sinistres**, **Entretien** (problèmes signalés) : liste de mes saisies et formulaire.
- **Contrôle véhicule** : points du référentiel par catégorie, gravité des anomalies, photos des 4 côtés.

L'application appelle l'API `/api/v1/mobile/` : le serveur ne renvoie que les saisies de l'utilisateur connecté, impose son nom de chauffeur et le prix du litre en vigueur. Le véhicule se choisit par son immatriculation, avec recherche à la frappe.

Connexion : e-mail ou matricule.

### Accès des chauffeurs

L'accès se donne depuis le web, sur la fiche du chauffeur (case « Donner accès à l'application mobile » ou bloc « Application mobile » de la fiche), ou pour tous d'un coup avec « Créer les accès manquants » dans la liste des chauffeurs.

- Identifiant : le matricule. Le compte reçoit le rôle Chauffeur et l'agence de la fiche.
- Un mot de passe provisoire s'affiche une seule fois, avec une fiche imprimable à remettre au chauffeur.
- À la première connexion, l'application demande de choisir son propre mot de passe. Le serveur refuse tout le reste tant que ce n'est pas fait (403, code `mot_de_passe_provisoire`).
- La fiche reste la référence : un changement de nom, de téléphone ou d'agence est recopié sur le compte. Un chauffeur suspendu ou parti perd son accès ; il le retrouve quand il revient en poste.
- Un compte créé à la main dans Administration › Utilisateurs avec le matricule du chauffeur reste relié automatiquement à sa fiche.

## Prérequis

- Flutter 3.50 ou plus récent (Dart 3.14)
- Android Studio (SDK Android) et/ou Xcode pour iOS

## Lancer l'application

```bash
cd mobile
flutter pub get
flutter run --dart-define=SERVEUR_URL=http://13.49.85.244
```

`SERVEUR_URL` vaut `http://13.49.85.244` par défaut. L'API est appelée sur `$SERVEUR_URL/api/v1`.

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

- **HTTPS** : le HTTP en clair est autorisé temporairement : pour 13.49.85.244 seulement sur Android (`android/app/src/main/res/xml/network_security_config.xml`), partout sur iOS (`NSAllowsArbitraryLoads` dans `ios/Runner/Info.plist`, iOS n'acceptant pas d'exception sur une adresse IP). À retirer dès que le serveur est en HTTPS. Côté serveur, `ALLOWED_HOSTS` doit contenir 13.49.85.244.
- **Jeton de notification** : l'appli envoie le jeton à `/appareils/`, qui n'existe pas encore côté backend (l'échec est ignoré).

## Accueil

- Carte du véhicule : immatriculation et compteur en titre (sans véhicule
  attribué : l'agence), état de la synchronisation (Synchronisé, en attente
  d'envoi, Hors ligne, refusée : un appui ouvre « Mes envois »).
- Compteurs du mois : un appui ouvre l'onglet. Pastille orange quand une
  action est attendue : aucun relevé depuis 7 jours, problème dont le statut
  a changé.
- Contrôle : « Pas encore fait aujourd'hui » ou « Fait aujourd'hui à … ».
- Mon historique : les 4 dernières saisies, tous types (`GET /api/mobile/historique/`
  pour « Voir tout », 50 au plus) ; les saisies pas encore envoyées en tête.
- Cloche : réponses du gestionnaire (statut d'une prise, d'un problème ou
  d'un sinistre changé depuis la dernière visite). Le téléphone garde le
  statut déjà vu de chaque saisie suivie (`suivies` de l'accueil) ; au
  premier lancement rien n'est signalé. En attendant les notifications
  Firebase, la cloche se met à jour à chaque chargement de l'accueil.

## Mode hors ligne

Activé ou non sur le web : **Paramètres › Règles & seuils › Application mobile**
(`mobile_hors_ligne`, délai d'envoi `mobile_hors_ligne_jours`, 3 jours par défaut).
Le réglage arrive avec `/mobile/accueil/` (`config`) et reste sur le téléphone.

- Activé : l'application s'ouvre sans réseau (profil, accueil, listes paramétrables,
  véhicules, prix du jour et dernières saisies gardés à la dernière connexion).
  Une saisie faite sans réseau est gardée sur le téléphone (photos copiées) et part
  d'elle-même au retour du réseau (toutes les 45 s, au retour dans l'application,
  ou « Tout envoyer maintenant »).
- Chaque saisie porte une clé unique (`X-Cle-Envoi`) : renvoyée, elle n'est créée
  qu'une fois. `X-Saisie-Le` : dans le délai d'envoi, la fenêtre de saisie est
  appréciée à la date de la saisie sur le téléphone.
- Une saisie refusée par le serveur reste sur le téléphone avec le motif
  (écran « Saisies en attente » : renvoyer ou supprimer).
- La file appartient au compte qui l'a remplie ; elle survit à la déconnexion.
- Désactivé : le réseau est nécessaire ; les saisies déjà en attente partent quand même.


## Lecture des photos (carburant)

L'écran « Nouvelle prise de carburant » se fait en 4 étapes : **photos**
(facultatives) puis véhicule, **la prise** (type, compteur, litres, paiement),
**station et ticket** (station, n° du ticket, commentaire, tout facultatif),
**récapitulatif** (points « À vérifier » en tête).
Le chauffeur photographie le **ticket** et le **tableau de bord**. Le texte est reconnu **sur le téléphone**
(Google ML Kit, `google_mlkit_text_recognition`) : rien n'est envoyé ailleurs,
et cela fonctionne sans réseau.

- Champs remplis : date et heure, litres, mode de paiement, n° du ticket,
  station (rapprochée de la liste du parc), compteur (nombre après « ODO »).
- Véhicule : la plaque lue sur la photo du tableau de bord (à défaut,
  l'immatriculation imprimée sur le ticket) choisit le véhicule du parc
  correspondant. Plaque hors du parc : le véhicule saisi est gardé et
  l'écart est signalé. Station lue mais absente de la liste : signalée.
- Relevé km : la photo du tableau de bord remplit de même le compteur et
  le véhicule.
  Ils restent modifiables ; le chauffeur valide toujours lui-même.
- Avant l'envoi, un encadré « À vérifier » signale, sans bloquer : un produit
  différent du carburant du véhicule, une autre immatriculation, un compteur
  en recul ou un prix du ticket différent de celui du parc.
- Les deux photos et ce qui a été lu sont envoyés avec la prise. Le serveur
  compare la lecture à la saisie (litres ou compteur corrigés, ticket déjà
  utilisé, date…) et prévient le gestionnaire par une alerte.
- Règles de lecture : `lib/core/lecture/lecture_photos.dart`, testées dans
  `test/lecture_photos_test.dart`. Le ticket se lit par mots repères (DATE,
  QTE, PRIX UNITAIRE, TOTAL…). Un ticket d'une nouvelle marque : ajouter son
  texte reconnu dans les tests et ajuster les règles.

Mise en place :
- **Android** : rien à faire (minSdk 21).
- **iOS** (sur un Mac, avec Xcode) : cible iOS 15 au minimum ; dans
  *Runner › Build Settings › Other Linker Flags*, ajouter `-ObjC` et
  `-all_load` ; ajouter `LatinOCRResources.bundle` (version 9.0.3 de
  `d-date/google-mlkit-swiftpm`) à *Copy Bundle Resources*. Voir la page du
  paquet `google_mlkit_text_recognition`.

## Icône et écran de lancement

L'icône (Android, iPhone) et les images de l'écran de lancement natif sont
générées à partir du logo (`outils/icones/logo_ubi.svg`, même dessin que
`lib/core/widgets/logo_ubi.dart`) :

```bash
cd outils/icones && node generer.js
```

L'écran de lancement natif (fond marine, tuile de 84 points au centre) et
l'écran de démarrage Flutter (`SplashScreen`, widget `TuileUbi`) placent la
tuile au même endroit : modifier l'un oblige à modifier l'autre.
