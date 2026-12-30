// Live streams (Module 17-4), against the in-memory demo backend.
import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/case_service.dart';
import 'package:advocate_sos/data/api/court_data_service.dart';
import 'package:advocate_sos/data/api/court_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/features/cases/case_detail_screen.dart';
import 'package:advocate_sos/features/cases/cases_screen.dart';
import 'package:advocate_sos/features/client/client_shell.dart';
import 'package:advocate_sos/features/courtdata/judges_screens.dart';
import 'package:advocate_sos/features/courts/court_detail_screen.dart';
import 'package:advocate_sos/features/courts/court_picker.dart';
import 'package:advocate_sos/features/courts/courts_screen.dart';
import 'package:advocate_sos/features/courts/live_links.dart';
import 'package:advocate_sos/features/courts/live_streams_screen.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  final opened = <(String, PreferredLaunchMode)>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final demo = DemoBackend.instance;
  final courts = CourtService.instance;
  late _Launcher launcher;

  setUp(() {
    demo.reset();
    CourtDataService.instance.clear();
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
    UrlLauncherPlatform.instance = launcher = _Launcher();
  });
  tearDown(() => Session.instance.setRole(Role.advocate));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, Widget w, {double width = 390}) async {
    t.view.physicalSize = Size(width, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await settle(t);
  }

  /// Live requests made so far.
  Iterable<String> asked() => demo.log.where((l) => l.contains('live-streams'));

  group('Links', () {
    test('fixed order, empty and unknown types left out, only web links', () {
      final l = CourtLiveLinks.fromJson({
        'display_board': [{'title': 'Board', 'url': 'http://court.gov.in/board', 'platform': 'website', 'note': null}],
        'live_stream': [
          {'title': null, 'url': 'https://www.youtube.com/@x', 'platform': 'youtube', 'note': 'n'},
          {'title': 'bad', 'url': 'javascript:alert(1)'},
          {'title': 'none', 'url': null},
        ],
        'vc_link': [],
        'new_type': [{'title': 'x', 'url': 'https://x.in'}],
      });
      expect([for (final (t, x) in l.sections) (t, x.length)], [('live_stream', 1), ('display_board', 1)]);
      final first = l.sections.first.$2.first;
      expect((first.title, first.source, first.note), ('Official link', 'YouTube', 'n'));
      expect(CourtLiveLinks.fromJson(null).isEmpty, isTrue);
    });

    test('a court is live only when the server says so and there is a link', () {
      Court c(Object? has, Object? links) => Court.fromJson({'id': '1', 'name': 'x', 'hasLiveStream': has, 'liveStreams': links});
      final links = {'live_stream': [{'title': 'a', 'url': 'https://a.gov.in'}]};
      expect(c(true, links).isLive, isTrue);
      expect(c(false, links).isLive, isFalse);
      expect(c(true, {'live_stream': []}).isLive, isFalse);
      expect(c(null, null).isLive, isFalse);
    });

    test('every court response carries them', () async {
      expect({for (final c in (await courts.courts(liveOnly: true)).$1) c.id}, {'ct-sci', 'ct-bhc', 'ct-dhc', 'ct-pune'});
      expect((await courts.court('ct-dhc')).liveStreams.sections, hasLength(3));
      expect((await CourtDataService.instance.courtJudges('ct-pune')).court.isLive, isTrue);
      expect((await CaseService.instance.detail('c1')).info.court!.isLive, isTrue);
      expect((await CaseService.instance.detail('c2')).info.court!.isLive, isFalse);
    });
  });

  group('GET /live-streams', () {
    test('server order, filters, and a 1-letter search is not sent', () async {
      expect([for (final c in await courts.liveCourts()) c.id], ['ct-sci', 'ct-bhc', 'ct-dhc', 'ct-pune']);
      expect([for (final c in await courts.liveCourts(q: 'delhi')) c.id], ['ct-dhc']);
      expect([for (final c in await courts.liveCourts(state: 'Maharashtra')) c.id], ['ct-bhc', 'ct-pune']);
      final vc = await courts.liveCourts(type: 'vc_link');
      expect([for (final c in vc) (c.id, c.kind, c.liveStreams.sections.single.$1)], [('ct-dhc', 'high_court', 'vc_link')]);
      expect(await courts.liveCourts(q: 'd'), hasLength(4));
      await expectLater(courts.liveCourts(type: 'nope'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION_FAILED')));
    });

    testWidgets('the screen, for clients too: sections, note, chips, search, state', (t) async {
      Session.instance.setRole(Role.client);
      await open(t, const LiveStreamsScreen());
      expect(find.text('Official link from High Court of Delhi'), findsOneWidget);
      expect(find.textContaining('needs the court\'s permission'), findsOneWidget);
      expect(find.text('Physical display board'), findsOneWidget);
      // Watch live, then VC, then the board.
      double y(String s) => t.getTopLeft(find.text(s)).dy;
      expect(y('Delhi High Court on YouTube') < y('VC links (in the daily cause list)') && y('VC links (in the daily cause list)') < y('Physical display board'), isTrue);

      await tap(t, find.widgetWithText(ChoiceChipX, 'Join hearing (VC)'));
      expect(find.text('Supreme Court of India'), findsNothing);
      expect(find.text('Physical display board'), findsNothing);
      await tap(t, find.widgetWithText(ChoiceChipX, 'All'));

      await t.enterText(find.byType(TextField), 'bombay');
      await settle(t);
      expect(find.text('Bombay High Court'), findsOneWidget);
      expect(find.text('Supreme Court of India'), findsNothing);
      await t.enterText(find.byType(TextField), 'zzz');
      await settle(t);
      expect(find.text('No courts match'), findsOneWidget);
      await t.enterText(find.byType(TextField), '');
      await settle(t);

      await tap(t, find.byIcon(LucideIcons.slidersHorizontal));
      await tap(t, find.widgetWithText(ChoiceChipX, 'Maharashtra'));
      expect(find.text('Bombay High Court'), findsOneWidget);
      expect(find.text('High Court of Delhi'), findsNothing);
      await close(t);
    });

    testWidgets('links open outside the app', (t) async {
      await open(t, const LiveStreamsScreen());
      await tap(t, find.text('Delhi High Court on YouTube'));
      expect(launcher.opened, [('https://www.youtube.com/@delhihighcourt-official4624', PreferredLaunchMode.externalApplication)]);
      await close(t);
    });

    testWidgets('on the client home', (t) async {
      Session.instance.setRole(Role.client);
      await open(t, const ClientShell());
      await tap(t, find.text('Live Streams'));
      expect(find.byType(LiveStreamsScreen), findsOneWidget);
      await close(t);
    });
  });

  group('The Live button', () {
    Future<void> sheet(WidgetTester t, Finder f, String court) async {
      await tap(t, f);
      expect(find.text('Official link from $court'), findsOneWidget);
      expect(asked(), isEmpty, reason: 'no extra call');
    }

    const pune = 'District and Sessions Court, Pune';

    testWidgets('courts list: only live courts', (t) async {
      await open(t, const CourtsScreen());
      expect(find.byType(LiveButton), findsNWidgets(4));
      await sheet(t, find.byType(LiveButton).first, 'Bombay High Court');
      await close(t);
    });

    testWidgets('picker: opens the links without picking; Live only filters', (t) async {
      await open(t, const CourtPickerScreen());
      await sheet(t, find.byType(LiveButton).first, 'Bombay High Court');
      expect(find.byType(CourtPickerScreen), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(t);
      expect(find.text('Family Court, Pune'), findsOneWidget);
      await tap(t, find.text('Live only'));
      expect(find.text('Family Court, Pune'), findsNothing);
      expect(find.byType(LiveButton), findsNWidgets(4));
      await close(t);
    });

    testWidgets('court page, for clients too; none where there is nothing', (t) async {
      Session.instance.setRole(Role.client);
      await open(t, const CourtDetailScreen(courtId: 'ct-dhc'));
      await sheet(t, find.text('Live'), 'High Court of Delhi');
      await close(t);
      await open(t, const CourtDetailScreen(courtId: 'ct-family'));
      expect(find.text('Live'), findsNothing);
      await close(t);
    });

    testWidgets('judges page, bar association and case page', (t) async {
      for (final s in const <Widget>[CourtJudgesScreen(courtId: 'ct-pune', courtName: pune), BarAssociationScreen(), CaseDetailScreen(caseId: 'c1')]) {
        await open(t, s);
        await sheet(t, find.byType(LiveButton).first, pune);
        await close(t);
      }
    });

    testWidgets('case list: a small badge only', (t) async {
      await open(t, const CasesScreen());
      expect(find.byType(LiveBadge), findsOneWidget);
      expect(find.byType(LiveButton), findsNothing);
      await close(t);
    });
  });

  testWidgets('fits a small phone with large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final s in const <Widget>[
      LiveStreamsScreen(),
      CourtsScreen(),
      CourtPickerScreen(),
      CourtDetailScreen(courtId: 'ct-dhc'),
      CourtJudgesScreen(courtId: 'ct-pune', courtName: 'District and Sessions Court, Pune'),
      BarAssociationScreen(),
      CasesScreen(),
    ]) {
      // The picker's "My court requests" link and the CNR on a case card need
      // more room in the (wide) test font.
      await open(t, s, width: s is CourtPickerScreen || s is CasesScreen ? 360 : 320);
      expect(t.takeException(), isNull, reason: '$s');
      await close(t);
    }
  });
}
