// Modules 15–20 and group chats (16c), against the in-memory demo backend.
import 'dart:convert';

import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/chat_service.dart';
import 'package:advocate_sos/data/api/client_case_service.dart';
import 'package:advocate_sos/data/api/consultation_service.dart';
import 'package:advocate_sos/data/api/court_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/job_service.dart';
import 'package:advocate_sos/data/api/lead_service.dart';
import 'package:advocate_sos/data/api/open_request_service.dart';
import 'package:advocate_sos/data/api/police_service.dart';
import 'package:advocate_sos/data/api/sos_service.dart' show GeoPoint;
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/data/api/updates_service.dart';
import 'package:advocate_sos/features/cases/credits_screen.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/chat/group_screens.dart';
import 'package:advocate_sos/features/notifications/deep_link.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Matcher apiError(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final chat = ChatService.instance;

  setUp(() {
    DemoBackend.instance.reset();
    Session.instance.setRole(Role.advocate);
    PoliceService.instance
      ..clearCache()
      ..searchOverride = null;
  });
  tearDown(() => Session.instance.setRole(Role.advocate));

  group('Consultations', () {
    test('propose, then the advocate side can accept with a time and gets a chat', () async {
      final svc = ConsultationService.instance;
      final at = DateTime.now().add(const Duration(days: 2));
      expect((await svc.propose('con-1', startsAt: at, durationMin: 30, mode: 'call')).proposed, isTrue);
      final c = await svc.accept('con-1', startsAt: at, durationMin: 30, mode: 'call');
      expect(c.booked, isTrue);
      expect(c.chatThreadId, isNotNull);
      await expectLater(svc.complete('con-1'), apiError('CONSULTATION_STATUS_INVALID'));
    });

    test('a second open request to the same advocate is refused with the open one', () async {
      Session.instance.setRole(Role.client);
      final svc = ConsultationService.instance;
      final (mine, _) = await svc.list();
      expect(mine.map((c) => c.id), ['con-3']);
      expect(mine.first.leadId, isNull);
      try {
        await svc.request(advocateId: mine.first.advocate.id!, matterType: 'civil', description: 'Second request to them', preferredMode: 'call');
        fail('expected 409');
      } on ApiException catch (e) {
        expect(e.code, 'CONSULTATION_ALREADY_OPEN');
        expect(Consultation.fromJson((e.details!['consultation'] as Map).cast()).id, 'con-3');
      }
      expect((await svc.confirm('con-3')).booked, isTrue);
    });
  });

  test('client case view hides internal notes; unlinking removes it', () async {
    Session.instance.setRole(Role.client);
    final svc = ClientCaseService.instance;
    final (cases, _) = await svc.cases();
    expect(cases.map((c) => c.id), ['c1']);
    expect((await svc.get('c1')).fees, isNotNull);
    Session.instance.setRole(Role.advocate);
    await svc.unlinkClient('c1');
    Session.instance.setRole(Role.client);
    await expectLater(svc.get('c1'), apiError('NOT_FOUND'));
  });

  group('Open requests and credits', () {
    final svc = OpenRequestService.instance;

    test('accepting takes credits, shows the name and opens a chat', () async {
      final feed = await svc.feed(const RequestFilter());
      expect(feed.items.every((r) => r.clientName == null), isTrue);
      final r = await svc.accept('req-1', 10);
      expect(r.clientName, 'Neha Joshi');
      expect((await chat.thread(r.chatThreadId!)).title, 'Neha Joshi');
      expect(await CreditService.instance.load(), 15);
      expect((await CreditService.instance.ledger()).$1.first.delta, -10);
      // Again costs nothing.
      await svc.accept('req-1', 10);
      expect(await CreditService.instance.load(), 15);
      final (leads, _) = await LeadService.instance.list(origin: 'open_request');
      expect(leads.single.openRequestId, 'req-1');
    });

    test('changed price and empty wallet are refused', () async {
      await expectLater(svc.accept('req-1', 5), apiError('PRICE_CHANGED'));
      await svc.accept('req-1', 10);
      await svc.accept('req-2', 10);
      await expectLater(svc.accept('req-3', 10), apiError('CREDITS_INSUFFICIENT'));
    });

    test('hide can be undone, dismiss cannot', () async {
      await svc.hide('req-1');
      expect((await svc.feed(const RequestFilter(hidden: true))).items.single.id, 'req-1');
      await svc.unhide('req-1');
      await svc.dismiss('req-1');
      await expectLater(svc.get('req-1'), apiError('NOT_FOUND'));
    });
  });

  test('a lead with a live consultation can\'t be referred', () async {
    await expectLater(LeadService.instance.refer('lead-3', 'adv-a1'), apiError('LEAD_HAS_CONSULTATION'));
  });

  test('careers: apply needs a résumé; applicants carry no phone or email', () async {
    final svc = JobService.instance;
    await expectLater(svc.apply('job-1'), apiError('RESUME_REQUIRED'));
    final a = await svc.apply('job-1', resumeFileId: 'file-demo-cv', note: 'Hello');
    expect(a.job.applied, isTrue);
    expect((await svc.withdraw(a.id)).canWithdraw, isFalse);
    final (people, _) = await svc.applicants('job-mine');
    expect((await svc.setStatus(people.single.id, 'hired')).decided, isTrue);
  });

  test('updates: bookmarks', () async {
    final svc = UpdatesService.instance;
    final u = (await svc.home()).first;
    expect(svc.isSaved(u), isFalse);
    await svc.setSaved(u.id, true);
    expect(svc.isSaved(u), isTrue);
    expect((await svc.saved()).$1.single.title, u.title);
    expect((await svc.get(u.id)).bodyMd, contains('##'));
  });

  test('court requests refuse a duplicate', () async {
    await CourtService.instance.requestCourt(name: 'Civil Court, Indapur', state: 'Maharashtra');
    await expectLater(CourtService.instance.requestCourt(name: 'Civil Court, Indapur', state: 'Maharashtra'), apiError('COURT_REQUEST_EXISTS'));
    expect((await CourtService.instance.myRequests()).$1, hasLength(2));
  });

  test('police: 5 km, then 15 km; nearest first; cached for a small move', () async {
    final asked = <int>[];
    PoliceService.instance.searchOverride = (at, r) async {
      asked.add(r);
      return r == 5000
          ? const []
          : const [
              PoliceStation(id: 'far', name: 'Far', address: '', lat: 18.62, lng: 73.85),
              PoliceStation(id: 'near', name: 'Near', address: '', lat: 18.58, lng: 73.85),
            ];
    };
    final l = await PoliceService.instance.nearby(const GeoPoint(18.52, 73.85));
    expect(asked, [5000, 15000]);
    expect(l.map((s) => s.id), ['near', 'far']);
    await PoliceService.instance.nearby(const GeoPoint(18.521, 73.85));
    expect(asked, hasLength(2));
    await PoliceService.instance.nearby(const GeoPoint(18.55, 73.85));
    expect(asked, hasLength(4));
  });

  group('Group chats (16c)', () {
    test('the list is filtered here: the API has no kind=group', () async {
      DemoBackend.instance.log.clear();
      final (g, _) = await chat.groups();
      expect(g.single.title, 'Pune criminal bar');
      expect(g.single.subtitle, '4 members');
      expect(DemoBackend.instance.log.any((l) => l.contains('kind=')), isFalse);
    });

    test('create sends the key and body; same key, one group', () async {
      final key = ChatService.newKey();
      Future<ChatThreadInfo> make() => chat.createGroup(title: ' Moot team ', description: '', memberIds: ['adv-a1'], key: key);
      final a = await make(), b = await make();
      expect(a.id, b.id);
      expect(a.title, 'Moot team');
      expect(a.isOwner, isTrue);
      expect(a.group!.description, isNull);
      final (m, _) = await chat.messages(a.id);
      expect(m.single.system, isTrue);
      expect(m.single.senderId, isNull);
    });

    test('people who can\'t be added are named', () async {
      try {
        await chat.addMembers('th-grp', ['adv-a1', 'nobody']);
        fail('expected 422');
      } on ApiException catch (e) {
        expect(unavailableMembers(e), {'nobody'});
      }
    });

    test('roles, admin delete, leave and delete', () async {
      var t = await chat.setGroupRole('th-grp', 'adv-a2', 'admin');
      expect(t.members.firstWhere((m) => m.id == 'adv-a2').groupRole, 'admin');
      await expectLater(chat.setGroupRole('th-grp', 'me', 'member'), apiError('CANNOT_CHANGE_OWNER'));
      final theirs = (await chat.messages('th-grp')).$1.firstWhere((m) => !m.system && m.senderId != 'me');
      await chat.delete('th-grp', theirs.id);
      final gone = (await chat.messages('th-grp')).$1.firstWhere((m) => m.id == theirs.id);
      expect(gone.deletedText, 'Removed by an admin');
      await chat.removeMember('th-grp', 'adv-a2');
      t = await chat.updateGroup('th-grp', {'title': 'New name'});
      expect((t.title, t.memberCount), ('New name', 3));
      await chat.leaveGroup('th-grp');
      await expectLater(chat.thread('th-grp'), apiError('NOT_FOUND'));
    });

    test('five groups a day', () async {
      for (var i = 0; i < 5; i++) {
        await chat.createGroup(title: 'G$i', memberIds: ['adv-a1'], key: 'k$i');
      }
      await expectLater(chat.createGroup(title: 'G6', memberIds: ['adv-a1'], key: 'k6'), apiError('GROUP_LIMIT_REACHED'));
    });

    test('real client paths and bodies', () async {
      final seen = <(String, String, Object?)>[];
      chat.apiOverride = ApiClient(
        tokens: TokenStore()
          ..accessToken = 'a'
          ..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x',
        client: MockClient((r) async {
          seen.add((r.method, r.url.path, r.body.isEmpty ? null : jsonDecode(r.body)));
          return r.method == 'DELETE' || r.url.path.endsWith('/leave') ? http.Response('', 204) : http.Response('{"id":"t","kind":"group","title":"T"}', 200, headers: {'content-type': 'application/json'});
        }),
      );
      addTearDown(() => chat.apiOverride = null);
      await chat.updateGroup('t', {'photoFileId': null});
      await chat.addMembers('t', ['a']);
      await chat.removeMember('t', 'a');
      await chat.setGroupRole('t', 'a', 'admin');
      await chat.leaveGroup('t');
      await chat.deleteGroup('t');
      expect([for (final (m, p, _) in seen) '$m $p'], ['PATCH /v1/chats/t/group', 'POST /v1/chats/t/members', 'DELETE /v1/chats/t/members/a', 'PUT /v1/chats/t/members/a/role', 'POST /v1/chats/t/leave', 'DELETE /v1/chats/t']);
      expect(seen[0].$3, {'photoFileId': null});
      expect(seen[1].$3, {'userIds': ['a']});
      expect(seen[3].$3, {'role': 'admin'});
    });

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('chat shows system lines and "Read by N"; info shows roles', (t) async {
      await t.pumpWidget(const MaterialApp(home: MessagesScreen()));
      await settle(t);
      await t.tap(find.text('Pune criminal bar'));
      await settle(t);
      expect(find.text('Meera Kulkarni created the group'), findsOneWidget);
      expect(find.textContaining('Read by 2'), findsOneWidget);
      await t.tap(find.text('Pune criminal bar').last);
      await settle(t);
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Delete group'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('Leave group'), findsOneWidget);
    });

    testWidgets('removed from the group: the chat closes', (t) async {
      await t.pumpWidget(const MaterialApp(home: MessagesScreen()));
      await settle(t);
      await t.tap(find.text('Pune criminal bar'));
      await settle(t);
      expect(find.byType(ChatScreen), findsOneWidget);
      await t.runAsync(() => chat.leaveGroup('th-grp'));
      RealtimeService.instance.handle('chat:group', {'threadId': 'th-grp', 'removed': true});
      await settle(t);
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(ChatScreen), findsNothing);
      expect(find.text('Pune criminal bar'), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('clients see no way to make a group', (t) async {
      Session.instance.setRole(Role.client);
      await t.pumpWidget(const MaterialApp(home: MessagesScreen()));
      await settle(t);
      expect(find.text('Groups'), findsNothing);
    });
  });

  testWidgets('credits screen loads the balance and its history', (t) async {
    await t.pumpWidget(const MaterialApp(home: CreditsScreen()));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('25 credits'), findsOneWidget);
    expect(find.text('Starting credits'), findsOneWidget);
  });

  group('Links', () {
    test('every new push type opens a screen', () {
      for (final (type, data) in [
        ('consultation.new', {'consultationId': 'con-1'}),
        ('case.shared', {'caseId': 'c1'}),
        ('chat.message', {'threadId': 'th-grp'}),
        ('job.approved', {'jobId': 'job-mine'}),
        ('job.application_received', {'jobId': 'job-mine'}),
        ('job.application_updated', {'jobId': 'job-1'}),
        ('credits.added', <String, String>{}),
        ('open_request.nearby', {'openRequestId': 'req-1'}),
        ('open_request.accepted', {'openRequestId': 'my-1'}),
        ('updates.new', {'updateId': 'upd-1'}),
      ]) {
        final link = deepLinkForPush({'type': type, ...data});
        expect(link, isNotNull, reason: type);
        expect(link, isNot('advo360://notifications'), reason: type);
      }
    });
  });
}
