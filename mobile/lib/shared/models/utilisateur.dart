// lib/shared/models/utilisateur.dart

import '../../core/config.dart';

/// URL absolue d'un fichier servi par Django (avatar…)
String? urlAbsolue(String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  return '${AppConfig.serverUrl}${url.startsWith('/') ? '' : '/'}$url';
}

/// Utilisateur connecté, tel que renvoyé par /auth/me/
/// (UserSerializer côté Django).
class AuthUser {
  final String id;
  final String email;
  final String prenom;
  final String nom;
  final String? telephone;
  final String? avatarUrl;

  /// Rôle : code technique (super_admin, gestionnaire, chauffeur…) et libellé
  final String? roleCode;
  final String? roleNom;

  /// Agence de rattachement
  final String? agenceId;
  final String? agenceNom;
  final String? agenceCode;

  /// Mot de passe provisoire (accès créé par le gestionnaire) : à remplacer
  /// avant d'utiliser l'application
  final bool doitChangerMdp;

  const AuthUser({
    required this.id,
    required this.email,
    required this.prenom,
    required this.nom,
    this.telephone,
    this.avatarUrl,
    this.roleCode,
    this.roleNom,
    this.agenceId,
    this.agenceNom,
    this.agenceCode,
    this.doitChangerMdp = false,
  });

  String get nomComplet => '$prenom $nom'.trim();

  /// Prénom pour l'accueil (« Bonjour Koffi ») ; e-mail à défaut
  String get prenomAffiche =>
      prenom.trim().isNotEmpty ? prenom.trim() : email.split('@').first;

  /// Initiales (prénom puis nom) : « Koffi YAO » → « KY »
  String get initiales {
    final lettres = [prenom, nom]
        .where((m) => m.trim().isNotEmpty)
        .map((m) => m.trim()[0].toUpperCase())
        .join();
    return lettres.isNotEmpty
        ? lettres
        : (email.isNotEmpty ? email[0].toUpperCase() : 'U');
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final role = json['role_detail'];
    final agence = json['agence_detail'];
    String? texte(dynamic v) => v == null || '$v'.isEmpty ? null : '$v';
    return AuthUser(
      id: '${json['id']}',
      email: json['email'] ?? '',
      prenom: json['first_name'] ?? '',
      nom: json['last_name'] ?? '',
      telephone: texte(json['telephone']),
      avatarUrl: urlAbsolue(texte(json['avatar'])),
      roleCode: role is Map ? texte(role['code']) : null,
      roleNom: role is Map ? texte(role['nom']) : null,
      agenceId: texte(json['agence']),
      agenceNom: agence is Map ? texte(agence['nom']) : null,
      agenceCode: agence is Map ? texte(agence['code']) : null,
      doitChangerMdp: json['doit_changer_mdp'] == true,
    );
  }

  /// Même profil, indicateur « mot de passe provisoire » changé
  AuthUser avecMotDePasseProvisoire(bool provisoire) => AuthUser(
        id: id,
        email: email,
        prenom: prenom,
        nom: nom,
        telephone: telephone,
        avatarUrl: avatarUrl,
        roleCode: roleCode,
        roleNom: roleNom,
        agenceId: agenceId,
        agenceNom: agenceNom,
        agenceCode: agenceCode,
        doitChangerMdp: provisoire,
      );
}
