// The 31 Dec 2026 update: 1 → 7 km search rings, the SOS message and legal
// news with full articles.
import 'dart:convert';
import 'dart:io';

import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/legal_news_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/data/api/updates_service.dart';
import 'package:advocate_sos/features/diary/legal_news.dart';
import 'package:advocate_sos/features/diary/updates_screen.dart';
import 'package:advocate_sos/features/notifications/deep_link.dart';
import 'package:advocate_sos/features/sos/incoming_sos_screen.dart';
import 'package:advocate_sos/features/sos/sos_active_screen.dart';
import 'package:advocate_sos/features/sos/sos_countdown_screen.dart';
import 'package:advocate_sos/features/sos/sos_message_widgets.dart';
import 'package:advocate_sos/features/sos/sos_screen.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/services/sos_message.dart';
import 'package:advocate_sos/services/sos_runtime.dart';
import 'package:advocate_sos/state/nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:record/record.dart';

class _FakeRecorder implements AudioRecorder {
  String? path;
  @override
  Future<bool> hasPermission({bool request = true}) async => true;
  @override
  Future<void> start(RecordConfig config, {required String path}) async {
    expect((config.encoder, config.numChannels), (AudioEncoder.aacLc, 1));
    this.path = path;
  }

  @override
  Future<String?> stop() async => path;
  @override
  Future<void> cancel() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final log = <(String, Object?)>[];
  late Map<String, http.Response Function(Object? body)> routes;
  late Directory dir;

  http.Response json(int code, Object? body) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});
  http.Response err(int code, String c, [Object? details]) => json(code, {'error': {'code': c, 'message': c, 'details': ?details}});
  String iso(int sec) => DateTime.now().toUtc().add(Duration(seconds: sec)).toIso8601String();
  Map<String, dynamic> msg({String? text = 'Help', bool audio = false, int at = 0, int expires = 300}) => {
        'hasMessage': true, 'messageType': audio ? (text == null ? 'audio' : 'both') : 'text', 'text': text,
        'audio': audio ? {'url': 'https://x/a', 'expiresAt': iso(expires), 'mime': 'audio/mp4', 'durationSec': 95} : null, 'updatedAt': iso(at),
      };
  Map<String, dynamic> sos({String role = 'requester', int? ring = 2, String? next, int accepted = 0, Object? message, bool? has}) => {
        'id': 'i1', 'code': 'SOS-1', 'status': 'active', 'category': 'A', 'currentRingKm': ring, 'band': ring, 'nextRingAt': next, 'myRole': role,
        'createdAt': iso(-60), 'activatedAt': iso(-30), 'counts': {'notified': 3, 'seen': 2, 'accepted': accepted, 'reached': 0}, 'responders': [], 'chatThreadId': 'th',
        'lastLocation': {'lat': 18.5, 'lng': 73.8}, 'videoAvailable': false, 'hasMessage': has ?? message != null, 'messageType': message == null ? (has == true ? 'both' : null) : (message as Map)['messageType'], 'message': message,
      };

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    log.clear();
    routes = {};
    dir = Directory.systemTemp.createTempSync('sos31');
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    final api = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async {
        final json = (r.headers['Content-Type'] ?? r.headers['content-type'] ?? '').contains('json');
        final key = '${r.method} ${r.url.path}', body = json && r.body.isNotEmpty ? jsonDecode(r.body) : null;
        log.add((key, body ?? r.url.queryParameters));
        return routes[key]?.call(body) ?? err(404, 'NOT_FOUND');
      }),
    );
    SosService.instance.apiOverride = FileService.instance.apiOverride = UpdatesService.instance.apiOverride = LegalNewsService.instance.apiOverride = api;
    SosMessageDraft.newRecorder = _FakeRecorder.new;
    SosMessageDraft.newPath = () async => (File('${dir.path}/a.m4a')..writeAsBytesSync(List.filled(64, 7))).path;
  });
  tearDown(() {
    SosMessageOutbox.instance.clear();
    SosRuntime.instance.stop();
    SosService.instance.clear();
    SosService.instance.apiOverride = FileService.instance.apiOverride = UpdatesService.instance.apiOverride = LegalNewsService.instance.apiOverride = null;
    UpdatesService.instance.clear();
    LegalNewsService.instance.clear();
    dir.deleteSync(recursive: true);
  });

  void uploads() {
    var n = 0;
    routes['POST /v1/files/uploads'] = (_) => json(201, {'fileId': 'f${++n}', 'uploadUrl': 'https://x/put', 'method': 'PUT', 'headers': {'Content-Type': 'audio/mp4'}});
    routes['PUT /put'] = (_) => http.Response('', 200);
    for (final i in [1, 2, 3]) {
      routes['POST /v1/files/f$i/complete'] = (_) => json(200, {'id': 'f$i', 'purpose': 'sos_audio', 'mime': 'audio/mp4', 'sizeBytes': 64, 'uploadStatus': 'uploaded'});
      routes['DELETE /v1/files/f$i'] = (_) => http.Response('', 204);
    }
  }

  SosVoiceNote note() => SosVoiceNote(path: (File('${dir.path}/n${log.length}.m4a')..writeAsBytesSync(List.filled(64, 1))).path, sec: 24);
  List<Object?> bodies(String key) => [for (final l in log) if (l.$1 == key) l.$2];

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> app(WidgetTester t, Widget home, {double height = 3600}) async {
    t.view.physicalSize = Size(780, height);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: home));
    await settle(t);
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  group('rings', () {
    test('currentRingKm, nextRingAt; band for older answers; status events', () {
      final i = SosIncident.fromJson({'incident': sos(ring: 3, next: iso(9))});
      expect((i.band, i.nextRingAt != null), (3, true));
      expect(SosIncident.fromJson({'id': 'x', 'band': 4}).band, 4);
      final up = i.withStatus({'status': 'active', 'currentRingKm': 7, 'nextRingAt': null, 'counts': {'notified': 9}});
      expect((up.band, up.nextRingAt, up.counts.notified, up.code), (7, null, 9, 'SOS-1'));
      expect(i.withStatus({'status': 'active'}).nextRingAt, i.nextRingAt);
    });

    test('text', () {
      final now = DateTime.now();
      String line(int? ring, [int? sec]) => ringLine(SosIncident(id: '', code: '', status: 'active', band: ring, nextRingAt: sec == null ? null : now.add(Duration(seconds: sec))), now: now);
      expect(line(3, 9), 'Searching within 3 km… widening to 4 km in 9 s');
      expect(line(3, -2), 'Searching within 3 km… widening to 4 km now');
      expect(line(7), startsWith('Searching within 7 km.'));
      expect(line(3), 'Searching within 3 km.');
    });

    testWidgets('the live screen counts down, and asks when no event came', (t) async {
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos(ring: 5, next: iso(9))});
      await app(t, SosActiveScreen(incident: SosIncident.fromJson(sos(ring: 5, next: iso(9)))));
      expect(find.textContaining('Searching within 5 km… widening to 6 km in'), findsOneWidget);
      RealtimeService.instance.handle('sos:status', {'incidentId': 'i1', 'status': 'active', 'currentRingKm': 6, 'nextRingAt': iso(-10), 'counts': {'accepted': 0}});
      final before = bodies('GET /v1/sos/i1').length;
      await t.pump(const Duration(seconds: 1));
      expect(bodies('GET /v1/sos/i1').length, before + 1);
      await done(t);
    });
  });

  group('SOS message', () {
    const at = GeoPoint(19.18, 72.84);

    test('goes out with the SOS; a refused message never blocks it', () async {
      var refuse = false;
      routes['POST /v1/sos'] = (b) => refuse && (b! as Map).containsKey('message') ? err(409, 'UPLOAD_NOT_COMPLETE') : json(201, {'incident': sos()});
      var r = await SosService.instance.raise(location: at, category: 'A', messageText: ' Help ', audioFileId: 'f1');
      expect(r.messageSent, isTrue);
      expect((bodies('POST /v1/sos').single! as Map)['message'], {'text': 'Help', 'audioFileId': 'f1'});
      refuse = true;
      log.clear();
      r = await SosService.instance.raise(location: at, messageText: 'Help', audioFileId: 'f1');
      expect(r.messageSent, isFalse);
      expect([for (final b in bodies('POST /v1/sos')) (b! as Map).containsKey('message')], [true, false]);
      refuse = false;
      log.clear();
      await SosService.instance.raise(location: at, messageText: '  ');
      expect((bodies('POST /v1/sos').single! as Map).containsKey('message'), isFalse);
    });

    test('upload rules: the five types, 25 MB, no time limit', () {
      final r = uploadRules['sos_audio']!;
      expect(r.maxBytes, 25 * 1024 * 1024);
      expect(r.mimes, containsAll(['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/mpeg']));
      expect(r.mimes.contains('audio/wav'), isFalse);
    });

    test('outbox: uploads, then text and audio together; a lost upload once more', () async {
      uploads();
      var first = true;
      routes['POST /v1/sos/i1/message'] = (b) {
        if (first) {
          first = false;
          return err(409, 'UPLOAD_NOT_COMPLETE');
        }
        return json(200, msg(audio: true));
      };
      final n = note();
      await SosMessageOutbox.instance.send('i1', text: 'Help', note: n);
      expect((bodies('POST /v1/files/uploads').first! as Map)..remove('sha256'), {'purpose': 'sos_audio', 'mime': 'audio/mp4', 'sizeBytes': 64, 'durationSec': 24});
      expect(bodies('POST /v1/sos/i1/message'), [{'text': 'Help', 'audioFileId': 'f1'}, {'text': 'Help', 'audioFileId': 'f2'}]);
      expect(SosMessageOutbox.instance.sending('i1'), isNull);
      expect(SosMessageOutbox.instance.sent('i1')!.audio!.durationSec, 95);
    });

    test('outbox: an error stays with Try again; an ended SOS drops it', () async {
      routes['POST /v1/sos/i1/message'] = (_) => err(429, 'RATE_LIMITED');
      await SosMessageOutbox.instance.send('i1', text: 'One');
      expect(SosMessageOutbox.instance.sending('i1')!.error, isNotNull);
      routes['POST /v1/sos/i1/message'] = (_) => json(200, msg(text: 'One'));
      await SosMessageOutbox.instance.retry('i1');
      expect(SosMessageOutbox.instance.sending('i1'), isNull);
      routes['POST /v1/sos/i1/message'] = (_) => err(409, 'SOS_STATE_CONFLICT');
      await SosMessageOutbox.instance.send('i1', text: 'Two');
      expect(SosMessageOutbox.instance.sending('i1'), isNull);
    });

    testWidgets('create screen: 500 characters, hold to record with a counter', (t) async {
      uploads();
      await app(t, const SosScreen(standalone: true));
      await t.enterText(find.byType(EditableText).first, 'x' * 600);
      await t.pump();
      expect(find.textContaining('500/500'), findsOneWidget);

      final hold = await t.startGesture(t.getCenter(find.text('Hold to record a voice note')));
      await t.pump(const Duration(milliseconds: 700));
      expect(find.text('Recording · let go to stop'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('00:02'), findsOneWidget);
      await hold.up();
      await settle(t);
      expect(find.textContaining('Voice note · 00:02'), findsOneWidget);

      // A tap records hands-free.
      await t.tap(find.bySemanticsLabel('Delete the voice note'));
      await settle(t);
      await t.tap(find.text('Hold to record a voice note'));
      await settle(t);
      expect(find.text('Recording · tap to stop'), findsOneWidget);
      await t.tap(find.text('Recording · tap to stop'));
      await settle(t);
      expect(find.textContaining('Voice note · 00:01'), findsOneWidget);
      await done(t);
    });

    testWidgets('requester: shows it and replaces it; a contact only learns there is one', (t) async {
      final m = msg(text: 'Old text', audio: true);
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos(message: m)});
      routes['POST /v1/sos/i1/message'] = (b) => json(200, msg(text: '${(b! as Map)['text']}', at: 5));
      await app(t, SosActiveScreen(incident: SosIncident.fromJson(sos(message: m))));
      expect(find.text('Old text'), findsOneWidget);
      expect(find.byType(SosAudioPlayer), findsOneWidget);
      await t.tap(find.text('Replace'));
      await settle(t);
      await t.enterText(find.byType(EditableText).last, 'Now at Malad');
      await t.pump();
      await t.tap(find.text('Send'));
      await settle(t);
      expect(bodies('POST /v1/sos/i1/message'), [{'text': 'Now at Malad'}]);
      expect(find.text('Now at Malad'), findsOneWidget);
      expect(find.byType(SosAudioPlayer), findsNothing);
      await done(t);

      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos(role: 'contact', has: true)});
      await app(t, SosActiveScreen(incident: SosIncident.fromJson(sos(role: 'contact', has: true))));
      expect(find.textContaining('Has a message and voice note'), findsOneWidget);
      expect(find.text('Add a message'), findsNothing);
      await done(t);
    });

    SosIncident counting([Object? message]) => SosIncident.fromJson({...sos(ring: null, message: message), 'status': 'countdown', 'createdAt': iso(0), 'countdownEndsAt': iso(60)});

    testWidgets('countdown: the message can be replaced', (t) async {
      routes['POST /v1/sos/i1/message'] = (b) => json(200, msg(text: '${(b! as Map)['text']}', at: 5));
      await app(t, SosCountdownScreen(incident: counting(msg(text: 'Old text'))));
      await t.tap(find.text('Replace message'));
      await settle(t);
      expect(find.text('Old text'), findsOneWidget);
      await t.enterText(find.byType(EditableText).last, 'New text');
      await t.pump();
      await t.tap(find.text('Send'));
      await settle(t);
      expect(bodies('POST /v1/sos/i1/message'), [{'text': 'New text'}]);
      // Opened again, it starts from the new one.
      await t.tap(find.text('Replace message'));
      await settle(t);
      expect(find.text('New text'), findsOneWidget);
      await done(t);
    });

    testWidgets('countdown ends while writing: goes live, the text is kept', (t) async {
      routes['POST /v1/sos/i1/message'] = (b) => json(200, msg(text: '${(b! as Map)['text']}', at: 5));
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos()});
      await app(t, SosCountdownScreen(incident: counting()));
      await t.tap(find.text('Add a message'));
      await settle(t);
      await t.enterText(find.byType(EditableText).last, 'At Malad');
      await t.pump();
      RealtimeService.instance.handle('sos:status', {'incidentId': 'i1', 'status': 'active'});
      await settle(t);
      expect(find.byType(SosCountdownScreen, skipOffstage: false), findsNothing);
      expect(find.byType(SosActiveScreen), findsOneWidget);
      expect(find.text('At Malad'), findsOneWidget);
      await t.tap(find.text('Send'));
      await settle(t);
      expect(bodies('POST /v1/sos/i1/message'), [{'text': 'At Malad'}]);
      expect(find.byType(SosMessageCard), findsOneWidget);
      await done(t);
    });

    testWidgets('SOS ended while writing in the countdown: sheet and screen close', (t) async {
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': {...sos(), 'status': 'cancelled'}});
      await app(t, const Text('home'));
      navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => SosCountdownScreen(incident: counting())));
      await settle(t);
      await t.tap(find.text('Add a message'));
      await settle(t);
      RealtimeService.instance.handle('sos:ended', {'incidentId': 'i1'});
      await settle(t);
      expect(find.text('home'), findsOneWidget);
      expect(find.byType(SosMessageComposer), findsNothing);
      await done(t);
    });

    testWidgets('advocate: a chip before, the content after accepting, then changes', (t) async {
      var mine = 'notified';
      routes['GET /v1/sos/i1/brief'] = (_) => json(200, {'id': 'i1', 'category': 'A', 'distanceKm': 1.5, 'raisedAt': iso(-30), 'status': 'active', 'acceptedCount': 0, 'myStatus': mine, 'hasMessage': true, 'messageType': 'audio'});
      routes['POST /v1/sos/i1/seen'] = (_) => http.Response('', 204);
      routes['POST /v1/sos/i1/accept'] = (_) => json(200, {'responder': {'id': 'me', 'name': 'Me', 'status': 'accepted'}, 'requester': {'id': 'r', 'name': 'Priya'}, 'chatThreadId': 'th', 'message': msg(text: 'First', audio: true)});
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('HAS A VOICE NOTE'), findsOneWidget);
      expect(log.where((l) => l.$1.endsWith('/message')), isEmpty);
      await done(t);

      mine = 'accepted';
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('First'), findsOneWidget);
      expect(find.byType(SosAudioPlayer), findsOneWidget);

      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg(text: 'Second', at: 5)});
      await settle(t);
      expect(find.text('Second'), findsOneWidget);
      expect(find.text('New SOS message'), findsOneWidget);

      // A push while it is open fetches it; an older answer changes nothing.
      routes['GET /v1/sos/i1/message'] = (_) => json(200, msg(text: 'Third', at: 9));
      expect(SosRuntime.instance.onPush({'type': 'sos.message', 'incidentId': 'i1'}), isTrue);
      await settle(t);
      expect(find.text('Third'), findsOneWidget);
      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg(text: 'Late', at: 1)});
      await settle(t);
      expect(find.text('Third'), findsOneWidget);
      // Tapped: back to the open SOS, no second one.
      openDeepLink(deepLinkForPush({'type': 'sos.message', 'incidentId': 'i1'}));
      await settle(t);
      expect(find.byType(IncomingSosScreen, skipOffstage: false), findsOneWidget);
      await done(t);
      expect(SosRuntime.instance.onPush({'type': 'sos.message', 'incidentId': 'other'}), isFalse);
    });

    test('demo backend: raise with a message, replace it, read it', () async {
      SosService.instance.apiOverride = FileService.instance.apiOverride = null;
      DemoBackend.instance.reset();
      final f = await FileService.instance.upload(LocalFile(bytes: Uint8List(10), name: 'a.m4a', mime: 'audio/mp4'), 'sos_audio', durationSec: 5000);
      final r = await SosService.instance.raise(location: at, messageText: 'Help', audioFileId: f.id);
      expect((r.incident.band, r.incident.messageType, r.incident.message!.audio!.durationSec), (null, 'both', 5000));
      final live = await SosService.instance.sendNow(r.incident.id);
      expect(live.status, 'active');
      expect((await SosService.instance.incident(live.id)).band, 1);
      await SosService.instance.setMessage(live.id, text: 'New');
      final m = await SosService.instance.message(live.id);
      expect((m!.text, m.audio), ('New', null));
      DemoBackend.instance.reset();
    });
  });

  group('legal news', () {
    Map<String, dynamic> news({String id = 'n1', String title = 'Bail ruling', bool body = true, String? attribution = 'Powered by GNews', String category = 'sports'}) => {
          'id': id, 'title': title, 'summary': 'The bench said so.', 'imageUrl': null, 'sourceName': 'LiveLaw', 'sourceUrl': 'https://www.livelaw.in', 'originalUrl': 'https://www.livelaw.in/news/a',
          'publishedAt': iso(-7200), 'category': category, 'bodyAvailable': body, 'content': body ? 'First <b>part</b>.\n\nSecond part.' : null, 'readMins': body ? 4 : null, 'provider': body ? 'gnews' : 'newsdata',
          'credit': {'sourceName': 'LiveLaw', 'sourceUrl': 'https://www.livelaw.in', 'originalUrl': 'https://www.livelaw.in/news/a', 'publishedAt': '2026-12-31T06:10:00.000Z', 'creditText': 'Originally published by LiveLaw'},
          'attribution': attribution,
        };

    test('categories', () => expect(legalNewsCategories.keys, ['court', 'legislation', 'profession', 'sports', 'politics', 'policy']));

    testWidgets('list: card, category filter, next page, search in what is loaded', (t) async {
      routes['GET /v1/bookmarks'] = (_) => json(200, {'items': [], 'nextCursor': null});
      routes['GET /v1/legal-news'] = (_) {
        final q = log.last.$2! as Map;
        return json(200, q['cursor'] == null ? {'items': [news()], 'nextCursor': 'c2'} : {'items': [news(id: 'n2', title: 'Tax bill')], 'nextCursor': null});
      };
      await app(t, const UpdatesScreen());
      expect(find.text('LiveLaw · 2 h ago'), findsOneWidget);
      expect(find.text('Originally published by LiveLaw'), findsOneWidget);
      expect(find.text('Read original'), findsOneWidget);
      expect(find.text('Powered by GNews'), findsOneWidget);
      await t.enterText(find.byType(EditableText).first, 'tax');
      await t.pump(const Duration(milliseconds: 400));
      await settle(t);
      expect(find.text('Bail ruling'), findsNothing);
      await t.tap(find.text('Load older updates'));
      await settle(t);
      expect((bodies('GET /v1/legal-news').last! as Map)['cursor'], 'c2');
      expect(find.text('Tax bill'), findsOneWidget);
      await t.tap(find.text('Courts').first);
      await settle(t);
      expect((bodies('GET /v1/legal-news').last! as Map)['category'], 'court');
      await done(t);
    });

    testWidgets('detail: credit, plain paragraphs, external link, share the original', (t) async {
      final opened = <Object?>[], shared = <Object?>[];
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), (c) async {
        if (c.method == 'launch') opened.add(c.arguments);
        return true;
      });
      m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (c) async {
        shared.add((c.arguments as Map)['text']);
        return 'ok';
      });
      routes['GET /v1/legal-news/n1'] = (_) => json(200, news());
      await app(t, const LegalNewsScreen(newsId: 'n1'));
      expect(find.text('Originally published by LiveLaw · 31 Dec 2026'), findsOneWidget);
      expect(find.text('First <b>part</b>.'), findsOneWidget);
      expect(find.text('Second part.'), findsOneWidget);
      expect(find.text('Sports · 4 min read'), findsOneWidget);
      expect(find.text('Image: LiveLaw'), findsNothing);
      expect(find.text('Powered by GNews'), findsOneWidget);
      expect(find.textContaining('Advo360'), findsNothing);
      await t.tap(find.text('Read the original article on LiveLaw'));
      await t.tap(find.bySemanticsLabel('Share'));
      await settle(t);
      expect((opened.single! as Map)['url'], 'https://www.livelaw.in/news/a');
      expect((opened.single! as Map)['useWebView'], isFalse);
      expect(shared, ['https://www.livelaw.in/news/a']);
      await done(t);
    });

    testWidgets('no body: summary and where to read it; the latest answer wins', (t) async {
      routes['GET /v1/legal-news/n1'] = (_) => json(200, news(body: false, attribution: null));
      await app(t, LegalNewsScreen(newsId: 'n1', initial: LegalNewsItem.fromJson(news())));
      expect(find.text('Second part.'), findsNothing);
      expect(find.text('The bench said so.'), findsOneWidget);
      expect(find.text('Full article available on LiveLaw'), findsOneWidget);
      expect(find.textContaining('Powered by'), findsNothing);
      await done(t);
    });

    testWidgets('taken down: says so and leaves the list', (t) async {
      routes['GET /v1/bookmarks'] = (_) => json(200, {'items': [], 'nextCursor': null});
      routes['GET /v1/legal-news'] = (_) => json(200, {'items': [news()], 'nextCursor': null});
      await app(t, const UpdatesScreen());
      await t.tap(find.text('Bail ruling'));
      await settle(t);
      expect(find.text('This article is no longer available'), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(t);
      expect(find.text('Bail ruling'), findsNothing);
      await done(t);
    });
  });
}
