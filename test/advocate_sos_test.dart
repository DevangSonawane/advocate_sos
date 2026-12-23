// Advocates raise SOS too (guide 11a).
import 'dart:convert';

import 'package:advocate_sos/core/ui.dart' show SlideAction, apiErrorText;
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/sos_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/advocate/advocate_shell.dart';
import 'package:advocate_sos/features/sos/incoming_sos_screen.dart';
import 'package:advocate_sos/features/sos/responder_hub_screen.dart';
import 'package:advocate_sos/features/sos/sos_active_screen.dart';
import 'package:advocate_sos/features/sos/sos_countdown_screen.dart';
import 'package:advocate_sos/features/sos/sos_history_screen.dart';
import 'package:advocate_sos/features/sos/sos_screen.dart';
import 'package:advocate_sos/features/sos/sos_settings_screen.dart';
import 'package:advocate_sos/services/push_service.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/services/sos_runtime.dart';
import 'package:advocate_sos/state/nav.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:advocate_sos/core/widgets/geo_map.dart';
import 'package:advocate_sos/core/widgets/live_map.dart';
import 'package:advocate_sos/features/sos/sos_map.dart';
import 'package:advocate_sos/services/location_service.dart';
import 'package:advocate_sos/services/places_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final log = <String>[];

  /// The strict server: own open → incoming empty, accept 409 even when
  /// I had accepted before.
  var ownOpen = false;
  String? mine; // my status on the colleague's SOS 'c1'
  var briefGone = false;
  var type = 'advocate';

  http.Response json(int code, Object? body) => http.Response(body == null ? '' : jsonEncode(body), code, headers: {'content-type': 'application/json; charset=utf-8'});
  String now() => DateTime.now().toUtc().toIso8601String();
  Map<String, Object?> inc(String id, String role, String status) => {
        'id': id, 'code': 'SOS-$id', 'status': status, 'category': 'A', 'band': 2, 'myRole': role, 'requesterType': role == 'requester' ? 'advocate' : type,
        'createdAt': now(), 'activatedAt': now(), 'countdownEndsAt': DateTime.now().toUtc().add(const Duration(minutes: 5)).toIso8601String(),
        'counts': {'notified': 3, 'seen': 0, 'accepted': 0, 'reached': 0},
        'responders': [if (role == 'responder') {'id': 'me', 'name': 'Me', 'status': mine}],
        'chatThreadId': 'th', 'lastLocation': {'lat': 18.5, 'lng': 73.8}, 'videoAvailable': false,
      };
  Map<String, Object?> brief() => {'incidentId': 'c1', 'category': 'A', 'requesterType': type, 'distanceKm': 1, 'raisedAt': now(), 'status': 'active', 'acceptedCount': 0, 'myStatus': mine ?? 'notified'};
  http.Response err(int s, String code, String m) => json(s, {'error': {'code': code, 'message': m}});

  void signIn({String status = 'verified', String role = 'advocate'}) => Session.instance.setUser(AppUser.fromJson({'id': 'me', 'fullName': 'Asha', 'role': role, 'advocateStatus': role == 'advocate' ? status : null}));

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    log.clear();
    ownOpen = false;
    mine = null;
    briefGone = false;
    type = 'advocate';
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    SosService.instance.apiOverride = ApiClient(tokens: tokens, baseUrl: 'https://x', client: MockClient((r) async {
      final p = r.url.path.replaceFirst('/v1/sos', '');
      log.add('${r.method} $p${r.url.queryParameters['role'] == null ? '' : ' ${r.url.queryParameters['role']}'}');
      switch ('${r.method} $p') {
        case 'POST ':
          expect(r.headers['X-Refresh-Token'], 'rt');
          expect(r.headers['Idempotency-Key'], isNotEmpty);
          ownOpen = true;
          return json(201, {'incident': inc('own', 'requester', 'countdown'), 'preview': {'advocatesInRange': 2, 'contacts': 0}});
        case 'GET /active':
          return ownOpen ? json(200, {'incident': inc('own', 'requester', 'active')}) : json(204, null);
        case 'GET /own':
          return json(200, {'incident': inc('own', 'requester', ownOpen ? 'active' : 'resolved')});
        case 'POST /own/resolve':
          ownOpen = false;
          return json(200, {'incident': inc('own', 'requester', 'resolved')});
        case 'POST /own/cancel':
          ownOpen = false;
          return json(204, null);
        case 'GET /own/report':
          return json(200, {'summary': {'code': 'SOS-own', 'category': 'A', 'status': 'resolved'}});
        case 'GET /incoming':
          return json(200, {'items': [if (!ownOpen) brief()], 'nextCursor': null});
        case 'GET /c1':
          return mine == null ? err(404, 'NOT_FOUND', 'x') : json(200, {'incident': inc('c1', 'responder', 'responding')});
        case 'GET /c1/brief':
          return briefGone ? err(404, 'NOT_FOUND', 'x') : json(200, brief());
        case 'POST /c1/seen':
          return json(204, null);
        case 'POST /c1/accept':
          if (ownOpen) return err(409, 'SOS_OWN_ACTIVE', 'You have your own open SOS. End it before accepting another.');
          mine ??= 'accepted';
          return json(200, {'responder': {'id': 'me', 'name': 'Me', 'status': mine}, 'requester': {'id': 'r', 'name': 'Rohan'}, 'exactLocation': {'lat': 18.5, 'lng': 73.8}, 'chatThreadId': 'th'});
        case 'POST /c1/status':
          mine = (jsonDecode(r.body) as Map)['status'] as String;
          return json(200, {'responder': {'id': 'me', 'name': 'Me', 'status': mine}});
        case 'POST /c1/withdraw':
          mine = 'withdrawn';
          return json(204, null);
        case 'GET /settings':
          return json(200, {'countdownSec': 5, 'defaultCategory': 'A'});
        case 'GET /contacts':
          return json(200, {'items': <Object>[]});
        case 'GET /history':
          final raised = r.url.queryParameters['role'] == 'raised';
          return json(200, {
            'stats': {'raised': 1, 'responded': 1},
            'items': [
              if (raised) {'id': 'old', 'code': 'SOS-mine', 'category': 'A', 'status': 'resolved', 'resolution': 'marked_safe', 'createdAt': now()},
              if (!raised && mine != null) {'id': 'c1', 'code': 'SOS-c1', 'category': 'A', 'status': 'responding', 'myStatus': mine, 'createdAt': now()},
            ],
            'nextCursor': null,
          });
      }
      return err(404, 'NOT_FOUND', 'x');
    }));
  });
  tearDown(() {
    SosRuntime.instance.stop();
    SosService.instance.clear();
    SosService.instance.apiOverride = null;
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> app(WidgetTester t, [Widget home = const Scaffold(body: Text('Home'))]) async {
    t.view.physicalSize = const Size(1200, 3600);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: home));
    await settle(t);
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  Finder all(Type x) => find.byType(x, skipOffstage: false);
  Future<void> openOwn(WidgetTester t) async {
    ownOpen = true;
    await SosService.instance.active();
    await settle(t);
  }

  group('requesterType', () {
    test('read from the brief and the incident; client when missing', () {
      expect(SosBrief.fromJson(brief()).fromAdvocate, isTrue);
      expect(SosBrief.fromJson(brief()).copyWith(status: 'responding').requesterType, 'advocate');
      expect(SosBrief.fromJson({'incidentId': 'x'}).requesterType, 'client');
      expect(SosIncident.fromJson(inc('own', 'requester', 'active')).copyWith(status: 'responding').requesterType, 'advocate');
      expect(SosIncident.fromJson({'id': 'x'}).requesterType, 'client');
    });

    test('notification titles', () {
      expect(PushService.sosAlertTitle('advocate'), 'SOS nearby · Advocate');
      expect(PushService.sosAlertTitle('client'), 'SOS nearby');
    });

    testWidgets('the alert says a colleague needs help, without a name', (t) async {
      signIn();
      await app(t, const IncomingSosScreen(incidentId: 'c1'));
      expect(find.text('ADVOCATE'), findsOneWidget);
      expect(find.text('A colleague near you needs help'), findsOneWidget);
      expect(find.textContaining('Rohan'), findsNothing);
      // A status event must not lose it.
      RealtimeService.instance.handle('sos:status', {'incidentId': 'c1', 'status': 'responding', 'counts': {'accepted': 1}});
      await settle(t);
      expect(find.text('ADVOCATE'), findsOneWidget);
      await done(t);
    });

    testWidgets('a client\'s alert has no badge', (t) async {
      type = 'client';
      signIn();
      await app(t, const IncomingSosScreen(incidentId: 'c1'));
      expect(find.text('ADVOCATE'), findsNothing);
      expect(find.text('Someone near you needs help'), findsOneWidget);
      await done(t);
    });

    testWidgets('list of alerts has the badge', (t) async {
      signIn();
      await app(t, const Scaffold(body: ResponderHubScreen()));
      expect(find.text('Advocate'), findsOneWidget);
      expect(find.text('A colleague may be in danger'), findsOneWidget);
      await done(t);
    });
  });

  group('raising', () {
    for (final status in ['verified', 'pending', 'none', 'rejected']) {
      testWidgets('an advocate ($status) has the SOS button in the tab', (t) async {
        signIn(status: status);
        await app(t, const AdvocateShell(initial: 2));
        expect(find.byType(SosScreen), findsOneWidget);
        expect(find.text('HOLD 2 SEC'), findsOneWidget);
        expect(find.byType(ResponderHubScreen), findsNothing);
        await t.tap(find.textContaining('Respond').first);
        await settle(t);
        expect(find.byType(ResponderHubScreen), findsOneWidget);
        expect(find.byType(SosScreen), findsNothing);
        expect(find.textContaining('Only verified advocates can respond'), status == 'verified' ? findsNothing : findsOneWidget);
        await done(t);
      });
    }

    testWidgets('an own SOS is restored on start, before any alert', (t) async {
      signIn();
      ownOpen = true;
      await app(t);
      SosRuntime.instance.start();
      await settle(t);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      await SosRuntime.instance.catchUp();
      await settle(t);
      expect(all(IncomingSosScreen), findsNothing);
      expect(log, isNot(contains('GET /incoming')));
      await done(t);
    });

    testWidgets('unverified: restored too, and never asks for alerts', (t) async {
      signIn(status: 'pending');
      ownOpen = true;
      await app(t);
      await SosRuntime.instance.catchUp();
      await settle(t);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(log, isNot(contains('GET /incoming')));
      await done(t);
    });

    testWidgets('settings: countdown and the Available note, no "only clients"', (t) async {
      signIn(status: 'pending');
      await app(t, const SosSettingsScreen());
      expect(find.text('Cancel countdown'), findsOneWidget);
      expect(find.text('Receiving alerts'), findsOneWidget);
      expect(find.textContaining('Only clients'), findsNothing);
      await done(t);
    });
  });

  group('while my own SOS is open', () {
    test('own follows raise, cancel, resolve, end and sign-out', () async {
      signIn();
      final s = SosService.instance;
      await s.raise(location: const GeoPoint(18.5, 73.8));
      expect(s.own.value?.id, 'own');
      s.ownEnded('other');
      expect(s.own.value, isNotNull);
      await s.cancel('own');
      expect(s.own.value, isNull);
      await s.raise(location: const GeoPoint(18.5, 73.8));
      await s.resolve('own');
      expect(s.own.value, isNull);
      ownOpen = true;
      await s.active();
      expect(s.own.value, isNotNull);
      s.clear();
      expect(s.own.value, isNull);
    });

    test('a "nothing open" answer already on its way does not undo a raise', () async {
      signIn();
      final late = SosService.instance.active();
      await SosService.instance.raise(location: const GeoPoint(18.5, 73.8));
      await late;
      expect(SosService.instance.own.value?.id, 'own');
    });

    testWidgets('no alert from the socket or a push; they come back when it ends', (t) async {
      signIn();
      await app(t);
      SosRuntime.instance.start();
      await openOwn(t);
      RealtimeService.instance.handle('sos:incoming', {'incidentId': 'c1', 'requesterType': 'client'});
      expect(SosRuntime.instance.onPush({'type': 'sos.incoming', 'incidentId': 'c1'}), isTrue);
      await settle(t);
      expect(all(IncomingSosScreen), findsNothing);

      ownOpen = false;
      RealtimeService.instance.handle('sos:ended', {'incidentId': 'own', 'status': 'resolved', 'resolution': 'timed_out'});
      await settle(t);
      expect(find.byType(IncomingSosScreen), findsOneWidget);
      await done(t);
    });

    testWidgets('accept → SOS_OWN_ACTIVE: the message, no retry, a way to my SOS', (t) async {
      signIn();
      await app(t, const IncomingSosScreen(incidentId: 'c1'));
      ownOpen = true; // raised on another phone
      final knob = find.descendant(of: find.byType(SlideAction), matching: find.byType(GestureDetector));
      await t.timedDrag(knob, const Offset(700, 0), const Duration(milliseconds: 400));
      await settle(t);
      expect(find.text('You have your own open SOS. End it before accepting another.'), findsWidgets);
      expect(find.text('Slide to accept'), findsNothing);
      expect(find.text('Open my SOS'), findsOneWidget);
      expect(log.where((l) => l == 'POST /c1/accept'), hasLength(1));
      await t.tap(find.text('Open my SOS'));
      await settle(t);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await done(t);
    });

    testWidgets('the Respond side says alerts are paused', (t) async {
      signIn();
      await app(t, const Scaffold(body: ResponderHubScreen()));
      expect(find.text('A colleague may be in danger'), findsOneWidget);
      await openOwn(t);
      expect(find.textContaining('Alerts are paused while your own SOS is open'), findsOneWidget);
      expect(find.text('A colleague may be in danger'), findsNothing);
      ownOpen = false;
      await SosService.instance.active();
      await settle(t);
      expect(find.text('A colleague may be in danger'), findsOneWidget);
      await done(t);
    });

    test('error text', () => expect(apiErrorText(ApiException('SOS_OWN_ACTIVE', '')), 'You have your own open SOS. End it before accepting another.'));
  });

  group('a responder who raises their own', () {
    testWidgets('own SOS on top; the other is in My responses, once, and still works', (t) async {
      signIn();
      mine = 'accepted';
      await app(t);
      SosRuntime.instance.start();
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const IncomingSosScreen(incidentId: 'c1')));
      await settle(t);
      expect(find.text('I need help too'), findsOneWidget);
      expect(find.text('You raised your own SOS'), findsNothing);

      final raised = await SosService.instance.raise(location: const GeoPoint(18.5, 73.8));
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => SosActiveScreen(incident: SosIncident.fromJson(inc('own', 'requester', 'active')))));
      await settle(t);
      expect(raised.incident.isRequester, isTrue);
      expect(log, isNot(contains('POST /c1/withdraw')));
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(find.text('My responses'), findsOneWidget);
      expect(find.text('You raised your own SOS'), findsOneWidget);
      expect(find.text('My SOS'), findsNothing);

      // Opens on top, although accepting again answers 409 now.
      await t.tap(find.text('You\'re responding'));
      await settle(t);
      expect(all(IncomingSosScreen), findsOneWidget);
      expect(find.byType(IncomingSosScreen), findsOneWidget);
      expect(find.text('Rohan'), findsWidgets, reason: 'what accepting showed is kept');
      expect(find.text('You raised your own SOS'), findsOneWidget);
      expect(find.text('I need help too'), findsNothing);

      await t.tap(find.text('I\'m on my way'));
      await settle(t);
      await t.pump(const Duration(seconds: 9));
      await settle(t);
      expect(log, contains('POST /c1/status'));

      await t.tap(find.text('My SOS'));
      await settle(t);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(all(IncomingSosScreen), findsNothing);
      await done(t);
    });

    testWidgets('after a restart, with the brief gone too', (t) async {
      signIn();
      mine = 'on_the_way';
      briefGone = true;
      await app(t);
      await openOwn(t);
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const IncomingSosScreen(incidentId: 'c1')));
      await settle(t);
      expect(find.text('I\'ve reached'), findsOneWidget);
      expect(find.text('You raised your own SOS'), findsOneWidget);
      await done(t);
    });

    testWidgets('Withdraw on the banner: asks, withdraws, takes it off the list and the screens', (t) async {
      signIn();
      mine = 'accepted';
      await app(t);
      SosRuntime.instance.start();
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const IncomingSosScreen(incidentId: 'c1')));
      await settle(t);
      await openOwn(t);
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => SosActiveScreen(incident: SosIncident.fromJson(inc('own', 'requester', 'active')))));
      await settle(t);
      await t.tap(find.text('Withdraw'));
      await settle(t);
      expect(log, isNot(contains('POST /c1/withdraw')));
      await t.tap(find.text('Withdraw').last);
      await settle(t);
      expect(log, contains('POST /c1/withdraw'));
      expect(find.text('My responses'), findsNothing);
      expect(all(IncomingSosScreen), findsNothing);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      await done(t);
    });
  });

  group('map', () {
    setUp(() => PlacesService.instance.configure(key: 'k'));
    tearDown(() {
      PlacesService.instance.configure(key: '');
      LocationService.instance.last = null;
    });
    Widget map({GeoPoint? at}) => SosMap(at: at, padding: EdgeInsets.zero, drawn: const LiveMap());

    testWidgets('with a Maps key: never the drawn city; asks for location when unknown', (t) async {
      await app(t, Scaffold(body: map()));
      expect(find.byType(LiveMap), findsNothing);
      expect(find.text('Turn on location'), findsOneWidget);
      await done(t);
    });

    testWidgets('no map until its tab is opened', (t) async {
      final tab = ValueNotifier(0);
      await app(t, Scaffold(body: ValueListenableBuilder(valueListenable: tab, builder: (_, i, _) => IndexedStack(index: i, children: [const Text('Home'), map()]))));
      expect(all(GeoMap), findsNothing);
      tab.value = 1;
      await settle(t);
      expect(find.byType(GeoMap), findsOneWidget);
      await done(t);
    });

    testWidgets('without a key the drawn map stays', (t) async {
      PlacesService.instance.configure(key: '');
      await app(t, Scaffold(body: map()));
      expect(find.byType(LiveMap), findsOneWidget);
      await done(t);
    });
  });

  testWidgets('history has both tabs, and raised works for advocates', (t) async {
    signIn();
    await app(t, const SosHistoryScreen());
    expect(find.text('Raised'), findsWidgets);
    expect(find.text('Responded'), findsWidgets);
    expect(log, contains('GET /history responded'));
    await t.tap(find.text('Raised').first);
    await settle(t);
    expect(log, contains('GET /history raised'));
    expect(find.text('SOS-mine'), findsOneWidget);
    await done(t);
  });

  testWidgets('from the raise screen, history opens on Raised', (t) async {
    signIn();
    await app(t, const SosHistoryScreen(initialTab: 0));
    expect(find.text('SOS-mine'), findsOneWidget);
    expect(find.byType(SosCountdownScreen), findsNothing);
    await done(t);
  });
}
