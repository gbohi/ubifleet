// Faux service mobile : données fixes, envois enregistrés pour vérification.

import 'package:ubifleet/core/services/mobile_service.dart';
import 'package:ubifleet/shared/models/mobile.dart';

const vehiculeTest = VehiculeCourt(id: 'v1', immatriculation: '4521 JK 01', kilometrage: 128450);

class Envoi {
  final Saisie saisie;
  final Map<String, dynamic> champs;
  final Map<String, String> fichiersUniques;
  final List<String> fichiers;
  Envoi(this.saisie, this.champs, this.fichiersUniques, this.fichiers);
}

class FauxService extends MobileService {
  final envois = <Envoi>[];
  TourneeEnCours? tourneeEnCours;

  @override
  Future<Accueil> accueil() async => const Accueil(
        chauffeur: ChauffeurProfil('CH-1', 'Koffi YAO'),
        vehicule: vehiculeTest,
        relevesMois: 12,
        prisesMois: 4,
      );

  @override
  Future<Referentiels> referentiels() async => const Referentiels(
        typesReleve: [Choix('releve', 'Relevé simple'), Choix('tournee', 'Tournée')],
        typesPrise: [Choix('tournee', 'Tournée'), Choix('course', 'Course')],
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
      [vehiculeTest].where((v) => v.immatriculation.contains(recherche)).toList();

  @override
  Future<ContexteVehicule> contexte(String vehiculeId) async =>
      ContexteVehicule(vehicule: vehiculeTest, prixLitre: 700, tourneeEnCours: tourneeEnCours);

  @override
  Future<Page> liste(Saisie saisie, {int page = 1}) async => Page(
        saisie == Saisie.releves
            ? [
                {
                  'id': 'r1',
                  'vehicule_immat': '4521 JK 01',
                  'kilometrage': 128450,
                  'date_releve': '2026-12-19',
                  'heure_releve': '07:38:00',
                  'type_display': 'Relevé simple',
                },
              ]
            : const [],
        false,
        saisie == Saisie.releves ? 1 : 0,
      );

  @override
  Future<Map<String, dynamic>> envoyer(Saisie saisie, Map<String, dynamic> champs,
      {Map<String, String> fichiersUniques = const {}, List<String> fichiers = const []}) async {
    envois.add(Envoi(saisie, champs, fichiersUniques, fichiers));
    return {'id': 'nouveau'};
  }
}
