// Lecture du ticket et du tableau de bord à partir du texte reconnu.
import 'package:flutter_test/flutter_test.dart';
import 'package:ubifleet/core/lecture/lecture_photos.dart';
import 'package:ubifleet/shared/models/mobile.dart';

import 'textes_photos.dart';

void main() {
  test('ticket TotalEnergies : tous les champs utiles', () {
    final t = lireTicket(ticketTotal);
    expect(t.marque, 'TotalEnergies');
    expect(t.station, 'TotalEnergies YOP BANCO NORD');
    expect(t.date, DateTime(2026, 12, 24, 11, 12));
    expect(t.avecHeure, isTrue);
    expect(t.quantite, 33.93);
    expect(t.prixUnitaire, 905);
    expect(t.total, 30707); // et non le montant de préautorisation
    expect(t.modePaiement, 'carte');
    expect(t.numero, '7941/8027');
    expect(t.immatriculation, 'AA 565 SX');
    expect(t.kilometrage, 25630);
    expect(t.produit, 'essence');
    expect(t.toJson()['date'], '2026-12-24');
    expect(t.toJson()['heure'], '11:12');
  });

  test('ticket : colonnes reconnues séparément puis remises en lignes', () {
    FragmentTexte f(String t, double x, double y) => FragmentTexte(t, gauche: x, haut: y, bas: y + 20);
    final lignes = regrouperEnLignes([
      f('30707', 300, 402), f('SUPER SP', 20, 400), f('33.93', 180, 398),
      f('TOTAL', 20, 450), f('30707 CFA', 250, 452),
    ]);
    expect(lignes, ['SUPER SP 33.93 30707', 'TOTAL 30707 CFA']);
    final t = lireTicket(lignes);
    expect((t.quantite, t.total, t.prixUnitaire), (33.93, 30707, 905));
  });

  test('autre ticket : gasoil, virgule décimale, milliers espacés, espèces', () {
    final t = lireTicket([
      'STATION PETRO IVOIRE RIVIERA 3',
      'Le 05-01-27 à 07h45',
      'GASOIL',
      'Volume : 40,50 L',
      'P.U : 715 F',
      'NET A PAYER 28 958 F',
      'Paiement : ESPECES',
      'N° ticket : 004512',
    ]);
    expect(t.marque, 'Petro Ivoire');
    expect(t.date, DateTime(2027, 1, 5, 7, 45));
    expect((t.produit, t.quantite, t.prixUnitaire, t.total), ('gasoil', 40.5, 715, 28958));
    expect((t.modePaiement, t.numero), ('especes', '004512'));
  });

  test('ticket : litres déduits du total et du prix', () {
    final t = lireTicket(['PRIX AU LITRE 700', 'TOTAL 14 000']);
    expect(t.quantite, 20);
  });

  test('photo illisible : lecture vide', () {
    expect(lireTicket(['', 'zzz']).vide, isTrue);
    expect(lireCompteur(['']).vide, isTrue);
  });

  test('tableau de bord : ODO et non TRIP, plaque collée', () {
    final c = lireCompteur(tableauDeBord);
    expect(c.kilometrage, 158949);
    expect(c.plaque, 'AB 211 JL');
  });

  test('tableau de bord sans le mot ODO : nombre plausible', () {
    final c = lireCompteur(['TRIP A 312.4', '48 260 km', '12:45', '2100'], dernierKm: 48000);
    expect(c.kilometrage, 48260);
    expect(lireCompteur(['0D0 158 949']).kilometrage, 158949);
  });

  test('immatriculation : confusions de lecture tolérées', () {
    expect(memeImmatriculation('4521 JK O1', '4521 JK 01'), isTrue);
    expect(memeImmatriculation('AA 565 SX', 'AB 211 JL'), isFalse);
  });

  test('station retrouvée dans la liste du parc', () {
    const stations = [
      Station('1', 'Total Riviera 2', 'Abidjan'),
      Station('2', 'TotalEnergies Yop Banco Nord', 'Yopougon'),
    ];
    expect(stationDuTicket(ticketTotal, stations)?.id, '2');
    expect(stationDuTicket(['SHELL MARCORY'], stations), isNull);
  });
}
