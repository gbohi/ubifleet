// lib/core/lecture/lecture_photos.dart
//
// Lecture du ticket de la station et du tableau de bord à partir du texte
// reconnu sur les photos (ML Kit, sur le téléphone). Ce fichier ne dépend
// d'aucun plugin : il se teste avec du texte.
//
// Le ticket se lit par mots repères (DATE, QTE, PRIX UNITAIRE, TOTAL…),
// communs à la plupart des stations ; les règles propres à une marque
// s'ajoutent dans _reglesMarque.

import '../../shared/models/mobile.dart';

/// Morceau de texte reconnu, avec sa position dans l'image.
class FragmentTexte {
  final String texte;
  final double gauche;
  final double haut;
  final double bas;
  const FragmentTexte(this.texte, {required this.gauche, required this.haut, required this.bas});

  double get milieu => (haut + bas) / 2;
  double get hauteur => bas - haut;
}

/// Remet en lignes les morceaux d'une même ligne du ticket : la
/// reconnaissance sépare souvent les colonnes (« SUPER SP » | « 33.93 » | « 30707 »).
List<String> regrouperEnLignes(List<FragmentTexte> fragments) {
  final tries = [...fragments.where((f) => f.texte.trim().isNotEmpty)]..sort((a, b) => a.milieu.compareTo(b.milieu));
  final lignes = <List<FragmentTexte>>[];
  for (final f in tries) {
    final derniere = lignes.isEmpty ? null : lignes.last;
    if (derniere != null) {
      final ref = derniere.first;
      final tolerance = (ref.hauteur < f.hauteur ? ref.hauteur : f.hauteur) * 0.55;
      if ((f.milieu - ref.milieu).abs() <= tolerance) {
        derniere.add(f);
        continue;
      }
    }
    lignes.add([f]);
  }
  return [
    for (final l in lignes) (l..sort((a, b) => a.gauche.compareTo(b.gauche))).map((f) => f.texte.trim()).join(' '),
  ];
}

// ── Outils ────────────────────────────────────────────────────────────

/// Majuscules sans accents, espaces simplifiés.
String normaliser(String s) {
  const accents = {'À': 'A', 'Â': 'A', 'Ä': 'A', 'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E', 'Î': 'I', 'Ï': 'I',
      'Ô': 'O', 'Ö': 'O', 'Ù': 'U', 'Û': 'U', 'Ü': 'U', 'Ç': 'C'};
  final m = s.toUpperCase().split('').map((c) => accents[c] ?? c).join();
  return m.replaceAll(RegExp(r'\s+'), ' ').trim();
}

final _nombreRe = RegExp(r'\d{1,3}(?:[  ]\d{3})+(?:[.,]\d+)?|\d+(?:[.,]\d+)?');

/// Nombres d'une ligne, dans l'ordre (« 30 707 » = 30707 ; « 33,93 » = 33.93).
/// [montant] : une virgule ou un point suivi de 3 chiffres sépare les milliers.
List<double> nombres(String ligne, {bool montant = false}) => [
      for (final m in _nombreRe.allMatches(ligne))
        ?_lireNombre(m.group(0)!, montant: montant),
    ];

double? _lireNombre(String brut, {bool montant = false}) {
  var s = brut.replaceAll(RegExp(r'[  ]'), '');
  if (montant && RegExp(r'^\d{1,3}[.,]\d{3}$').hasMatch(s)) s = s.replaceAll(RegExp(r'[.,]'), '');
  return double.tryParse(s.replaceAll(',', '.'));
}

String? _premier(RegExp re, String texte, [int groupe = 1]) => re.firstMatch(texte)?.group(groupe)?.trim();

// Immatriculations de Côte d'Ivoire : « 4521 JK 01 » (ancienne) ou « AA 565 SX » (nouvelle)
final _plaqueNouvelle = RegExp(r'([A-Z]{2})(\d{3})([A-Z]{2})');
final _plaqueAncienne = RegExp(r'(\d{3,4})([A-Z]{2})(\d{2})');

/// Plaque trouvée dans un texte, mise en forme (« AB 211 JL »), ou null.
String? trouverPlaque(String texte) {
  final compact = normaliser(texte).replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final n = _plaqueNouvelle.firstMatch(compact);
  if (n != null) return '${n[1]} ${n[2]} ${n[3]}';
  final a = _plaqueAncienne.firstMatch(compact);
  if (a != null) return '${a[1]} ${a[2]} ${a[3]}';
  return null;
}

// Confusions courantes de la lecture (même table que le serveur)
const _sosies = {'O': '0', 'Q': '0', 'D': '0', 'I': '1', 'L': '1', 'Z': '2', 'S': '5', 'B': '8', 'G': '6'};

/// Même immatriculation, à une confusion de lecture près (O/0, I/1…).
bool memeImmatriculation(String a, String b) {
  String n(String s) =>
      normaliser(s).replaceAll(RegExp(r'[^A-Z0-9]'), '').split('').map((c) => _sosies[c] ?? c).join();
  return n(a).isNotEmpty && n(a) == n(b);
}

// ── Ticket de la station ──────────────────────────────────────────────

class LectureTicket {
  final String? marque;
  final String? station;
  final DateTime? date;
  final bool avecHeure;
  final double? quantite;
  final double? prixUnitaire;
  final double? total;
  final String? modePaiement; // carte | especes
  final String? numero;
  final String? immatriculation;
  final int? kilometrage;
  final String? produit; // essence | gasoil

  const LectureTicket({
    this.marque,
    this.station,
    this.date,
    this.avecHeure = false,
    this.quantite,
    this.prixUnitaire,
    this.total,
    this.modePaiement,
    this.numero,
    this.immatriculation,
    this.kilometrage,
    this.produit,
  });

  /// Rien d'utile n'a été lu
  bool get vide => date == null && quantite == null && total == null && numero == null;

  Map<String, dynamic> toJson() => {
        if (marque != null) 'marque': marque,
        if (station != null) 'station': station,
        if (date != null) 'date': _dateIso(date!),
        if (date != null && avecHeure) 'heure': _heure(date!),
        if (quantite != null) 'quantite': quantite,
        if (prixUnitaire != null) 'prix_unitaire': prixUnitaire,
        if (total != null) 'total': total,
        if (modePaiement != null) 'mode_paiement': modePaiement,
        if (numero != null) 'numero': numero,
        if (immatriculation != null) 'immatriculation': immatriculation,
        if (kilometrage != null) 'kilometrage': kilometrage,
        if (produit != null) 'produit': produit,
      };
}

String _deux(int n) => n.toString().padLeft(2, '0');
String _dateIso(DateTime d) => '${d.year}-${_deux(d.month)}-${_deux(d.day)}';
String _heure(DateTime d) => '${_deux(d.hour)}:${_deux(d.minute)}';

const _marques = {
  'TOTALENERGIES': 'TotalEnergies',
  'TOTAL ENERGIES': 'TotalEnergies',
  'VIVO ENERGY': 'Vivo Energy (Shell)',
  'SHELL': 'Vivo Energy (Shell)',
  'PETRO IVOIRE': 'Petro Ivoire',
  'PETROIVOIRE': 'Petro Ivoire',
  'ORYX': 'Oryx',
  'OLA ENERGY': 'OLA Energy',
  'CORLAY': 'Corlay',
};

final _produitEssence = RegExp(r'\b(SUPER|SANS PLOMB|ESSENCE|SP ?9[58]|UNLEADED)\b');
final _produitGasoil = RegExp(r'\b(GASOIL|GAZOIL|GAS OIL|GAZ OIL|DIESEL|GO ?ROUTIER)\b');
final _date = RegExp(r'\b(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})\b');
final _heureRe = RegExp(r'\b([01]?\d|2[0-3])[:hH]([0-5]\d)\b');

LectureTicket lireTicket(List<String> brutes) {
  final lignes = [for (final l in brutes) normaliser(l)]..removeWhere((l) => l.isEmpty);
  final tout = lignes.join('\n');

  String? marque;
  for (final e in _marques.entries) {
    if (tout.contains(e.key)) {
      marque = e.value;
      break;
    }
  }
  if (marque == null && RegExp(r'^TOTAL\b(?!\s*:?\s*\d)', multiLine: true).hasMatch(tout)) marque = 'TotalEnergies';

  // Nom de la station : ligne de la marque suivie d'autres mots (« TOTALENERGIES YOP BANCO NORD »)
  String? station;
  for (final l in brutes) {
    final n = normaliser(l);
    final cle = _marques.keys.where(n.contains).firstOrNull;
    if (cle == null) continue;
    final reste = n.replaceFirst(cle, '').trim();
    if (reste.split(' ').where((m) => m.length >= 2).length >= 2) {
      station = l.trim();
      break;
    }
  }

  // Date et heure : de préférence sur la ligne « DATE »
  DateTime? date;
  var avecHeure = false;
  final ligneDate = lignes.firstWhere((l) => l.contains('DATE') && _date.hasMatch(l),
      orElse: () => lignes.firstWhere((l) => _date.hasMatch(l), orElse: () => ''));
  final md = _date.firstMatch(ligneDate);
  if (md != null) {
    final j = int.parse(md[1]!), m = int.parse(md[2]!);
    var a = int.parse(md[3]!);
    if (a < 100) a += 2000;
    if (j >= 1 && j <= 31 && m >= 1 && m <= 12 && a >= 2000 && a <= 2100) {
      final apres = ligneDate.substring(md.end);
      final mh = _heureRe.firstMatch(apres) ??
          _heureRe.firstMatch(lignes.firstWhere((l) => l.contains('HEURE'), orElse: () => ''));
      date = DateTime(a, m, j, mh == null ? 0 : int.parse(mh[1]!), mh == null ? 0 : int.parse(mh[2]!));
      avecHeure = mh != null;
    }
  }

  // Produit et quantité : ligne du produit (« SUPER SP 33.93 30707 »)
  String? produit;
  double? quantite;
  double? montantLigne;
  for (final l in lignes) {
    final essence = _produitEssence.hasMatch(l), gasoil = _produitGasoil.hasMatch(l);
    if (!essence && !gasoil) continue;
    produit ??= gasoil ? 'gasoil' : 'essence';
    final ns = nombres(l.replaceAll(_produitEssence, ' ').replaceAll(_produitGasoil, ' '));
    final decimaux = RegExp(r'\d+[.,]\d{1,3}\b').allMatches(l).map((m) => _lireNombre(m[0]!)).whereType<double>();
    final q = decimaux.where((n) => n > 0.5 && n < 500).firstOrNull;
    if (q != null) {
      quantite = q;
      if (ns.length >= 2 && ns.last != q) montantLigne = ns.last;
      break;
    }
  }
  // Sinon : « VOLUME : 33,93 L », « QTE 33.93 », « 33,93 L »
  quantite ??= () {
    for (final l in lignes) {
      if (RegExp(r'\b(VOLUME|QUANTITE|QTE|LITRES?)\b').hasMatch(l) || RegExp(r'\d[.,]\d+ ?L\b').hasMatch(l)) {
        final n = nombres(l).where((n) => n > 0.5 && n < 500 && n != n.roundToDouble()).firstOrNull;
        if (n != null) return n;
      }
    }
    return null;
  }();

  double? valeurApres(RegExp repere, {bool montant = true}) {
    for (final l in lignes) {
      final m = repere.firstMatch(l);
      if (m == null) continue;
      final n = nombres(l.substring(m.end), montant: montant).firstOrNull;
      if (n != null) return n;
    }
    return null;
  }

  var prix = valeurApres(RegExp(r'PRIX\s*(UNIT\w*|AU LITRE|/ ?L)|P\.?\s?U\.?\b|PU\b'));
  var total = valeurApres(RegExp(r'^(TOTAL|NET A PAYER|MONTANT TTC|A PAYER)\b(?!ENERGIES)'));
  total ??= montantLigne;

  // Valeurs déduites l'une de l'autre si l'une manque
  if (quantite == null && prix != null && total != null && prix > 0) {
    quantite = double.parse((total / prix).toStringAsFixed(2));
  }
  if (total == null && quantite != null && prix != null) total = (quantite * prix).roundToDouble();
  if (prix == null && quantite != null && total != null && quantite > 0) {
    prix = (total / quantite).roundToDouble();
  }

  String? paiement;
  if (RegExp(r'ESPECE|CASH|LIQUIDE').hasMatch(tout)) paiement = 'especes';
  if (RegExp(r'CARTE|CARD').hasMatch(tout)) paiement = 'carte';

  final numero = _premier(RegExp(r'TICKET\s*(?:N[O°º]?|NUM\w*)\b[^:\d\n]*[:#]?\s*(\d[\d/\-]*\d)'), tout) ??
      _premier(RegExp(r'N[O°º]\.?\s*(?:DE\s*)?(?:TICKET|RECU|TRANSACTION)\s*[:#]?\s*(\d[\d/\-]*\d)'), tout);

  String? immat;
  final ligneImmat = lignes.firstWhere((l) => RegExp(r'\bI[NM]MAT').hasMatch(l), orElse: () => '');
  if (ligneImmat.isNotEmpty) immat = trouverPlaque(ligneImmat.replaceFirst(RegExp(r'^.*?I[NM]MAT\w*\.?'), ''));

  final km = _premier(RegExp(r'KM\s*ACTUEL\s*[:.]?\s*(\d{3,7})'), tout);

  return LectureTicket(
    marque: marque,
    station: station,
    date: date,
    avecHeure: avecHeure,
    quantite: quantite,
    prixUnitaire: prix,
    total: total,
    modePaiement: paiement,
    numero: numero,
    immatriculation: immat,
    kilometrage: km == null ? null : int.tryParse(km),
    produit: produit,
  );
}

/// Station de la liste dont le nom ressemble le plus au texte du ticket.
Station? stationDuTicket(List<String> lignes, List<Station> stations) {
  const generiques = {'STATION', 'TOTAL', 'TOTALENERGIES', 'ENERGIES', 'SERVICE', 'SHELL', 'VIVO', 'ENERGY', 'PETRO',
      'IVOIRE', 'ORYX', 'RELAIS', 'DE', 'DU', 'DES', 'LA', 'LE'};
  final mots = normaliser(lignes.join(' ')).split(RegExp(r'[^A-Z0-9]+')).toSet();
  Station? meilleure;
  var meilleurScore = 0.0;
  for (final s in stations) {
    final cles = normaliser(s.nom)
        .split(RegExp(r'[^A-Z0-9]+'))
        .where((m) => m.length >= 3 && !generiques.contains(m))
        .toSet();
    if (cles.isEmpty) continue;
    final trouves = cles.where(mots.contains).length;
    final score = trouves / cles.length;
    if (trouves > 0 && score >= 0.6 && score > meilleurScore) {
      meilleure = s;
      meilleurScore = score;
    }
  }
  return meilleure;
}

// ── Tableau de bord ───────────────────────────────────────────────────

class LectureCompteur {
  final int? kilometrage;
  final String? plaque;
  const LectureCompteur({this.kilometrage, this.plaque});

  bool get vide => kilometrage == null && plaque == null;

  Map<String, dynamic> toJson() => {
        if (kilometrage != null) 'kilometrage': kilometrage,
        if (plaque != null) 'plaque': plaque,
      };
}

final _odo = RegExp(r'\b[O0]D[O0](?:METRE|METER)?\b\s*[:.]?\s*(\d[\d  .]{2,9}\d)');
// Lignes d'autres compteurs à écarter (partiel, consommation, autonomie, vitesse)
final _autresCompteurs = RegExp(r'TRIP|L/100|AVG|AVERAGE|MOY|KM/H|RANGE|AUTONOMIE|DTE');

/// [dernierKm] : dernier kilométrage connu du véhicule, pour départager
/// plusieurs nombres quand le mot « ODO » n'est pas lu.
LectureCompteur lireCompteur(List<String> brutes, {int? dernierKm}) {
  final lignes = [for (final l in brutes) normaliser(l)]..removeWhere((l) => l.isEmpty);

  int? km;
  for (final l in lignes) {
    final m = _odo.firstMatch(l);
    if (m != null) {
      km = int.tryParse(m[1]!.replaceAll(RegExp(r'[^0-9]'), ''));
      if (km != null) break;
    }
  }
  if (km == null) {
    // Nombres entiers d'au moins 4 chiffres, hors autres compteurs
    final candidats = <int>[
      for (final l in lignes)
        if (!_autresCompteurs.hasMatch(l))
          for (final m in RegExp(r'(?<![\d.,])\d{1,3}(?:[  ]\d{3})+(?![\d.,])|(?<![\d.,])\d{4,7}(?![\d.,])').allMatches(l))
            int.parse(m[0]!.replaceAll(RegExp(r'\D'), '')),
    ]..removeWhere((n) => n < 1000);
    if (candidats.isNotEmpty) {
      final plausibles = dernierKm == null
          ? <int>[]
          : candidats.where((n) => n >= dernierKm && n <= dernierKm + 20000).toList();
      final choix = plausibles.isNotEmpty ? plausibles : candidats;
      km = choix.reduce((a, b) => a > b ? a : b);
    }
  }

  String? plaque;
  for (final l in lignes) {
    if (_odo.hasMatch(l) || _autresCompteurs.hasMatch(l)) continue;
    plaque = trouverPlaque(l);
    if (plaque != null) break;
  }
  return LectureCompteur(kilometrage: km, plaque: plaque);
}
