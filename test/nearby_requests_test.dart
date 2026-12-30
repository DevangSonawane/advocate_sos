import 'dart:convert';

import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/open_request_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/advocate/home_screen.dart';
import 'package:advocate_sos/features/cases/client_requests_screen.dart';
import 'package:advocate_sos/services/availability_tracker.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A client's new request reaches an advocate whose screen is already open.
void main() {
  final asked = <Uri>[];
  var posted = <int>[], fail = 0;

  Map<String, dynamic> request(int i, {int km = 3}) => {
        'id': 'r$i', 'matterType': 'civil', 'description': 'Request number $i', 'areaText': 'Shivajinagar', 'urgency': 'today', 'preferredMode': 'call', 'distanceKm': km,
        'postedAt': '2026-12-30T08:00:00Z', 'expiresAt': '2027-12-31T08:00:00Z', 'status': 'open', 'acceptCount': 0, 'maxAccepts': 3, 'costCredits': 1, 'myState': 'new',
      };

  setUp(() {
    asked.clear();
    posted = [];
    fail = 0;
    DemoBackend.instance.reset();
    Session.instance.setRole(Role.advocate);
    OpenRequestService.instance.apiOverride = ApiClient(
      tokens: TokenStore()
        ..accessToken = 'x'
        ..accessExpiresAt = DateTime(2100),
      client: MockClient((r) async {
        asked.add(r.url);
        if (fail != 0) return http.Response(jsonEncode({'error': {'code': fail == 403 ? 'ADVOCATE_NOT_VERIFIED' : 'INTERNAL', 'message': 'x'}}), fail);
        return http.Response(jsonEncode({'items': [for (final i in posted) request(i)], 'nextCursor': null, 'total': posted.length, 'creditBalance': 5, 'locationNeeded': false}), 200);
      }),
    );
  });
  tearDown(() => OpenRequestService.instance.apiOverride = null);

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await settle(t);
  }

  for (final (name, screen) in [('Home', Scaffold(body: HomeScreen(onNavigate: (_) {}))), ('the list', const ClientRequestsScreen())]) {
    testWidgets('$name shows a new request within a minute, by itself', (t) async {
      await open(t, screen);
      expect(find.textContaining('Request number 1'), findsNothing);
      posted = [1];
      await t.pump(const Duration(seconds: 61));
      await settle(t);
      expect(find.textContaining('Request number 1'), findsOneWidget);
    });

    for (final event in ['open_request:nearby', AvailabilityTracker.placeChanged, 'connect']) {
      testWidgets('$name reloads at once on $event', (t) async {
        await open(t, screen);
        posted = [1];
        RealtimeService.instance.handle(event, {});
        await settle(t);
        expect(find.textContaining('Request number 1'), findsOneWidget);
      });
    }
  }

  testWidgets('a quiet refresh that fails keeps the list', (t) async {
    posted = [1];
    await open(t, const ClientRequestsScreen());
    fail = 500;
    await t.pump(const Duration(seconds: 61));
    await settle(t);
    expect(find.textContaining('Request number 1'), findsOneWidget);
  });

  testWidgets('nothing near: says where it looked and looks further', (t) async {
    await open(t, const ClientRequestsScreen());
    expect(find.text('Within 10 km of your chamber'), findsOneWidget);
    await t.tap(find.text('Look within 25 km'));
    await settle(t);
    expect(asked.last.queryParameters['radiusKm'], '25');
    expect(find.text('Within 25 km of your chamber'), findsOneWidget);
    expect(find.text('Look within 25 km'), findsNothing);
  });

  testWidgets('Home tells a failure apart from not being verified', (t) async {
    fail = 500;
    await open(t, Scaffold(body: HomeScreen(onNavigate: (_) {})));
    expect(find.text('Couldn\'t load client requests'), findsOneWidget);
    fail = 0;
    posted = [1];
    await t.tap(find.text('Couldn\'t load client requests'));
    await settle(t);
    expect(find.textContaining('Request number 1'), findsOneWidget);

    fail = 403;
    await t.pumpWidget(const SizedBox());
    await open(t, Scaffold(body: HomeScreen(onNavigate: (_) {})));
    expect(find.text('Available once your enrolment is verified'), findsOneWidget);
  });
}
