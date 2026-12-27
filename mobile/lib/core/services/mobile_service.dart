// lib/core/services/mobile_service.dart
//
// Appels à l'API mobile : le serveur ne renvoie que les saisies de
// l'utilisateur connecté et impose son nom de chauffeur.
//
// Mode hors ligne (s'il est activé sur le web) : chaque lecture réussie est
// gardée sur le téléphone ; sans réseau, on relit cette copie.

import 'package:dio/dio.dart';
import '../../shared/models/mobile.dart';
import '../api/api_client.dart';
import '../format.dart';
import 'hors_ligne.dart';
import 'stockage_local.dart';

/// Les cinq listes de saisies de l'application.
enum Saisie {
  releves('releves-km'),
  prises('prises'),
  sinistres('sinistres'),
  signalements('signalements'),
  controles('controles');

  final String chemin;
  const Saisie(this.chemin);
}

/// Préfixe des copies locales (effacées à la déconnexion)
const prefixeCache = 'cache_';

class MobileService {
  static const _base = '/mobile';

  /// Lecture au serveur ; copie gardée ; sans réseau, la copie si le mode
  /// hors ligne est autorisé.
  Future<dynamic> _lire(String nom, Future<Response> Function() appel) async {
    try {
      final data = (await appel()).data;
      horsLigne.signalerReseau(disponible: true);
      await stockageLocal.ecrire('$prefixeCache$nom', data);
      return data;
    } catch (e) {
      if (!sansReseau(e)) rethrow;
      horsLigne.signalerReseau(disponible: false);
      if (!horsLigne.autorise) rethrow;
      final copie = await stockageLocal.lire('$prefixeCache$nom');
      if (copie == null) rethrow;
      return copie;
    }
  }

  Future<Accueil> accueil() async {
    final data = await _lire('accueil', () => apiClient.get('$_base/accueil/')) as Map<String, dynamic>;
    final config = data['config'];
    if (config is Map) await horsLigne.configurer(config);
    return Accueil.fromJson(data);
  }

  Future<Referentiels> referentiels() async => Referentiels.fromJson(
      await _lire('referentiels', () => apiClient.get('$_base/referentiels/')) as Map<String, dynamic>);

  Future<List<VehiculeCourt>> vehicules(String recherche) async {
    try {
      final res = await apiClient.get('$_base/vehicules/', params: {'search': recherche});
      horsLigne.signalerReseau(disponible: true);
      return (res.data as List).map((e) => VehiculeCourt.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      if (!sansReseau(e)) rethrow;
      horsLigne.signalerReseau(disponible: false);
      final tous = await vehiculesGardes();
      if (!horsLigne.autorise || tous.isEmpty) rethrow;
      final q = recherche.toUpperCase().replaceAll(' ', '');
      return tous.where((v) => v.immatriculation.toUpperCase().replaceAll(' ', '').contains(q)).take(30).toList();
    }
  }

  /// Tous les véhicules visibles, gardés pour chercher sans réseau.
  Future<void> garderVehicules() async {
    final res = await apiClient.get('$_base/vehicules/', params: {'tous': '1'});
    await stockageLocal.ecrire('${prefixeCache}vehicules', res.data);
  }

  Future<List<VehiculeCourt>> vehiculesGardes() async {
    final l = await stockageLocal.lire('${prefixeCache}vehicules');
    return l is List ? l.map((e) => VehiculeCourt.fromJson(Map<String, dynamic>.from(e as Map))).toList() : const [];
  }

  Future<ContexteVehicule> contexte(String vehiculeId) async {
    const nom = '${prefixeCache}contextes';
    try {
      final data = (await apiClient.get('$_base/vehicules/$vehiculeId/contexte/')).data as Map<String, dynamic>;
      horsLigne.signalerReseau(disponible: true);
      final gardes = Map<String, dynamic>.from((await stockageLocal.lire(nom) as Map?) ?? const {});
      gardes[vehiculeId] = data;
      await stockageLocal.ecrire(nom, gardes);
      return ContexteVehicule.fromJson(data);
    } catch (e) {
      if (!sansReseau(e)) rethrow;
      horsLigne.signalerReseau(disponible: false);
      if (!horsLigne.autorise) rethrow;
      final garde = ((await stockageLocal.lire(nom) as Map?) ?? const {})[vehiculeId];
      if (garde is Map) {
        return ContexteVehicule.fromJson(Map<String, dynamic>.from(garde), horsLigne: true);
      }
      // Jamais consulté en ligne : compteur de la liste, prix du jour
      final v = (await vehiculesGardes()).where((v) => v.id == vehiculeId).firstOrNull;
      if (v == null) rethrow;
      final ref = await stockageLocal.lire('${prefixeCache}referentiels');
      final prix = ref is Map ? Referentiels.fromJson(Map<String, dynamic>.from(ref)).prixCarburant : const {};
      return ContexteVehicule(vehicule: v, prixLitre: prix[v.typeCarburant], horsLigne: true);
    }
  }

  /// Mes saisies récentes, tous types confondus (écran Historique).
  Future<List<Map<String, dynamic>>> historique({int limite = 50}) async => lignesHistorique(
      await _lire('historique', () => apiClient.get('$_base/historique/', params: {'limite': limite})));

  /// Détail d'une saisie (copie gardée : relu sans réseau si déjà ouvert).
  Future<Map<String, dynamic>> detail(Saisie saisie, String id) async => Map<String, dynamic>.from(
      await _lire('detail_${saisie.name}_$id', () => apiClient.get('$_base/${saisie.chemin}/$id/')) as Map);

  /// Sans réseau : seule la première page gardée est disponible.
  Future<Page> liste(Saisie saisie, {int page = 1}) async {
    if (page > 1) return Page.fromJson((await apiClient.get('$_base/${saisie.chemin}/', params: {'page': page})).data);
    final data = await _lire('liste_${saisie.name}', () => apiClient.get('$_base/${saisie.chemin}/', params: {'page': 1}));
    return Page.fromJson(data);
  }

  /// Envoi d'une saisie (multipart : photos et documents joints).
  ///
  /// [cle] : identifiant unique de la saisie, le même à chaque nouvel essai
  /// (le serveur ne la crée qu'une fois). [saisieLe] : moment de la saisie
  /// sur le téléphone (fenêtre de saisie appréciée à cette date).
  Future<Map<String, dynamic>> envoyer(Saisie saisie, Map<String, dynamic> champs,
      {Map<String, String> fichiersUniques = const {},
      List<String> fichiers = const [],
      String? cle,
      DateTime? saisieLe}) async {
    final form = FormData();
    champs.forEach((cle, valeur) {
      if (valeur != null && '$valeur'.isNotEmpty) form.fields.add(MapEntry(cle, '$valeur'));
    });
    for (final e in fichiersUniques.entries) {
      form.files.add(MapEntry(e.key, await MultipartFile.fromFile(e.value, filename: _nom(e.value))));
    }
    for (final chemin in fichiers) {
      form.files.add(MapEntry('fichiers', await MultipartFile.fromFile(chemin, filename: _nom(chemin))));
    }
    final res = await apiClient.postMultipart('$_base/${saisie.chemin}/', form, headers: {
      'X-Cle-Envoi': ?cle,
      if (saisieLe != null) 'X-Saisie-Le': dateHeureApi(saisieLe),
    });
    return res.data as Map<String, dynamic>;
  }

  static String _nom(String chemin) => chemin.split(RegExp(r'[/\\]')).last;
}

/// Remplaçable dans les tests
MobileService mobileService = MobileService();
