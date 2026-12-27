// lib/shared/models/mobile.dart
//
// Données renvoyées par l'API mobile (/api/v1/mobile/).

int? _entier(dynamic v) => v is int ? v : int.tryParse('${v ?? ''}');
double? _decimal(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Véhicule réduit à ce que l'application affiche : l'immatriculation.
class VehiculeCourt {
  final String id;
  final String immatriculation;
  final int kilometrage;

  /// Connu seulement dans la liste gardée pour le mode hors ligne
  final String? typeCarburant;

  const VehiculeCourt({required this.id, required this.immatriculation, this.kilometrage = 0, this.typeCarburant});

  factory VehiculeCourt.fromJson(Map<String, dynamic> j) => VehiculeCourt(
        id: '${j['id']}',
        immatriculation: '${j['immatriculation'] ?? ''}',
        kilometrage: _entier(j['kilometrage_actuel']) ?? 0,
        typeCarburant: j['type_carburant'] as String?,
      );

  @override
  bool operator ==(Object other) => other is VehiculeCourt && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class TourneeEnCours {
  final String numero;
  final int tournee;
  final String code;
  final String? agenceCode;
  const TourneeEnCours({required this.numero, required this.tournee, required this.code, this.agenceCode});

  String get libelle => agenceCode == null ? code : '$code · $agenceCode';
}

/// Ce qu'il faut savoir avant une saisie : compteur, prix, tournée en cours.
class ContexteVehicule {
  final VehiculeCourt vehicule;
  final double? prixLitre;
  final TourneeEnCours? tourneeEnCours;

  /// Sans réseau : données gardées sur le téléphone, peut-être plus à jour
  final bool horsLigne;

  const ContexteVehicule({required this.vehicule, this.prixLitre, this.tourneeEnCours, this.horsLigne = false});

  factory ContexteVehicule.fromJson(Map<String, dynamic> j, {bool horsLigne = false}) {
    final te = j['tournee_en_cours'];
    return ContexteVehicule(
      vehicule: VehiculeCourt.fromJson(j),
      prixLitre: _decimal(j['prix_litre']),
      tourneeEnCours: te is Map<String, dynamic>
          ? TourneeEnCours(
              numero: '${te['numero']}',
              tournee: _entier(te['tournee']) ?? 0,
              code: '${te['code']}',
              agenceCode: te['agence_code'] as String?,
            )
          : null,
      horsLigne: horsLigne,
    );
  }
}

/// Élément de liste paramétrable : code + libellé.
class Choix {
  final String code;
  final String libelle;
  const Choix(this.code, this.libelle);

  static List<Choix> liste(dynamic v) => v is List
      ? v.map((e) => Choix('${e['code']}', '${e['libelle']}')).toList()
      : const [];
}

class Tournee {
  final int id;
  final String code;
  final String libelle;
  final String agenceCode;
  const Tournee(this.id, this.code, this.libelle, this.agenceCode);

  String get affichage => '$code · $agenceCode';
}

class Station {
  final String id;
  final String nom;
  final String ville;
  const Station(this.id, this.nom, this.ville);
}

class ElementControle {
  final int id;
  final String nom;
  final String categorie;
  final String categorieLibelle;
  final bool obligatoire;
  const ElementControle(this.id, this.nom, this.categorie, this.categorieLibelle, this.obligatoire);
}

class Referentiels {
  final List<Choix> typesReleve;
  final List<Choix> typesPrise;
  final List<Tournee> tournees;
  final List<Station> stations;
  final List<Choix> typesSinistre;
  final List<Choix> zonesProbleme;
  final List<Choix> etatsRoulage;
  final List<Choix> typesControle;
  final List<ElementControle> elementsControle;

  /// Prix du litre du jour par carburant (affiché sans réseau)
  final Map<String, double> prixCarburant;

  const Referentiels({
    this.prixCarburant = const {},
    this.typesReleve = const [],
    this.typesPrise = const [],
    this.tournees = const [],
    this.stations = const [],
    this.typesSinistre = const [],
    this.zonesProbleme = const [],
    this.etatsRoulage = const [],
    this.typesControle = const [],
    this.elementsControle = const [],
  });

  factory Referentiels.fromJson(Map<String, dynamic> j) => Referentiels(
        prixCarburant: {
          for (final e in ((j['prix_carburant'] as Map?) ?? const {}).entries)
            if (_decimal(e.value) != null) '${e.key}': _decimal(e.value)!,
        },
        typesReleve: Choix.liste(j['types_releve']),
        typesPrise: Choix.liste(j['types_prise']),
        tournees: [
          for (final t in (j['tournees'] as List? ?? const []))
            Tournee(_entier(t['id']) ?? 0, '${t['code']}', '${t['libelle']}', '${t['agence_code']}'),
        ],
        stations: [
          for (final s in (j['stations'] as List? ?? const []))
            Station('${s['id']}', '${s['nom']}', '${s['ville'] ?? ''}'),
        ],
        typesSinistre: Choix.liste(j['types_sinistre']),
        zonesProbleme: Choix.liste(j['zones_probleme']),
        etatsRoulage: Choix.liste(j['etats_roulage']),
        typesControle: Choix.liste(j['types_controle']),
        elementsControle: [
          for (final e in (j['elements_controle'] as List? ?? const []))
            ElementControle(_entier(e['id']) ?? 0, '${e['nom']}', '${e['categorie']}',
                '${e['categorie_libelle']}', e['obligatoire'] == true),
        ],
      );
}

class ChauffeurProfil {
  final String matricule;
  final String nomComplet;
  const ChauffeurProfil(this.matricule, this.nomComplet);
}

/// Données de l'accueil : profil chauffeur, véhicule habituel, compteurs.
class Accueil {
  final ChauffeurProfil? chauffeur;
  final VehiculeCourt? vehicule;
  final int relevesMois;
  final int prisesMois;
  final int sinistresOuverts;
  final int signalementsOuverts;

  /// Dernier contrôle du véhicule : date_heure, statut, statut_display
  final Map<String, dynamic>? dernierControle;

  /// Jour du dernier relevé de kilométrage
  final DateTime? dernierReleve;

  /// 4 dernières saisies, tous types (type, id, titre, resume, quand, statut…)
  final List<Map<String, dynamic>> historique;

  /// Saisies dont le gestionnaire fait évoluer le statut (cloche)
  final List<Map<String, dynamic>> suivies;

  const Accueil({
    this.chauffeur,
    this.vehicule,
    this.relevesMois = 0,
    this.prisesMois = 0,
    this.sinistresOuverts = 0,
    this.signalementsOuverts = 0,
    this.dernierControle,
    this.dernierReleve,
    this.historique = const [],
    this.suivies = const [],
  });

  factory Accueil.fromJson(Map<String, dynamic> j) {
    final c = j['chauffeur'];
    final v = j['vehicule'];
    final n = (j['compteurs'] as Map?) ?? const {};
    return Accueil(
      chauffeur: c is Map ? ChauffeurProfil('${c['matricule']}', '${c['nom_complet']}') : null,
      vehicule: v is Map<String, dynamic> ? VehiculeCourt.fromJson(v) : null,
      relevesMois: _entier(n['releves_mois']) ?? 0,
      prisesMois: _entier(n['prises_mois']) ?? 0,
      sinistresOuverts: _entier(n['sinistres_ouverts']) ?? 0,
      signalementsOuverts: _entier(n['signalements_ouverts']) ?? 0,
      dernierControle: j['dernier_controle'] is Map ? Map<String, dynamic>.from(j['dernier_controle']) : null,
      dernierReleve: j['dernier_releve'] == null ? null : DateTime.tryParse('${j['dernier_releve']}'),
      historique: lignesHistorique(j['historique']),
      suivies: lignesHistorique(j['suivies']),
    );
  }
}

/// Lignes d'historique reçues du serveur.
List<Map<String, dynamic>> lignesHistorique(dynamic v) =>
    v is List ? [for (final l in v) if (l is Map) Map<String, dynamic>.from(l)] : const [];

/// Page d'une liste paginée par le serveur.
class Page {
  final List<Map<String, dynamic>> elements;
  final bool suivante;
  final int total;
  const Page(this.elements, this.suivante, this.total);

  factory Page.fromJson(dynamic data) {
    if (data is List) {
      return Page(data.cast<Map<String, dynamic>>(), false, data.length);
    }
    final m = data as Map<String, dynamic>;
    final resultats = (m['results'] as List? ?? const []).cast<Map<String, dynamic>>();
    return Page(resultats, m['next'] != null, _entier(m['count']) ?? resultats.length);
  }
}
