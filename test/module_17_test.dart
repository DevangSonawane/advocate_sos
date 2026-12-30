// Module 17 (court data), against the in-memory demo backend.
import 'dart:convert';

import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/case_service.dart';
import 'package:advocate_sos/data/api/court_data_service.dart';
import 'package:advocate_sos/data/api/court_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/diary_service.dart';
import 'package:advocate_sos/data/api/notification_service.dart';
import 'package:advocate_sos/data/api/plan_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/cases/case_detail_screen.dart';
import 'package:advocate_sos/features/cases/cnr_lookup_screen.dart';
import 'package:advocate_sos/features/client/client_case_screen.dart';
import 'package:advocate_sos/features/courtdata/acts_screens.dart';
import 'package:advocate_sos/features/courtdata/court_order_screen.dart';
import 'package:advocate_sos/features/courtdata/court_tab.dart';
import 'package:advocate_sos/features/courtdata/court_widgets.dart';
import 'package:advocate_sos/features/courtdata/fir_screen.dart';
import 'package:advocate_sos/features/courtdata/judges_screens.dart';
import 'package:advocate_sos/features/courtdata/today_in_court.dart';
import 'package:advocate_sos/features/courts/court_detail_screen.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/features/diary/bare_acts_screen.dart';
import 'package:advocate_sos/features/notifications/deep_link.dart';
import 'package:advocate_sos/features/plans/plan_limit_sheet.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Matcher apiError(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));
const newCnr = 'MHPU010055512026', delhiCnr = 'DLND020047882015';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final demo = DemoBackend.instance;
  final court = CourtDataService.instance;
  final opened = <String>[];

  setUp(() {
    demo.reset();
    court.clear();
    opened.clear();
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
    // Links opened in the browser.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      const BasicMessageChannel<Object?>('dev.flutter.pigeon.url_launcher_macos.UrlLauncherApi.launchUrl', StandardMessageCodec()),
      (m) async => null,
    );
  });
  tearDown(() {
    court.apiOverride = null;
    Session.instance.setUser(null);
    Session.instance.setRole(Role.advocate);
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, Widget w, {double width = 390, double height = 3000}) async {
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.tap(find.text(text).last);
    await settle(t);
  }

  int calls(String s) => demo.log.where((l) => l.startsWith(s)).length;

  group('Rules', () {
    test('a CNR is 4 letters and 12 digits; spaces and dashes go', () async {
      expect(courtCnrValid(' dlnd02-004788-2015 '), isTrue);
      expect(courtCnrValid('DLN0200478820155'), isFalse);
      expect(courtCnrValid('DLND02004788201'), isFalse);
      expect((await court.lookup('dlnd02-004788 2015')).data.record.cnr, delhiCnr);
    });

    test('every code has the guide\'s words', () {
      String text(String code, {Map<String, dynamic>? details, int? after}) => apiErrorText(ApiException(code, 'server', details: details, retryAfter: after));
      expect(text('COURT_DATA_NOT_ENABLED'), contains('not available right now'));
      expect(text('COURT_DATA_BUDGET_REACHED', details: {'resetsAt': '2027-01-01T18:30:00Z'}), allOf(contains('paused for today'), contains('12:00 AM')));
      expect(text('COURT_DATA_BUDGET_REACHED'), contains('paused for today'));
      expect(text('COURT_DATA_BUSY'), contains('try again in a minute'));
      expect(text('COURT_DATA_PROVIDER_ERROR'), contains('Could not reach the court service'));
      expect(text('CNR_NOT_FOUND'), contains('No case found for this CNR'));
      expect(text('CASE_CNR_EXISTS'), contains('already in your list'));
      expect(text('COURT_ORDER_PREPARING', after: 60), contains('60 s'));
      expect(text('COURT_ORDER_UNAVAILABLE'), contains('hasn\'t published a copy yet'));
      expect(text('FIR_UNAVAILABLE'), contains('no copy of this FIR'));
      expect(text('FIR_DAILY_LIMIT'), contains('tomorrow'));
      expect(text('VALIDATION_ERROR'), 'server');
      for (final c in ['COURT_MATCH_NEEDED', 'COURT_LINK_EXISTS', 'FIR_NOT_IN_CASE', 'AMBIGUOUS_STATION', 'UNKNOWN_STATION']) {
        expect(text(c), isNot('server'), reason: c);
      }
    });

    test('every plan limit has a sentence and a label', () {
      for (final f in ['courtRefreshesPerMonth', 'courtOrderDownloadsPerMonth', 'courtCaseSearchesPerMonth', 'actSectionLookupsPerMonth', 'orderAiSummariesPerMonth', 'firPdfDownloadsPerMonth', 'linkedCourtCasesMax']) {
        String say(int limit) => planLimitText(ApiException('PLAN_LIMIT_REACHED', 'server', details: {'feature': f, 'limit': limit, 'used': limit}));
        expect(say(3), contains('3 of 3'), reason: f);
        expect(say(0), contains('aren\'t included'), reason: f);
        expect(planFeatureLabels, contains(f));
      }
    });

    test('COURT_DATA_NOT_ENABLED switches off only its own part', () async {
      demo.orderAiOn = false;
      await expectLater(court.aiSummary('ord-1'), apiError('COURT_DATA_NOT_ENABLED'));
      expect([for (final f in CourtFeature.values) court.isOff(f)], [false, true, false]);
      demo.orderAiOn = true;
      await court.aiSummary('ord-1');
      expect(court.isOff(CourtFeature.aiSummary), isFalse);
    });

    test('dates in other forms are shown as the court wrote them', () {
      expect(courtDate('2027-01-20'), '20 Jan 2027');
      expect(courtDate('2027-01-20T00:00:00Z'), '20 Jan 2027');
      expect(courtDate('20-01-2027'), '20-01-2027');
    });
  });

  group('17-1 link', () {
    test('a new case gets a court hearing; the same CNR again is refused', () async {
      final cases = CaseService.instance.version, diary = DiaryService.instance.version;
      final id = await court.linkNew(newCnr);
      expect(CaseService.instance.version, greaterThan(cases));
      expect(DiaryService.instance.version, greaterThan(diary));
      final h = await CaseService.instance.hearings(id);
      expect(h.items.single.fromCourt, isTrue);
      await expectLater(court.linkNew(newCnr), apiError('CASE_CNR_EXISTS'));
      await court.unlink(id);
      expect(await court.caseData(id), isNull);
      expect((await CaseService.instance.detail(id)).hearings, hasLength(1));
    });

    test('a match that is needed comes with candidates, also as a 409', () async {
      final l = await court.lookup(delhiCnr);
      expect((l.matchNeeded, l.candidates.length), (true, 2));
      try {
        await court.linkNew(delhiCnr);
        fail('no 409');
      } on ApiException catch (e) {
        expect((e.status, e.code, CourtCandidate.of(e).length), (409, 'COURT_MATCH_NEEDED', 2));
      }
      expect(await court.linkNew(delhiCnr, courtId: 'ct-sci'), isNotEmpty);
    });

    test('link sends an Idempotency-Key; a busy answer ends it', () async {
      final keys = <String?>[];
      var status = 503;
      court.apiOverride = ApiClient(
        tokens: TokenStore()
          ..accessToken = 't'
          ..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x.test',
        client: MockClient((r) async {
          keys.add(r.headers['Idempotency-Key']);
          return http.Response(jsonEncode(status == 201 ? {'caseId': 'n1', 'cnr': newCnr} : {'error': {'code': 'COURT_DATA_BUSY', 'message': 'x'}}), status);
        }),
      );
      await expectLater(court.linkNew(newCnr), apiError('COURT_DATA_BUSY'));
      status = 201;
      expect(await court.linkNew(newCnr), 'n1');
      expect(keys.toSet(), hasLength(2));
      expect(keys, everyElement(isNotNull));
    });

    testWidgets('CNR → preview → court picker → the case, at From court', (t) async {
      await open(t, const CnrLookupScreen());
      await t.enterText(find.byType(TextFormField).first, 'DLND02');
      await tap(t, 'Look up');
      expect(find.textContaining('4 letters and 12 digits, e.g.'), findsOneWidget);
      expect(calls('POST /v1/court-cases/lookup'), 0);
      await t.enterText(find.byType(TextFormField).first, 'ABCD010000012020');
      await tap(t, 'Look up');
      expect(find.text('No case found for this CNR.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'dlnd-02004788-2015');
      await tap(t, 'Look up');
      expect(find.text('Rohan Mehta vs Union of India'), findsOneWidget);
      expect(find.textContaining(courtSourceLabel), findsOneWidget);
      await tap(t, 'Add to my cases');
      expect(calls('POST /v1/court-cases/link'), 0);
      await tap(t, 'Supreme Court of India');
      await tap(t, 'Add to my cases');
      expect(find.byType(CaseDetailScreen), findsOneWidget);
      expect(find.text('Refresh now'), findsOneWidget);
      await close(t);
    });

    testWidgets('a case I already have can be linked from the preview', (t) async {
      await open(t, const CnrLookupScreen());
      await t.enterText(find.byType(TextFormField).first, 'MHPU020004122024');
      await tap(t, 'Look up');
      expect(find.text('This case is already in your list.'), findsOneWidget);
      await tap(t, 'Link it to court data');
      expect(demo.isLinked('c2'), isTrue);
      await close(t);
    });

    testWidgets('an existing case links, refreshes and unlinks on its tab', (t) async {
      await open(t, const CaseDetailScreen(caseId: 'c2', initialTab: CaseDetailScreen.courtTab));
      await tap(t, 'Look up');
      await tap(t, 'Link to this case');
      expect(find.text('Refresh now'), findsOneWidget);
      expect(find.text('FIR copy'), findsNothing); // no FIR in this record
      final before = calls('GET /v1/cases/c2/court-data');
      await tap(t, 'Refresh now');
      expect(find.textContaining('about a minute'), findsOneWidget);
      await t.pump(const Duration(seconds: 61));
      await settle(t);
      expect(calls('GET /v1/cases/c2/court-data'), before + 1);
      await tap(t, 'Unlink from court');
      await tap(t, 'Unlink');
      expect(demo.isLinked('c2'), isFalse);
      expect(find.text('Look up'), findsOneWidget);
      await close(t);
    });

    testWidgets('a paused budget still shows the saved data', (t) async {
      await open(t, const CaseDetailScreen(caseId: 'c1', initialTab: CaseDetailScreen.courtTab));
      demo.failCourt('court-data/refresh', 503, 'COURT_DATA_BUDGET_REACHED', details: {'resetsAt': '2027-01-01T18:30:00Z'});
      await tap(t, 'Refresh now');
      expect(find.textContaining('paused for today'), findsOneWidget);
      expect(find.text('State of Maharashtra vs Kunal Bhosale'), findsOneWidget);
      await close(t);
    });
  });

  group('17-2 and 17-8 orders', () {
    testWidgets('a copy being prepared counts down, then can be asked for again', (t) async {
      demo.failCourt('ord-1/pdf', 503, 'COURT_ORDER_PREPARING', retryAfter: 60);
      await open(t, const CourtOrderScreen(orderId: 'ord-1'));
      expect(find.textContaining('Heard both sides'), findsOneWidget);
      expect(find.textContaining(orderPdfLabel), findsOneWidget);
      await tap(t, 'Certified copy');
      expect(find.textContaining('try again in 5'), findsOneWidget);
      await t.pump(const Duration(seconds: 62));
      for (var i = 0; i < 62; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('Certified copy'), findsOneWidget);
      await tap(t, 'Certified copy');
      expect(calls('GET /v1/court/orders/ord-1/pdf'), 2);
      await close(t);
    });

    testWidgets('no published copy and no text are said plainly', (t) async {
      await open(t, const CourtOrderScreen(orderId: 'ord-3'));
      expect(find.textContaining('hasn\'t published the text'), findsOneWidget);
      await tap(t, 'Certified copy');
      expect(find.textContaining('hasn\'t published a copy yet'), findsOneWidget);
      await close(t);
    });

    testWidgets('AI summary: asked, pending, ready after the push, always labelled', (t) async {
      await open(t, const CourtOrderScreen(orderId: 'ord-1'));
      expect(find.text(orderAiLabel), findsOneWidget);
      await tap(t, 'AI summary');
      expect(find.textContaining('Being made'), findsOneWidget);
      expect(find.text(orderAiLabel), findsOneWidget);
      demo.setSummary('ord-1', 'ready');
      NotificationService.instance.announce();
      await settle(t);
      expect(find.text('Protection continued'), findsOneWidget);
      expect(find.text(orderAiLabel), findsOneWidget);
      await close(t);
    });

    testWidgets('a failed summary can be tried again; switched off it is hidden', (t) async {
      demo.setSummary('ord-1', 'failed');
      await open(t, const CourtOrderScreen(orderId: 'ord-1'));
      await tap(t, 'Try again');
      expect(calls('POST /v1/court/orders/ord-1/ai-summary'), 1);
      expect(find.textContaining('Being made'), findsOneWidget);
      await close(t);
      demo.orderAiOn = false;
      await open(t, const CourtOrderScreen(orderId: 'ord-2'));
      expect(find.text('AI summary'), findsNothing);
      expect(find.text('Certified copy'), findsOneWidget);
      await close(t);
    });
  });

  group('17-3 today, 17-6 judges', () {
    testWidgets('home section and the week, up to 7 days ahead', (t) async {
      await open(t, const Scaffold(body: SingleChildScrollView(child: TodayInCourtSection())));
      expect(find.text('Today in court'), findsOneWidget);
      expect(find.textContaining('Court 4 · Item 18 · Arguments'), findsOneWidget);
      await tap(t, 'See week');
      expect(find.byType(TodayInCourtScreen), findsOneWidget);
      await tap(t, 'Tomorrow');
      expect(find.text('None of your linked cases are listed'), findsOneWidget);
      await close(t);
    });

    testWidgets('a court page shows judges only where there are some', (t) async {
      await open(t, const CourtDetailScreen(courtId: 'ct-sci'));
      expect(find.text('Judges'), findsNothing);
      await close(t);
      await open(t, const CourtDetailScreen(courtId: DemoBackend.primaryCourtId));
      await tap(t, 'Judges');
      expect(find.byType(CourtJudgesScreen), findsOneWidget);
      expect(find.text(judgeNotListed), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'judge b');
      await settle(t);
      expect(find.text('Sample Judge B'), findsOneWidget);
      expect(find.text('Sample Judge A'), findsNothing);
      await close(t);
      final (list, _) = await CourtService.instance.courts();
      expect({for (final c in list) if (c.hasJudgeData == true) c.id}, {DemoBackend.primaryCourtId});
    });

    testWidgets('Bar association lists the courts with judges and opens them', (t) async {
      await open(t, const BarAssociationScreen());
      expect(find.text('District and Sessions Court, Pune'), findsOneWidget);
      expect(find.text('Family Court, Pune'), findsNothing); // no judge data
      await t.enterText(find.byType(TextField), 'goa');
      await settle(t);
      expect(find.text('No courts match'), findsOneWidget);
      await t.enterText(find.byType(TextField), '');
      await settle(t);
      await tap(t, 'District and Sessions Court, Pune');
      expect(find.byType(CourtJudgesScreen), findsOneWidget);
      expect(find.text('Sample Judge A'), findsOneWidget);
      await close(t);
    });

    testWidgets('judges of a case', (t) async {
      await open(t, const CaseJudgesScreen(caseId: 'c1'));
      expect(find.text('Courtroom now'), findsOneWidget);
      expect(find.text('Sample Judge B'), findsOneWidget);
      await close(t);
    });
  });

  group('17-5 search', () {
    testWidgets('needs a name; pages on a tap; adds, or opens what I have', (t) async {
      await open(t, const CnrLookupScreen(initialTab: 1));
      await tap(t, 'Find cases');
      expect(find.text('Enter an advocate or a party name.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Meera Kulkarni');
      await tap(t, 'Any state');
      await t.enterText(find.byType(TextField).last, 'maha');
      await settle(t);
      await tap(t, 'Maharashtra');
      await tap(t, 'Find cases');
      expect(demo.log.last, allOf(contains('/v1/court-cases/search?'), contains('advocate=Meera+Kulkarni'), contains('stateCode=MH')));
      expect(find.text('Already in your cases'), findsNWidgets(2));
      expect(calls('GET /v1/court-cases/search?'), 1);
      await tap(t, 'Show more');
      expect(find.text('Add'), findsNWidgets(2));
      await tap(t, 'Add');
      await tap(t, 'Add to my cases');
      expect(find.byType(CaseDetailScreen), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(t);
      expect(find.text('Already in your cases'), findsNWidgets(3));
      await close(t);
    });

    testWidgets('over the monthly searches opens the upgrade sheet', (t) async {
      demo.failCourt('court-cases/search', 402, 'PLAN_LIMIT_REACHED', details: {'feature': 'courtCaseSearchesPerMonth', 'limit': 5, 'used': 5});
      await open(t, const CnrLookupScreen(initialTab: 1));
      await t.enterText(find.byType(TextFormField).at(1), 'Bhosale');
      await tap(t, 'Find cases');
      expect(find.text('See plans'), findsOneWidget);
      expect(find.text('You\'ve used 5 of 5 court case searches this month'), findsNWidgets(2));
      await close(t);
    });
  });

  group('17-7 acts', () {
    testWidgets('sections of a case, with text, label and the new law', (t) async {
      await open(t, const CaseProvisionsScreen(caseId: 'c1'));
      expect(find.textContaining('Sample text of this section'), findsOneWidget);
      expect(find.textContaining(actsSourceLabel), findsOneWidget);
      expect(find.text('Now: Bharatiya Nyaya Sanhita, 2023 · Section 318'), findsOneWidget);
      await tap(t, 'Now: Bharatiya Nyaya Sanhita, 2023 · Section 318');
      expect(find.byType(ActSectionScreen), findsOneWidget);
      await close(t);
    });

    testWidgets('search, open by number, and old ↔ new', (t) async {
      await open(t, const IndiaCodeScreen());
      await t.enterText(find.byType(TextFormField).first, 'cheating');
      await tap(t, 'Search');
      expect(find.text('Results (2)'), findsOneWidget);

      await tap(t, 'Old ↔ new');
      await t.enterText(find.byType(TextFormField).at(0), 'IPC');
      await t.enterText(find.byType(TextFormField).at(1), '420');
      await tap(t, 'Find equivalent');
      expect(find.text('Now: Bharatiya Nyaya Sanhita, 2023 · Section 318'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), '1');
      await tap(t, 'Find equivalent');
      expect(find.text('No old or new equivalent for this section'), findsOneWidget);

      await t.tap(find.text('Section').first);
      await settle(t);
      await t.enterText(find.byType(TextFormField).at(0), 'code');
      await t.enterText(find.byType(TextFormField).at(1), '420');
      await tap(t, 'Open section');
      expect(find.text('Which act?'), findsOneWidget);
      await tap(t, 'Indian Penal Code, 1860');
      expect(find.byType(ActSectionScreen), findsOneWidget);
      await close(t);
    });
  });

  group('Bare Acts', () {
    testWidgets('a card opens the act, and its sections come from India Code', (t) async {
      await open(t, const BareActsScreen());
      await tap(t, 'Bharatiya Nyaya Sanhita, 2023');
      expect(find.byType(ActScreen), findsOneWidget);
      expect(demo.log.where((l) => l.contains('/acts/')), isEmpty);
      await tap(t, 'Cheating');
      expect(find.textContaining('Sample text of this section'), findsOneWidget);
      expect(demo.log.where((l) => l.contains('/acts/section')), hasLength(1));
      await close(t);
    });

    testWidgets('an act India Code doesn\'t know is said plainly, never made up', (t) async {
      await open(t, const BareActsScreen());
      await tap(t, 'Consumer Protection Act, 2019');
      await t.enterText(find.byType(TextFormField), '35');
      await tap(t, 'Open');
      expect(find.textContaining('couldn\'t be found in India Code'), findsOneWidget);
      await close(t);
    });

    testWidgets('the search box searches every act, not only the cards', (t) async {
      await open(t, const BareActsScreen());
      await t.enterText(find.byType(TextField).first, 'cheating');
      await settle(t);
      expect(find.text('Limitation Act, 1963'), findsNothing);
      await tap(t, 'Search “cheating” in all acts');
      expect(find.text('Results (2)'), findsOneWidget);
      await close(t);
    });

    testWidgets('the finder opens the new section', (t) async {
      await open(t, const BareActsScreen());
      await tap(t, 'Old → new section finder');
      await t.enterText(find.byType(TextField).last, '420');
      await settle(t);
      await tap(t, 'BNS s.318(4)');
      expect(find.byType(ActSectionScreen), findsOneWidget);
      expect(find.text('BNS · Section 318'), findsOneWidget);
      await close(t);
    });
  });

  group('17-9 FIR', () {
    const fir = FirDetails(caseNumber: '142', policeStation: 'Shivajinagar', year: '2025');

    testWidgets('checked for free, fetched, ready', (t) async {
      await open(t, const FirScreen(caseId: 'c1', fir: fir));
      expect(find.text('Can be fetched from the police portal'), findsOneWidget);
      expect(find.text(firLabel), findsOneWidget);
      await tap(t, 'Get FIR copy');
      expect(find.text('Being fetched from the police portal'), findsOneWidget);
      await tap(t, 'Check again');
      expect(find.text('The copy is ready to open'), findsOneWidget);
      await close(t);
    });

    testWidgets('more than one station: pick, then look up with its code', (t) async {
      demo.failCourt('fir/lookup', 422, 'AMBIGUOUS_STATION', details: {
        'candidates': [
          {'stationCode': '11', 'station': 'Shivajinagar City', 'district': 'Pune'},
          {'code': 12, 'name': 'Shivajinagar Rural'},
        ],
      });
      await open(t, const FirScreen(caseId: 'c1', fir: fir));
      expect(find.text('Shivajinagar Rural'), findsOneWidget);
      await tap(t, 'Shivajinagar City');
      expect(find.text('Which police station?'), findsNothing);
      expect(find.text('Shivajinagar City'), findsOneWidget); // from the new lookup
      await close(t);
    });

    testWidgets('hidden once the server says there is no FIR, or it is switched off', (t) async {
      for (final off in [false, true]) {
        demo.reset();
        court.clear();
        off ? demo.firPdfOn = false : demo.failCourt('fir/lookup', 422, 'FIR_NOT_IN_CASE');
        await open(t, const CaseDetailScreen(caseId: 'c1', initialTab: CaseDetailScreen.courtTab));
        await tap(t, 'FIR copy');
        expect(find.byType(FirScreen), findsNothing);
        expect(find.text('FIR copy'), findsNothing);
        await close(t);
      }
    });
  });

  group('Who can use it', () {
    testWidgets('clients and unverified advocates see none of it and nothing is asked', (t) async {
      void none() => expect(demo.log.where((l) => l.contains('court-') || l.contains('/judges') || l.contains('live-streams') || l.contains('/acts/')), isEmpty);
      const screens = <Widget>[CnrLookupScreen(), CourtOrderScreen(orderId: 'ord-1'), TodayInCourtScreen(), BarAssociationScreen(), CaseProvisionsScreen(caseId: 'c1'), CourtJudgesScreen(courtId: 'ct-pune', courtName: 'x'), Scaffold(body: TodayInCourtSection())];
      Session.instance.setRole(Role.client);
      for (final s in screens) {
        await open(t, s);
        expect(find.textContaining(courtSourceLabel), findsNothing);
      }
      await open(t, const CourtDetailScreen(courtId: DemoBackend.primaryCourtId));
      expect(find.text('Judges'), findsNothing);
      none();
      expect(pageForDeepLink('court-orders/ord-1'), isNot(isA<CourtOrderScreen>()));
      expect(pageForDeepLink('cases/c1'), isA<ClientCaseScreen>());

      Session.instance.setUser(const AppUser(id: 'me', role: Role.advocate, fullName: 'Asha Rao', advocateStatus: 'pending'));
      court.apiOverride = demo.api;
      for (final s in screens) {
        await open(t, s);
        if (s is! Scaffold) expect(find.text(verifiedOnly), findsOneWidget);
      }
      none();
      await close(t);
    });

    testWidgets('switched off: said once, with a way to try again', (t) async {
      demo.courtDataOn = false;
      await open(t, const CaseDetailScreen(caseId: 'c1', initialTab: CaseDetailScreen.courtTab));
      expect(find.text('Court data is not available right now'), findsOneWidget);
      demo.courtDataOn = true;
      await tap(t, 'Try again');
      expect(find.text('Refresh now'), findsOneWidget);
      await close(t);
    });
  });

  group('Notifications', () {
    test('links and labels', () async {
      expect(deepLinkForPush({'type': 'court.listed_today', 'caseId': 'c1'}), 'advo360://cases/c1');
      expect(deepLinkForPush({'type': 'court.fir_ready', 'caseId': 'c1'}), 'advo360://cases/c1');
      expect(deepLinkForPush({'type': 'court.case_updated', 'caseId': 'c1'}), 'advo360://cases/c1');
      expect(deepLinkForPush({'type': 'court.order_ai_ready', 'orderId': 'ord-1', 'caseId': 'c1'}), 'advo360://court-orders/ord-1');
      expect(pageForDeepLink('court-orders/ord-1'), isA<CourtOrderScreen>());
      final p = {for (final i in (await NotificationService.instance.prefs()).items) i.type: i.label};
      expect((p['court.listed_today'], p['court.order_ai_ready'], p['court.fir_ready']), ('Cases listed today', 'AI order summaries', 'FIR copies'));
      expect(p.keys.where((k) => k.startsWith('court.')).every(isLiveNotificationType), isTrue);
    });
  });

  testWidgets('every screen fits a small phone with large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    demo.setSummary('ord-1', 'ready');
    final c1 = (await CaseService.instance.detail('c1')).info;
    await open(t, Scaffold(body: SingleChildScrollView(child: CourtTab(caseInfo: c1, onChanged: () async {}))), width: 320);
    expect(find.text('Refresh now'), findsOneWidget);
    expect(t.takeException(), isNull);
    for (final s in const <Widget>[
      CnrLookupScreen(),
      CnrLookupScreen(initialTab: 1),
      CourtOrderScreen(orderId: 'ord-1'),
      TodayInCourtScreen(),
      CaseJudgesScreen(caseId: 'c1'),
      CourtJudgesScreen(courtId: 'ct-pune', courtName: 'District and Sessions Court, Pune'),
      CaseProvisionsScreen(caseId: 'c1'),
      IndiaCodeScreen(initialTab: 2),
      BareActsScreen(),
      FirScreen(caseId: 'c1', fir: FirDetails(caseNumber: '142', policeStation: 'Shivajinagar', year: '2025')),
    ]) {
      await open(t, s, width: 320);
      expect(t.takeException(), isNull, reason: '$s');
      await close(t);
    }
  });
}
