// Modules 5–8 (courts, cases, diary, limitation): the API client rules and
// the screens' data flows, run against the in-memory demo backend.
import 'dart:convert';

import 'package:advocate_sos/core/format.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/case_service.dart';
import 'package:advocate_sos/data/api/court_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/diary_service.dart';
import 'package:advocate_sos/data/api/limitation_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<ApiException> fails(Future<Object?> f) => f.then<ApiException>((_) => throw StateError('expected an error'), onError: (Object e) => e as ApiException);

Future<ApiClient> client(MockClientHandler h) async {
  final t = TokenStore();
  await t.save(access: 'a', refresh: 'r', expiresIn: 900);
  return ApiClient(tokens: t, baseUrl: 'https://x', client: MockClient(h));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    DemoBackend.instance.reset();
  });

  group('API client', () {
    test('getCached keeps the copy for max-age, then revalidates with If-None-Match and reuses it on 304', () async {
      var calls = 0;
      String? sentTag;
      final api = await client((r) async {
        calls++;
        sentTag = r.headers['If-None-Match'];
        if (sentTag == '"v1"') return http.Response('', 304, headers: {'etag': '"v1"', 'cache-control': 'max-age=0'});
        return http.Response(jsonEncode({'items': [1]}), 200, headers: {'content-type': 'application/json', 'etag': '"v1"', 'cache-control': 'max-age=0'});
      });
      expect((await api.getCached('/v1/courts'))!['items'], [1]);
      expect(sentTag, isNull);
      expect((await api.getCached('/v1/courts'))!['items'], [1]);
      expect(sentTag, '"v1"');
      expect(calls, 2);

      final fresh = await client((r) async {
        calls++;
        return http.Response(jsonEncode({'ok': true}), 200, headers: {'content-type': 'application/json', 'cache-control': 'max-age=300'});
      });
      calls = 0;
      await fresh.getCached('/v1/holidays', query: {'from': '2026-01-01'});
      await fresh.getCached('/v1/holidays', query: {'from': '2026-01-01'});
      expect(calls, 1, reason: 'within max-age no request is sent');
    });

    test('create sends an Idempotency-Key and a retry reuses the same key', () async {
      final keys = <String?>[];
      final api = await client((r) async {
        keys.add(r.headers['Idempotency-Key']);
        if (keys.length == 1) {
          return http.Response(jsonEncode({'error': {'code': 'IDEMPOTENCY_IN_PROGRESS', 'message': 'wait'}}), 409, headers: {'content-type': 'application/json'});
        }
        return http.Response(jsonEncode({'id': 'x'}), 201, headers: {'content-type': 'application/json'});
      });
      expect((await api.create('/v1/cases', body: {'title': 'A'}))!['id'], 'x');
      expect(keys, hasLength(2));
      expect(keys.first, isNotEmpty);
      expect(keys[0], keys[1]);
    });
  });

  group('format', () {
    test('paise in rupees (en_IN) and back', () {
      expect(Fmt.rupees(12345600), '₹1,23,456.00');
      expect(Fmt.parsePaise('1,500.50'), 150050);
      expect(Fmt.parsePaise('abc'), isNull);
    });
    test('IST wall time is sent with +05:30, and UTC shown in IST', () {
      expect(Fmt.istIso(DateTime(2026, 3, 5, 9, 30)), '2026-03-05T09:30:00+05:30');
      final ist = Fmt.toIst(DateTime.utc(2026, 3, 4, 20, 0));
      expect([ist.day, ist.hour, ist.minute], [5, 1, 30]);
      expect(Fmt.range('2026-05-10', '2026-06-06'), contains('–'));
    });
    test('CNR is cleaned to 16 characters', () {
      expect(normaliseCnr(' mhpu01-001234-2024 '), 'MHPU010012342024');
      expect(cnrValid('mhpu01-001234-2024'), isTrue);
      expect(cnrValid('MHPU0100123'), isFalse);
    });
    test('filing during a vacation: open, closed or not known', () {
      expect(Holiday.filingLabel(true), 'Filing open');
      expect(Holiday.filingLabel(false), 'Filing closed');
      expect(Holiday.filingLabel(null), 'Filing: not known');
    });
  });

  group('M5 courts', () {
    test('search, filter by kind, detail hides missing links, holidays', () async {
      final all = await CourtService.instance.courts(q: 'pune');
      expect(all.$1, isNotEmpty);
      final sc = await CourtService.instance.courts(kinds: ['supreme_court']);
      expect(sc.$1.every((c) => c.kind == 'supreme_court'), isTrue);
      final d = await CourtService.instance.court('ct-pune');
      expect(d.name, isNotEmpty);
      for (final g in [d.links.court, d.links.highCourt, d.links.supremeCourt]) {
        if (g != null) expect(g.links.every((l) => l.$2.isNotEmpty), isTrue);
      }
      final h = await CourtService.instance.courtHolidays('ct-bhc', year: DateTime.now().year);
      expect(h.any((x) => x.kind == 'vacation'), isTrue);
    });

    test('the holidays range is capped at 366 days', () async {
      final e = await fails(CourtService.instance.holidays(from: '2026-01-01', to: '2027-06-01'));
      expect(e.code, 'VALIDATION_FAILED');
    });
  });

  group('M6 cases', () {
    test('create, duplicate CNR, dispose, delete and restore', () async {
      final input = CaseInput()
        ..put('title', 'Test v. Demo')
        ..put('type', 'civil')
        ..put('cnr', 'mhpu01-009999-2026')
        ..put('courtId', 'ct-pune');
      final c = await CaseService.instance.create(input);
      expect(c.cnr, 'MHPU010099992026');

      final dup = await fails(CaseService.instance.create(CaseInput()
        ..put('title', 'Again')
        ..put('type', 'civil')
        ..put('cnr', 'MHPU010099992026')));
      expect(dup.code, 'CASE_CNR_EXISTS');

      final disposed = await CaseService.instance.setDisposed(c.id, true, stage: 'Decreed');
      expect(disposed.disposed, isTrue);
      final blocked = await fails(CaseService.instance.addHearing(c.id, date: Fmt.ymd(Fmt.todayIst().add(const Duration(days: 3)))));
      expect(blocked.code, 'CASE_DISPOSED');
      await CaseService.instance.setDisposed(c.id, false);

      await CaseService.instance.delete(c.id);
      final deleted = await CaseService.instance.list(status: 'deleted');
      expect(deleted.items.map((x) => x.id), contains(c.id));
      final back = await CaseService.instance.restore(c.id);
      expect(back.deletedAt, isNull);
    });

    test('hearing outcome only from the hearing day; then the next date', () async {
      final future = Fmt.ymd(Fmt.todayIst().add(const Duration(days: 5)));
      final h = await CaseService.instance.addHearing('c1', date: future, purpose: 'Arguments');
      final early = await fails(CaseService.instance.updateHearing('c1', h.id, {'outcome': 'Adjourned'}));
      expect(early.code, 'HEARING_NOT_HELD_YET');

      final detail = await CaseService.instance.detail('c4');
      expect(detail.info.hearingStatus, 'overdue', reason: 'status comes from the server');
    });

    test('notes, fees in paise with totals, documents need a case to share', () async {
      final n = await CaseService.instance.addNote('c1', 'Private note');
      expect(n.internal, isTrue);
      await CaseService.instance.addFee('c1', date: Fmt.ymd(Fmt.todayIst()), label: 'Drafting', amountPaise: 250000, received: true);
      final (fees, totals) = await CaseService.instance.fees('c1');
      expect(fees.items, isNotEmpty);
      expect(totals.balance, totals.total - totals.received);

      final docs = await CaseService.instance.documents();
      final loose = docs.items.where((d) => d.caseId == null).firstOrNull;
      if (loose != null) {
        final e = await fails(CaseService.instance.updateDocument(loose.id, {'access': 'client'}));
        expect(e.code, 'DOCUMENT_NEEDS_CASE');
      }
      expect(docs.quotaBytes, greaterThan(0));
    });
  });

  group('M7 diary', () {
    test('ranges over 92 days are refused before any request', () async {
      DemoBackend.instance.log.clear();
      expect(() => DiaryService.instance.range(from: '2026-01-01', to: '2026-06-01'), throwsArgumentError);
      expect(DemoBackend.instance.log, isEmpty);
    });

    test('appointments: at most 3 reminders; a reminder has no duration', () async {
      final day = Fmt.todayIst().add(const Duration(days: 2));
      final e = await DiaryService.instance.add(kind: 'appointment', title: 'Client meeting', startsAt: Fmt.istIso(DateTime(day.year, day.month, day.day, 11)), durationMin: 30, remindBeforeMin: [60, 1440]);
      expect(e.remindBeforeMin, [60, 1440]);
      final items = await DiaryService.instance.range(from: Fmt.ymd(day), to: Fmt.ymd(day));
      expect(items.where((i) => i.id == e.id).single.date, Fmt.ymd(day));

      final tooMany = await fails(DiaryService.instance.add(kind: 'reminder', title: 'x', startsAt: Fmt.istIso(day), remindBeforeMin: [0, 10, 60, 1440]));
      expect(tooMany.code, 'VALIDATION_FAILED');
      final withDuration = await fails(DiaryService.instance.add(kind: 'reminder', title: 'x', startsAt: Fmt.istIso(day), durationMin: 30));
      expect(withDuration.code, 'VALIDATION_FAILED');

      await DiaryService.instance.delete(e.id);
      final today = await DiaryService.instance.today();
      expect(today.date, Fmt.ymd(Fmt.todayIst()));
    });
  });

  group('M8 limitation', () {
    test('custom period: calculate, save needs reviewedAck, links its diary entry', () async {
      final input = LimitationInput(days: 30, label: 'Appeal (custom)', orderDate: Fmt.ymd(Fmt.todayIst().subtract(const Duration(days: 5))), courtId: 'ct-pune');
      final r = await LimitationService.instance.calculate(input);
      expect(r.disclaimer, isNotEmpty);
      expect(r.breakdown, isNotEmpty);
      expect(r.warnings, isNotEmpty, reason: 'a custom period always warns');

      final noAck = await fails(LimitationService.instance.save(input, reviewedAck: false));
      expect(noAck.code, 'VALIDATION_FAILED');

      final saved = await LimitationService.instance.save(input, reviewedAck: true, title: 'Appeal', caseId: 'c1');
      expect(saved.diaryEventId, isNotNull);
      final entry = await DiaryService.instance.entry(saved.diaryEventId!);
      expect(entry.limitationCalcId, saved.id);

      final renamed = await LimitationService.instance.update(saved.id, {'title': 'Appeal to DJ'});
      expect(renamed.title, 'Appeal to DJ');
      await LimitationService.instance.delete(saved.id);
      expect((await fails(LimitationService.instance.get(saved.id))).code, 'NOT_FOUND');
    });

    test('without a court, holidays are not checked and it says so', () async {
      final r = await LimitationService.instance.calculate(LimitationInput(days: 10, orderDate: Fmt.ymd(Fmt.todayIst())));
      expect(r.warnings.join(' ').toLowerCase(), contains('court'));
    });
  });
}
