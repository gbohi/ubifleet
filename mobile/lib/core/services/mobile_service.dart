// lib/core/services/mobile_service.dart
//
// Appels à l'API mobile : le serveur ne renvoie que les saisies de
// l'utilisateur connecté et impose son nom de chauffeur.

import 'package:dio/dio.dart';
import '../../shared/models/mobile.dart';
import '../api/api_client.dart';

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

class MobileService {
  static const _base = '/mobile';

  Future<Accueil> accueil() async =>
      Accueil.fromJson((await apiClient.get('$_base/accueil/')).data as Map<String, dynamic>);

  Future<Referentiels> referentiels() async =>
      Referentiels.fromJson((await apiClient.get('$_base/referentiels/')).data as Map<String, dynamic>);

  Future<List<VehiculeCourt>> vehicules(String recherche) async {
    final res = await apiClient.get('$_base/vehicules/', params: {'search': recherche});
    return (res.data as List).map((e) => VehiculeCourt.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ContexteVehicule> contexte(String vehiculeId) async => ContexteVehicule.fromJson(
      (await apiClient.get('$_base/vehicules/$vehiculeId/contexte/')).data as Map<String, dynamic>);

  Future<Page> liste(Saisie saisie, {int page = 1}) async =>
      Page.fromJson((await apiClient.get('$_base/${saisie.chemin}/', params: {'page': page})).data);

  /// Envoi d'une saisie (multipart : photos et documents joints).
  Future<Map<String, dynamic>> envoyer(Saisie saisie, Map<String, dynamic> champs,
      {Map<String, String> fichiersUniques = const {}, List<String> fichiers = const []}) async {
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
    final res = await apiClient.postMultipart('$_base/${saisie.chemin}/', form);
    return res.data as Map<String, dynamic>;
  }

  static String _nom(String chemin) => chemin.split(RegExp(r'[/\\]')).last;
}

/// Remplaçable dans les tests
MobileService mobileService = MobileService();
