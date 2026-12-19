// lib/shared/providers/envois_provider.dart
//
// Saisies faites sans réseau (mode hors ligne activé sur le web) : gardées
// sur le téléphone, puis envoyées d'elles-mêmes au retour du réseau.
//
// - Chaque saisie porte une clé unique : renvoyée plusieurs fois, elle n'est
//   créée qu'une fois par le serveur.
// - Une saisie refusée par le serveur (kilométrage, tournée…) reste sur le
//   téléphone avec le motif ; le chauffeur la supprime ou la renvoie.
// - La file appartient au compte qui l'a remplie : un autre chauffeur qui se
//   connecte sur le même téléphone ne l'envoie jamais sous son nom.

import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../core/services/hors_ligne.dart';
import '../../core/services/mobile_service.dart';
import '../../core/services/stockage_local.dart';

enum EtatEnvoi { attente, refuse }

enum ResultatEnvoi { envoye, enAttente }

class EnvoiEnAttente {
  final String cle;
  final Saisie saisie;
  final Map<String, String> champs;
  final Map<String, String> fichiersUniques;
  final List<String> fichiers;
  final DateTime creeLe;

  /// Affichage dans les listes : immatriculation, puis le détail
  final String titre;
  final String detail;
  EtatEnvoi etat;
  String? erreur;

  EnvoiEnAttente({
    required this.cle,
    required this.saisie,
    required this.champs,
    this.fichiersUniques = const {},
    this.fichiers = const [],
    required this.creeLe,
    required this.titre,
    this.detail = '',
    this.etat = EtatEnvoi.attente,
    this.erreur,
  });

  Map<String, dynamic> toJson() => {
        'cle': cle,
        'saisie': saisie.name,
        'champs': champs,
        'fichiers_uniques': fichiersUniques,
        'fichiers': fichiers,
        'cree_le': creeLe.toUtc().toIso8601String(),
        'titre': titre,
        'detail': detail,
        'etat': etat.name,
        'erreur': erreur,
      };

  static EnvoiEnAttente? fromJson(dynamic j) {
    try {
      final m = Map<String, dynamic>.from(j as Map);
      return EnvoiEnAttente(
        cle: m['cle'] as String,
        saisie: Saisie.values.byName(m['saisie'] as String),
        champs: Map<String, String>.from(m['champs'] as Map),
        fichiersUniques: Map<String, String>.from((m['fichiers_uniques'] as Map?) ?? const {}),
        fichiers: List<String>.from((m['fichiers'] as List?) ?? const []),
        creeLe: DateTime.parse(m['cree_le'] as String).toLocal(),
        titre: '${m['titre'] ?? ''}',
        detail: '${m['detail'] ?? ''}',
        etat: m['etat'] == EtatEnvoi.refuse.name ? EtatEnvoi.refuse : EtatEnvoi.attente,
        erreur: m['erreur'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Identifiant aléatoire (UUID v4) de la saisie
String nouvelleCle() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

class EnvoisProvider extends ChangeNotifier {
  final MobileService? _service;
  EnvoisProvider([this._service]) {
    horsLigne.addListener(_reseauChange);
  }

  MobileService get _api => _service ?? mobileService;

  String? _compte;
  List<EnvoiEnAttente> _envois = [];
  bool _synchro = false;
  bool _deconnecteAvant = false;

  /// Prévenu de chaque saisie arrivée au serveur (listes et compteurs)
  void Function(Saisie saisie)? surEnvoi;

  List<EnvoiEnAttente> get envois => List.unmodifiable(_envois);
  List<EnvoiEnAttente> pour(Saisie s) => _envois.where((e) => e.saisie == s).toList();
  int get enAttente => _envois.where((e) => e.etat == EtatEnvoi.attente).length;
  int get refuses => _envois.where((e) => e.etat == EtatEnvoi.refuse).length;
  bool get synchronisation => _synchro;

  String get _nom => 'envois_$_compte';

  /// Session ouverte : file du compte, puis tentative d'envoi.
  Future<void> ouvrir(String compte) async {
    if (_compte == compte) return;
    _compte = compte;
    final l = await stockageLocal.lire(_nom);
    _envois = [
      if (l is List)
        for (final j in l) ?EnvoiEnAttente.fromJson(j),
    ];
    notifyListeners();
    if (_envois.isNotEmpty) synchroniser();
  }

  /// Déconnexion : la file reste sur le téléphone pour ce compte.
  void fermer() {
    _compte = null;
    _envois = [];
    notifyListeners();
  }

  Future<void> _sauver() async {
    if (_compte == null) return;
    await stockageLocal.ecrire(_nom, [for (final e in _envois) e.toJson()]);
  }

  /// Envoie une saisie. Sans réseau et si le web l'autorise, elle est gardée
  /// sur le téléphone. Une saisie refusée par le serveur lève l'erreur
  /// (affichée dans le formulaire, qui reste ouvert pour la corriger).
  Future<ResultatEnvoi> soumettre(
    Saisie saisie,
    Map<String, dynamic> champs, {
    Map<String, String> fichiersUniques = const {},
    List<String> fichiers = const [],
    required String titre,
    String detail = '',
  }) async {
    final cle = nouvelleCle();
    final maintenant = DateTime.now();
    final propres = <String, String>{
      for (final e in champs.entries)
        if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
    };
    try {
      await _api.envoyer(saisie, propres,
          fichiersUniques: fichiersUniques, fichiers: fichiers, cle: cle, saisieLe: maintenant);
      horsLigne.signalerReseau(disponible: true);
      return ResultatEnvoi.envoye;
    } catch (e) {
      if (!sansReseau(e) || !horsLigne.autorise || _compte == null) rethrow;
      horsLigne.signalerReseau(disponible: false);
      // Copie des photos : le dossier temporaire peut être vidé par le système
      final uniques = <String, String>{};
      for (final f in fichiersUniques.entries) {
        uniques[f.key] = await stockageLocal.garderFichier(f.value, cle);
      }
      final autres = [for (final f in fichiers) await stockageLocal.garderFichier(f, cle)];
      _envois.add(EnvoiEnAttente(
        cle: cle,
        saisie: saisie,
        champs: propres,
        fichiersUniques: uniques,
        fichiers: autres,
        creeLe: maintenant,
        titre: titre,
        detail: detail,
      ));
      await _sauver();
      notifyListeners();
      return ResultatEnvoi.enAttente;
    }
  }

  /// Envoie les saisies en attente, dans l'ordre où elles ont été faites
  /// (un relevé avant la prise qui le suit). [refusees] : renvoie aussi
  /// celles que le serveur a refusées.
  Future<void> synchroniser({bool refusees = false}) async {
    if (_synchro || _compte == null) return;
    final compte = _compte;
    _synchro = true;
    notifyListeners();
    try {
      for (final e in [..._envois]) {
        if (_compte != compte) return;
        if (e.etat == EtatEnvoi.refuse && !refusees) continue;
        try {
          await _api.envoyer(e.saisie, e.champs,
              fichiersUniques: e.fichiersUniques, fichiers: e.fichiers, cle: e.cle, saisieLe: e.creeLe);
          horsLigne.signalerReseau(disponible: true);
          _envois.remove(e);
          await _sauver();
          await stockageLocal.supprimerDossier(e.cle);
          surEnvoi?.call(e.saisie);
          notifyListeners();
        } catch (err) {
          if (sansReseau(err)) {
            horsLigne.signalerReseau(disponible: false);
            break;
          }
          final code = err is DioException ? err.response?.statusCode : null;
          // Session à renouveler ou serveur en difficulté : on réessaiera
          if (code == 401 || (code != null && code >= 500)) break;
          e.etat = EtatEnvoi.refuse;
          e.erreur = err is FileSystemException
              ? 'Une photo de cette saisie est introuvable sur le téléphone.'
              : messageErreurApi(err) ?? "Le serveur a refusé cette saisie.";
          await _sauver();
          notifyListeners();
        }
      }
    } finally {
      _synchro = false;
      notifyListeners();
    }
  }

  Future<void> reessayer(EnvoiEnAttente e) async {
    e.etat = EtatEnvoi.attente;
    e.erreur = null;
    await _sauver();
    notifyListeners();
    await synchroniser();
  }

  Future<void> supprimer(EnvoiEnAttente e) async {
    _envois.remove(e);
    await _sauver();
    await stockageLocal.supprimerDossier(e.cle);
    notifyListeners();
  }

  /// Retour du réseau : envoi sans attendre
  void _reseauChange() {
    final deconnecte = horsLigne.deconnecte;
    if (_deconnecteAvant && !deconnecte && enAttente > 0) synchroniser();
    _deconnecteAvant = deconnecte;
  }

  @override
  void dispose() {
    horsLigne.removeListener(_reseauChange);
    super.dispose();
  }
}
