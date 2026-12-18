// Google Places over HTTP with keys restricted to the app.
import 'dart:convert';

import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/police_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart' show GeoPoint;
import 'package:advocate_sos/services/places_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final places = PlacesService.instance;
  late List<http.Request> seen;
  late http.Response Function(http.Request) reply;

  setUp(() {
    seen = [];
    places.httpClient = MockClient((r) async {
      seen.add(r);
      return reply(r);
    });
    PoliceService.instance.clearCache();
  });
  tearDown(() => places.configure(key: ''));

  http.Response json(Object o) => http.Response(jsonEncode(o), 200, headers: {'content-type': 'application/json; charset=utf-8'});

  test('Android and iOS calls identify the app', () async {
    reply = (_) => json({});
    places.configure(key: 'k', app: 'com.advo360.app', cert: 'AB12');
    await places.autocomplete('Kothrud');
    expect(seen.last.headers, containsPair('X-Android-Package', 'com.advo360.app'));
    expect(seen.last.headers, containsPair('X-Android-Cert', 'AB12'));
    expect(seen.last.headers, containsPair('X-Goog-Api-Key', 'k'));
    places.configure(key: 'k', app: 'com.advo360.app', ios: true);
    await places.autocomplete('Kothrud');
    expect(seen.last.headers, containsPair('X-Ios-Bundle-Identifier', 'com.advo360.app'));
    expect(seen.last.headers.containsKey('X-Android-Package'), isFalse);
  });

  test('one session token per search and pick; short text isn\'t sent', () async {
    places.configure(key: 'k');
    reply = (r) => r.method == 'GET' ? json({'location': {'latitude': 18.5, 'longitude': 73.8}}) : json({});
    await places.autocomplete('Ko');
    expect(seen, isEmpty);
    await places.autocomplete('Kot');
    await places.autocomplete('Koth');
    String token(http.Request r) => (jsonDecode(r.body) as Map)['sessionToken'] as String;
    final t = token(seen[0]);
    expect(token(seen[1]), t);
    final d = await places.details(const PlaceSuggestion(placeId: 'p1', primary: 'Kothrud'));
    expect((d!.name, d.lat), ('Kothrud', 18.5));
    expect(seen[2].url.queryParameters['sessionToken'], t);
    await places.autocomplete('Baner');
    expect(token(seen[3]), isNot(t));
  });

  test('police search asks for no phone; the number comes on tap, once', () async {
    places.configure(key: 'k');
    reply = (r) => r.url.path.endsWith(':searchNearby')
        ? json({'places': [{'id': 's1', 'displayName': {'text': 'Deccan'}, 'formattedAddress': 'Pune', 'location': {'latitude': 18.52, 'longitude': 73.85}}]})
        : json({'nationalPhoneNumber': '020 1234'});
    final s = (await PoliceService.instance.nearby(const GeoPoint(18.52, 73.85))).single;
    expect(seen.single.headers['X-Goog-FieldMask'], isNot(contains('hone')));
    expect(await PoliceService.instance.phone(s), '020 1234');
    expect(await PoliceService.instance.phone(s), '020 1234');
    expect(seen, hasLength(2));
    expect(seen.last.headers['X-Goog-FieldMask'], 'nationalPhoneNumber');
  });

  test('a refused key is an error, not an empty list', () async {
    places.configure(key: 'k');
    reply = (_) => http.Response('{"error":{}}', 403);
    await expectLater(places.autocomplete('Kothrud'), throwsA(isA<ApiException>()));
  });
}
