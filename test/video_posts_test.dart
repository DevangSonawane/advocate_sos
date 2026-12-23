// Video posts, against the demo backend, with stand-ins for the phone's
// video tools, the picker and the player.
import 'dart:async';
import 'dart:convert';

import 'package:advocate_sos/core/media/mp4.dart';
import 'package:advocate_sos/core/media/video_tools.dart';
import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/feed_service.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/plan_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/network/compose_post_screen.dart';
import 'package:advocate_sos/features/network/post_video.dart';
import 'package:advocate_sos/features/network/post_widgets.dart';
import 'package:advocate_sos/features/network/video_edit_screen.dart';
import 'package:advocate_sos/features/plans/plan_limit_sheet.dart';
import 'package:advocate_sos/features/plans/plans_screen.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class FakeTools extends VideoTools {
  VideoInfo info = const VideoInfo(duration: Duration(seconds: 42), size: Size(1920, 1080));
  Object? compressError;
  Completer<void>? hold;
  final cuts = <(Duration, Duration)>[];
  final cancelled = <String>[];
  final discarded = <String>[];
  int size = 1000;

  @override
  Future<VideoInfo> probe(String path) async => info;
  @override
  Future<List<Uint8List>> frames(String path, List<Duration> at, {required double side, int quality = 85}) async => [for (final _ in at) _png];
  @override
  Future<(LocalFile, int)> compress(String path, {required String id, required Duration start, required Duration end, void Function(double)? onProgress}) async {
    cuts.add((start, end));
    onProgress?.call(0.5);
    await hold?.future;
    if (cancelled.contains(id)) throw const VideoCancelled();
    if (compressError case final Object e) throw e;
    return (LocalFile(bytes: Uint8List(size), name: 'video.mp4', mime: 'video/mp4'), videoSeconds(end - start));
  }

  @override
  Future<void> cancel(String id) async {
    cancelled.add(id);
    if (hold?.isCompleted == false) hold!.complete();
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}

class FakePicker extends ImagePickerPlatform {
  Duration? maxDuration;
  int asked = 0;
  @override
  Future<XFile?> getVideo({required ImageSource source, CameraDevice preferredCameraDevice = CameraDevice.rear, Duration? maxDuration}) async {
    asked++;
    this.maxDuration = maxDuration;
    return XFile('/tmp/picked.mov');
  }
}

class FakePlayer extends VideoPlayerPlatform {
  final opened = <String>[];
  final calls = <String>[];
  final events = <int, StreamController<VideoEvent>>{};

  /// Links that won't open.
  bool Function(String uri) broken = (_) => false;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = opened.length;
    final uri = options.dataSource.uri!;
    opened.add(uri);
    final c = events[id] = StreamController<VideoEvent>();
    broken(uri)
        ? c.addError(PlatformException(code: 'VideoError', message: '403'))
        : c.add(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 42), size: const Size(1280, 720)));
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<void> seekTo(int playerId, Duration position) async => calls.add('seek ${position.inSeconds}');
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<Duration> getPosition(int playerId) async => const Duration(seconds: 7);
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}

/// An MP4 with one track per codec.
Uint8List mp4(List<String> codecs) {
  List<int> box(String type, List<int> body) => [...(ByteData(4)..setUint32(0, body.length + 8)).buffer.asUint8List(), ...ascii.encode(type), ...body];
  List<int> trak(String c) => box('trak', box('mdia', box('minf', box('stbl', box('stsd', [0, 0, 0, 0, 0, 0, 0, 1, ...box(c, List.filled(20, 0))])))));
  return Uint8List.fromList([...box('ftyp', [1, 2, 3, 4]), ...box('mdat', List.filled(50, 7)), ...box('moov', [for (final c in codecs) ...trak(c)])]);
}

ApiException limit(Map<String, Object?> d) => ApiException('PLAN_LIMIT_REACHED', 'server words', status: 402, details: {'feature': 'videoPostsPerMonth', ...d});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final demo = DemoBackend.instance;
  final feed = FeedService.instance;
  final files = FileService.instance;
  final plans = PlanService.instance;
  late FakeTools tools;
  late FakePicker picker;
  late FakePlayer player;

  setUp(() {
    demo.reset();
    plans.clear();
    Session.instance.setRole(Role.advocate);
    VideoTools.instance = tools = FakeTools();
    ImagePickerPlatform.instance = picker = FakePicker();
    VideoPlayerPlatform.instance = player = FakePlayer();
  });
  tearDown(() {
    feed.apiOverride = files.apiOverride = plans.apiOverride = null;
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
  });

  Future<void> settle(WidgetTester t, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, Widget w, {Size size = const Size(390, 900)}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }

  /// Video button → library → edit screen → Use video.
  Future<void> addVideo(WidgetTester t) async {
    await t.tap(find.text('Video'));
    await settle(t);
    await t.tap(find.text('Choose from library'));
    await settle(t);
    await t.tap(find.text('Use video'));
    await settle(t);
  }

  int count(String line) => demo.log.where((l) => l == line).length;
  LocalFile video([int n = 1000]) => LocalFile(bytes: Uint8List(n), name: 'v.mp4', mime: 'video/mp4');
  LocalFile cover() => LocalFile(bytes: _png, name: 'c.jpg', mime: 'image/jpeg');
  Future<FeedPost> made({String? body}) async => feed.create(
        body: body,
        videoFileId: (await files.upload(video(), 'feed_video', durationSec: 42)).id,
        thumbnailFileId: (await files.upload(cover(), 'feed_video_thumb')).id,
        guidelinesAccepted: true,
      );

  group('Rules', () {
    test('type and size of the video and its cover', () {
      expect(FileService.check(video(), 'feed_video'), isNull);
      expect(FileService.check(video(50 << 20), 'feed_video'), isNull);
      expect(FileService.check(video((50 << 20) + 1), 'feed_video'), contains('50 MB'));
      expect(FileService.check(LocalFile(bytes: Uint8List(9), name: 'x', mime: 'video/quicktime'), 'feed_video'), isNotNull);
      for (final (mime, ok) in [('image/jpeg', true), ('image/png', true), ('image/webp', true), ('image/heic', false)]) {
        expect(FileService.check(LocalFile(bytes: Uint8List(9), name: 'x', mime: mime), 'feed_video_thumb') == null, ok, reason: mime);
      }
      expect(FileService.check(LocalFile(bytes: Uint8List((5 << 20) + 1), name: 'x', mime: 'image/jpeg'), 'feed_video_thumb'), contains('5 MB'));
    });

    test('720p at most, whole seconds rounded up, 1 to 60', () {
      expect(scaleTo720p(const Size(1280, 720)), 1);
      expect(scaleTo720p(const Size(640, 480)), 1);
      expect(scaleTo720p(const Size(1080, 1920)), closeTo(2 / 3, 1e-9));
      expect(scaleTo720p(const Size(3840, 2160)), closeTo(1 / 3, 1e-9));
      expect(scaleTo720p(const Size(1080, 1080)), closeTo(2 / 3, 1e-9));
      expect([for (final ms in [200, 1000, 41001, 59900, 60040]) videoSeconds(Duration(milliseconds: ms))], [1, 1, 42, 60, 60]);
    });

    test('only H.264 with AAC goes out', () {
      expect(mp4Codecs(mp4(['avc1', 'mp4a'])), {'avc1', 'mp4a'});
      expect(isPlayableMp4(mp4(['avc1', 'mp4a'])), isTrue);
      expect(isPlayableMp4(mp4(['avc1'])), isTrue, reason: 'no sound is fine');
      expect(isPlayableMp4(mp4(['hvc1', 'mp4a'])), isFalse);
      expect(isPlayableMp4(mp4(['avc1', 'Opus'])), isFalse);
      expect(isPlayableMp4(mp4(['mp4a'])), isFalse);
      expect(isPlayableMp4(Uint8List.fromList(List.filled(100, 255))), isFalse);
      expect(isPlayableMp4(Uint8List(0)), isFalse);
    });

    test('the plan: missing or 0 = not included, null = unlimited', () {
      MyPlan plan(List<Map<String, Object?>> usage) => MyPlan.fromJson({'plan': {'id': 'p', 'name': 'P'}, 'usage': usage});
      Map<String, Object?> u(int? limit, int used) => {'feature': 'videoPostsPerMonth', 'limit': limit, 'used': used};
      expect(plan([]).videoPosts.included, isFalse);
      expect(plan([u(0, 0)]).videoPosts.included, isFalse);
      expect((plan([u(3, 2)]).videoPosts.included, plan([u(3, 2)]).videoPosts.usedUp), (true, false));
      expect(plan([u(3, 3)]).videoPosts.usedUp, isTrue);
      expect((plan([u(null, 99)]).videoPosts.included, plan([u(null, 99)]).videoPosts.usedUp), (true, false));
      expect(plan([u(3, 2)]).videoPosts.label, 'Video posts a month');
    });

    test('what the 402 says', () {
      expect(planLimitText(limit({'limit': 3, 'used': 3})), 'You\'ve used 3 of 3 video posts this month');
      expect(planLimitText(limit({'limit': 0, 'used': 0})), 'Video posts aren\'t in your plan');
      expect(planLimitText(limit({})), 'Video posts aren\'t in your plan');
    });
  });

  group('API', () {
    test('exactly the guide\'s requests, video first', () async {
      final sent = <(String, Map<String, dynamic>, Map<String, String>)>[];
      var n = 0;
      final api = ApiClient(
        tokens: TokenStore()..accessToken = 't'..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x',
        client: MockClient((r) async {
          if (r.method == 'POST' && r.body.isNotEmpty) sent.add((r.url.path, jsonDecode(r.body) as Map<String, dynamic>, r.headers));
          if (r.url.path == '/v1/files/uploads') return http.Response(jsonEncode({'fileId': 'f${++n}', 'uploadUrl': 'https://x/put', 'headers': {'Content-Type': 'video/mp4'}}), 201);
          if (r.method == 'PUT') {
            expect(r.headers.containsKey('Authorization'), isFalse);
            expect(r.bodyBytes.length, anyOf(200000, _png.length));
            return http.Response('', 200);
          }
          if (r.url.path.endsWith('/complete')) return http.Response(jsonEncode({'id': 'f$n', 'purpose': 'p', 'mime': 'm', 'sizeBytes': 1, 'uploadStatus': 'uploaded'}), 200);
          return http.Response(jsonEncode({'id': 'post', 'author': {'id': 'me', 'fullName': 'A'}}), 201);
        }),
      );
      files.apiOverride = feed.apiOverride = api;
      final v = await files.upload(video(200000), 'feed_video', durationSec: 42);
      final c = await files.upload(cover(), 'feed_video_thumb');
      await feed.create(body: ' Caption ', tags: ['bail'], videoFileId: v.id, thumbnailFileId: c.id, guidelinesAccepted: true);
      expect(sent[0].$2.keys, {'purpose', 'mime', 'sizeBytes', 'sha256', 'durationSec'});
      expect((sent[0].$2['purpose'], sent[0].$2['mime'], sent[0].$2['sizeBytes'], sent[0].$2['durationSec']), ('feed_video', 'video/mp4', 200000, 42));
      expect(sent[0].$2['sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(sent[1].$2['purpose'], 'feed_video_thumb');
      expect(sent[1].$2.containsKey('durationSec'), isFalse);
      expect(sent[2].$2, {'body': 'Caption', 'tags': ['bail'], 'videoFileId': 'f1', 'thumbnailFileId': 'f2', 'guidelinesAccepted': true});
      expect(sent[2].$3['Idempotency-Key'], isNotNull);
    });

    test('a video post reads back; photo and text posts have none', () async {
      final p = await made();
      expect(p.media, isEmpty);
      expect((p.video!.durationSec, p.body), (42, null));
      expect(p.video!.thumbnail!.url, isNotNull);
      expect(p.video!.expired, isFalse);
      expect(p.copyWith(likeCount: 3).video, same(p.video), reason: 'a like must not lose the video');
      expect((await feed.post('post-1')).video, isNull);
      expect((await plans.loadMine()).videoPosts.used, 1);
    });

    test('402 before a single byte is sent', () async {
      demo.videoPosts(limit: 2, used: 2);
      await expectLater(files.upload(video(), 'feed_video', durationSec: 4), throwsA(isA<ApiException>().having((e) => (e.status, e.details!['used']), 'e', (402, 2))));
      expect(demo.log.where((l) => l.startsWith('PUT')), isEmpty);
      expect((await files.upload(cover(), 'post_media')).id, isNotEmpty, reason: 'photos still work');
    });

    test('cancelling stops the sending and deletes the file', () async {
      var stop = false, seen = 0;
      await expectLater(
        files.upload(video(1 << 20), 'feed_video', durationSec: 4, cancelled: () => stop, onProgress: (_) {
          if (++seen == 3) stop = true;
        }),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CANCELLED')),
      );
      await Future<void>.delayed(Duration.zero);
      expect(seen, lessThan(16));
      expect(demo.log.where((l) => l.endsWith('/complete')), isEmpty);
      expect(demo.log.where((l) => l.startsWith('DELETE /v1/files/')), hasLength(1));
    });
  });

  group('Composer', () {
    testWidgets('trim, compress, upload, post', (t) async {
      demo.videoPosts(limit: 3, used: 1);
      await open(t, const ComposePostScreen());
      expect(find.text('Videos: 1 / 3 this month'), findsOneWidget);
      await addVideo(t);
      expect(picker.maxDuration, const Duration(seconds: 60));
      expect(tools.cuts.single, (Duration.zero, const Duration(seconds: 42)));
      expect(find.text('Video · 0:42'), findsOneWidget);
      expect(find.text('Ready to post'), findsOneWidget);
      demo.log.removeWhere((l) => l.startsWith('GET'));
      // No caption needed.
      await t.tap(find.text('Post'));
      await settle(t);
      await t.tap(find.text('I have read and agree to the guidelines'));
      await t.pump();
      await t.tap(find.text('Agree and post'));
      await settle(t);
      expect(count('POST /v1/posts'), 1);
      expect(demo.log.where((l) => l.startsWith('DELETE')), isEmpty, reason: 'the posted files stay');
      expect(tools.discarded, ['/tmp/picked.mov']);
      expect((await t.runAsync(() => feed.byUser('me')))!.$1.first.video, isNotNull);
      await close(t);
    });

    testWidgets('not in the plan: locked, opens the plans, nothing is picked', (t) async {
      demo.videoPosts(limit: 0);
      await open(t, const ComposePostScreen());
      expect(find.textContaining('vailable on higher plans'), findsOneWidget);
      await t.tap(find.text('Video'));
      await settle(t);
      expect(find.byType(PlansScreen), findsOneWidget);
      expect(picker.asked, 0);
      await close(t);
    });

    testWidgets('used up: locked until the reset', (t) async {
      demo.videoPosts(limit: 2, used: 2);
      await open(t, const ComposePostScreen());
      expect(find.textContaining(RegExp(r'^Videos: 2 / 2 this month · more from 1 [A-Z][a-z]{2}$')), findsOneWidget);
      await t.tap(find.text('Video'));
      await settle(t);
      expect(find.text('You\'ve used 2 of 2 video posts this month'), findsOneWidget);
      expect(find.textContaining('Resets on 1 '), findsOneWidget);
      await t.tap(find.text('OK'));
      await settle(t);
      expect(picker.asked, 0);
      await close(t);
    });

    testWidgets('unlimited shows no count', (t) async {
      demo.videoPosts(limit: null, used: 40);
      await open(t, const ComposePostScreen());
      expect(find.textContaining('this month'), findsNothing);
      await t.tap(find.text('Video'));
      await settle(t);
      expect(find.text('Record a video'), findsOneWidget);
      await close(t);
    });

    testWidgets('the limit is hit only at the upload: sheet, and the text stays', (t) async {
      demo.videoPosts(limit: 2, used: 1);
      tools.hold = Completer<void>();
      await open(t, const ComposePostScreen());
      await t.enterText(find.byType(TextField).first, 'My caption');
      await addVideo(t);
      expect(find.text('Preparing video · 50%'), findsOneWidget);
      demo.videoPosts(limit: 2, used: 2);
      tools.hold!.complete();
      await settle(t);
      expect(find.text('You\'ve used 2 of 2 video posts this month'), findsWidgets);
      expect(find.text('See plans'), findsOneWidget);
      await t.tap(find.text('OK'));
      await settle(t);
      expect(find.text('My caption'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await close(t);
    });

    testWidgets('503: paused, draft kept; trying again does not compress again', (t) async {
      demo.videoUploadsPaused = true;
      await open(t, const ComposePostScreen());
      await t.enterText(find.byType(TextField).first, 'Kept');
      await addVideo(t);
      expect(find.text('Video uploads are paused for a while. Please try again later.'), findsOneWidget);
      expect(find.text('Kept'), findsOneWidget);
      await t.tap(find.text('Post'), warnIfMissed: false);
      await settle(t, 3);
      expect(count('POST /v1/posts'), 0);
      demo.videoUploadsPaused = false;
      await t.tap(find.text('Try again'));
      await settle(t);
      expect(find.text('Ready to post'), findsOneWidget);
      expect(tools.cuts, hasLength(1));
      await close(t);
    });

    testWidgets('too big after compression is refused on the phone', (t) async {
      tools.size = (50 << 20) + 1;
      await open(t, const ComposePostScreen());
      await addVideo(t);
      expect(find.textContaining('50 MB'), findsOneWidget);
      expect(count('POST /v1/files/uploads'), 0);
      await close(t);
    });

    testWidgets('removing it stops the work and frees the photo button', (t) async {
      tools.hold = Completer<void>();
      await open(t, const ComposePostScreen());
      await addVideo(t);
      await t.tap(find.text('Photo'));
      await settle(t, 3);
      expect(find.textContaining('either photos or one video'), findsOneWidget);
      await t.tap(find.byIcon(LucideIcons.x).first);
      await settle(t);
      expect(find.textContaining('Video · '), findsNothing);
      expect(tools.cancelled, hasLength(1));
      expect(tools.discarded, hasLength(1));
      expect(count('POST /v1/files/uploads'), 0);
      await close(t);
    });

    testWidgets('leaving without posting deletes both files', (t) async {
      await open(t, const Scaffold());
      t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const ComposePostScreen()));
      await settle(t);
      await addVideo(t);
      // The bar is built after the body, so its button is the last one.
      await t.tap(find.byIcon(LucideIcons.x).last);
      await settle(t);
      await t.tap(find.text('Discard'));
      await settle(t);
      expect(demo.log.where((l) => l.startsWith('DELETE /v1/files/')), hasLength(2));
      await close(t);
    });

    testWidgets('a refused caption keeps the video', (t) async {
      await t.runAsync(() => feed.create(body: 'First', guidelinesAccepted: true));
      await open(t, const ComposePostScreen());
      await addVideo(t);
      await t.enterText(find.byType(TextField).first, 'Call me on 9876543210');
      await t.pump();
      await t.tap(find.text('Post'));
      await settle(t);
      expect(find.text('Remove phone numbers and email addresses.'), findsOneWidget);
      expect(find.text('Ready to post'), findsOneWidget);
      await close(t);
    });

    testWidgets('not verified: nothing is picked', (t) async {
      Session.instance.setUser(const AppUser(id: 'me', role: Role.advocate, fullName: 'Asha Rao', advocateStatus: 'pending'));
      feed.apiOverride = plans.apiOverride = demo.api;
      await open(t, const ComposePostScreen());
      await t.tap(find.text('Video'));
      await settle(t, 3);
      expect(find.text('Available once verified'), findsOneWidget);
      expect(picker.asked, 0);
      await close(t);
    });
  });

  group('Edit screen', () {
    Future<VideoCut?> edit(WidgetTester t, Duration d, Future<void> Function() act, {Size size = const Size(390, 900)}) async {
      VideoCut? cut;
      await open(t, const Scaffold(), size: size);
      unawaited(t.state<NavigatorState>(find.byType(Navigator).first).push<VideoCut>(MaterialPageRoute(builder: (_) => VideoEditScreen(path: '/tmp/a.mov', info: VideoInfo(duration: d, size: const Size(1920, 1080))))).then((c) => cut = c));
      await settle(t);
      await act();
      await t.tap(find.text('Use video'));
      await settle(t);
      await close(t);
      return cut;
    }

    testWidgets('a long video starts at a minute, and can never be longer', (t) async {
      final cut = await edit(t, const Duration(minutes: 5), () async {
        expect(find.text('1:00 of 5:00'), findsOneWidget);
        expect(find.textContaining('up to 60 seconds'), findsOneWidget);
        final s = t.widget<RangeSlider>(find.byType(RangeSlider));
        s.onChanged!(const RangeValues(0, 200000));
        await t.pump();
        expect(find.text('1:00 of 5:00'), findsOneWidget);
      });
      expect((cut!.start, cut.end), (const Duration(milliseconds: 140100), const Duration(seconds: 200)));
      expect(videoSeconds(cut.length), 60);
      expect(cut.cover, isNotEmpty);
    });

    testWidgets('at least a second, also at the very end', (t) async {
      final cut = await edit(t, const Duration(seconds: 10), () async {
        t.widget<RangeSlider>(find.byType(RangeSlider)).onChanged!(const RangeValues(9900, 10000));
        await t.pump();
      });
      expect((cut!.start, cut.end), (const Duration(seconds: 9), const Duration(seconds: 10)));
    });

    testWidgets('fits a small phone; a very short clip has no slider', (t) async {
      final cut = await edit(t, const Duration(milliseconds: 600), () async => expect(find.byType(RangeSlider), findsNothing), size: const Size(320, 568));
      expect(cut!.end, const Duration(milliseconds: 600));
    });
  });

  group('Playing', () {
    testWidgets('the card shows the length and loads nothing until tapped', (t) async {
      final p = (await t.runAsync(made))!;
      await open(t, Scaffold(body: ListView(children: [PostCard(p: p)])));
      expect(find.text('0:42'), findsOneWidget);
      expect(player.opened, isEmpty);
      await t.tap(find.byType(PostVideoCover));
      await settle(t);
      expect(player.opened, [p.video!.url]);
      expect(player.calls, contains('play'));
      await close(t);
    });

    FeedPost withUrl(FeedPost p, String url, {bool lapsed = false}) => FeedPost(id: p.id, author: p.author, createdAt: p.createdAt, video: PostVideo(fileId: p.video!.fileId, url: url, durationSec: 42, expiresAt: DateTime.now().add(Duration(minutes: lapsed ? -1 : 5))));

    testWidgets('a lapsed link is renewed before playing', (t) async {
      final p = (await t.runAsync(made))!;
      demo.log.clear();
      await open(t, VideoViewer(post: withUrl(p, 'https://old', lapsed: true)));
      expect(count('GET /v1/posts/${p.id}'), 1);
      expect(player.opened, [p.video!.url]);
      await close(t);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      expect(player.calls, contains('dispose'));
    });

    testWidgets('a link that fails is renewed once, then it says so', (t) async {
      final p = (await t.runAsync(made))!;
      player.broken = (u) => u == 'https://old';
      await open(t, VideoViewer(post: withUrl(p, 'https://old')));
      expect(player.opened, ['https://old', p.video!.url]);
      expect(player.calls, contains('play'));

      player.broken = (_) => true;
      player.opened.clear();
      await t.pumpWidget(const SizedBox());
      await open(t, VideoViewer(post: withUrl(p, 'https://old')));
      expect(player.opened, hasLength(2));
      expect(find.textContaining('couldn\'t be played'), findsOneWidget);
      player.broken = (_) => false;
      await t.tap(find.text('Try again'));
      await settle(t);
      expect(player.calls.last, 'play');
      await close(t);
    });

    testWidgets('failing half way goes on from there', (t) async {
      final p = (await t.runAsync(made))!;
      await open(t, VideoViewer(post: p));
      await settle(t);
      player.events[0]!.addError(PlatformException(code: 'VideoError', message: 'gone'));
      await settle(t);
      expect(player.opened, hasLength(2));
      expect(player.calls, contains('seek 7'));
      await close(t);
    });

    testWidgets('a removed post says so and leaves the lists', (t) async {
      final p = (await t.runAsync(made))!;
      await t.runAsync(() => feed.delete(p.id));
      final gone = <String>[];
      final sub = feed.changes.listen((c) => c.post == null ? gone.add(c.id) : null);
      await open(t, VideoViewer(post: withUrl(p, 'https://old', lapsed: true)));
      expect(find.text('This post isn\'t available any more.'), findsOneWidget);
      expect(gone, [p.id]);
      expect(player.opened, isEmpty);
      unawaited(sub.cancel());
      await close(t);
    });

    testWidgets('pauses under another screen, such as an SOS alert', (t) async {
      final p = (await t.runAsync(made))!;
      await open(t, VideoViewer(post: p));
      expect(player.calls.last, 'play');
      player.calls.clear();
      unawaited(t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await settle(t);
      expect(player.calls, contains('pause'));
      await close(t);
    });
  });
}
