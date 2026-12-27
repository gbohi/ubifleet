// Faux service mobile : données fixes, envois enregistrés pour vérification.

import 'package:dio/dio.dart';
import 'package:ubifleet/core/services/mobile_service.dart';
import 'package:ubifleet/shared/models/mobile.dart';

const vehiculeTest = VehiculeCourt(
  id: 'v1',
  immatriculation: '4521 JK 01',
  kilometrage: 128450,
  typeCarburant: 'diesel',
);

/// Véhicule dont la plaque figure sur la photo du tableau de bord d'exemple
const vehiculePhoto = VehiculeCourt(
  id: 'v2',
  immatriculation: 'AB 211 JL',
  kilometrage: 158000,
  typeCarburant: 'diesel',
);

class Envoi {
  final Saisie saisie;
  final Map<String, dynamic> champs;
  final Map<String, String> fichiersUniques;
  final List<String> fichiers;
  final String? cle;
  final DateTime? saisieLe;
  Envoi(this.saisie, this.champs, this.fichiersUniques, this.fichiers, {this.cle, this.saisieLe});
}

/// Erreur d'un appel sans réseau
DioException coupure() => DioException(
  requestOptions: RequestOptions(path: '/'),
  type: DioExceptionType.connectionError,
);

/// Refus du serveur (400) avec un message
DioException refus(String message) {
  final options = RequestOptions(path: '/');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: options, statusCode: 400, data: {'detail': message}),
  );
}

class FauxService extends MobileService {
  final envois = <Envoi>[];
  TourneeEnCours? tourneeEnCours;

  /// Réponse des prochains envois : null = accepté, sinon l'erreur levée
  Object? Function(Envoi envoi)? reponse;

  /// Accueil : dernières saisies, saisies suivies (cloche), dernier contrôle et relevé
  List<Map<String, dynamic>> historiqueAccueil = const [];
  List<Map<String, dynamic>> suivies = const [];
  Map<String, dynamic>? dernierControle;
  DateTime? dernierReleve;

  @override
  Future<Accueil> accueil() async => Accueil(
    chauffeur: const ChauffeurProfil('CH-1', 'Koffi YAO'),
    vehicule: vehiculeTest,
    relevesMois: 12,
    prisesMois: 4,
    dernierControle: dernierControle,
    dernierReleve: dernierReleve,
    historique: historiqueAccueil,
    suivies: suivies,
  );

  @override
  Future<List<Map<String, dynamic>>> historique({int limite = 50}) async => historiqueAccueil;

  @override
  Future<Referentiels> referentiels() async => const Referentiels(
    typesReleve: [Choix('releve', 'Relevé simple'), Choix('tournee', 'Tournée')],
    typesPrise: [Choix('tournee', 'Tournée'), Choix('course', 'Course')],
    stations: [Station('s1', 'Total Riviera 2', 'Abidjan'), Station('s2', 'TotalEnergies Yop Banco Nord', 'Yopougon')],
    tournees: [Tournee(5, '05A', 'Yopougon nord', 'YOP')],
    typesSinistre: [Choix('accident', 'Accident'), Choix('vol', 'Vol')],
    zonesProbleme: [Choix('freins', 'Freins'), Choix('moteur', 'Moteur')],
    etatsRoulage: [Choix('ok', 'Peut rouler')],
    typesControle: [Choix('depart', 'Contrôle départ'), Choix('retour', 'Contrôle retour')],
    elementsControle: [
      ElementControle(1, 'Phares avant', 'eclairage', 'Éclairage', true),
      ElementControle(2, 'Feux stop', 'eclairage', 'Éclairage', false),
      ElementControle(3, 'Pression et usure', 'pneumatiques', 'Pneumatiques', true),
    ],
  );

  @override
  Future<List<VehiculeCourt>> vehicules(String recherche) async =>
      [vehiculeTest, vehiculePhoto].where((v) => v.immatriculation.contains(recherche)).toList();

  @override
  Future<ContexteVehicule> contexte(String vehiculeId) async => ContexteVehicule(
    vehicule: vehiculeId == vehiculePhoto.id ? vehiculePhoto : vehiculeTest,
    prixLitre: 700,
    tourneeEnCours: tourneeEnCours,
  );

  /// Signalements rendus par la liste Entretien
  List<Map<String, dynamic>> signalements = const [];

  /// Sinistres rendus par la liste Sinistres
  List<Map<String, dynamic>> sinistres = const [];

  /// Le relevé de la liste a été saisi hors délai
  bool releveHorsDelai = false;

  /// Relevés rendus par la liste Km
  List<Map<String, dynamic>> get releves => [
    {
      'id': 'r1',
      'vehicule_immat': '4521 JK 01',
      'kilometrage': 128450,
      'date_releve': '2026-12-19',
      'heure_releve': '07:38:00',
      'type_display': 'Relevé simple',
      if (releveHorsDelai) ...{'saisie_hors_delai': true, 'hors_delai_par_nom': 'Awa Koné'},
    },
  ];

  /// Prises rendues par la liste Carburant
  List<Map<String, dynamic>> prises = const [];

  @override
  Future<Map<String, dynamic>> detail(Saisie saisie, String id) async =>
      [...signalements, ...sinistres, ...prises, ...releves].firstWhere((e) => e['id'] == id, orElse: () => {'id': id});

  @override
  Future<Page> liste(Saisie saisie, {int page = 1}) async => saisie == Saisie.signalements
      ? Page(signalements, false, signalements.length)
      : saisie == Saisie.sinistres
      ? Page(sinistres, false, sinistres.length)
      : saisie == Saisie.prises
      ? Page(prises, false, prises.length)
      : Page(saisie == Saisie.releves ? releves : const [], false, saisie == Saisie.releves ? 1 : 0);

  @override
  Future<Map<String, dynamic>> envoyer(
    Saisie saisie,
    Map<String, dynamic> champs, {
    Map<String, String> fichiersUniques = const {},
    List<String> fichiers = const [],
    String? cle,
    DateTime? saisieLe,
  }) async {
    final envoi = Envoi(saisie, champs, fichiersUniques, fichiers, cle: cle, saisieLe: saisieLe);
    final erreur = reponse?.call(envoi);
    if (erreur != null) throw erreur;
    envois.add(envoi);
    return {'id': 'nouveau'};
  }

  @override
  Future<void> garderVehicules() async {}
}
