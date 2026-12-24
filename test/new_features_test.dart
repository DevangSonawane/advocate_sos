import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/bar_service.dart';
import 'package:advocate_sos/data/api/chat_service.dart';
import 'package:advocate_sos/data/api/consultation_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/open_request_service.dart';
import 'package:advocate_sos/data/api/police_service.dart';
import 'package:advocate_sos/data/api/roster_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart' show GeoPoint;
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/advocate/advocate_shell.dart';
import 'package:advocate_sos/features/advocate/home_screen.dart';
import 'package:advocate_sos/features/cases/cases_screen.dart';
import 'package:advocate_sos/features/cases/client_requests_screen.dart';
import 'package:advocate_sos/features/cases/cnr_lookup_screen.dart';
import 'package:advocate_sos/features/cases/document_vault_screen.dart';
import 'package:advocate_sos/features/cases/pdf_viewer_screen.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/client/client_shell.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/features/diary/bare_acts_screen.dart';
import 'package:advocate_sos/features/diary/diary_screen.dart';
import 'package:advocate_sos/features/diary/display_board_screen.dart';
import 'package:advocate_sos/features/diary/forms_screen.dart';
import 'package:advocate_sos/features/diary/notes_screen.dart';
import 'package:advocate_sos/features/diary/police_admin_screen.dart';
import 'package:advocate_sos/features/diary/updates_screen.dart';
import 'package:advocate_sos/features/network/network_screen.dart';
import 'package:advocate_sos/main.dart' show AdvocateSosApp;
import 'package:advocate_sos/features/premium/broadcast_screen.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';

void main() {
  group('API-backed mock services', () {
    test('RosterService returns court roaster entries', () async {
      final r = await RosterService.instance.fetch();
      expect(r.items, isNotEmpty);
    });

    test('PoliceService returns nearby police stations sorted by distance', () async {
      final list = await PoliceService.instance.nearby(const GeoPoint(18.52, 73.85));
      expect(list, isNotEmpty);
      expect(list.first.distanceKm, isNotNull);
    });

    test('BarService returns my court first, with its advocates', () async {
      final (courts, _) = await BarService.instance.courts();
      expect(courts.first.isMine, isTrue);
      final (advocates, _) = await BarService.instance.advocates(courts.first.court.id);
      expect(advocates, hasLength(courts.first.advocateCount));
    });
  });

  group('Updated screens smoke tests', () {
    testWidgets('HomeScreen removes Bare Acts, Proxy, Enrolment banner, Hearing card and shows Roaster & Legal updates', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeScreen(onNavigate: (_) {}))));
      await tester.pumpAndSettle();

      expect(find.text('Bare Acts'), findsNothing);
      expect(find.text('Proxy'), findsNothing);
      expect(find.text('Appearances nearby'), findsNothing);
      expect(find.text('No hearings coming up. Add a case or a hearing date to see it here.'), findsNothing);
      expect(find.text('Roaster'), findsOneWidget);
      expect(find.text('Client requests'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Legal updates'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('Legal updates'), findsOneWidget);
    });

    testWidgets('DiaryScreen shows horizontal bar quick actions without Add case: Bare Acts, Case Management, Forms, PDF Annotator, My Documents', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: DiaryScreen())));
      await tester.pumpAndSettle();

      expect(find.text('Add case'), findsNothing);
      expect(find.text('Add entry'), findsNothing);
      expect(find.text('Case Management'), findsOneWidget);
      expect(find.text('Leads'), findsOneWidget);
      expect(find.text('Bare Acts'), findsOneWidget);
      expect(find.text('My Notes'), findsOneWidget);
      expect(find.text('Forms'), findsOneWidget);
      expect(find.text('PDF Annotator'), findsOneWidget);
      expect(find.text('My Documents'), findsOneWidget);
      expect(find.text('Roaster'), findsOneWidget);
      expect(find.text('Proxy'), findsOneWidget);
    });

    testWidgets('DiaryScreen arrows beside the calendar title switch the month', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: DiaryScreen())));
      await tester.pumpAndSettle();

      final today = Fmt.todayIst();
      String title(int offset) => DateFormat('MMMM y').format(DateTime(today.year, today.month + offset));
      Finder arrow(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

      final heading = find.text(title(0)).last;
      expect(tester.getCenter(arrow('Previous month')).dy, closeTo(tester.getCenter(heading).dy, 1));
      expect(tester.getCenter(arrow('Next month')).dy, closeTo(tester.getCenter(heading).dy, 1));

      await tester.tap(arrow('Next month'));
      await tester.pumpAndSettle();
      expect(find.text(title(1)), findsWidgets);
      expect(find.text(title(0)), findsNothing);

      await tester.tap(arrow('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(arrow('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text(title(-1)), findsWidgets);
    });

    testWidgets('BareActsScreen, FormsScreen, PdfAnnotatorScreen, CnrLookupScreen and NotesScreen Calendar & Reminders render cleanly', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: BareActsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Bare Acts'), findsOneWidget);
      expect(find.text('BNS'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: FormsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Forms'), findsOneWidget);
      expect(find.text('Vakalatnama'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: PdfAnnotatorScreen()));
      await tester.pumpAndSettle();
      expect(find.text('PDF Annotator'), findsOneWidget);
      expect(find.text('Open PDF from device'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: CnrLookupScreen()));
      await tester.pumpAndSettle();
      expect(find.text('CNR'), findsAtLeastNWidgets(1));
      expect(find.text('FIR No.'), findsAtLeastNWidgets(1));
      expect(find.text('Party name'), findsOneWidget);
      await tester.tap(find.text('FIR No.').first);
      await tester.pumpAndSettle();
      expect(find.text('FIR number'), findsOneWidget);
      await tester.tap(find.text('Party name'));
      await tester.pumpAndSettle();
      expect(find.text('Patwardhan v. Patwardhan'), findsAtLeastNWidgets(1));

      await tester.pumpWidget(const MaterialApp(home: NotesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Add note'), findsOneWidget);
      expect(find.text('Add reminder'), findsOneWidget);
      expect(find.text('Calendar & Reminders'), findsOneWidget);
      await tester.tap(find.text('Calendar & Reminders'));
      await tester.pumpAndSettle();
      expect(find.textContaining('reminders'), findsAtLeastNWidgets(1));

      await tester.pumpWidget(const MaterialApp(home: DocumentVaultScreen(title: 'My documents')));
      await tester.pumpAndSettle();
      expect(find.text('My documents'), findsOneWidget);
    });

    testWidgets('NetworkScreen removes Proxy counsel and keeps Feed & Careers', (tester) async {
      DemoBackend.instance.reset();
      Session.instance.setRole(Role.advocate);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: NetworkScreen())));
      await tester.pumpAndSettle();

      expect(find.text('Feed'), findsOneWidget);
      expect(find.text('Careers'), findsOneWidget);
      expect(find.text('Proxy counsel'), findsNothing);
    });

    testWidgets('UpdatesScreen provides News and Blogs tabs, Daily News (State & Topic), Weekly / Monthly / Yearly and My Saved, with no made-up content', (tester) async {
      DemoBackend.instance.reset();
      await tester.pumpWidget(const MaterialApp(home: UpdatesScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Daily News'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('My Saved'), findsOneWidget);
      expect(find.text('News'), findsOneWidget);
      expect(find.text('Blogs'), findsOneWidget);
      expect(find.textContaining('Bare Acts'), findsNothing);
      expect(find.text('All States'), findsOneWidget);
      expect(find.text('All Topics'), findsAtLeastNWidgets(1));

      for (final tab in ['Weekly', 'Monthly', 'Yearly']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(find.textContaining('igest'), findsNothing);
      }

      Session.instance.setRole(Role.client);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ClientHome(onNavigate: (_) {}))));
      await tester.pumpAndSettle();
      expect(find.text('Updates'), findsOneWidget);
      expect(find.textContaining('Bare Acts'), findsNothing);
    });

    testWidgets('navBarGap stays non-negative for small bottom insets and AdvocateSosApp handles Session updates & dark mode cleanly', (tester) async {
      for (final inset in [0.0, 2.0, 4.0, 8.0, 16.0, 24.0, 40.0, 48.0]) {
        expect(navBarGap(inset), greaterThanOrEqualTo(0));
      }

      DemoBackend.instance.reset();
      Session.instance.setRole(Role.advocate);
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(bottom: 4)),
          child: AdvocateSosApp(home: AdvocateShell()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      Session.instance.setUnreadChat(2);
      await tester.pump();
      Session.instance.setDark(true);
      await tester.pump();
      Session.instance.setDark(false);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('ClientRequestsScreen, DisplayBoardScreen (Roaster), BarAssociationScreen, PoliceAdminScreen, BroadcastScreen render cleanly', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ClientRequestsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Client requests'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: DisplayBoardScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Roaster'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: BarAssociationScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Bar association'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: PoliceAdminScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Police stations'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: BroadcastScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Bulk WhatsApp Broadcast'), findsOneWidget);
    });

    testWidgets('AdvocateShell replaces Case diary tab with Chat tab and CasesScreen works standalone', (tester) async {
      DemoBackend.instance.reset();
      Session.instance.setRole(Role.advocate);
      await tester.pumpWidget(const MaterialApp(home: AdvocateShell(initial: 3)));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Cases'), findsNothing);
      expect(find.byType(MessagesScreen), findsOneWidget);
      expect(find.text('Messages'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: CasesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Case diary'), findsOneWidget);
      expect(find.text('Tools'), findsNothing);
    });

    testWidgets('Chat panel integrates with REST APIs for received threads and incoming requests', (tester) async {
      Session.instance.setRole(Role.advocate);
      final calls = <String>[];
      final fakeApi = ApiClient(
        tokens: TokenStore()
          ..accessToken = 'tok'
          ..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://api.example.test',
        client: MockClient((req) async {
          calls.add('${req.method} ${req.url.path}');
          if (req.url.path == '/v1/chats') {
            return http.Response(
              '{"items":[{"id":"th-live-1","kind":"consultation","title":"Live API Client","unreadCount":1,"lastMessage":{"kind":"text","preview":"Hello Advocate","senderId":"u-1","createdAt":"2026-12-19T09:00:00Z"}}],"nextCursor":null}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/v1/consultations') {
            return http.Response(
              '{"items":[{"id":"con-live-1","status":"pending","matterType":"civil","description":"Need urgent legal consultation","client":{"id":"u-2","name":"Asha Rao"},"advocate":{"id":"me","name":"Meera"},"createdAt":"2026-12-19T08:30:00Z"}],"nextCursor":null}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/v1/consultations/con-live-1/accept' && req.method == 'POST') {
            return http.Response(
              '{"id":"con-live-1","status":"accepted","matterType":"civil","description":"Need urgent legal consultation","client":{"id":"u-2","name":"Asha Rao"},"advocate":{"id":"me","name":"Meera"},"chatThreadId":"th-live-2","createdAt":"2026-12-19T08:30:00Z"}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/v1/chats/th-live-2') {
            return http.Response(
              '{"id":"th-live-2","kind":"consultation","title":"Asha Rao","members":[{"id":"me","name":"Meera","role":"advocate"},{"id":"u-2","name":"Asha Rao","role":"client"}]}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/v1/chats/th-live-2/messages') {
            return http.Response(
              '{"items":[],"nextCursor":null}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path == '/v1/open-requests/home') {
            return http.Response(
              '{"items":[],"total":0,"creditBalance":10,"locationNeeded":false}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200, headers: {'content-type': 'application/json'});
        }),
      );
      ChatService.instance.apiOverride = fakeApi;
      ConsultationService.instance.apiOverride = fakeApi;
      OpenRequestService.instance.apiOverride = fakeApi;
      addTearDown(() {
        ChatService.instance.apiOverride = null;
        ConsultationService.instance.apiOverride = null;
        OpenRequestService.instance.apiOverride = null;
      });

      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MessagesScreen(showBack: false))));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(calls, contains('GET /v1/chats'));
      expect(calls, contains('GET /v1/consultations'));
      expect(calls, contains('GET /v1/open-requests/home'));
      expect(find.text('Live API Client'), findsOneWidget);
      expect(find.text('1 incoming chat request'), findsOneWidget);

      await tester.tap(find.text('1 incoming chat request'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Asha Rao'), findsOneWidget);
      expect(find.text('Accept & chat'), findsOneWidget);

      await tester.tap(find.text('Accept & chat'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(calls, contains('POST /v1/consultations/con-live-1/accept'));
      expect(calls, contains('GET /v1/chats/th-live-2'));
      expect(calls, contains('GET /v1/chats/th-live-2/messages'));
      expect(find.byType(ChatScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
