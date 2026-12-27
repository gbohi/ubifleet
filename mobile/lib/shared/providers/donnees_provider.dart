// lib/shared/providers/donnees_provider.dart
//
// Données partagées par les écrans : accueil (véhicule habituel, compteurs)
// et listes paramétrables. Prévient les listes quand une saisie est envoyée.

import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/services/hors_ligne.dart';
import '../../core/services/mobile_service.dart';
import '../../core/services/stockage_local.dart';
import '../models/mobile.dart';

class DonneesProvider extends ChangeNotifier {
  final MobileService _service;
  DonneesProvider([MobileService? service]) : _service = service ?? mobileService;

  Accueil? _accueil;
  Referentiels? _referentiels;
  String? _erreur;
  bool _chargement = false;
  final Map<Saisie, int> _versions = {for (final s in Saisie.values) s: 0};

  /// Cloche : statut de chaque saisie suivie tel que le chauffeur l'a vu
  /// (copie effacée à la déconnexion, comme les autres copies locales).
  static const _nomVus = '${prefixeCache}statuts_vus';
  Map<String, String> _vus = {};
  DateTime? _vuLe;
  bool _vusLus = false;
  List<Map<String, dynamic>> _nouveautes = const [];

  Accueil? get accueil => _accueil;
  Referentiels get referentiels => _referentiels ?? const Referentiels();
  bool get referentielsCharges => _referentiels != null;
  String? get erreur => _erreur;
  bool get chargement => _chargement;

  /// Change à chaque saisie envoyée : la liste concernée se recharge.
  int version(Saisie s) => _versions[s] ?? 0;

  /// Réponses du gestionnaire pas encore vues : statut changé depuis la
  /// dernière visite (prise validée ou rejetée, problème pris en charge…).
  List<Map<String, dynamic>> get nouveautes => _nouveautes;

  /// Un problème signalé a changé de statut (pastille de l'accueil)
  bool get problemeAVoir => _nouveautes.any((l) => l['type'] == 'signalements');

  /// Aucun relevé depuis plus de 7 jours (pastille de l'accueil)
  bool get releveAFaire {
    final a = _accueil;
    if (a == null || a.vehicule == null) return false;
    final d = a.dernierReleve;
    return d == null || DateTime.now().difference(d).inDays > 7;
  }

  /// Véhicule proposé par défaut dans les formulaires
  VehiculeCourt? get vehiculeHabituel => _accueil?.vehicule;

  Future<void> charger() async {
    _chargement = true;
    _erreur = null;
    notifyListeners();
    try {
      final resultats = await Future.wait([_service.accueil(), _service.referentiels()]);
      _accueil = resultats[0] as Accueil;
      _referentiels = resultats[1] as Referentiels;
      await _comparerStatuts();
      // Mode hors ligne : liste des véhicules gardée pour chercher sans réseau
      if (horsLigne.autorise && !horsLigne.deconnecte) {
        _service.garderVehicules().catchError((_) {});
      }
    } catch (e) {
      _erreur = messageErreurApi(e) ?? 'Impossible de charger les données.';
    } finally {
      _chargement = false;
      notifyListeners();
    }
  }

  /// Après un envoi réussi : liste à recharger et compteurs de l'accueil.
  Future<void> saisieEnregistree(Saisie s, {VehiculeCourt? vehicule}) async {
    _versions[s] = version(s) + 1;
    notifyListeners();
    try {
      _accueil = await _service.accueil();
      await _comparerStatuts();
      notifyListeners();
    } catch (_) {
      // Compteurs mis à jour au prochain chargement
    }
  }

  /// Compare le statut des saisies suivies à celui déjà vu.
  /// Premier chargement : tout est noté comme vu, rien n'est signalé.
  Future<void> _comparerStatuts() async {
    final a = _accueil;
    if (a == null) return;
    if (!_vusLus) {
      _vusLus = true;
      final j = await stockageLocal.lire(_nomVus);
      if (j is Map) {
        _vuLe = DateTime.tryParse('${j['le'] ?? ''}');
        final st = j['statuts'];
        if (st is Map) _vus = {for (final e in st.entries) '${e.key}': '${e.value}'};
      }
    }
    final premiere = _vuLe == null;
    final vus = <String, String>{};
    final nouvelles = <Map<String, dynamic>>[];
    for (final l in a.suivies) {
      final id = '${l['id']}', statut = '${l['statut'] ?? ''}';
      final vu = _vus[id];
      bool nouvelle;
      if (premiere) {
        nouvelle = false;
      } else if (vu != null) {
        nouvelle = vu != statut;
      } else {
        // Jamais vue sur ce téléphone : modifiée après la dernière visite,
        // et pas seulement au moment où elle a été saisie
        final m = lireDate(l['modifie_le']), c = lireDate(l['cree_le']);
        nouvelle = m != null && c != null && m.isAfter(_vuLe!) && m.difference(c) > const Duration(minutes: 2);
      }
      if (nouvelle) {
        nouvelles.add(l);
        if (vu != null) vus[id] = vu;
      } else {
        vus[id] = statut;
      }
    }
    _vus = vus;
    _vuLe ??= DateTime.now();
    _nouveautes = nouvelles;
    await _sauverVus();
  }

  Future<void> _sauverVus() async {
    try {
      await stockageLocal.ecrire(_nomVus, {'le': _vuLe?.toIso8601String(), 'statuts': _vus});
    } catch (_) {
      // Rien de grave : la cloche se recalera au prochain chargement
    }
  }

  /// Cloche ouverte : les réponses affichées sont vues.
  Future<void> marquerVues() async {
    for (final l in _nouveautes) {
      _vus['${l['id']}'] = '${l['statut'] ?? ''}';
    }
    _nouveautes = const [];
    _vuLe = DateTime.now();
    notifyListeners();
    await _sauverVus();
  }

  void vider() {
    _vus = {};
    _vuLe = null;
    _vusLus = false;
    _nouveautes = const [];
    _accueil = null;
    _referentiels = null;
    _erreur = null;
    notifyListeners();
  }

  @visibleForTesting
  void definirPourTest({Accueil? accueil, Referentiels? referentiels}) {
    _accueil = accueil;
    _referentiels = referentiels;
    notifyListeners();
  }
}
