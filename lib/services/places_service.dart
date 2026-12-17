import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

/// Google Places (New) Autocomplete + Details, India only (guide M14 §14.b).
/// The key comes from `--dart-define=GOOGLE_MAPS_API_KEY=…` (sent separately;
/// use your own dev key until then). Without it, [configured] is false and
/// screens offer the area search instead.
class PlacesService {
  PlacesService._();
  static final instance = PlacesService._();

  static const apiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
  bool get configured => apiKey.isNotEmpty;

  final _http = http.Client();

  /// One session per search → pick, as Google bills it.
  String _session = const Uuid().v4();

  Future<List<PlaceSuggestion>> autocomplete(String input) async {
    if (!configured || input.trim().length < 2) return const [];
    final res = await _http.post(
      Uri.parse('https://places.googleapis.com/v1/places:autocomplete'),
      headers: {'Content-Type': 'application/json', 'X-Goog-Api-Key': apiKey},
      body: jsonEncode({'input': input.trim(), 'includedRegionCodes': ['in'], 'sessionToken': _session, 'languageCode': 'en'}),
    );
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(res.body) as Map<String, dynamic>;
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

  /// Lat/lng, place id and the locality for a picked suggestion.
  Future<PlaceDetails?> details(String placeId) async {
    if (!configured) return null;
    final res = await _http.get(
      Uri.parse('https://places.googleapis.com/v1/places/$placeId?sessionToken=$_session'),
      headers: {'X-Goog-Api-Key': apiKey, 'X-Goog-FieldMask': 'id,displayName,formattedAddress,location,addressComponents'},
    );
    _session = const Uuid().v4();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(res.body) as Map<String, dynamic>;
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

    final name = '${(j['displayName'] as Map?)?['text'] ?? ''}';
    final area = part(['sublocality_level_1', 'sublocality', 'neighborhood', 'locality']) ?? name;
    final city = part(['locality', 'administrative_area_level_3', 'administrative_area_level_2']);
    return PlaceDetails(placeId: '${j['id'] ?? placeId}', name: name, address: '${j['formattedAddress'] ?? ''}', lat: (loc['latitude'] as num).toDouble(), lng: (loc['longitude'] as num).toDouble(), area: area, city: city);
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
