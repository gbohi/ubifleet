// lib/core/format.dart
//
// Formats d'affichage (français) et d'envoi au serveur.

import 'package:intl/intl.dart';

final _milliers = NumberFormat.decimalPattern('fr_FR');

String km(num? valeur) => valeur == null ? '—' : '${_milliers.format(valeur)} km';
String fcfa(num? valeur) => valeur == null ? '—' : '${_milliers.format(valeur.round())} F';
String nombre(num? valeur) => valeur == null ? '—' : _milliers.format(valeur);
String litres(num? valeur) =>
    valeur == null ? '—' : '${NumberFormat('#,##0.##', 'fr_FR').format(valeur)} L';

/// Nom saisi en majuscules remis en forme : « KOUASSI FLORENT » → « Kouassi Florent »
String nomPropre(String nom) => nom
    .split(RegExp(r'(?<=[\s-])|(?=[\s-])'))
    .map((m) => m.length > 1 && m == m.toUpperCase() ? m[0] + m.substring(1).toLowerCase() : m)
    .join();

/// « Aujourd'hui », « Hier » ou « lun. 15 déc. »
String jour(DateTime? d) {
  if (d == null) return '—';
  final maintenant = DateTime.now();
  final aujourdhui = DateTime(maintenant.year, maintenant.month, maintenant.day);
  final ce = DateTime(d.year, d.month, d.day);
  final ecart = aujourdhui.difference(ce).inDays;
  if (ecart == 0) return "Aujourd'hui";
  if (ecart == 1) return 'Hier';
  return DateFormat(ce.year == aujourdhui.year ? 'EEE d MMM' : 'd MMM y', 'fr_FR').format(ce);
}

String dateCourte(DateTime d) => DateFormat('dd/MM/yyyy', 'fr_FR').format(d);
String heure(DateTime d) => DateFormat('HH:mm', 'fr_FR').format(d);

/// Envoi au serveur
String dateApi(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String heureApi(DateTime d) => DateFormat('HH:mm').format(d);
String dateHeureApi(DateTime d) => d.toUtc().toIso8601String();

/// Lecture des valeurs du serveur
DateTime? lireDate(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
num? lireNombre(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}');

/// Date (« 2026-12-19 ») et heure (« 07:38:00 ») séparées → DateTime local
DateTime? lireDateHeure(dynamic date, dynamic heure) {
  final d = DateTime.tryParse('${date ?? ''}');
  if (d == null) return null;
  final h = '${heure ?? ''}'.split(':');
  if (h.length < 2) return d;
  return DateTime(d.year, d.month, d.day, int.tryParse(h[0]) ?? 0, int.tryParse(h[1]) ?? 0);
}

String jourHeure(DateTime? d) => d == null ? '—' : '${jour(d)} · ${heure(d)}';
