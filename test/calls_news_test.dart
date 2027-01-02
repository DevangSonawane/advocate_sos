// Guide 11v (SOS video calls) and 20c (legal news).
import 'dart:convert';

import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/sos_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/data/api/legal_news_service.dart';
import 'package:advocate_sos/data/api/updates_service.dart';
import 'package:advocate_sos/features/advocate/home_screen.dart';
import 'package:advocate_sos/features/diary/updates_screen.dart';
import 'package:advocate_sos/features/sos/sos_call_screen.dart';
import 'package:advocate_sos/services/call_media.dart';
import 'package:advocate_sos/services/realtime_service.dart';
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
  late Map<String, Object?> state; // what GET one call answers
  var tokenNo = 0;

  Map<String, Object?> call(String status, {bool video = true, bool access = false, String? reason, int? sec}) => {
        'callId': 'c1', 'incidentId': 'i1', 'callerId': 'a', 'calleeId': 'b', 'status': status,
        'startedAt': DateTime.now().toUtc().toIso8601String(), 'endReason': reason, 'durationSec': sec, 'provider': 'livekit', 'videoAvailable': video,
        'providerData': access ? {'url': 'wss://lk.test', 'token': 'fresh-${++tokenNo}', 'room': 'r'} : null,
      };

  http.Response json(int code, Object? body) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});

  Future<ApiClient> client(Future<http.Response> Function(http.Request r) f) async {
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    return ApiClient(tokens: tokens, baseUrl: 'https://x', client: MockClient(f));
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    CallMedia.create = FakeCallMedia.new;
    FakeCallMedia.failNext = 0;
    log.clear();
    tokenNo = 0;
    state = call('ringing');
    SosService.instance.apiOverride = await client((r) async {
      log.add('${r.method} ${r.url.path.split('/').last}');
      return switch (r.url.path.split('/').last) {
        'answer' => json(200, call('active', access: true)),
        'decline' => json(200, call('declined', reason: 'declined')),
        'end' => json(200, call('ended', reason: 'hung_up', sec: 249)),
        'c1' => json(200, state),
        _ => json(404, {'error': {'code': 'NOT_FOUND', 'message': 'x'}}),
      };
    });
  });
  tearDown(() {
    SosService.instance.apiOverride = null;
    UpdatesService.instance.apiOverride = LegalNewsService.instance.apiOverride = null;
    UpdatesService.instance.clear();
  });

  void event(String name, Map<String, Object?> data) => RealtimeService.instance.handle(name, {'callId': 'c1', 'incidentId': 'i1', ...data});

  Future<void> open(WidgetTester t, {bool incoming = false, Map<String, Object?>? initial}) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: SosCallScreen(incidentId: 'i1', callId: 'c1', incoming: incoming, otherName: 'Asha', initial: initial == null ? null : SosCall.fromJson(initial))));
    await t.pump();
    await t.pump();
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  group('SOS video call', () {
    testWidgets('caller joins only after the answer, with the token from the event', (t) async {
      await open(t, initial: call('ringing'));
      expect(find.text('Ringing…'), findsOneWidget);
      expect(FakeCallMedia.last.tokens, isEmpty);
      expect(FakeCallMedia.last.prepared, 1);

      event('sos:call:answered', {'videoAvailable': true, 'providerData': {'url': 'wss://lk.test', 'token': 'mine', 'room': 'r'}});
      await t.pump();
      await t.pump();
      expect(FakeCallMedia.last.tokens, ['mine']);
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('Call 112'), findsOneWidget);

      event('sos:call:media', {'state': 'peer_left'});
      await t.pump();
      await t.pump();
      expect(find.text('Reconnecting…'), findsOneWidget);
      event('sos:call:media', {'state': 'connected'});
      await t.pump();
      await t.pump();
      expect(find.text('Reconnecting…'), findsNothing);

      event('sos:call:ended', {'reason': 'hung_up', 'durationSec': 249});
      await t.pump();
      await t.pump();
      expect(find.text('Call ended · 04:09'), findsOneWidget);
      expect(FakeCallMedia.last.closed, isTrue);
      await done(t);
    });

    testWidgets('callee answers with audio only', (t) async {
      await open(t, incoming: true, initial: call('ringing'));
      expect(FakeCallMedia.last.rings, 1);
      expect(FakeCallMedia.last.prepared, 0, reason: 'no camera before answering');
      await t.tap(find.text('Audio only'));
      await t.pump();
      await t.tap(find.bySemanticsLabel('Answer'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(log, contains('POST answer'));
      expect(FakeCallMedia.last.tokens, ['fresh-1']);
      expect(FakeCallMedia.last.cameraOn, isFalse);
      await done(t);
    });

    testWidgets('missed answered event: GET after the socket is back', (t) async {
      await open(t, initial: call('ringing'));
      state = call('active', access: true);
      RealtimeService.instance.handle('connect', {});
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(FakeCallMedia.last.tokens, hasLength(1));
      await done(t);
    });

    testWidgets('a refused token is replaced, never reused', (t) async {
      await open(t, initial: call('ringing'));
      FakeCallMedia.failNext = 2;
      state = call('active', access: true);
      event('sos:call:answered', {'videoAvailable': true, 'providerData': {'url': 'wss://lk.test', 'token': 'old', 'room': 'r'}});
      await t.pump();
      // The answer to each GET carries another token.
      state = call('active', access: true);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      final used = FakeCallMedia.last.tokens;
      expect(used.first, 'old');
      expect(used.skip(1), isNot(contains('old')));
      expect(FakeCallMedia.last.phase, MediaPhase.connected);
      await done(t);
    });

    testWidgets('gives up after a few tries and offers another', (t) async {
      await open(t, initial: call('ringing'));
      FakeCallMedia.failNext = 100;
      state = call('active', access: true);
      event('sos:call:answered', {'videoAvailable': true, 'providerData': {'url': 'wss://lk.test', 'token': 'old', 'room': 'r'}});
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('Couldn\'t connect'), findsOneWidget);
      FakeCallMedia.failNext = 0;
      await t.tap(find.text('Try again'));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(FakeCallMedia.last.phase, MediaPhase.connected);
      expect(find.text('Couldn\'t connect'), findsNothing);
      await done(t);
    });

    testWidgets('video unavailable: no connect; chat and Call 112 stay', (t) async {
      await open(t, initial: call('ringing', video: false));
      event('sos:call:answered', {'videoAvailable': false, 'providerData': null});
      await t.pump();
      await t.pump();
      expect(FakeCallMedia.last.tokens, isEmpty);
      expect(find.text('Video unavailable'), findsWidgets);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Call 112'), findsOneWidget);
      expect(find.text('Mute'), findsNothing);
      await done(t);
    });

    testWidgets('opened from a push when it is already over', (t) async {
      state = call('missed', reason: 'missed');
      await open(t, incoming: true);
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Missed call'), findsOneWidget);
      expect(find.text('Answer'), findsNothing);
      await done(t);
    });

    testWidgets('end tells the server and shows the duration', (t) async {
      await open(t, initial: call('ringing'));
      await t.tap(find.bySemanticsLabel('Cancel'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(log, contains('POST end'));
      expect(find.text('Call ended · 04:09'), findsOneWidget);
      expect(FakeCallMedia.last.closed, isTrue);
      await done(t);
    });

    test('every end reason has its own text', () {
      expect(callEndText('join_failed', incoming: false), 'The call couldn\'t connect');
      expect(callEndText('missed', incoming: false), 'No answer');
      expect(callEndText('missed', incoming: true), 'Missed call');
      expect(callEndText('incident_ended', incoming: true), 'The SOS has ended');
      expect(callEndText('something_new', incoming: true), 'Call ended');
    });
  });

  group('Legal news', () {
    Map<String, Object?> news({Object? image, Object? url = 'https://news.example.in/a', String category = 'high_courts'}) => {
          'id': 'n1', 'title': 'Bail ruling', 'category': category, 'source': 'Old name', 'publisher': 'Nyaya Times', 'excerpt': 'Short text.', 'readMins': 1,
          'publishedAt': '2026-12-21T13:10:00.000Z', 'bookmarked': false, 'sourceType': 'news', 'originalUrl': url, 'imageUrl': image, 'attribution': 'Powered by NewsData.io', 'bodyMd': null,
        };

    test('model: null body and image, unknown category, bad link', () {
      final u = LegalUpdateItem.fromJson(news(category: 'brand_new', url: 'javascript:alert(1)'));
      expect((u.isNews, u.bodyMd, u.imageUrl, u.originalUrl, u.source), (true, null, null, null, 'Nyaya Times'));
      expect(updateCategoryLabel(u.category), 'Legal news');
      expect(newsLine(LegalUpdateItem.fromJson(news())), matches(RegExp(r'21 Dec( \d{4})?, 6:40 pm')));
      expect(u.withBookmark(true).attribution, 'Powered by NewsData.io');
    });

    testWidgets('news detail has no body or spinner, only the way out', (t) async {
      await t.runAsync(() async => UpdatesService.instance.apiOverride = await client((r) async => json(200, news())));
      await t.pumpWidget(const MaterialApp(home: ArticleScreen(updateId: 'n1')));
      await t.pump();
      await t.pump();
      expect(find.text('Read on Nyaya Times'), findsOneWidget);
      expect(find.text('Powered by NewsData.io'), findsOneWidget);
      expect(find.text('Read the source'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await done(t);
    });

    testWidgets('home: updates move by themselves in place of Today', (t) async {
      t.view.physicalSize = const Size(780, 3000);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: HomeScreen(onNavigate: (_) {}))));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Today'), findsNothing);
      expect(find.text('Legal updates'), findsOneWidget);
      final slides = find.descendant(of: find.byType(LegalUpdatesSection), matching: find.byType(PageView));
      double page() => t.widget<PageView>(slides).controller!.page!;
      expect(page(), 0);
      await t.pump(const Duration(seconds: 4));
      await t.pump(const Duration(seconds: 1));
      expect(page(), closeTo(1, 0.01));
      await done(t);
    });

    testWidgets('home: never hides; says what is wrong and recovers', (t) async {
      var mode = 'down';
      final paths = <String>[];
      await t.runAsync(() async => UpdatesService.instance.apiOverride = await client((r) async {
            paths.add(r.url.path);
            if (mode == 'down') return json(500, {'error': {'code': 'INTERNAL', 'message': 'Something broke.'}});
            if (mode == 'list' && r.url.path.endsWith('/home')) return json(200, {'items': []});
            return json(200, {'items': mode == 'none' ? [] : [news()]});
          }));
      Future<void> load() async {
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 20));
        }
      }

      await t.pumpWidget(const MaterialApp(home: Scaffold(body: LegalUpdatesSection())));
      await load();
      expect(find.text('Legal updates'), findsOneWidget);
      mode = 'none';
      await t.tap(find.text('Try again'));
      await load();
      expect(find.text('No updates yet.'), findsOneWidget);

      // Back online; the home answer is empty but the main list is not.
      mode = 'list';
      paths.clear();
      RealtimeService.instance.handle('connect', {});
      await load();
      expect(paths, ['/v1/updates/home', '/v1/updates']);
      expect(find.text('Bail ruling'), findsOneWidget);
      await done(t);
    });

    testWidgets('Weekly / Monthly / Yearly are the server\'s updates by date', (t) async {
      Map<String, dynamic> at(String id, int days) => {...news(), 'id': id, 'title': '$days days old', 'publishedAt': DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String()};
      var items = [at('a', 2), at('b', 20)];
      await t.runAsync(() async => LegalNewsService.instance.apiOverride = UpdatesService.instance.apiOverride = await client((r) async => json(200, {'items': r.url.path.endsWith('bookmarks') ? [] : items, 'nextCursor': null})));
      await t.pumpWidget(const MaterialApp(home: UpdatesScreen()));
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('2 days old'), findsOneWidget);
      await t.tap(find.text('Weekly'));
      await t.pump();
      expect(find.text('2 days old'), findsOneWidget);
      expect(find.text('20 days old'), findsNothing);

      // Nothing published: every tab says so, with nothing made up.
      items = [];
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(const MaterialApp(home: UpdatesScreen()));
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('No updates yet.'), findsOneWidget);
      for (final (tab, days) in [('Weekly', 7), ('Monthly', 30), ('Yearly', 365)]) {
        await t.tap(find.text(tab));
        await t.pump();
        expect(find.text('No updates in the past $days days.'), findsOneWidget);
      }
      await done(t);
    });

    testWidgets('a removed update says so and leaves the lists', (t) async {
      await t.runAsync(() async => UpdatesService.instance.apiOverride = await client((r) async => json(404, {'error': {'code': 'NOT_FOUND', 'message': 'x'}})));
      await t.pumpWidget(const MaterialApp(home: ArticleScreen(updateId: 'n1')));
      await t.pump();
      await t.pump();
      expect(find.text('This update is no longer available'), findsOneWidget);
      expect(UpdatesService.instance.isGone('n1'), isTrue);
      await done(t);
    });

    test('removing a bookmark that is already gone is fine; other errors are not', () async {
      var code = 404;
      UpdatesService.instance.apiOverride = await client((r) async => json(code, {'error': {'code': code == 404 ? 'NOT_FOUND' : 'INTERNAL', 'message': 'x'}}));
      await UpdatesService.instance.setSaved('n1', false);
      code = 500;
      await expectLater(UpdatesService.instance.setSaved('n1', false), throwsA(isA<ApiException>()));
    });
  });
}
