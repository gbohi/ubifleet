// Texte reconnu sur les photos d'exemple (ticket TotalEnergies, tableau de
// bord), et faux lecteur pour les tests d'écran.

import 'dart:convert';

import 'package:ubifleet/core/services/lecture_texte.dart';

// Texte du ticket TotalEnergies (Yopougon) tel que le téléphone le reconnaît
const ticketTotal = [
  'TotalEnergies',
  'DATE: 24/12/2026 11:12',
  'TotalEnergies YOP BANCO NORD',
  'YOPOUGON',
  'AUTOROUTE DU NORD, ENT E ZONE',
  'INDUSTRIELLE',
  'STATION/Term:28/180316',
  'Ticket Client',
  'NUMERO POMPE: 2',
  'TICKET NO/SAM CHRONO:7941/8027',
  'PAIEMENT PAR CARTE',
  'PAN: 790318 ****** **** 0 6',
  'CLIENT: UBIPHARM COTE D\'IVOIRE',
  'MONTANT PREAUTO: 70693 CFA',
  'PRODUITS QTE MONTANT',
  'SUPER SP 33.93 30707',
  'PRIX UNITAIRE 905 CFA/L',
  'TOTAL 30707 CFA',
  'INMAT: AA 565 SX',
  'KM Préc: 25413',
  'KM actuel: 25630',
  'CONSOM 15.63L/100',
  'RESTANT: 39,986 CFA',
];

const tableauDeBord = [
  'E',
  'F',
  'Average fuel consumption',
  '8.0 L/100km',
  'TRIP 29.2km',
  'ODO 158949 km',
  'AB211JL',
];

/// Rend, à chaque photo, le texte suivant de la liste
class FauxLecteur implements LecteurTexte {
  final List<List<String>> textes;
  var _i = 0;
  FauxLecteur(this.textes);

  @override
  Future<List<String>> lignes(String chemin) async => textes[_i++ % textes.length];
}

/// Image PNG de 1 × 1 pixel
final pngVide = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');
