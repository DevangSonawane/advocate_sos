// Guide 20d: the News and Blogs tabs.
import 'dart:convert';

import 'package:advocate_sos/core/widgets/markdown.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/legal_news_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/data/api/updates_service.dart';
import 'package:advocate_sos/features/diary/updates_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final svc = UpdatesService.instance;
  final asked = <Uri>[];

  String later(int min) => DateTime.now().toUtc().add(Duration(minutes: min)).toIso8601String();

  Map<String, dynamic> blog({String id = 'b1', String title = 'My first year at the Bar', int? coverMin = 15, bool full = false}) {
    final link = 'https://x/v1/files/cov/content?token=old';
    return {
      'id': id, 'title': title, 'excerpt': 'Notes from a year of hearings.', 'category': 'other', 'sourceType': 'editorial',
      'author': {'id': 'a1', 'name': 'Adv. R. Sharma'},
      'coverImage': coverMin == null ? null : {'fileId': 'cov', 'url': link, 'expiresAt': later(coverMin), 'mime': 'image/jpeg'},
      'imageUrl': coverMin == null ? null : link,
      'publisher': 'Advo360 Editorial', 'originalUrl': 'https://example.com/full-article', 'attribution': null, 'readMins': 3,
      'publishedAt': later(-60), 'bookmarked': false, 'court': null,
      if (full) ...{
        'bodyMd': '# Start\n\nBe **early**.\n\n| Day | Court |\n|---|---|\n| Mon | JMFC |\n\n```\nCNR 1\n```\n\n[Good](https://ok.example/a) [Bad](javascript:alert)\n\n<script>alert(1)</script>\n\nThe end.',
        'sourceUrl': 'https://example.com/full-article',
        'file': {'id': 'pdf1', 'sizeBytes': 2048, 'sha256': 'ab'},
      },
    };
  }

  /// The same article from `/v1/legal-news`.
  Map<String, dynamic> legal() => {
        'id': 'n1', 'title': 'Bail ruling', 'summary': 'Short text.', 'category': 'court', 'imageUrl': null, 'sourceName': 'Nyaya Times', 'originalUrl': 'https://news.example.in/a',
        'publishedAt': later(-30), 'bodyAvailable': true, 'content': 'Full text.', 'attribution': 'Powered by GNews',
      };

  Map<String, dynamic> news() => {
        'id': 'n1', 'title': 'Bail ruling', 'excerpt': 'Short text.', 'category': 'high_courts', 'sourceType': 'news', 'author': null, 'coverImage': null, 'imageUrl': null,
        'publisher': 'Nyaya Times', 'originalUrl': 'https://news.example.in/a', 'attribution': 'Powered by NewsData.io', 'readMins': 1, 'publishedAt': later(-30), 'bookmarked': false, 'court': null, 'bodyMd': null,
      };

  http.Response json(Object? body, [int code = 200]) => http.Response(jsonEncode(body), code, headers: {'content-type': 'application/json'});

  Future<void> serve(http.Response Function(http.Request r) f) async {
    final tokens = TokenStore();
    await tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900);
    svc.apiOverride = FileService.instance.apiOverride = LegalNewsService.instance.apiOverride = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async {
        asked.add(r.url);
        return f(r);
      }),
    );
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    asked.clear();
  });
  tearDown(() {
    svc.apiOverride = FileService.instance.apiOverride = LegalNewsService.instance.apiOverride = null;
    svc.clear();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  test('model: a blog and a news card', () {
    final b = LegalUpdateItem.fromJson(blog(full: true)), n = LegalUpdateItem.fromJson(news());
    expect((b.isNews, b.author, b.byline, b.cover!.fileId, b.cover!.expired, b.imageUrl), (false, 'Adv. R. Sharma', 'Adv. R. Sharma', 'cov', false, b.cover!.url));
    expect((b.originalUrl, b.sourceUrl, b.fileId, b.attribution), ('https://example.com/full-article', 'https://example.com/full-article', 'pdf1', null));
    expect((n.isNews, n.author, n.byline, n.cover, n.imageUrl, n.bodyMd), (true, null, 'Nyaya Times', null, null, null));
    final kept = b.withBookmark(true);
    expect((kept.author, kept.cover, kept.bookmarked), (b.author, b.cover, true));
    expect(LegalUpdateItem.fromJson(blog(coverMin: -1)).cover!.expired, isTrue);
    expect(LegalUpdateItem.fromJson(blog(coverMin: null)).cover, isNull);
  });

  test('demo: sourceType filters, both without it, 400 for anything else', () async {
    DemoBackend.instance.reset();
    final (blogs, _) = await svc.list(source: UpdateSource.blogs);
    final (fresh, _) = await svc.list(source: UpdateSource.news);
    final (all, _) = await svc.list();
    expect(blogs, isNotEmpty);
    expect(fresh, isNotEmpty);
    expect(blogs.any((u) => u.isNews), isFalse);
    expect(fresh.every((u) => u.isNews), isTrue);
    expect(all.length, blogs.length + fresh.length);
    await expectLater(
      svc.api.get('/v1/updates', query: {'sourceType': 'blog'}),
      throwsA(isA<ApiException>().having((e) => (e.code, e.fields.keys.first), 'error', ('VALIDATION_FAILED', 'sourceType'))),
    );
    // Bookmarks work for a blog too.
    await svc.setSaved(blogs.first.id, true);
    expect((await svc.saved()).$1.single.id, blogs.first.id);
    await svc.setSaved(blogs.first.id, false);
    expect((await svc.saved()).$1, isEmpty);
  });

  testWidgets('each tab asks its own route; the search carries over', (t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() => serve((r) => json({
          'items': r.url.path.endsWith('bookmarks') ? [] : [r.url.path.endsWith('legal-news') ? legal() : blog(coverMin: null)],
          'nextCursor': null,
        })));
    List<Map<String, String>> lists() => [for (final u in asked) if (u.path.endsWith('/updates')) u.queryParameters];
    int newsAsked() => asked.where((u) => u.path.endsWith('/legal-news')).length;

    await t.pumpWidget(const MaterialApp(home: UpdatesScreen()));
    await settle(t);
    expect(newsAsked(), 1);
    expect(lists(), isEmpty);
    expect(find.text('Bail ruling'), findsOneWidget);
    expect(find.text('Powered by GNews'), findsOneWidget);
    expect(find.text('All States'), findsOneWidget);

    await t.tap(find.text('Blogs'));
    await settle(t);
    expect(lists().last['sourceType'], 'editorial');
    expect(find.text('My first year at the Bar'), findsOneWidget);
    expect(find.textContaining('Adv. R. Sharma'), findsOneWidget);
    expect(find.text('Bail ruling'), findsNothing);
    expect(find.text('Powered by GNews'), findsNothing);
    expect(find.text('All States'), findsNothing);

    // Nothing changed: going back shows what is there.
    await t.tap(find.text('News'));
    await settle(t);
    expect((newsAsked(), lists().length), (1, 1));
    expect(find.text('Bail ruling'), findsOneWidget);

    // News is searched in what is loaded, blogs by the server.
    await t.enterText(find.byType(EditableText).first, 'bail');
    await t.pump(const Duration(milliseconds: 400));
    await settle(t);
    expect((newsAsked(), find.text('Bail ruling').evaluate().length), (1, 1));
    await t.tap(find.text('Blogs'));
    await settle(t);
    expect((lists().last['sourceType'], lists().last['q']), ('editorial', 'bail'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('blog detail: Markdown, author, PDF and one link', (t) async {
    t.view.physicalSize = const Size(780, 3400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final opened = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), (c) async {
      if (c.method == 'launch') opened.add('${(c.arguments as Map)['url']}');
      return true;
    });
    await t.runAsync(() => serve((r) => json(r.url.path.contains('/files/') ? {'url': 'https://x/pdf?token=new', 'expiresAt': later(5)} : {...blog(full: true), 'coverImage': null, 'imageUrl': null})));
    await t.pumpWidget(const MaterialApp(home: ArticleScreen(updateId: 'b1')));
    await settle(t);
    expect(find.byType(MarkdownText), findsOneWidget);
    expect(find.byType(UpdateImage), findsNothing);
    expect(find.textContaining('Adv. R. Sharma'), findsOneWidget);
    for (final x in ['Start', 'JMFC', 'The end.']) {
      expect(find.textContaining(x, findRichText: true), findsWidgets, reason: x);
    }
    expect(find.text('Open the PDF'), findsOneWidget);
    expect(find.text('Read the source'), findsOneWidget);
    expect(find.textContaining('Read on'), findsNothing);
    expect(t.takeException(), isNull);

    void tapLink(String text) {
      for (final w in t.widgetList<RichText>(find.byType(RichText))) {
        w.text.visitChildren((s) {
          if (s is TextSpan && s.text == text && s.recognizer is TapGestureRecognizer) (s.recognizer! as TapGestureRecognizer).onTap!();
          return true;
        });
      }
    }

    tapLink('Good');
    tapLink('Bad');
    await settle(t);
    expect(opened, ['https://ok.example/a']);
    await t.tap(find.text('Open the PDF'));
    await settle(t);
    expect(asked.last.path, '/v1/files/pdf1/url');
    expect(opened.last, 'https://x/pdf?token=new');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('an expired cover asks for a new link before loading', (t) async {
    await t.runAsync(() => serve((r) => json({'url': 'https://x/new-link', 'expiresAt': later(15)})));
    await t.pumpWidget(MaterialApp(home: UpdateImage(LegalUpdateItem.fromJson(blog(coverMin: -1)), height: 100)));
    expect(find.byType(CachedNetworkImage), findsNothing, reason: 'the expired link is never tried');
    await settle(t);
    expect([for (final u in asked) u.path], ['/v1/files/cov/url']);
    final img = t.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect((img.imageUrl, img.cacheKey), ('https://x/new-link', 'cover-cov'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });

  testWidgets('a cover that fails is renewed once, then a placeholder', (t) async {
    await t.runAsync(() => serve((r) => json({'url': 'https://x/new-link', 'expiresAt': later(15)})));
    await t.pumpWidget(MaterialApp(home: UpdateImage(LegalUpdateItem.fromJson(blog()), height: 100)));
    CachedNetworkImage img() => t.widget(find.byType(CachedNetworkImage));
    expect(img().imageUrl, contains('token=old'));
    expect(asked, isEmpty);
    final ctx = t.element(find.byType(CachedNetworkImage));
    for (var i = 0; i < 3; i++) {
      img().errorWidget!(ctx, img().imageUrl, Exception('403'));
      await settle(t);
    }
    expect(img().imageUrl, 'https://x/new-link');
    expect(asked, hasLength(1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });
}
