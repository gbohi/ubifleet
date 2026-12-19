// lib/shared/providers/donnees_provider.dart
//
// Données partagées par les écrans : accueil (véhicule habituel, compteurs)
// et listes paramétrables. Prévient les listes quand une saisie est envoyée.

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../core/services/hors_ligne.dart';
import '../../core/services/mobile_service.dart';
import '../models/mobile.dart';

class DonneesProvider extends ChangeNotifier {
  final MobileService _service;
  DonneesProvider([MobileService? service]) : _service = service ?? mobileService;

  Accueil? _accueil;
  Referentiels? _referentiels;
  String? _erreur;
  bool _chargement = false;
  final Map<Saisie, int> _versions = {for (final s in Saisie.values) s: 0};

  Accueil? get accueil => _accueil;
  Referentiels get referentiels => _referentiels ?? const Referentiels();
  bool get referentielsCharges => _referentiels != null;
  String? get erreur => _erreur;
  bool get chargement => _chargement;

  /// Change à chaque saisie envoyée : la liste concernée se recharge.
  int version(Saisie s) => _versions[s] ?? 0;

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
      notifyListeners();
    } catch (_) {
      // Compteurs mis à jour au prochain chargement
    }
  }

  void vider() {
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
