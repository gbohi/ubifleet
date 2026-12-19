// lib/core/services/position_service.dart
//
// Position GPS du téléphone et adresse lisible (si le système sait la donner).

import 'dart:ui' show Locale;

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class PositionTrouvee {
  final double latitude;
  final double longitude;
  final String? adresse;
  const PositionTrouvee(this.latitude, this.longitude, this.adresse);
}

class PositionIndisponible implements Exception {
  final String message;
  const PositionIndisponible(this.message);
  @override
  String toString() => message;
}

class PositionService {
  Future<PositionTrouvee> positionActuelle() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const PositionIndisponible('Activez la localisation du téléphone.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const PositionIndisponible("L'application n'a pas l'autorisation d'utiliser votre position.");
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
    );
    return PositionTrouvee(p.latitude, p.longitude, await _adresse(p.latitude, p.longitude));
  }

  Future<String?> _adresse(double lat, double lon) async {
    try {
      final lieux = await Geocoding(locale: const Locale('fr', 'FR')).placemarkFromCoordinates(lat, lon);
      if (lieux.isEmpty) return null;
      final l = lieux.first;
      final morceaux = <String>{
        for (final m in [l.street, l.subLocality, l.locality])
          if (m != null && m.trim().isNotEmpty) m.trim(),
      };
      return morceaux.isEmpty ? null : morceaux.join(', ');
    } catch (_) {
      return null; // pas de géocodeur ou pas de réseau : les coordonnées suffisent
    }
  }
}

final positionService = PositionService();
