import 'dart:convert';
import 'dart:typed_data';

import 'package:advocate_sos/data/api/advocate_service.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(int status, Object body) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Future<TokenStore> signedIn() async {
  final t = TokenStore();
  await t.save(access: 'acc', refresh: 'rt', expiresIn: 900);
  return t;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('enrolment number', () {
    test('cleans up like the server', () {
      expect(normaliseEnrolmentNo('mah 1234 2015'), 'MAH/1234/2015');
      expect(normaliseEnrolmentNo('Mah-1234-2015'), 'MAH/1234/2015');
      expect(normaliseEnrolmentNo(' MAH//1234//2015 '), 'MAH/1234/2015');
    });
    test('accepts and rejects the guide examples', () {
      for (final ok in ['MAH/1234/2015', 'mah 1234 2015', 'Mah-1234-2015', 'D/567A/09']) {
        expect(enrolmentNoValid(ok), isTrue, reason: ok);
      }
      for (final bad in ['1234/2015', 'MAH/1234', 'MAH/1234/15X', 'TOOLONGCODE/1/2015']) {
        expect(enrolmentNoValid(bad), isFalse, reason: bad);
      }
    });
  });

  test('parses a rejected verification with fieldsToFix and lastDecision', () {
    final v = Verification.fromJson({
      'status': 'rejected',
      'submissionStatus': 'draft',
      'completedSteps': 4,
      'totalSteps': 4,
      'steps': {
        'photo': {'complete': true, 'fileId': 'p1'},
        'details': {'complete': true, 'enrolmentNo': 'MAH/1234/2015', 'enrolmentYear': 2015, 'practiceAreas': ['criminal']},
        'certificate': {'complete': true, 'fileId': 'c1'},
        'idCard': {'complete': true, 'frontFileId': 'f1', 'backFileId': 'b1'},
      },
      'rejectReason': 'Blurred ID card.',
      'fieldsToFix': ['idCard'],
      'lastDecision': {'status': 'rejected', 'reviewedAt': '2026-12-14T05:06:18.789Z'},
      'timeline': [
        {'key': 'account_created', 'label': 'Account created', 'at': '2026-12-14T03:54:39.939Z'},
        {'key': 'documents_submitted', 'label': 'Documents submitted', 'at': null},
      ],
    });
    expect(v.editable, isTrue);
    expect(v.allDone, isTrue);
    expect(v.done, VStep.values.toSet());
    expect(v.fieldsToFix, {VStep.idCard});
    expect(v.idBackFileId, 'b1');
    expect(v.details.enrolmentYear, 2015);
    expect(v.lastDecision, 'rejected');
    expect(v.timeline[1].at, isNull);
  });

  test('user object reads avatar, languages and city; cache key drops the token', () {
    final u = AppUser.fromJson({
      'id': 'u1', 'role': 'advocate', 'fullName': 'Asha', 'advocateStatus': 'verified',
      'avatarUrl': 'https://api.advsos360.com/v1/files/abc/content?token=123.x', 'languages': ['English', 'Marathi'], 'city': 'Pune',
    });
    expect(u.isVerifiedAdvocate, isTrue);
    expect(u.languages, ['English', 'Marathi']);
    expect(u.avatarCacheKey, 'https://api.advsos360.com/v1/files/abc/content');
  });

  test('upload: link with Idempotency-Key, PUT without Authorization, then complete', () async {
    final bytes = Uint8List.fromList(List.generate(3000, (i) => i % 256));
    final seen = <String>[];
    var puts = 0;
    final api = ApiClient(
      tokens: await signedIn(),
      baseUrl: 'https://x',
      client: MockClient((r) async {
        seen.add('${r.method} ${r.url.path}');
        if (r.url.path == '/v1/files/uploads') {
          final b = jsonDecode(r.body);
          expect(r.headers['Idempotency-Key'], isNotEmpty);
          expect(r.headers['Authorization'], 'Bearer acc');
          expect(b['sha256'], sha256.convert(bytes).toString());
          expect(b['sizeBytes'], 3000);
          return json(201, {'fileId': 'f1', 'uploadUrl': 'https://x/v1/files/f1/content?token=t', 'method': 'PUT', 'headers': {'Content-Type': 'image/jpeg', 'Content-Length': '3000'}});
        }
        if (r.method == 'PUT') {
          expect(r.headers.containsKey('Authorization'), isFalse);
          expect(r.headers['Content-Type'], 'image/jpeg');
          expect(r.bodyBytes.length, 3000);
          // First try drops the connection: the same PUT is sent again.
          if (puts++ == 0) throw http.ClientException('reset');
          return http.Response('', 200);
        }
        if (r.url.path == '/v1/files/f1/complete') {
          return json(200, {'id': 'f1', 'purpose': 'avatar', 'mime': 'image/jpeg', 'sizeBytes': 3000, 'uploadStatus': 'uploaded'});
        }
        return json(404, {'error': {'code': 'NOT_FOUND', 'message': 'x'}});
      }),
    );
    FileService.instance.apiOverride = api;
    final progress = <double>[];
    final f = await FileService.instance.upload(LocalFile(bytes: bytes, name: 'a.jpg', mime: 'image/jpeg'), 'avatar', onProgress: progress.add);
    expect(f.id, 'f1');
    expect(puts, 2);
    expect(progress.last, 1.0);
    expect(seen, ['POST /v1/files/uploads', 'PUT /v1/files/f1/content', 'PUT /v1/files/f1/content', 'POST /v1/files/f1/complete']);
  });

  test('upload: wrong type or size is refused before any request', () async {
    final big = LocalFile(bytes: Uint8List(6 * 1024 * 1024), name: 'a.jpg', mime: 'image/jpeg');
    expect(FileService.check(big, 'avatar'), contains('5 MB'));
    final pdf = LocalFile(bytes: Uint8List(10), name: 'a.pdf', mime: 'application/pdf');
    expect(FileService.check(pdf, 'avatar'), contains('type'));
    expect(FileService.check(pdf, 'verification'), isNull);
  });

  test('UNAUTHENTICATED or ACCOUNT_SUSPENDED on a protected call ends the session without refreshing', () async {
    for (final (status, code) in [(401, 'UNAUTHENTICATED'), (403, 'ACCOUNT_SUSPENDED')]) {
      String? ended;
      var refreshes = 0;
      final tokens = await signedIn();
      final api = ApiClient(
        tokens: tokens,
        baseUrl: 'https://x',
        client: MockClient((r) async {
          if (r.url.path == '/v1/auth/refresh') refreshes++;
          return json(status, {'error': {'code': code, 'message': 'Your session has ended.'}});
        }),
      )..onSessionEnded = (m) => ended = m;
      await expectLater(api.get('/v1/me'), throwsA(isA<ApiException>()));
      expect(ended, 'Your session has ended.');
      expect(refreshes, 0);
      expect(tokens.refreshToken, isNull);
    }
  });

  test('PATCH and query strings', () async {
    late http.Request last;
    final api = ApiClient(tokens: await signedIn(), baseUrl: 'https://x', client: MockClient((r) async {
      last = r;
      return json(200, {'items': [], 'nextCursor': null});
    }));
    await api.get('/v1/courts', query: {'q': 'pune', 'cursor': null, 'limit': '20'});
    expect(last.url.query, 'q=pune&limit=20');
    await api.patch('/v1/me', body: {'city': null});
    expect(last.method, 'PATCH');
    expect(jsonDecode(last.body), {'city': null});
  });
}
