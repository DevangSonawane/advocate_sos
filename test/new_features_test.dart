import 'package:advocate_sos/data/api/bar_service.dart';
import 'package:advocate_sos/data/api/client_lead_service.dart';
import 'package:advocate_sos/data/api/police_service.dart';
import 'package:advocate_sos/data/api/roster_service.dart';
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
  group('ClientLeadService & credit wallet', () {
    test('supports creating, hiding, accepting with 10 credits, and dismissing leads', () {
      final svc = ClientLeadService.instance;
      final startCredits = svc.credits;
      final created = svc.createFromClient(
        clientName: 'Test Client',
        matterType: 'Property',
        title: 'Boundary dispute notice',
        description: 'Need help responding to a boundary notice.',
        area: 'Kothrud, Pune',
        mode: 'In person',
      );
      expect(svc.open.any((l) => l.id == created.id), isTrue);

      // Hide -> moves to hidden, still acceptable
      svc.hide(created.id);
      expect(svc.open.any((l) => l.id == created.id), isFalse);
      expect(svc.hidden.any((l) => l.id == created.id), isTrue);

      // Accept hidden lead -> deducts 10 credits & unlocks
      final accepted = svc.accept(created.id);
      expect(accepted, isTrue);
      expect(svc.credits, startCredits - 10);
      expect(svc.accepted.any((l) => l.id == created.id && l.unlocked), isTrue);

      // Dismiss -> removes from open/hidden/accepted
      svc.dismiss(created.id);
      expect(svc.all.any((l) => l.id == created.id), isFalse);
    });
  });

  group('API-backed mock services', () {
    test('RosterService returns court roaster entries', () async {
      final r = await RosterService.instance.fetch();
      expect(r.items, isNotEmpty);
    });

    test('PoliceService returns nearby police stations sorted by distance', () async {
      final list = await PoliceService.instance.nearby();
      expect(list, isNotEmpty);
      expect(list.first.distanceKm, isNotNull);
    });

    test('BarService returns courts with advocates details', () async {
      final bars = await BarService.instance.list();
      expect(bars, isNotEmpty);
      expect(bars.every((b) => b.advocates.isNotEmpty), isTrue);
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
      expect(find.text('Bar Association'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: PoliceAdminScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Police Administrations'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: BroadcastScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Bulk WhatsApp Broadcast'), findsOneWidget);
    });
  });
}
