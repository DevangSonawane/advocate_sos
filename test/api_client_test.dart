import 'dart:convert';
import 'dart:io';

import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(int status, Object body, {Map<String, String> headers = const {}}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json', ...headers});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('parses the error shape, field errors and Retry-After', () async {
    final api = ApiClient(
      tokens: TokenStore(),
      baseUrl: 'https://x',
      client: MockClient((r) async => r.url.path.endsWith('signup')
          ? json(400, {
              'error': {
                'code': 'VALIDATION_FAILED',
                'message': 'Some fields are missing or invalid.',
                'details': {
                  'fields': [
                    {'path': 'phone', 'message': 'Enter a 10-digit mobile number.'}
                  ]
                },
                'requestId': 'req-1'
              }
            })
          : json(429, {'error': {'code': 'RATE_LIMITED', 'message': 'Too many attempts.'}}, headers: {'retry-after': '42'})),
    );
    final e = await api.post('/v1/auth/signup', body: {}).then<ApiException?>((_) => null, onError: (e) => e as ApiException);
    expect(e!.code, 'VALIDATION_FAILED');
    expect(e.fields['phone'], 'Enter a 10-digit mobile number.');
    expect(e.requestId, 'req-1');
    final r = await api.post('/v1/auth/login', body: {}).then<ApiException?>((_) => null, onError: (e) => e as ApiException);
    expect(r!.code, 'RATE_LIMITED');
    expect(r.retryAfter, 42);
  });

  test('refreshes first when the access token has lapsed, and only once for parallel calls', () async {
    var refreshes = 0;
    final seenAuth = <String?>[];
    final tokens = TokenStore();
    await tokens.save(access: 'old', refresh: 'rt-1', expiresIn: 900);
    tokens.accessExpiresAt = DateTime.now().subtract(const Duration(seconds: 1));

    final api = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async {
        if (r.url.path == '/v1/auth/refresh') {
          refreshes++;
          expect(jsonDecode(r.body)['refreshToken'], 'rt-1');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return json(200, {'accessToken': 'new', 'refreshToken': 'rt-2', 'expiresIn': 900});
        }
        seenAuth.add(r.headers['Authorization']);
        return json(200, {'items': [], 'nextCursor': null});
      }),
    );

    await Future.wait([api.get('/v1/auth/sessions'), api.get('/v1/auth/sessions'), api.get('/v1/auth/sessions')]);
    expect(refreshes, 1);
    expect(seenAuth, everyElement('Bearer new'));
    expect(tokens.refreshToken, 'rt-2');
  });

  test('retries once after TOKEN_EXPIRED', () async {
    var calls = 0;
    final tokens = TokenStore();
    await tokens.save(access: 'a1', refresh: 'rt-1', expiresIn: 900);
    final api = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async {
        if (r.url.path == '/v1/auth/refresh') return json(200, {'accessToken': 'a2', 'refreshToken': 'rt-2', 'expiresIn': 900});
        calls++;
        return r.headers['Authorization'] == 'Bearer a2'
            ? json(200, {'ok': true})
            : json(401, {'error': {'code': 'TOKEN_EXPIRED', 'message': 'Expired'}});
      }),
    );
    expect(await api.get('/v1/auth/sessions'), {'ok': true});
    expect(calls, 2);
  });

  test('a rejected refresh clears the session and reports it', () async {
    var ended = false;
    final tokens = TokenStore();
    await tokens.save(access: 'a1', refresh: 'rt-1', expiresIn: 900);
    tokens.accessExpiresAt = DateTime.now().subtract(const Duration(seconds: 1));
    final api = ApiClient(
      tokens: tokens,
      baseUrl: 'https://x',
      client: MockClient((r) async => json(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'Please log in again.'}})),
    )..onSessionEnded = (_) => ended = true;
    await expectLater(api.get('/v1/auth/sessions'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'UNAUTHENTICATED')));
    expect(ended, isTrue);
    expect(tokens.refreshToken, isNull);
  });

  test('with no session at all, a protected call fails without reporting a lost session', () async {
    var ended = false;
    final api = ApiClient(tokens: TokenStore(), baseUrl: 'https://x', client: MockClient((_) async => json(200, {})))..onSessionEnded = (_) => ended = true;
    await expectLater(api.get('/v1/auth/sessions'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'UNAUTHENTICATED')));
    expect(ended, isFalse);
  });

  test('network failures become NETWORK errors', () async {
    final api = ApiClient(tokens: TokenStore(), baseUrl: 'https://x', client: MockClient((_) async => throw const SocketException('down')));
    await expectLater(api.post('/v1/auth/login', body: {}), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });

  test('device id is created once and reused', () async {
    final a = await TokenStore().deviceId();
    final b = await TokenStore().deviceId();
    expect(a, b);
    expect(a.length, greaterThanOrEqualTo(8));
  });

  // Talks to the real server with requests that create nothing.
  group('live API', () {
    final live = Platform.environment['LIVE_API'] == '1';
    test('wrong login → INVALID_CREDENTIALS; unknown reset → ACCOUNT_NOT_FOUND', () async {
      HttpOverrides.global = null; // the test binding blocks real sockets
      final api = ApiClient(tokens: TokenStore(), client: _RealClient());
      final login = await api
          .post('/v1/auth/login', body: {'identifier': 'nobody.probe@example.invalid', 'password': 'not-a-real-pass', 'device': {'deviceId': 'test-probe-device-01', 'platform': 'ios'}})
          .then<ApiException?>((_) => null, onError: (e) => e as ApiException);
      expect(login?.code, 'INVALID_CREDENTIALS');
      final forgot = await api.post('/v1/auth/password/forgot', body: {'identifier': 'nobody.probe@example.invalid'}).then<ApiException?>((_) => null, onError: (e) => e as ApiException);
      expect(forgot?.code, 'ACCOUNT_NOT_FOUND');
    }, skip: live ? false : 'set LIVE_API=1 to run against api.advsos360.com');
  });
}

/// flutter_test blocks real HTTP by default; this goes around it.
class _RealClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final io = HttpClient();
    final req = await io.openUrl(request.method, request.url);
    request.headers.forEach(req.headers.set);
    if (request is http.Request) req.add(utf8.encode(request.body));
    final res = await req.close();
    final headers = <String, String>{};
    res.headers.forEach((k, v) => headers[k] = v.join(','));
    return http.StreamedResponse(res, res.statusCode, headers: headers);
  }
}
