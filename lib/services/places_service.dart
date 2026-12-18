import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../data/api/api_error.dart';
import '../data/api/police_service.dart';
import '../data/api/sos_service.dart' show GeoPoint;

/// Google Maps setup and Places API (New) over HTTP, India only.
///
/// The key lives in uncommitted files (`android/secrets.properties`,
/// `ios/Flutter/Secrets.xcconfig`) and comes from the native side with the
/// app's identity. The keys are restricted to the app, so every call carries
/// that identity in headers; Google refuses it otherwise. Without a key,
/// [configured] is false: screens offer area search and the drawn map.
class PlacesService {
  PlacesService._();
  static final instance = PlacesService._();

  String _key = '';
  Map<String, String> _identity = const {};
  bool get configured => _key.isNotEmpty;

  /// Reads the key at startup. Never throws.
  Future<void> init() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      final c = await const MethodChannel('advo360/maps').invokeMapMethod<String, String?>('config');
      configure(key: c?['key'] ?? '', app: c?['app'] ?? '', cert: c?['cert'], ios: Platform.isIOS);
    } catch (e) {
      debugPrint('Maps setup failed: $e');
    }
  }

  @visibleForTesting
  void configure({required String key, String app = '', String? cert, bool ios = false}) {
    _key = key.trim();
    _identity = ios ? {'X-Ios-Bundle-Identifier': app} : {'X-Android-Package': app, 'X-Android-Cert': ?cert};
  }

  /// Set in tests to use a fake client.
  http.Client httpClient = http.Client();

  /// One session per search → pick, as Google bills it.
  String _session = const Uuid().v4();

  /// Call when a search screen opens, so an abandoned search isn't continued.
  void newSession() => _session = const Uuid().v4();

  /// [body] null = GET. Throws [ApiException] on any failure.
  Future<Map<String, dynamic>> _call(String path, {Map<String, dynamic>? body, String? fields}) async {
    if (!configured) throw ApiException('PLACES_UNAVAILABLE', 'Place search isn\'t set up in this build.');
    final url = Uri.parse('https://places.googleapis.com/v1/$path');
    final headers = {'X-Goog-Api-Key': _key, ..._identity, 'X-Goog-FieldMask': ?fields, if (body != null) 'Content-Type': 'application/json'};
    final http.Response res;
    try {
      res = await (body == null ? httpClient.get(url, headers: headers) : httpClient.post(url, headers: headers, body: jsonEncode(body))).timeout(const Duration(seconds: 12));
    } catch (_) {
      throw ApiException('NETWORK', 'Couldn\'t reach Google Maps. Check your internet and try again.');
    }
    final text = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) {
      // Google says here which restriction refused the key.
      if (kDebugMode) debugPrint('Places $path: ${res.statusCode} $text');
      throw ApiException('PLACES_UNAVAILABLE', 'Google Maps search isn\'t available right now.');
    }
    return (jsonDecode(text) as Map).cast<String, dynamic>();
  }

  Future<List<PlaceSuggestion>> autocomplete(String input) async {
    if (!configured || input.trim().length < 3) return const [];
    final j = await _call('places:autocomplete', body: {'input': input.trim(), 'includedRegionCodes': ['in'], 'sessionToken': _session, 'languageCode': 'en'});
    return [
      for (final s in (j['suggestions'] as List? ?? const []))
        if (s is Map && s['placePrediction'] is Map)
          PlaceSuggestion(
            placeId: '${s['placePrediction']['placeId']}',
            primary: '${(s['placePrediction']['structuredFormat'] as Map?)?['mainText']?['text'] ?? s['placePrediction']['text']?['text'] ?? ''}',
            secondary: '${(s['placePrediction']['structuredFormat'] as Map?)?['secondaryText']?['text'] ?? ''}',
          ),
    ];
  }

  /// Up to 10 police stations within [radiusM] of [at], nearest first. No
  /// phone numbers: that field costs more, see [phone].
  Future<List<PoliceStation>> policeNear(GeoPoint at, int radiusM) async => policeFromJson(
        await _call('places:searchNearby', body: policeSearchBody(at, radiusM), fields: 'places.id,places.displayName,places.formattedAddress,places.location'),
      );

  /// A place's phone number, or null when Google has none. Only call this
  /// when the user taps a station.
  Future<String?> phone(String placeId) async => (await _call('places/$placeId', fields: 'nationalPhoneNumber'))['nationalPhoneNumber'] as String?;

  static Map<String, dynamic> policeSearchBody(GeoPoint at, int radiusM) => {
        'includedTypes': ['police'],
        'maxResultCount': 10,
        'rankPreference': 'DISTANCE',
        'locationRestriction': {
          'circle': {
            'center': {'latitude': at.lat, 'longitude': at.lng},
            'radius': radiusM,
          },
        },
      };

  static List<PoliceStation> policeFromJson(Object? body) => [
        for (final p in ((body is Map ? body['places'] : null) as List? ?? const []))
          if (p is Map && p['location'] is Map)
            PoliceStation(
              id: '${p['id']}',
              name: '${(p['displayName'] as Map?)?['text'] ?? 'Police station'}',
              address: '${p['formattedAddress'] ?? ''}',
              lat: ((p['location'] as Map)['latitude'] as num).toDouble(),
              lng: ((p['location'] as Map)['longitude'] as num).toDouble(),
            ),
      ];

  /// Lat/lng and the locality for a picked suggestion. Ends the session. The
  /// name comes from the suggestion, as asking Google for it costs more.
  Future<PlaceDetails?> details(PlaceSuggestion s) async {
    final Map<String, dynamic> j;
    try {
      j = await _call('places/${s.placeId}?sessionToken=$_session', fields: 'id,formattedAddress,location,addressComponents');
    } finally {
      newSession();
    }
    final loc = j['location'] as Map?;
    if (loc == null) return null;
    String? part(List<String> types) {
      for (final t in types) {
        for (final c in (j['addressComponents'] as List? ?? const [])) {
          if (c is Map && (c['types'] as List? ?? const []).contains(t)) return '${c['longText'] ?? c['shortText']}';
        }
      }
      return null;
    }

    final name = s.primary;
    final area = part(['sublocality_level_1', 'sublocality', 'neighborhood', 'locality']) ?? name;
    final city = part(['locality', 'administrative_area_level_3', 'administrative_area_level_2']);
    return PlaceDetails(placeId: '${j['id'] ?? s.placeId}', name: name, address: '${j['formattedAddress'] ?? ''}', lat: (loc['latitude'] as num).toDouble(), lng: (loc['longitude'] as num).toDouble(), area: area, city: city);
  }
}

class PlaceSuggestion {
  const PlaceSuggestion({required this.placeId, required this.primary, this.secondary = ''});
  final String placeId;
  final String primary;
  final String secondary;
}

class PlaceDetails {
  const PlaceDetails({required this.placeId, required this.name, required this.address, required this.lat, required this.lng, required this.area, this.city});
  final String placeId;
  final String name;
  final String address;
  final double lat;
  final double lng;

  /// Locality / sublocality, e.g. "Kothrud".
  final String area;

  /// e.g. "Pune".
  final String? city;
}
