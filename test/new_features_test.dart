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
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/features/diary/diary_screen.dart';
import 'package:advocate_sos/features/diary/display_board_screen.dart';
import 'package:advocate_sos/features/diary/police_admin_screen.dart';
import 'package:advocate_sos/features/premium/broadcast_screen.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

    testWidgets('DiaryScreen has Proxy, Roaster, Bar Assoc., Police Admin and Add entry -> Case, My notes, Limitations', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: DiaryScreen())));
      await tester.pumpAndSettle();

      expect(find.text('Roaster'), findsOneWidget);
      expect(find.text('Proxy'), findsOneWidget);
      expect(find.text('Bar Assoc.'), findsOneWidget);
      expect(find.text('Police Admin'), findsOneWidget);
      expect(find.text('Acts & forms'), findsNothing);

      await tester.tap(find.text('Add entry'));
      await tester.pumpAndSettle();
      expect(find.text('Case'), findsOneWidget);
      expect(find.text('My notes'), findsAtLeastNWidgets(1));
      expect(find.text('Limitations'), findsOneWidget);
      expect(find.text('Appointment'), findsNothing);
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
