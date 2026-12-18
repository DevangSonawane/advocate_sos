import 'dart:math' as math;

import '../../services/places_service.dart';
import '../../state/session.dart';
import 'sos_service.dart' show GeoPoint;

/// A police station from Google Places. The backend sends none.
class PoliceStation {
  const PoliceStation({required this.id, required this.name, required this.address, required this.lat, required this.lng, this.distanceKm});
  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;

  /// Worked out here, straight line from the user's GPS.
  final double? distanceKm;

  PoliceStation withDistance(double km) => PoliceStation(id: id, name: name, address: address, lat: lat, lng: lng, distanceKm: km);
}

/// Police stations near me, straight from Google Places (changelog, "Nearest
/// police station"). Searched only when the Police screen opens and kept for
/// 10 minutes; a phone number is fetched only when the user taps Call.
class PoliceService {
  PoliceService._();
  static final instance = PoliceService._();

  static const keepFor = Duration(minutes: 10);

  /// Search radius in metres: 5 km first, then 15 km when nothing is found.
  static const radii = [5000, 15000];

  /// Tests only: replaces the Google call.
  Future<List<PoliceStation>> Function(GeoPoint at, int radiusM)? searchOverride;

  List<PoliceStation>? _cached;
  GeoPoint? _cachedAt;
  DateTime? _cachedTime;

  /// Nearest first; empty when there is none within 15 km. [fresh] skips the
  /// cache. Moving more than 1 km away searches again.
  Future<List<PoliceStation>> nearby(GeoPoint at, {bool fresh = false}) async {
    final hit = _cached;
    if (!fresh && hit != null && DateTime.now().difference(_cachedTime!) < keepFor && km(at, _cachedAt!) < 1) return _sorted(hit, at);
    final search = searchOverride ?? (Session.instance.user == null && !PlacesService.instance.configured ? _demo : PlacesService.instance.policeNear);
    var found = const <PoliceStation>[];
    for (final r in radii) {
      found = await search(at, r);
      if (found.isNotEmpty) break;
    }
    _cached = found;
    _cachedAt = at;
    _cachedTime = DateTime.now();
    return _sorted(found, at);
  }

  /// Numbers already fetched, by place id. A null value = Google has none.
  final _phones = <String, String?>{};

  Future<String?> phone(PoliceStation s) async {
    if (_phones.containsKey(s.id)) return _phones[s.id];
    return _phones[s.id] = s.id.startsWith('demo-') ? _demoPhones[s.id] : await PlacesService.instance.phone(s.id);
  }

  static const _demoPhones = {'demo-1': '020 0000 0001', 'demo-2': '020 0000 0002'};

  void clearCache() {
    _cached = null;
    _phones.clear();
  }

  static List<PoliceStation> _sorted(List<PoliceStation> l, GeoPoint at) =>
      [for (final s in l) s.withDistance(km(at, GeoPoint(s.lat, s.lng)))]..sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));

  /// Great-circle distance in km.
  static double km(GeoPoint a, GeoPoint b) {
    double rad(double d) => d * math.pi / 180;
    final h = math.pow(math.sin(rad(b.lat - a.lat) / 2), 2) + math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(rad(b.lng - a.lng) / 2), 2);
    return 6371 * 2 * math.asin(math.min(1, math.sqrt(h)));
  }

  /// Sample stations for the signed-out demo without a Google key.
  static Future<List<PoliceStation>> _demo(GeoPoint at, int radiusM) async => [
        PoliceStation(id: 'demo-1', name: 'Shivajinagar Police Station', address: 'Shivajinagar, Pune, Maharashtra 411005', lat: at.lat + 0.006, lng: at.lng + 0.004),
        PoliceStation(id: 'demo-2', name: 'Deccan Gymkhana Police Station', address: 'Deccan Gymkhana, Pune, Maharashtra 411004', lat: at.lat - 0.011, lng: at.lng - 0.009),
        PoliceStation(id: 'demo-3', name: 'Kothrud Police Station', address: 'Kothrud, Pune, Maharashtra 411038', lat: at.lat - 0.018, lng: at.lng - 0.032),
      ];
}
