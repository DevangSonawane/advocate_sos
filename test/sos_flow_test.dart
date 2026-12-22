// Suspended accounts, calls on top of their SOS, and who gets a Call button.
import 'dart:convert';

import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/auth_service.dart';
import 'package:advocate_sos/data/api/nearby_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/nearby/availability_card.dart';
import 'package:advocate_sos/features/notifications/deep_link.dart';
import 'package:advocate_sos/features/onboarding/suspended_screen.dart';
import 'package:advocate_sos/features/onboarding/welcome_screen.dart';
import 'package:advocate_sos/features/sos/incoming_sos_screen.dart';
import 'package:advocate_sos/features/sos/sos_active_screen.dart';
import 'package:advocate_sos/features/sos/sos_call_screen.dart';
import 'package:advocate_sos/features/sos/sos_widgets.dart';
import 'package:advocate_sos/services/availability_tracker.dart';
import 'package:advocate_sos/services/call_media.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/services/sos_runtime.dart';
import 'package:advocate_sos/state/nav.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_call_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final log = <String>[];
  var role = 'requester';
  var video = true;
  var accepted = 2;

  http.Response json(int code, Object? body) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});
  const suspended = {'error': {'code': 'ACCOUNT_SUSPENDED', 'message': 'Suspended for repeated false alerts.'}};

  Future<ApiClient> client(Future<http.Response> Function(http.Request r) f) async {
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    return ApiClient(tokens: tokens, baseUrl: 'https://x', client: MockClient(f));
  }

  Map<String, Object?> sos() => {
        'id': 'i1', 'code': 'SOS-1', 'status': accepted > 0 ? 'responding' : 'active', 'category': 'A', 'band': 2, 'myRole': role,
        'createdAt': DateTime.now().toUtc().toIso8601String(), 'activatedAt': DateTime.now().toUtc().toIso8601String(),
        'counts': {'notified': 3, 'seen': 2, 'accepted': accepted, 'reached': 0},
        'responders': [for (var i = 0; i < accepted; i++) {'id': 'adv-$i', 'name': 'Advocate $i', 'status': 'accepted', 'reachConfirmed': false}],
        'chatThreadId': 'th', 'lastLocation': {'lat': 18.5, 'lng': 73.8}, 'videoAvailable': video,
      };

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    CallMedia.create = FakeCallMedia.new;
    log.clear();
    role = 'requester';
    video = true;
    accepted = 2;
    SosService.instance.apiOverride = await client((r) async {
      log.add('${r.method} ${r.url.path}');
      return switch (r.url.path) {
        '/v1/sos/active' => json(200, sos()),
        '/v1/sos/i1' => json(200, sos()),
        '/v1/sos/i1/brief' => json(200, {'incidentId': 'i1', 'category': 'A', 'distanceKm': 1, 'raisedAt': DateTime.now().toUtc().toIso8601String(), 'status': 'responding', 'acceptedCount': 1, 'myStatus': 'accepted', 'band': 2}),
        '/v1/sos/i1/accept' => json(200, {'responder': {'id': 'me', 'name': 'Me', 'status': 'accepted'}, 'requester': {'id': 'r', 'name': 'Priya'}, 'exactLocation': {'lat': 18.5, 'lng': 73.8}, 'chatThreadId': 'th'}),
        '/v1/sos/i1/calls/c1/decline' => json(200, {'callId': 'c1', 'incidentId': 'i1', 'callerId': 'a', 'calleeId': 'b', 'status': 'declined', 'endReason': 'declined', 'videoAvailable': true}),
        '/v1/sos/i1/calls/c1' => json(200, {'callId': 'c1', 'incidentId': 'i1', 'callerId': 'a', 'calleeId': 'b', 'status': 'ringing', 'startedAt': DateTime.now().toUtc().toIso8601String(), 'videoAvailable': true}),
        _ => json(404, {'error': {'code': 'NOT_FOUND', 'message': 'x'}}),
      };
    });
  });
  tearDown(() {
    SosRuntime.instance.stop();
    SosService.instance.apiOverride = null;
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
    AuthService.instance.lastSuspended = null;
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> app(WidgetTester t, [Widget home = const Scaffold(body: Text('Home'))]) async {
    t.view.physicalSize = const Size(780, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: home));
    await settle(t);
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  const link = 'advo360://sos/i1/calls/c1';
  Finder all(Type x) => find.byType(x, skipOffstage: false);

  group('call on top of its SOS', () {
    testWidgets('tapped notification: SOS first, call on top, back to the SOS', (t) async {
      await app(t);
      openDeepLink(link);
      await settle(t);
      expect(find.byType(SosCallScreen), findsOneWidget);
      expect(all(SosActiveScreen), findsOneWidget);

      await t.tap(find.bySemanticsLabel('Decline'));
      await t.pump(const Duration(seconds: 5));
      await settle(t);
      expect(all(SosCallScreen), findsNothing);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Responders'), findsOneWidget);
      expect(find.byType(Call112Button), findsWidgets);
      await done(t);
    });

    testWidgets('something covers the SOS: the tap clears it, no second SOS', (t) async {
      await app(t);
      openDeepLink('advo360://sos/i1');
      await settle(t);
      navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Chat page'))));
      await settle(t);
      openDeepLink(link);
      openDeepLink(link);
      await settle(t);
      expect(all(SosCallScreen), findsOneWidget);
      expect(all(SosActiveScreen), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(t);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(find.text('Chat page', skipOffstage: false), findsNothing);
      await done(t);
    });

    testWidgets('cold start: restoring the SOS does not cover the call', (t) async {
      Session.instance.setUser(AppUser.fromJson(const {'id': 'b', 'fullName': 'Priya', 'role': 'client'}));
      await app(t);
      final restoring = SosRuntime.instance.restore();
      openDeepLink(link);
      await settle(t);
      await restoring;
      await settle(t);
      expect(all(SosActiveScreen), findsOneWidget);
      expect(find.byType(SosCallScreen), findsOneWidget);
      await done(t);
    });

    testWidgets('an advocate also lands on the SOS they accepted', (t) async {
      role = 'responder';
      await app(t);
      SosRuntime.instance.onPush({'type': 'sos.call', 'incidentId': 'i1', 'callId': 'c1'});
      await settle(t);
      expect(find.byType(SosCallScreen), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(t);
      expect(find.byType(IncomingSosScreen), findsOneWidget);
      expect(find.text('Navigate'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      await done(t);
    });
  });

  group('Call button', () {
    Future<void> requester(WidgetTester t) => app(t, SosActiveScreen(incident: SosIncident.fromJson(sos())));

    testWidgets('client: one per advocate who accepted, nothing starts by itself', (t) async {
      await requester(t);
      expect(find.bySemanticsLabel('Call Advocate 0'), findsOneWidget);
      expect(find.bySemanticsLabel('Call Advocate 1'), findsOneWidget);
      expect(find.text('Video unavailable. Use chat, or call 112 in danger.'), findsNothing);
      expect(log.where((l) => l.contains('/calls')), isEmpty);
      await done(t);
    });

    testWidgets('client: none before anyone accepts', (t) async {
      accepted = 0;
      await requester(t);
      expect(find.bySemanticsLabel(RegExp('^Call Advocate')), findsNothing);
      expect(find.text('Video unavailable. Use chat, or call 112 in danger.'), findsNothing);
      await done(t);
    });

    testWidgets('client: video down hides it; chat stays', (t) async {
      video = false;
      await requester(t);
      expect(find.bySemanticsLabel(RegExp('^Call Advocate')), findsNothing);
      expect(find.text('Video unavailable. Use chat, or call 112 in danger.'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      await done(t);
    });

    testWidgets('trusted contact: never', (t) async {
      role = 'contact';
      await requester(t);
      expect(find.bySemanticsLabel(RegExp('^Call Advocate')), findsNothing);
      await done(t);
    });

    testWidgets('advocate: after accepting, only while video is up', (t) async {
      role = 'responder';
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('Call'), findsOneWidget);
      expect(find.byType(SosCallScreen), findsNothing);
      expect(log.where((l) => l.contains('/calls')), isEmpty);

      video = false;
      RealtimeService.instance.handle('connect', {});
      await settle(t);
      expect(find.text('Call'), findsNothing);
      expect(find.text('Video unavailable. Use chat, or call 112 in danger.'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      await done(t);
    });
  });

  group('Available advocate', () {
    final t = AvailabilityTracker.instance;
    tearDown(() {
      t.signOut();
      NearbyService.instance.apiOverride = null;
    });

    testWidgets('no location: Home and the switch say alerts may not come', (tester) async {
      Session.instance.setUser(AppUser.fromJson(const {'id': 'a', 'fullName': 'Asha', 'role': 'advocate', 'advocateStatus': 'verified'}));
      var up = false;
      var on = true;
      NearbyService.instance.apiOverride = await client((r) async => up ? json(200, {'available': on, 'sosRadiusKm': 10, 'locationSharing': true, 'liveLocationFreshUntil': null}) : json(500, {'error': {'code': 'INTERNAL', 'message': 'x'}}));
      await app(tester, const Scaffold(body: Column(children: [SosReachNotice(), AvailabilityCard()])));
      expect(t.state, isNull);
      expect(find.text('SOS alerts may not reach you'), findsNothing);

      // Couldn't load at the start: opening the app again picks it up.
      up = true;
      t.resume();
      await settle(tester);
      expect(t.available, isTrue);
      expect(t.unreachable, isTrue);
      expect(find.text('SOS alerts may not reach you'), findsOneWidget);
      expect(find.text('On, but location is off: SOS alerts may not reach you'), findsOneWidget);

      // Switched off by choice: nothing to warn about.
      on = false;
      await t.load();
      await settle(tester);
      expect(find.text('SOS alerts may not reach you'), findsNothing);
      t.signOut();
      await done(tester);
    });
  });

  group('suspended account', () {
    test('any protected call, or renewing the login, reports it with the reason', () async {
      for (final expired in [false, true]) {
        String? reason;
        var ended = false;
        final api = await client((_) async => json(403, suspended));
        if (expired) api.tokens.accessExpiresAt = DateTime.now().subtract(const Duration(seconds: 1));
        api
          ..onSessionEnded = ((_) => ended = true)
          ..onSuspended = (e) => reason = suspensionReason(e);
        await expectLater(api.get('/v1/me'), throwsA(isA<ApiException>()));
        expect(reason, 'Suspended for repeated false alerts.');
        expect(ended, isFalse);
        expect(api.tokens.refreshToken, isNull);
      }
    });

    test('support email: address, id in the subject, details in the body', () {
      final m = supportMail(const SuspendedAccount(id: 'u-42', email: 'priya+a@example.com', phone: '+919876543210'));
      expect((m.scheme, m.path), ('mailto', 'advosos360@gmail.com'));
      expect(m.toString(), isNot(contains('+')), reason: 'mail apps show a raw + as it is, or as a space');
      expect(m.queryParameters['subject'], 'Account suspended – u-42');
      expect(m.queryParameters['body'], allOf(contains('User ID: u-42\r\n'), contains('Registered email: priya+a@example.com\r\n'), contains('Registered phone: +919876543210\r\n')));

      final typed = supportMail(const SuspendedAccount(phone: '9876543210'));
      expect(typed.queryParameters['subject'], 'Account suspended – 9876543210');
      expect(typed.queryParameters['body'], isNot(anyOf(contains('User ID'), contains('email:'), contains('null'))));
      expect(supportMail(null).queryParameters['subject'], 'Account suspended');
    });

    testWidgets('the id is kept from the session, also when signing in again', (t) async {
      AccountSuspendedScreen page() => t.widget(find.byType(AccountSuspendedScreen));
      final auth = AuthService.instance;
      addTearDown(() => auth.onSuspended = null);
      auth.onSuspended = (reason, account) => openSuspended(navigatorKey.currentState!, reason, account);
      await app(t);
      Session.instance.setUser(AppUser.fromJson(const {'id': 'u-42', 'fullName': 'Priya', 'role': 'client', 'email': 'priya@example.com', 'phone': '+919876543210'}));
      await auth.endSuspended('Why');
      await settle(t);
      expect(Session.instance.user, isNull);
      expect((page().account?.id, page().account?.email), ('u-42', 'priya@example.com'));

      final again = ApiException('ACCOUNT_SUSPENDED', 'Why', status: 403);
      openIfSuspended(t.element(find.byType(AccountSuspendedScreen)), again, phone: '9876543210');
      await settle(t);
      expect(page().account?.id, 'u-42');
      openIfSuspended(t.element(find.byType(AccountSuspendedScreen)), again, email: 'other@example.com');
      await settle(t);
      expect((page().account?.id, page().account?.email), (null, 'other@example.com'));
      await done(t);
    });

    testWidgets('signing in shows the reason and support, not a toast', (t) async {
      await app(t);
      final ctx = t.element(find.text('Home'));
      expect(openIfSuspended(ctx, ApiException('INVALID_CREDENTIALS', 'x')), isFalse);
      expect(openIfSuspended(ctx, ApiException('ACCOUNT_SUSPENDED', 'Suspended for repeated false alerts.', status: 403), email: 'priya@example.com'), isTrue);
      await settle(t);
      expect(find.text('Account suspended'), findsOneWidget);
      expect(find.text('Suspended for repeated false alerts.'), findsOneWidget);
      expect(find.text('Contact support'), findsOneWidget);
      expect(navigatorKey.currentState!.canPop(), isFalse);
      await t.tap(find.text('Use another account'));
      await settle(t);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await done(t);
    });
  });
}
