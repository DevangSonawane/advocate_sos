// Photos and video in an SOS message: upload, attach, retry, the create and
// live screens, and what advocates see.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:advocate_sos/core/media/video_tools.dart';
import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/data/api/chat_service.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/sos/incident_report_screen.dart';
import 'package:advocate_sos/features/sos/incoming_sos_screen.dart';
import 'package:advocate_sos/features/sos/sos_active_screen.dart';
import 'package:advocate_sos/features/sos/sos_media_widgets.dart';
import 'package:advocate_sos/features/sos/sos_screen.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/services/sos_media.dart';
import 'package:advocate_sos/services/sos_message.dart';
import 'package:advocate_sos/services/sos_runtime.dart';
import 'package:advocate_sos/state/nav.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'video_posts_test.dart' show FakePlayer, mp4;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _Tools extends VideoTools {
  final cancelled = <String>[], discarded = <String>[];
  bool still = true;
  @override
  Future<VideoInfo> probe(String path) async => const VideoInfo(duration: Duration(milliseconds: 41200), size: Size(1920, 1080));
  @override
  Future<List<Uint8List>> frames(String path, List<Duration> at, {required double side, int quality = 85}) async => still ? [_png] : throw const VideoProblem('no');
  @override
  Future<LocalFile> forSos(String path, {required String id, required Set<String> mimes, required int maxBytes, Duration? duration, void Function(double)? onProgress}) async {
    onProgress?.call(0.5);
    return LocalFile(bytes: Uint8List(500), name: 'sos.mov', mime: 'video/quicktime');
  }

  @override
  Future<void> cancel(String id) async => cancelled.add(id);
  @override
  Future<void> discard(String path) async => discarded.add(path);
}

class _Picker extends ImagePickerPlatform {
  int? limit;
  Duration? maxDuration;
  @override
  Future<List<XFile>> getMultiImageWithOptions({MultiImagePickerOptions options = const MultiImagePickerOptions()}) async {
    limit = options.limit;
    return [for (var i = 0; i < 7; i++) XFile.fromData(_png, name: 'p$i.png', mimeType: 'image/png')];
  }

  @override
  Future<XFile?> getVideo({required ImageSource source, CameraDevice preferredCameraDevice = CameraDevice.rear, Duration? maxDuration}) async {
    this.maxDuration = maxDuration;
    return XFile('/tmp/picked.mov');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final log = <(String, Object?)>[];
  late Map<String, FutureOr<http.Response> Function(Object? body)> routes;
  late Directory dir;
  late _Tools tools;
  final out = SosMessageOutbox.instance;
  const at = GeoPoint(18.5, 73.8);

  http.Response json(int code, Object? body) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});
  http.Response err(int code, String c, {String? path}) => json(code, {'error': {'code': c, 'message': c, if (path != null) 'details': {'fields': [{'path': path, 'message': 'x'}]}}});
  String iso(int sec) => DateTime.now().toUtc().add(Duration(seconds: sec)).toIso8601String();

  // The server's message, changed by the routes below.
  var images = <String>[];
  String? video, still, text;
  var stamp = 0, n = 0, round = 0;
  final purposes = <String, String>{};
  Map<String, dynamic> msg({int expires = 300}) {
    final some = images.isNotEmpty || video != null || text != null;
    return {
      'hasMessage': some, 'messageType': text == null ? null : 'text', 'imageCount': images.length, 'hasVideo': video != null, 'text': text, 'audio': null,
      'images': [for (final i in images) {'fileId': i, 'url': 'https://x/dl/$i/$round', 'expiresAt': iso(expires), 'mime': 'image/jpeg'}],
      'video': video == null ? null : {'fileId': video, 'url': 'https://x/dl/$video/$round', 'expiresAt': iso(expires), 'mime': 'video/quicktime', 'sizeBytes': 500, 'durationSec': 42, 'thumbnail': still == null ? null : {'url': 'https://x/dl/$still/$round', 'expiresAt': iso(expires), 'mime': 'image/jpeg'}},
      'updatedAt': iso(stamp),
    };
  }

  Map<String, dynamic> sos({String role = 'requester', bool message = true, String status = 'active'}) => {
        'id': 'i1', 'code': 'SOS-1', 'status': status, 'category': 'A', 'currentRingKm': 2, 'myRole': role, 'createdAt': iso(-60), 'activatedAt': iso(-30), 'chatThreadId': 'th',
        'counts': {'notified': 3, 'seen': 2, 'accepted': 0, 'reached': 0}, 'responders': [], 'lastLocation': {'lat': 18.5, 'lng': 73.8}, 'videoAvailable': false,
        'hasMessage': msg()['hasMessage'], 'messageType': msg()['messageType'], 'imageCount': images.length, 'hasVideo': video != null, 'message': message && msg()['hasMessage'] == true ? msg() : null,
      };

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    log.clear();
    images = [];
    video = still = text = null;
    stamp = n = round = 0;
    purposes.clear();
    dir = Directory.systemTemp.createTempSync('sosmedia');
    VideoTools.instance = tools = _Tools();
    SosMediaStore.tempDir = () async => dir;
    routes = {
      'POST /v1/files/uploads': (b) {
        final id = 'f${++n}';
        purposes[id] = '${(b! as Map)['purpose']}';
        return json(201, {'fileId': id, 'uploadUrl': 'https://x/put/$id', 'method': 'PUT', 'headers': {'Content-Type': 'image/png'}});
      },
      'POST /v1/sos/i1/message/images': (b) {
        stamp++;
        images.add('${(b! as Map)['fileId']}');
        return json(200, msg());
      },
      'POST /v1/sos/i1/message': (b) {
        stamp++;
        final m = b! as Map;
        if (m.containsKey('videoFileId')) {
          video = m['videoFileId'] as String?;
          still = m['videoThumbFileId'] as String?;
        }
        return json(200, msg());
      },
      'GET /v1/sos/i1/message': (_) {
        round++;
        return json(200, msg());
      },
      'GET /v1/sos/i1': (_) => json(200, {'incident': sos()}),
    };
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    final api = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async {
        final isJson = (r.headers['Content-Type'] ?? r.headers['content-type'] ?? '').contains('json');
        final key = '${r.method} ${r.url.path}', body = isJson && r.body.isNotEmpty ? jsonDecode(r.body) : null;
        log.add((key, body));
        final own = routes[key];
        if (own != null) return own(body);
        if (key.startsWith('PUT /put/')) return http.Response('', 200);
        if (key.endsWith('/complete')) {
          final id = r.url.pathSegments[2];
          return json(200, {'id': id, 'purpose': purposes[id], 'mime': 'x', 'sizeBytes': 1, 'uploadStatus': 'uploaded'});
        }
        if (key.startsWith('DELETE /v1/sos/i1/message/images/')) {
          stamp++;
          return images.remove(r.url.pathSegments.last) ? json(200, msg()) : err(404, 'NOT_FOUND');
        }
        if (key.startsWith('DELETE /v1/files/')) return http.Response('', 204);
        if (key.startsWith('GET /dl/')) return http.Response.bytes(_png, 200);
        return err(404, 'NOT_FOUND');
      }),
    );
    SosService.instance.apiOverride = ChatService.instance.apiOverride = FileService.instance.apiOverride = api;
  });
  tearDown(() {
    out.clear();
    SosRuntime.instance.stop();
    SosService.instance.clear();
    SosService.instance.apiOverride = ChatService.instance.apiOverride = FileService.instance.apiOverride = null;
    VideoTools.instance = VideoTools();
    dir.deleteSync(recursive: true);
  });

  List<Object?> bodies(String key) => [for (final l in log) if (l.$1 == key) l.$2];
  int count(String key) => log.where((l) => l.$1 == key).length;
  SosMediaItem photo([int size = 100]) => SosMediaItem.photo(LocalFile(bytes: Uint8List(size), name: 'a.jpg', mime: 'image/jpeg'));
  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 200 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(ok(), isTrue);
  }

  group('model', () {
    test('only photos or a video is a message too; empty is none', () {
      images = ['a', 'b'];
      video = 'v';
      still = 's';
      final m = SosMessage.fromJson(msg())!;
      expect((m.images.length, m.video!.durationSec, m.video!.thumbnail!.fileId, m.type, m.hasWords), (2, 42, 'v/still', null, false));
      final i = SosIncident.fromJson(sos());
      expect((i.imageCount, i.hasVideo, i.messageType), (2, true, null));
      images = [];
      video = null;
      expect(SosMessage.fromJson(msg()), isNull);
      final gone = i.copyWith(message: SosMessage.parse(msg()));
      expect((gone.message, gone.hasMessage, gone.imageCount, gone.hasVideo), (null, false, 0, false));
    });

    test('the chip', () {
      expect(sosMessageChip('text', images: 2, video: true), 'Text + 2 photos + video');
      expect(sosMessageChip(null, images: 1), '1 photo');
      expect(sosMessageChip(null, video: true), 'Video');
      expect(sosMessageChip('both', video: true), 'Text + voice note + video');
      expect(sosMessageChip('audio'), 'Has a voice note');
    });
  });

  group('queue', () {
    test('each goes in by itself; text is untouched; the video with its still', () async {
      text = 'Help';
      out.addMedia('i1', [photo(), photo(), SosMediaItem.video('/tmp/a.mov')]);
      await until(() => out.media('i1').isEmpty);
      expect(count('POST /v1/sos/i1/message/images'), 2);
      final uploads = bodies('POST /v1/files/uploads').cast<Map<String, dynamic>>();
      expect(uploads.map((u) => u['purpose']), unorderedEquals(['sos_image', 'sos_image', 'sos_video', 'sos_video_thumb']));
      expect(uploads.firstWhere((u) => u['purpose'] == 'sos_video')['durationSec'], 42);
      expect(uploads.firstWhere((u) => u['purpose'] == 'sos_video')['mime'], 'video/quicktime');
      final set = bodies('POST /v1/sos/i1/message').single! as Map;
      expect((purposes[set['videoFileId']], purposes[set['videoThumbFileId']], set.length), ('sos_video', 'sos_video_thumb', 2));
      expect((out.sent('i1')!.text, out.sent('i1')!.images.length, out.sent('i1')!.video != null), ('Help', 2, true));
      expect(tools.discarded, ['/tmp/a.mov']);
    });

    test('no still: the video goes without', () async {
      tools.still = false;
      out.addMedia('i1', [SosMediaItem.video('/tmp/a.mov')]);
      await until(() => out.media('i1').isEmpty);
      expect(bodies('POST /v1/sos/i1/message').single, {'videoFileId': 'f1'});
    });

    test('what each error says, and which can be retried', () async {
      Future<SosMediaItem> fail(SosMediaItem i) async {
        out.addMedia('i1', [i]);
        await until(() => i.error != null);
        return i;
      }

      var i = await fail(photo(15 * 1024 * 1024 + 1));
      expect((i.problem(live: true), i.canRetry), ('Photo must be under 15 MB', false));
      expect(log, isEmpty);
      i = await fail(SosMediaItem.photo(LocalFile(bytes: Uint8List(9), name: 'a.gif', mime: 'image/gif')));
      expect((i.problem(live: true), i.canRetry), ('This file type isn\'t supported', false));
      routes['PUT /put/f1'] = (_) => err(422, 'IMAGE_INVALID');
      i = await fail(photo());
      expect((i.problem(live: true), i.canRetry), ('This photo can\'t be used', false));
      routes['POST /v1/files/uploads'] = (_) => err(400, 'VALIDATION_FAILED', path: 'sizeBytes');
      expect((await fail(SosMediaItem.video('/v'))).problem(live: true), 'Video must be under 100 MB');
      routes['POST /v1/files/uploads'] = (_) => err(507, 'SOS_MEDIA_STORAGE_LOW');
      i = await fail(SosMediaItem.video('/v'));
      expect((i.problem(live: true), i.canRetry), ('Video can\'t be added right now. Your SOS is active.', true));
      // A newer video took the place of the failed one.
      expect(out.media('i1').where((x) => x.isVideo), [i]);
    });

    test('retry goes on from where it stopped; a lost upload is sent again', () async {
      final add = routes['POST /v1/sos/i1/message/images']!;
      routes['POST /v1/sos/i1/message/images'] = (_) => err(500, 'INTERNAL');
      final i = photo();
      out.addMedia('i1', [i]);
      await until(() => i.error != null);
      expect((i.uploaded, i.canRetry), (true, true));
      var first = true;
      routes['POST /v1/sos/i1/message/images'] = (b) {
        if (!first) return add(b);
        first = false;
        return err(409, 'UPLOAD_NOT_COMPLETE');
      };
      await out.retryMedia('i1', i);
      expect(count('POST /v1/files/uploads'), 2);
      expect(images, ['f2']);
      expect(out.media('i1'), isEmpty);
    });

    test('the SOS ended, or was cancelled: nothing is left', () async {
      routes['POST /v1/sos/i1/message/images'] = (_) => err(409, 'SOS_STATE_CONFLICT');
      out.addMedia('i1', [photo()]);
      await until(() => out.media('i1').isEmpty);
      await until(() => count('DELETE /v1/files/f1') == 1);
      out.addMedia('i1', [SosMediaItem.video('/tmp/b.mov')]);
      out.drop('i1');
      expect(out.media('i1'), isEmpty);
      expect(tools.cancelled, hasLength(1));
      await until(() => tools.discarded.contains('/tmp/b.mov'));
      expect(count('POST /v1/sos/i1/message'), 0);
    });

    test('remove a photo and the video; one already out is no error', () async {
      images = ['a', 'b'];
      video = 'v';
      await out.removePhoto('i1', 'a');
      expect(out.sent('i1')!.images.single.fileId, 'b');
      await out.removeVideo('i1', 'v');
      expect(bodies('POST /v1/sos/i1/message').single, {'videoFileId': null});
      await out.removePhoto('i1', 'zzz');
      await out.removePhoto('i1', 'b');
      expect(out.sent('i1')!.isEmpty, isTrue);
    });
  });

  group('upload from disk and download', () {
    test('a file is hashed and sent as it is', () async {
      final f = File('${dir.path}/v.mp4')..writeAsBytesSync(List.generate(300000, (i) => i % 251));
      List<int>? sent;
      final tokens = TokenStore();
      await tokens.save(access: 'a', refresh: 'r', expiresIn: 900);
      FileService.instance.apiOverride = ApiClient(tokens: tokens, baseUrl: 'https://x', client: MockClient((r) async {
        if (r.url.path.endsWith('uploads')) {
          log.add(('up', jsonDecode(r.body)));
          return json(201, {'fileId': 'f', 'uploadUrl': 'https://x/put', 'headers': {}});
        }
        if (r.method == 'PUT') {
          sent = r.bodyBytes;
          return http.Response('', 200);
        }
        return json(200, {'id': 'f', 'purpose': 'sos_video', 'mime': 'video/mp4', 'sizeBytes': 300000, 'uploadStatus': 'uploaded'});
      }));
      final seen = <double>[];
      await FileService.instance.upload(LocalFile.onDisk(path: f.path, size: 300000, name: 'v.mp4', mime: 'video/mp4'), 'sos_video', onProgress: seen.add);
      expect(sent, f.readAsBytesSync());
      expect((log.last.$2! as Map)['sizeBytes'], 300000);
      expect((log.last.$2! as Map)['sha256'], hasLength(64));
      expect(seen.last, 1);
    });

    test('a refused link is renewed once; a removed video says so; cancel leaves nothing', () async {
      images = ['a'];
      video = 'v';
      final m = SosMessage.fromJson(msg())!;
      routes['GET /dl/v/0'] = (_) => http.Response('', 403);
      final f = await SosMediaStore.instance.video('i1', m.video!);
      expect(f.readAsBytesSync(), _png);
      expect(f.path, endsWith('.mov'));
      expect(count('GET /v1/sos/i1/message'), 1);
      // Expired photos ask once together.
      images = ['a', 'b'];
      final old = SosMessage.fromJson(msg(expires: -10))!;
      await Future.wait([for (final i in old.images) SosMediaStore.instance.image('i1', i)]);
      expect(count('GET /v1/sos/i1/message'), 2);
      await expectLater(SosMediaStore.instance.video('i1', m.video!, cancelled: () => true), throwsA(isA<ApiException>()));
      expect(Directory('${dir.path}/sos_video').listSync(), isEmpty);
      video = null;
      await expectLater(SosMediaStore.instance.video('i1', m.video!), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('which videos go as they are', () async {
      final real = VideoTools();
      final rule = uploadRules['sos_video']!;
      final ok = File('${dir.path}/a.mp4')..writeAsBytesSync(mp4(['avc1', 'mp4a']));
      final f = await real.forSos(ok.path, id: '1', mimes: rule.mimes, maxBytes: rule.maxBytes);
      expect((f.path, f.mime, f.size), (ok.path, 'video/mp4', ok.lengthSync()));
      // Can't be converted here: the original goes when it may.
      final hevc = File('${dir.path}/b.mov')..writeAsBytesSync(mp4(['hvc1', 'mp4a']));
      expect((await real.forSos(hevc.path, id: '2', mimes: rule.mimes, maxBytes: rule.maxBytes)).mime, 'video/quicktime');
      await expectLater(real.forSos(ok.path, id: '3', mimes: rule.mimes, maxBytes: 10), throwsA(isA<ApiException>().having((e) => e.fields.keys, 'fields', ['sizeBytes'])));
      final odd = File('${dir.path}/c.avi')..writeAsBytesSync([1]);
      await expectLater(real.forSos(odd.path, id: '4', mimes: rule.mimes, maxBytes: rule.maxBytes), throwsA(isA<ApiException>().having((e) => e.fields.keys, 'fields', ['mime'])));
    });
  });

  group('screens', () {
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> app(WidgetTester t, Widget home) async {
      t.view.physicalSize = const Size(780, 3600);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: home));
      await settle(t);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20));
    }

    testWidgets('create: up to 5 photos and a video, uploading at once; the SOS goes without them', (t) async {
      final picker = ImagePickerPlatform.instance = _Picker();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/geolocator'), (c) async => null);
      await app(t, const SosScreen(standalone: true));
      await t.tap(find.text('Add photos'));
      await settle(t);
      expect(find.text('Camera'), findsOneWidget);
      await t.tap(find.text('Gallery'));
      await settle(t);
      expect(picker.limit, 5);
      expect(find.text('Photos 5/5'), findsOneWidget);
      expect(bodies('POST /v1/files/uploads'), hasLength(5));
      expect(find.bySemanticsLabel('Remove the photo'), findsNWidgets(5));
      await t.tap(find.bySemanticsLabel('Remove the photo').first);
      await settle(t);
      expect(find.text('Photos 4/5'), findsOneWidget);
      expect(log.where((l) => l.$1.startsWith('DELETE /v1/files/')), hasLength(1));

      await t.tap(find.text('Add video'));
      await settle(t);
      await t.tap(find.text('Record'));
      await settle(t);
      expect(picker.maxDuration, isNull);
      expect(find.text('Replace video'), findsOneWidget);
      expect(log.where((l) => l.$1.contains('/sos/i1/')), isEmpty);
      // Leaving without an SOS deletes the uploads.
      await done(t);
      expect(log.where((l) => l.$1.startsWith('DELETE /v1/files/')), hasLength(7));
    });

    testWidgets('live: progress, a failure with Retry, then the picture; remove', (t) async {
      final gate = Completer<http.Response>();
      routes['PUT /put/f1'] = (_) => gate.future;
      await app(t, SosActiveScreen(incident: SosIncident.fromJson(sos())));
      expect(find.text('Add a message'), findsOneWidget);
      out.addMedia('i1', [photo()]);
      await settle(t);
      expect(find.textContaining('Photo · Uploading'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      gate.complete(err(500, 'INTERNAL'));
      await settle(t);
      expect(find.text('The photo didn\'t go through'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await settle(t);
      expect(images, ['f2']);
      expect(find.text('Photos 1/5'), findsOneWidget);
      // Words are still to be added: photos alone don't make a message card.
      expect(find.text('Add a message'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Remove photo 1'));
      await settle(t);
      expect(images, isEmpty);
      expect(find.text('Add photos'), findsOneWidget);
      await done(t);
    });

    testWidgets('a trusted contact sees only the counts', (t) async {
      images = ['a', 'b'];
      video = 'v';
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos(role: 'contact', message: false)});
      await app(t, SosActiveScreen(incident: SosIncident.fromJson(sos(role: 'contact', message: false))));
      expect(find.textContaining('2 photos + video'), findsOneWidget);
      expect(find.byType(SosMediaEditor), findsNothing);
      await done(t);
    });

    testWidgets('advocate: everything before accepting and after it, changes live', (t) async {
      images = ['a', 'b'];
      video = 'v';
      still = 's';
      text = 'At the gate';
      var mine = 'notified';
      routes['GET /v1/sos/i1/brief'] = (_) => json(200, {'id': 'i1', 'category': 'A', 'distanceKm': 1.5, 'raisedAt': iso(-30), 'status': 'active', 'acceptedCount': 0, 'myStatus': mine, 'hasMessage': true, 'messageType': 'text', 'imageCount': 2, 'hasVideo': true});
      routes['POST /v1/sos/i1/seen'] = (_) => http.Response('', 204);
      routes['POST /v1/sos/i1/accept'] = (_) => json(200, {'responder': {'id': 'me', 'name': 'Me', 'status': 'accepted'}, 'requester': {'id': 'r', 'name': 'Priya'}, 'chatThreadId': 'th', 'message': msg()});
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos(role: 'responder')});
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('TEXT + 2 PHOTOS + VIDEO'), findsOneWidget);
      // To decide with: the words, the photos and the video, open to a tap.
      expect(find.text('At the gate'), findsOneWidget);
      expect(find.descendant(of: find.byType(SosMediaTiles), matching: find.byType(Image)), findsNWidgets(3));
      expect(find.text('Slide to accept'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Photo 1 of 2'));
      await settle(t);
      expect(find.text('1 of 2'), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(t);
      // Added while deciding.
      stamp = 3;
      text = 'Now at the station';
      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg()});
      await settle(t);
      expect(find.text('Now at the station'), findsOneWidget);
      // The label follows what is there now.
      stamp = 4;
      images = ['a', 'b', 'c'];
      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg()});
      await settle(t);
      expect(find.text('TEXT + 3 PHOTOS + VIDEO'), findsOneWidget);
      // Changed while offline: asked for again.
      stamp = 5;
      images = ['a', 'b'];
      text = 'At the gate';
      RealtimeService.instance.handle('connect', const {});
      await settle(t);
      expect(find.text('At the gate'), findsOneWidget);
      expect(find.bySemanticsLabel('Photo 2 of 2'), findsOneWidget);
      // No longer mine to see: the card goes.
      final ok = routes['GET /v1/sos/i1/message']!;
      routes['GET /v1/sos/i1/message'] = (_) => err(404, 'NOT_FOUND');
      await expectLater(SosService.instance.message('i1'), throwsA(isA<ApiException>()));
      await settle(t);
      expect(find.byType(SosMediaTiles), findsNothing);
      routes['GET /v1/sos/i1/message'] = ok;
      await done(t);

      // A server that keeps it until then: the label only, and no error.
      final open = routes['GET /v1/sos/i1/message']!;
      routes['GET /v1/sos/i1/message'] = (_) => err(404, 'NOT_FOUND');
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('TEXT + 2 PHOTOS + VIDEO'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsNothing);
      expect(find.textContaining('exact location and message once you accept'), findsOneWidget);
      expect(find.text('Load their message again'), findsNothing);
      await done(t);
      // No connection: it can be asked for again.
      routes['GET /v1/sos/i1/message'] = (_) => err(500, 'INTERNAL');
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      routes['GET /v1/sos/i1/message'] = open;
      await t.tap(find.text('Load their message again'));
      await settle(t);
      expect(find.byType(SosMediaTiles), findsOneWidget);
      await done(t);

      log.clear();
      SosMediaStore.instance.clear();
      round = 0;
      mine = 'accepted';
      await app(t, const IncomingSosScreen(incidentId: 'i1'));
      expect(find.text('At the gate'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsOneWidget);
      // Each picture once, however often the links change.
      expect((count('GET /dl/a/0'), count('GET /dl/b/0'), count('GET /dl/s/0'), count('GET /dl/v/0')), (1, 1, 1, 0));
      expect(find.descendant(of: find.byType(SosMediaTiles), matching: find.byType(Image)), findsNWidgets(3));
      await t.tap(find.bySemanticsLabel('Photo 2 of 2'));
      await settle(t);
      expect(find.text('2 of 2'), findsOneWidget);
      await t.tap(find.byType(BackButton).evaluate().isEmpty ? find.byIcon(LucideIcons.chevronLeft).last : find.byType(BackButton));
      await settle(t);

      stamp = 9;
      images = [];
      video = text = null;
      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg()});
      await settle(t);
      expect(find.byType(SosMediaTiles), findsNothing);
      await done(t);
    });

    testWidgets('chat: the SOS message is pinned at the top, for both sides', (t) async {
      images = ['a'];
      video = 'v';
      still = 's';
      text = 'At the gate';
      Map<String, Object?> chat(String id, String body, int at) => {'id': id, 'threadId': 'th', 'kind': 'text', 'senderId': 'u9', 'body': body, 'createdAt': iso(at)};
      routes['GET /v1/chats/th'] = (_) => json(200, {'id': 'th', 'kind': 'sos', 'title': 'SOS-1', 'sosIncidentId': 'i1', 'members': []});
      routes['GET /v1/chats/th/messages'] = (_) => json(200, {'items': [chat('m2', 'After', 60), chat('m1', 'Before', -60)], 'nextCursor': null});
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': {...sos(role: 'responder'), 'requester': {'id': 'r', 'name': 'Priya Joshi'}}});
      await app(t, const ChatScreen(threadId: 'th'));
      expect(find.textContaining('Priya\'s SOS message'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsOneWidget);
      double y(String s) => t.getCenter(find.text(s)).dy;
      expect(y('At the gate') < y('Before') && y('Before') < y('After'), isTrue);
      // Folded to its title and back; the keyboard folds it too.
      await t.tap(find.textContaining('SOS message'));
      await settle(t);
      expect(find.text('At the gate'), findsNothing);
      await t.tap(find.textContaining('SOS message'));
      await settle(t);
      expect(find.text('At the gate'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Photo 1 of 1'));
      await settle(t);
      expect(find.byType(SosPhotoViewer), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(t);

      // Changed while the chat is open; another SOS is none of its business.
      stamp = 90;
      text = 'Inside now';
      RealtimeService.instance.handle('sos:message', {'incidentId': 'other', 'message': msg()});
      await settle(t);
      expect(find.text('Inside now'), findsNothing);
      RealtimeService.instance.handle('sos:message', {'incidentId': 'i1', 'message': msg()});
      await settle(t);
      expect(y('Inside now') < y('Before'), isTrue);
      final ok = routes['GET /v1/sos/i1/message']!;
      routes['GET /v1/sos/i1/message'] = (_) => err(404, 'NOT_FOUND');
      await expectLater(SosService.instance.message('i1'), throwsA(isA<ApiException>()));
      await settle(t);
      expect(find.byType(SosMediaTiles), findsNothing);
      expect(find.text('Before'), findsOneWidget);
      routes['GET /v1/sos/i1/message'] = ok;
      await done(t);

      // The one who raised it, in a chat without messages yet.
      routes['GET /v1/chats/th/messages'] = (_) => json(200, {'items': [], 'nextCursor': null});
      routes['GET /v1/sos/i1'] = (_) => json(200, {'incident': sos()});
      await app(t, const ChatScreen(threadId: 'th', sosIncidentId: 'i1'));
      expect(find.textContaining('Your SOS message'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsOneWidget);
      t.view.viewInsets = const FakeViewPadding(bottom: 600);
      await settle(t);
      expect(find.byType(SosMediaTiles), findsNothing);
      t.view.viewInsets = FakeViewPadding.zero;
      await done(t);
    });

    testWidgets('after the end: the report keeps the message, for who may see it', (t) async {
      images = ['a'];
      text = 'At the gate';
      routes['GET /v1/sos/i1/report'] = (_) => json(200, {'summary': {'id': 'i1', 'code': 'SOS-1', 'status': 'resolved', 'category': 'A', 'raisedAt': iso(-600)}, 'timeline': [], 'responders': [], 'calls': []});
      await app(t, const IncidentReportScreen(incidentId: 'i1'));
      expect(find.text('At the gate'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsOneWidget);
      await done(t);
      routes['GET /v1/sos/i1/message'] = (_) => err(404, 'NOT_FOUND');
      await app(t, const IncidentReportScreen(incidentId: 'i1'));
      expect(find.text('Raised'), findsOneWidget);
      expect(find.byType(SosMediaTiles), findsNothing);
      await done(t);
    });

    testWidgets('the video is downloaded, played from the phone and deleted', (t) async {
      final player = VideoPlayerPlatform.instance = FakePlayer();
      video = 'v';
      final v = SosMessage.fromJson(msg())!.video!;
      await app(t, const Scaffold());
      // Real files: as long as they take, also on a busy machine.
      Future<void> real(bool Function() ok) async {
        for (var i = 0; i < 300 && !ok(); i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
          await t.pump(const Duration(milliseconds: 50));
        }
      }

      final gate = Completer<void>();
      routes['GET /dl/v/0'] = (_) async {
        await gate.future;
        return http.Response.bytes(List.filled(500, 1), 200);
      };
      navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => SosVideoScreen(incidentId: 'i1', video: v)));
      await real(() => log.any((l) => l.$1 == 'GET /dl/v/0'));
      expect(find.textContaining('Downloading'), findsOneWidget);
      gate.complete();
      await real(() => player.calls.contains('play'));
      final opened = player.opened.single;
      expect(opened, allOf(startsWith('file://'), endsWith('.mov')));
      expect(player.calls, contains('play'));
      final f = File.fromUri(Uri.parse(opened));
      expect(f.existsSync(), isTrue);
      navigatorKey.currentState!.pop();
      await t.pump(const Duration(seconds: 1));
      await real(() => !f.existsSync());
      expect(f.existsSync(), isFalse);
      await done(t);
    });
  });

  test('demo backend: photos and video next to the text', () async {
    SosService.instance.apiOverride = ChatService.instance.apiOverride = FileService.instance.apiOverride = null;
    DemoBackend.instance.reset();
    final s = SosService.instance;
    Future<String> up(String purpose, String mime) async => (await FileService.instance.upload(LocalFile(bytes: Uint8List(10), name: 'a', mime: mime), purpose)).id;
    final id = (await s.raise(location: at, messageText: 'Help')).incident.id;
    final ids = [for (var i = 0; i < 6; i++) await up('sos_image', 'image/jpeg')];
    for (final i in [...ids.take(5), ids.first]) {
      await s.addImage(id, i);
    }
    await expectLater(s.addImage(id, ids.last), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'SOS_MESSAGE_IMAGE_LIMIT')));
    await s.setVideo(id, await up('sos_video', 'video/mp4'), thumbFileId: await up('sos_video_thumb', 'image/jpeg'));
    await s.removeImage(id, ids.first);
    var m = (await s.setMessage(id, text: 'New'))!;
    expect((m.text, m.images.length, m.video!.thumbnail != null), ('New', 4, true));
    m = (await s.removeVideo(id))!;
    expect((m.video, m.images.length, m.text), (null, 4, 'New'));
    final i = await s.incident(id);
    expect((i.imageCount, i.hasVideo, i.messageType), (4, false, 'text'));
    DemoBackend.instance.reset();
  });

  test('demo backend: alerted advocates read it until they decline', () async {
    SosService.instance.apiOverride = ChatService.instance.apiOverride = FileService.instance.apiOverride = null;
    DemoBackend.instance.reset();
    final s = SosService.instance;
    await s.incoming();
    expect((await s.message('sos-near'))?.text, isNotNull);
    await s.decline('sos-near');
    await expectLater(s.message('sos-near'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
    DemoBackend.instance.reset();
  });
}
