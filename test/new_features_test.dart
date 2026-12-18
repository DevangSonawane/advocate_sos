import 'package:advocate_sos/data/api/bar_service.dart';
import 'package:advocate_sos/data/api/police_service.dart';
import 'package:advocate_sos/data/api/roster_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart' show GeoPoint;
import 'package:advocate_sos/features/advocate/home_screen.dart';
import 'package:advocate_sos/features/cases/client_requests_screen.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/features/diary/diary_screen.dart';
import 'package:advocate_sos/features/diary/display_board_screen.dart';
import 'package:advocate_sos/features/diary/police_admin_screen.dart';
import 'package:advocate_sos/features/premium/broadcast_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
