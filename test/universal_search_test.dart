import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/features/advocate/home_screen.dart';
import 'package:advocate_sos/features/cases/case_detail_screen.dart';
import 'package:advocate_sos/features/cases/limitation_screen.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/diary/diary_screen.dart';
import 'package:advocate_sos/features/network/network_lists.dart';
import 'package:advocate_sos/features/network/network_screen.dart';
import 'package:advocate_sos/features/search/search_sources.dart';
import 'package:advocate_sos/features/search/universal_search_screen.dart';
import 'package:advocate_sos/data/api/case_service.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester t, Widget w) async {
  await t.binding.setSurfaceSize(const Size(390, 1600));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(DemoBackend.instance.reset);

  test('every source answers in the demo, and the word match needs all words', () async {
    for (final s in searchSources()) {
      await s.find('court');
    }
    expect(searchMatches('pune family', ['Family Court', 'Pune']), isTrue);
    expect(searchMatches('pune civil', ['Family Court', 'Pune']), isFalse);
  });

  test('finds things that are really there, in lists the server cannot search', () async {
    final sources = {for (final s in searchSources()) s.title: s};
    for (final title in ['Chats', 'Documents', 'Diary', 'Network posts', 'Consultations', 'Proxy requests']) {
      final hits = await sources[title]!.find('a');
      expect(hits, isNotEmpty, reason: title);
      final again = await sources[title]!.find(hits.first.title);
      expect([for (final h in again) h.title], contains(hits.first.title), reason: title);
    }
  });

  testWidgets('home search finds a case and opens it', (t) async {
    final c = (await t.runAsync(() => CaseService.instance.list(status: 'all')))!.items.first;
    await _pump(t, HomeScreen(onNavigate: (_) {}));
    await t.tap(find.text('Search anything in the app'));
    await _settle(t);
    expect(find.byType(UniversalSearchScreen), findsOneWidget);
    await t.enterText(find.byType(TextField), c.title);
    await _settle(t);
    expect(find.text('Cases'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(GroupedList), matching: find.text(c.title)).first);
    await _settle(t);
    expect(find.byType(CaseDetailScreen), findsOneWidget);
  });

  testWidgets('search opens app pages by name', (t) async {
    await _pump(t, const UniversalSearchScreen());
    await t.enterText(find.byType(TextField), 'limitation');
    await _settle(t);
    await t.tap(find.text('Limitation').first);
    await _settle(t);
    expect(find.byType(LimitationScreen), findsOneWidget);
  });

  testWidgets('a failed list is named and can be retried; no access is quiet; stale answers are dropped', (t) async {
    var fail = true;
    await _pump(
      t,
      UniversalSearchScreen(sources: [
        SearchSource('Good', LucideIcons.file, (q) async {
          if (q == 'slow') await Future<void>.delayed(const Duration(milliseconds: 600));
          return [SearchHit('hit $q', open: (_) async {})];
        }),
        SearchSource('Flaky', LucideIcons.file, (q) async => fail ? throw ApiException.network() : [SearchHit('flaky $q', open: (_) async {})]),
        SearchSource('Closed', LucideIcons.file, (q) async => throw ApiException('ADVOCATE_NOT_VERIFIED', 'no', status: 403)),
      ]),
    );
    await t.enterText(find.byType(TextField), 'slow');
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byType(TextField), 'fast');
    await _settle(t);
    expect(find.text('hit fast'), findsOneWidget);
    expect(find.text('hit slow'), findsNothing);
    expect(find.text('Couldn\'t search Flaky.'), findsOneWidget);

    fail = false;
    await t.tap(find.text('Try again'));
    await _settle(t);
    expect(find.text('flaky fast'), findsOneWidget);
    expect(find.textContaining('Couldn\'t search'), findsNothing);
  });

  testWidgets('gray lines: home, diary, and between chats but not after the last', (t) async {
    await _pump(t, HomeScreen(onNavigate: (_) {}));
    final y = t.getCenter(find.byType(SectionDivider)).dy;
    expect(y, greaterThan(t.getCenter(find.text('Client requests')).dy));
    expect(y, lessThan(t.getCenter(find.text('Legal updates')).dy));

    await _pump(t, const DiaryScreen());
    expect(t.getCenter(find.byType(SectionDivider)).dy, lessThan(t.getCenter(find.text('Month')).dy));

    await _pump(t, const MessagesScreen());
    final rows = find.byType(ThreadAvatar).evaluate().length;
    expect(rows, greaterThan(1));
    expect(find.byType(SectionDivider), findsNWidgets(rows - 1));
  });

  testWidgets('Network header: Saved posts instead of messages', (t) async {
    await _pump(t, const NetworkScreen());
    final saved = find.descendant(of: find.byType(PageHeading), matching: find.byIcon(LucideIcons.bookmark));
    expect(saved, findsOneWidget);
    expect(find.descendant(of: find.byType(PageHeading), matching: find.byIcon(LucideIcons.messageCircle)), findsNothing);
    await t.tap(saved);
    await _settle(t);
    expect(find.byType(SavedPostsScreen), findsOneWidget);
  });
}
