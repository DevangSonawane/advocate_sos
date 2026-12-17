import 'dart:math' as math;

import 'api_client.dart';
import 'demo_backend.dart';
import 'sos_service.dart' show GeoPoint;
import '../../state/session.dart';

class PoliceStation {
  const PoliceStation({
    required this.id,
    required this.name,
    required this.division,
    required this.address,
    required this.phone,
    required this.controlRoomPhone,
    required this.shoName,
    required this.jurisdiction,
    required this.lat,
    required this.lng,
    this.distanceKm,
    this.open24x7 = true,
  });

  final String id;
  final String name;
  final String division;
  final String address;
  final String phone;
  final String controlRoomPhone;
  final String shoName;
  final String jurisdiction;
  final double lat;
  final double lng;
  final double? distanceKm;
  final bool open24x7;

  PoliceStation withDistance(double km) => PoliceStation(
        id: id,
        name: name,
        division: division,
        address: address,
        phone: phone,
        controlRoomPhone: controlRoomPhone,
        shoName: shoName,
        jurisdiction: jurisdiction,
        lat: lat,
        lng: lng,
        distanceKm: km,
        open24x7: open24x7,
      );

  factory PoliceStation.fromJson(Map<String, dynamic> j) => PoliceStation(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        division: '${j['division'] ?? 'Police Division'}',
        address: '${j['address'] ?? ''}',
        phone: '${j['phone'] ?? '112'}',
        controlRoomPhone: '${j['controlRoomPhone'] ?? '112'}',
        shoName: '${j['shoName'] ?? 'Duty Officer'}',
        jurisdiction: '${j['jurisdiction'] ?? ''}',
        lat: (j['lat'] as num?)?.toDouble() ?? 18.5204,
        lng: (j['lng'] as num?)?.toDouble() ?? 73.8567,
        distanceKm: (j['distanceKm'] as num?)?.toDouble(),
        open24x7: j['open24x7'] as bool? ?? true,
      );
}

/// Fetches nearest Police Administration stations (`GET /v1/police-stations/nearby`)
/// with local distance calculation & mock fallback when offline or unimplemented.
class PoliceService {
  PoliceService._();
  static final instance = PoliceService._();

  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  Future<List<PoliceStation>> nearby({GeoPoint? location, String? query}) async {
    try {
      if (Session.instance.user != null || apiOverride != null) {
        final j = await api.get('/v1/police-stations/nearby', query: {
          if (location != null) 'lat': '${location.lat}',
          if (location != null) 'lng': '${location.lng}',
          if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        });
        final items = j?['items'] as List? ?? const [];
        if (items.isNotEmpty) {
          return [for (final x in items) PoliceStation.fromJson((x as Map).cast<String, dynamic>())];
        }
      }
    } catch (_) {
      // Fall back to mock police stations below.
    }

    final origin = location ?? const GeoPoint(18.5308, 73.8475);
    final q = query?.trim().toLowerCase() ?? '';
    final list = [
      for (final s in _mockStations)
        if (q.isEmpty ||
            s.name.toLowerCase().contains(q) ||
            s.address.toLowerCase().contains(q) ||
            s.division.toLowerCase().contains(q) ||
            s.jurisdiction.toLowerCase().contains(q))
          s.withDistance(_haversineKm(origin.lat, origin.lng, s.lat, s.lng)),
    ]..sort((a, b) => (a.distanceKm ?? 999).compareTo(b.distanceKm ?? 999));
    return list;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.sin(dLon / 2) * math.sin(dLon / 2);
    final km = r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return (km * 10).round() / 10;
  }

  static const _mockStations = [
    PoliceStation(
      id: 'ps-shivajinagar',
      name: 'Shivajinagar Police Station',
      division: 'Zone 1 · Pune City Police',
      address: 'Near District Court Gate 2, Shivajinagar, Pune 411005',
      phone: '020-25536262',
      controlRoomPhone: '112',
      shoName: 'Sr. PI Chandrakant Jadhav',
      jurisdiction: 'District Court, JMFC, Deccan & JM Road',
      lat: 18.5314,
      lng: 73.8446,
    ),
    PoliceStation(
      id: 'ps-deccan',
      name: 'Deccan Gymkhana Police Station',
      division: 'Zone 1 · Pune City Police',
      address: 'Bhandarkar Road, Deccan Gymkhana, Pune 411004',
      phone: '020-25674411',
      controlRoomPhone: '112',
      shoName: 'Sr. PI Girish Dighavkar',
      jurisdiction: 'Deccan, FC Road, Law College Road',
      lat: 18.5196,
      lng: 73.8412,
    ),
    PoliceStation(
      id: 'ps-kothrud',
      name: 'Kothrud Police Station',
      division: 'Zone 3 · Pune City Police',
      address: 'Paud Road, Near Karve Statue, Kothrud, Pune 411038',
      phone: '020-25382111',
      controlRoomPhone: '112',
      shoName: 'Sr. PI Sandeep Deshmane',
      jurisdiction: 'Kothrud, Karve Nagar, Warje border',
      lat: 18.5074,
      lng: 73.8077,
    ),
    PoliceStation(
      id: 'ps-lashkar',
      name: 'Lashkar (Camp) Police Station',
      division: 'Zone 2 · Pune City Police',
      address: 'MG Road, Camp, Pune 411001',
      phone: '020-26345100',
      controlRoomPhone: '112',
      shoName: 'Sr. PI Ashok Kadam',
      jurisdiction: 'Camp, Family Court, MG Road',
      lat: 18.5162,
      lng: 73.8794,
    ),
    PoliceStation(
      id: 'ps-cyber',
      name: 'Pune Cyber Crime Police Station',
      division: 'Crime Branch · Pune Police Commissionerate',
      address: 'Police Commissionerate Campus, Camp, Pune 411001',
      phone: '020-29710097',
      controlRoomPhone: '1930',
      shoName: 'PI Meenal Patil',
      jurisdiction: 'Online fraud, cyber & financial offences',
      lat: 18.5228,
      lng: 73.8762,
    ),
  ];
}
