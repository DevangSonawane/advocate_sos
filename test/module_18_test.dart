// Module 18 (proxy counsel, feed, follow and connect), against the in-memory
// demo backend and, for headers and gates, a fake server.
import 'dart:convert';

import 'package:advocate_sos/data/api/advocate_service.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/diary_service.dart';
import 'package:advocate_sos/data/api/feed_service.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/nearby_service.dart';
import 'package:advocate_sos/data/api/network_service.dart';
import 'package:advocate_sos/data/api/notification_service.dart';
import 'package:advocate_sos/data/api/proxy_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/features/advocate/advocate_shell.dart';
import 'package:advocate_sos/features/client/advocate_profile_screen.dart';
import 'package:advocate_sos/features/network/compose_post_screen.dart';
import 'package:advocate_sos/features/network/network_lists.dart';
import 'package:advocate_sos/features/network/network_screen.dart';
import 'package:advocate_sos/features/network/post_screen.dart';
import 'package:advocate_sos/features/network/proxy_screen.dart';
import 'package:advocate_sos/features/notifications/deep_link.dart';
import 'package:advocate_sos/features/notifications/notifications_screen.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Matcher apiError(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

AppUser user(String status) => AppUser(id: 'me', role: Role.advocate, fullName: 'Asha Rao', advocateStatus: status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final demo = DemoBackend.instance;
  final proxy = ProxyService.instance;
  final feed = FeedService.instance;
  final net = NetworkService.instance;
  final access = NetworkAccess.instance;

  /// A signed-in person whose Module 18 calls still reach the demo data.
  void signIn(String status) {
    Session.instance.setUser(user(status));
    proxy.apiOverride = feed.apiOverride = net.apiOverride = demo.api;
    NearbyService.instance.apiOverride = demo.api;
    AdvocateService.instance.apiOverride = demo.api;
  }

  setUp(() async {
    demo.reset();
    Session.instance.setRole(Role.advocate);
    net.clear();
    await access.check();
    await net.sync(force: true);
  });
  tearDown(() {
    proxy.apiOverride = feed.apiOverride = net.apiOverride = null;
    NearbyService.instance.apiOverride = null;
    AdvocateService.instance.apiOverride = null;
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
  });

  Future<void> open(WidgetTester t, Widget w, {double width = 390}) async {
    t.view.physicalSize = Size(width * 2, 900 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  group('Proxy', () {
    test('near me is soonest first and hides the details', () async {
      final r = await proxy.near();
      expect(r.locationNeeded, isFalse);
      expect(r.items.map((x) => x.id), ['px-1', 'px-2', 'px-3']);
      expect(r.items.every((x) => x.details == null && x.canAccept && x.canReport), isTrue);
      expect((await proxy.get('px-1')).details, isNull);
    });

    test('accepting shows the details, opens a chat and fills the diary; withdrawing undoes it', () async {
      final before = DiaryService.instance.version;
      final r = await proxy.accept('px-1');
      expect(r.accepted && r.isResponder, isTrue);
      expect(r.details!.caseNo, 'SCC 1182/2025');
      expect(r.details!.instructions, isNotNull);
      expect(r.details!.chatThreadId, isNotNull);
      expect(DiaryService.instance.version, greaterThan(before));
      final d = Fmt.ymd(Fmt.toIst(r.neededAt));
      final day = await DiaryService.instance.range(from: d, to: d);
      expect(day.any((e) => e.title.startsWith('Proxy:')), isTrue);
      await expectLater(proxy.accept('px-1'), apiError('PROXY_NOT_OPEN'));
      expect(r.canWithdraw, isTrue);
      final back = await proxy.withdraw('px-1');
      expect(back.open, isTrue);
      expect(back.details, isNull);
    });

    test('from a hearing the server fills the rest; by hand it needs a court and time', () async {
      final today = Fmt.todayIst();
      final l = await DiaryService.instance.range(from: Fmt.ymd(today.add(const Duration(days: 1))), to: Fmt.ymd(today.add(const Duration(days: 59))), kinds: const ['hearing']);
      final h = l.firstWhere((x) => x.hearing?.court != null);
      final r = await proxy.create(hearingId: h.id, kind: 'pass_over', matter: ' Listed for arguments ');
      expect(Fmt.ymd(Fmt.toIst(r.neededAt)), h.date);
      expect(Fmt.toIst(r.neededAt).hour, 11);
      expect(r.matter, 'Listed for arguments');
      expect(r.feePaise, isNull);
      expect(r.details!.caseTitle, isNotNull);
      final hidden = await proxy.create(hearingId: h.id, kind: 'mention', matter: 'No details', shareCaseDetails: false);
      expect(hidden.details!.caseTitle, isNull);
      await expectLater(proxy.create(kind: 'mention', matter: 'By hand'), apiError('VALIDATION_FAILED'));
      await expectLater(proxy.create(kind: 'mention', matter: 'Soon', courtId: 'ct-pune', neededAt: DateTime.now().add(const Duration(minutes: 5))), apiError('NEEDED_AT_OUT_OF_RANGE'));
      expect((await proxy.create(kind: 'mention', matter: 'By hand', courtId: 'ct-pune', neededAt: DateTime.now().add(const Duration(days: 2)), feePaise: 50000)).isRequester, isTrue);
    });

    test('requester: edit, cancel, release, done, not attended', () async {
      final r = await proxy.update('px-mine', {'matter': 'Changed', 'feePaise': null});
      expect((r.matter, r.feePaise), ('Changed', null));
      expect((await proxy.cancel('px-mine')).status, 'cancelled');
      await expectLater(proxy.update('px-mine', {'matter': 'x'}), apiError('PROXY_NOT_OPEN'));
      await expectLater(proxy.cancel('px-mine'), apiError('PROXY_STATE'));
      final past = await proxy.get('px-done');
      expect((past.canComplete, past.canNoShow, past.canCancel, past.canReport), (true, true, false, false));
      expect((await proxy.noShow('px-done')).status, 'no_show');
    });

    test('mine filters by role and status; reports go through', () async {
      expect((await proxy.mine()).$1.map((x) => x.id), ['px-done', 'px-took', 'px-mine']);
      expect((await proxy.mine(role: 'accepted')).$1.single.id, 'px-took');
      expect((await proxy.mine(role: 'requested', status: 'open')).$1.single.id, 'px-mine');
      await proxy.report('px-1', 'fake', note: ' ');
      await expectLater(proxy.report('px-mine', 'fake'), apiError('CANNOT_REPORT_OWN'));
    });

    test('clients are refused', () async {
      Session.instance.setRole(Role.client);
      await expectLater(proxy.near(), apiError('FORBIDDEN'));
    });

    test('a lost answer is retried with the same Idempotency-Key', () async {
      final keys = <String?>[];
      var n = 0;
      proxy.apiOverride = ApiClient(
        tokens: TokenStore()..accessToken = 't'..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x.test',
        client: MockClient((r) async {
          keys.add(r.headers['Idempotency-Key']);
          if (n++ == 0) return http.Response('{"error":{"code":"INTERNAL","message":"x"}}', 500);
          return http.Response(jsonEncode({'id': 'p', 'status': 'accepted', 'kind': 'mention', 'neededAt': '2030-01-01T00:00:00Z', 'matter': 'm', 'myRole': 'responder'}), 200);
        }),
      );
      await expectLater(proxy.accept('p'), throwsA(isA<ApiException>()));
      await proxy.accept('p');
      await proxy.accept('p');
      expect(keys[0], isNotNull);
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
    });

    testWidgets('accept from the list, then the details and Open chat show', (t) async {
      await open(t, const ProxyScreen());
      expect(find.text('Near me'), findsOneWidget);
      expect(find.textContaining('SCC 1182/2025'), findsNothing);
      expect(find.text('Mutual favour'), findsWidgets);
      await t.tap(find.text('Accept').first);
      await settle(t);
      await t.tap(find.text('Accept').last);
      await settle(t);
      await t.scrollUntilVisible(find.text('SCC 1182/2025'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('SCC 1182/2025'), findsOneWidget);
      expect(find.text('Open chat'), findsOneWidget);
      expect(find.text('Withdraw'), findsOneWidget);
      await close(t);
    });

    testWidgets('no location: asks for a court or chamber', (t) async {
      demo.proxyLocationNeeded = true;
      await open(t, const ProxyScreen());
      expect(find.text('Set primary court'), findsOneWidget);
      expect(find.text('Set chamber location'), findsOneWidget);
      await close(t);
    });

    testWidgets('not verified: locked, and nothing is requested', (t) async {
      signIn('pending');
      demo.log.clear();
      await open(t, const ProxyScreen());
      expect(find.text('Available once verified'), findsOneWidget);
      expect(demo.log.where((x) => x.contains('proxy-requests')), isEmpty);
      await close(t);
    });

    testWidgets('the form checks, then sends', (t) async {
      await open(t, const ProxyFormScreen());
      await t.tap(find.text('Send request'));
      await settle(t);
      expect(find.text('Say what the matter is about.'), findsOneWidget);
      expect(find.text('Choose the court.'), findsOneWidget);
      expect(find.text('Pick a date and time.'), findsOneWidget);
      await close(t);
    });

    testWidgets('a socket update refreshes the open request', (t) async {
      await open(t, const ProxyDetailScreen(id: 'px-mine'));
      expect(find.text('Open'), findsOneWidget);
      await t.runAsync(() => proxy.cancel('px-mine'));
      RealtimeService.instance.handle('proxy:updated', {'id': 'px-mine', 'status': 'cancelled'});
      await settle(t);
      expect(find.text('Cancelled'), findsOneWidget);
      await close(t);
    });
  });

  group('Feed', () {
    test('tabs, tags, profile, saved and the under-review badge', () async {
      final (all, _) = await feed.feed('for_you');
      expect(all.map((p) => p.id), ['post-1', 'post-2', 'post-3', 'post-4', 'post-5']);
      expect(all.last.underReview && all.last.mine, isTrue);
      expect((await feed.feed('following')).$1.map((p) => p.id), ['post-1']);
      expect((await feed.feed('for_you', tag: 'Bail')).$1.single.id, 'post-2');
      expect((await feed.byUser('me')).$1.map((p) => p.id), ['post-3', 'post-5']);
      expect((await feed.saved()).$1.single.id, 'post-2');
    });

    test('like and save are safe to repeat and tell open lists', () async {
      final p = await feed.post('post-2');
      final seen = <PostChange>[];
      final sub = feed.changes.listen(seen.add);
      await feed.setLike(p, true);
      await feed.setLike(p, true);
      await feed.setSaved(p, false);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen.first.post!.likeCount, 2);
      final now = await feed.post('post-2');
      expect((now.likedByMe, now.likeCount, now.savedByMe), (true, 2, false));
      expect((await feed.likes('post-2')).$1.map((x) => x.id), contains('me'));
    });

    test('guidelines must be accepted once; refusals keep the server text', () async {
      expect((await feed.guidelines()).accepted, isFalse);
      await expectLater(feed.create(body: 'Hello'), apiError('GUIDELINES_NOT_ACCEPTED'));
      await expectLater(feed.create(body: 'Call 9876543210', guidelinesAccepted: true), apiError('CONTACT_DETAILS_NOT_ALLOWED'));
      await expectLater(feed.create(body: 'PAN ABCDE1234F', guidelinesAccepted: true), apiError('ID_NUMBERS_NOT_ALLOWED'));
      await expectLater(feed.create(body: 'Bail for Rs 5000', guidelinesAccepted: true), apiError('FEES_NOT_ALLOWED_IN_POSTS'));
      expect((await feed.create(body: 'Hello', tags: ['Pune'], guidelinesAccepted: true)).tags, ['Pune']);
      expect((await feed.guidelines()).accepted, isTrue);
    });

    test('comments: oldest first, deletable by the author and the post owner', () async {
      final (l, _) = await feed.comments('post-1');
      expect(l.map((c) => (c.id, c.canDelete)), [('cm-1', false), ('cm-2', true)]);
      expect((await feed.comments('post-3')).$1.single.canDelete, isTrue);
      await expectLater(feed.comment('post-1', 'mail a@b.com'), apiError('CONTACT_DETAILS_NOT_ALLOWED'));
      final c = await feed.comment('post-1', ' Thanks ');
      expect(c.body, 'Thanks');
      await feed.deleteComment(c.id);
      await expectLater(feed.reportPost('post-3', 'spam'), apiError('CANNOT_REPORT_OWN'));
      await expectLater(feed.reportComment('cm-2', 'spam'), apiError('CANNOT_REPORT_OWN'));
      await feed.reportComment('cm-1', 'misinformation', note: 'Wrong');
    });

    test('tags and photo rules', () {
      expect(cleanTag('#Bail matters,'), 'Bailmatters');
      expect(cleanTag('जामीन'), isNull, reason: 'the API takes letters and numbers only, so combining signs are refused');
      expect(cleanTag('a.b'), isNull);
      LocalFile f(String mime) => LocalFile(bytes: Uint8List(10), name: 'x', mime: mime);
      expect(FileService.check(f('image/jpeg'), 'post_media'), isNull);
      expect(FileService.check(f('video/mp4'), 'post_media'), isNotNull);
    });

    testWidgets('post with the guidelines sheet; it lands on top of the feed', (t) async {
      await open(t, const Scaffold(body: FeedView()));
      t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const ComposePostScreen()));
      await settle(t);
      await t.enterText(find.byType(TextField).first, 'A new circular is out.');
      await t.pump();
      await t.tap(find.text('Post'));
      await settle(t);
      expect(find.text('Guidelines coming soon'), findsOneWidget);
      await t.tap(find.text('I have read and agree to the guidelines'));
      await t.pump();
      await t.tap(find.text('Agree and post'));
      await settle(t);
      expect(find.text('A new circular is out.'), findsOneWidget);
      expect(find.byType(ComposePostScreen), findsNothing);
      await close(t);
    });

    testWidgets('a refused post keeps the text and shows why', (t) async {
      await t.runAsync(() => feed.create(body: 'First', guidelinesAccepted: true));
      await open(t, const ComposePostScreen());
      await t.enterText(find.byType(TextField).first, 'Call me on 9876543210');
      await t.pump();
      await t.tap(find.text('Post'));
      await settle(t);
      expect(find.text('Remove phone numbers and email addresses.'), findsOneWidget);
      expect(find.text('Call me on 9876543210'), findsOneWidget);
      await close(t);
    });

    testWidgets('comment on a post and delete it', (t) async {
      await open(t, const PostScreen(postId: 'post-1'));
      expect(find.text('Very useful, thank you.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Noted.');
      await t.pump();
      await t.tap(find.byIcon(LucideIcons.arrowUp));
      await settle(t);
      expect(find.text('Noted.'), findsOneWidget);
      await t.longPress(find.text('Noted.'));
      await settle(t);
      expect(find.text('Report to moderators'), findsNothing);
      await t.tap(find.text('Delete'));
      await settle(t);
      await t.tap(find.text('Delete').last);
      await settle(t);
      expect(find.text('Noted.'), findsNothing);
      await close(t);
    });

    testWidgets('not verified: can read, and actions only say why', (t) async {
      signIn('pending');
      await open(t, const Scaffold(body: FeedView()));
      expect(find.textContaining('corrected vakalatnamas'), findsOneWidget);
      expect(find.text('Advocates near your courts'), findsNothing);
      demo.log.clear();
      await t.tap(find.byIcon(LucideIcons.heart).first, warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Available once verified'), findsOneWidget);
      expect(demo.log, isEmpty);
      await close(t);
    });
  });

  group('Follow and connect', () {
    test('request, accept (both follow), decline, remove', () async {
      expect(net.incoming, 1);
      const p = NetPerson(id: 'adv-a3', name: 'Adv. C');
      final c = await net.connect(p);
      expect((c.connected, c.incoming), (false, false));
      expect(net.connectionWith('adv-a3')!.id, c.id);
      await expectLater(net.connect(p), apiError('REQUEST_PENDING'));
      await net.remove(c);
      expect(net.connectionWith('adv-a3'), isNull);

      final asked = (await net.connections('incoming')).$1.single;
      expect(net.follows(asked.person.id), isFalse);
      await net.accept(asked);
      expect(net.incoming, 0);
      expect(net.follows(asked.person.id), isTrue);
      expect((await net.connections('accepted')).$1.length, 2);
      await expectLater(net.connect(asked.person), apiError('ALREADY_CONNECTED'));
    });

    test('REQUEST_PENDING from them turns into an Accept', () async {
      net.clear();
      await expectLater(net.connect(const NetPerson(id: 'adv-a2', name: 'Adv. B')), apiError('REQUEST_PENDING'));
      expect(net.connectionWith('adv-a2')!.incoming, isTrue);
    });

    test('follow lists, suggestions, real connection count, block clears', () async {
      await net.follow('adv-a2');
      expect((await net.following('me')).$1.map((p) => p.id), containsAll(['adv-a1', 'adv-a2']));
      await net.unfollow('adv-a2');
      expect(net.follows('adv-a2'), isFalse);
      expect((await net.suggestions()).map((p) => p.id), isNot(contains('adv-a1')));
      final me = await demo.api.get('/v1/advocates/me');
      expect((me!['stats'] as Map)['connections'], 1);
    });

    testWidgets('inbox: accept removes the row; socket reloads it', (t) async {
      await open(t, const ConnectionsScreen());
      expect(find.text('Requests (1)'), findsOneWidget);
      await t.tap(find.text('Accept').first);
      await settle(t);
      expect(find.text('No requests waiting'), findsOneWidget);
      demo.log.clear();
      RealtimeService.instance.handle('connection:updated', {'id': 'cx-9', 'status': 'pending'});
      await settle(t);
      expect(demo.log.where((x) => x.startsWith('GET /v1/connections?status=incoming')).length, greaterThanOrEqualTo(2));
      await close(t);
    });

    testWidgets('profile: buttons and posts for advocates, nothing for clients', (t) async {
      await open(t, const AdvocateProfileScreen(advocateId: 'adv-a2'));
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);
      await t.tap(find.text('Posts'));
      await settle(t);
      expect(find.textContaining('default bail'), findsOneWidget);
      await close(t);
      Session.instance.setRole(Role.client);
      await open(t, const AdvocateProfileScreen(advocateId: 'adv-a2'));
      expect(find.text('Follow'), findsNothing);
      expect(find.text('Posts'), findsNothing);
      await close(t);
    });
  });

  group('FEED_MODE', () {
    testWidgets('the Network tab goes when the feed answers 404, and comes back', (t) async {
      // The test font is wider than the real one.
      await open(t, const AdvocateShell(initial: 4), width: 480);
      expect(find.byType(NetworkScreen), findsOneWidget);
      demo.feedOn = false;
      await t.runAsync(access.check);
      await settle(t);
      expect(access.on, isFalse);
      expect(find.byType(NetworkScreen, skipOffstage: false), findsNothing);
      expect(find.byIcon(LucideIcons.users), findsNothing);
      demo.feedOn = true;
      await t.runAsync(access.check);
      await settle(t);
      expect(find.byType(NetworkScreen, skipOffstage: false), findsOneWidget);
      await close(t);
    });

    test('network trouble keeps the last answer; clients never have it', () async {
      net.apiOverride = ApiClient(tokens: TokenStore()..accessToken = 't'..accessExpiresAt = DateTime(2100), baseUrl: 'https://x.test', client: MockClient((_) async => throw http.ClientException('offline')));
      await access.check();
      expect(access.on, isTrue);
      Session.instance.setRole(Role.client);
      expect(access.on, isFalse);
    });
  });

  group('Pushes and links', () {
    test('types open the right place, with or without a scheme', () {
      expect(deepLinkForPush({'type': 'proxy.accepted', 'deepLink': 'proxy/px-1'}), 'proxy/px-1');
      expect((pageForDeepLink('proxy/px-1') as ProxyDetailScreen).id, 'px-1');
      expect(pageForDeepLink('advo360://proxy/px-1'), isA<ProxyDetailScreen>());
      expect(pageForDeepLink('advo360://post/post-1'), isA<PostScreen>());
      expect(pageForDeepLink('connections'), isA<ConnectionsScreen>());
      expect(pageForDeepLink('network/activity'), isA<UserPostsScreen>());
      expect(pageForDeepLink('advo360://network/followers'), isA<PeopleScreen>());
      for (final (type, link) in const [
        ('network.likes', 'advo360://network/activity'),
        ('network.comments', 'advo360://network/activity'),
        ('network.follow', 'advo360://network/followers'),
        ('network.connection_request', 'advo360://connections'),
        ('network.connection_accepted', 'advo360://connections'),
        ('post.removed', 'advo360://network/activity'),
        ('proxy.expired', 'advo360://proxy'),
      ]) {
        expect(deepLinkForPush({'type': type}), link);
      }
      Session.instance.setRole(Role.client);
      for (final l in ['proxy/px-1', 'post/post-1', 'connections', 'network/activity']) {
        expect(pageForDeepLink(l), isA<NotificationsScreen>(), reason: l);
      }
    });

    test('every new type can be switched off except post.removed', () async {
      final p = await NotificationService.instance.prefs();
      final t = {for (final i in p.items) i.type: i};
      for (final x in ['network.likes', 'network.comments', 'network.follow', 'network.connection_request', 'network.connection_accepted', 'proxy.nearby', 'proxy.accepted', 'proxy.updated', 'proxy.expired']) {
        expect(liveNotificationTypes, contains(x));
        expect(t[x]!.editable, isTrue, reason: x);
      }
      expect(t['post.removed']!.editable, isFalse);
      expect(appSocketEvents, containsAll(['proxy:updated', 'connection:updated']));
    });
  });
}
