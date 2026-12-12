import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_error.dart';
import 'token_store.dart';

/// JSON over HTTPS with bearer auth. Protected calls refresh the access token
/// first when it has lapsed, and retry once on `TOKEN_EXPIRED`. Only one
/// refresh ever runs at a time: the server treats a second refresh with the
/// same token as theft and ends the session (API guide §4.5).
class ApiClient {
  ApiClient({required this.tokens, http.Client? client, String? baseUrl})
      : _http = client ?? http.Client(),
        _base = baseUrl ?? ApiConfig.baseUrl;

  final TokenStore tokens;
  final http.Client _http;
  final String _base;

  /// Called when the session can't be renewed (refresh got 401).
  void Function()? onSessionEnded;

  Completer<void>? _refreshing;

  Future<Map<String, dynamic>?> get(String path, {bool auth = true}) => _send('GET', path, auth: auth);
  Future<Map<String, dynamic>?> post(String path, {Object? body, bool auth = false}) => _send('POST', path, body: body, auth: auth);
  Future<Map<String, dynamic>?> put(String path, {Object? body, bool auth = true}) => _send('PUT', path, body: body, auth: auth);
  Future<Map<String, dynamic>?> delete(String path, {Object? body, bool auth = true}) => _send('DELETE', path, body: body, auth: auth);

  Future<Map<String, dynamic>?> _send(String method, String path, {Object? body, bool auth = false, bool retried = false}) async {
    if (auth && !tokens.accessValid) await refresh();
    try {
      return await _raw(method, path, body: body, auth: auth);
    } on ApiException catch (e) {
      if (auth && !retried && e.code == 'TOKEN_EXPIRED') {
        tokens.accessToken = null;
        await refresh();
        return _send(method, path, body: body, auth: auth, retried: true);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> _raw(String method, String path, {Object? body, bool auth = false}) async {
    final req = http.Request(method, Uri.parse('$_base$path'))
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    if (auth && tokens.accessToken != null) req.headers['Authorization'] = 'Bearer ${tokens.accessToken}';

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(ApiConfig.timeout));
    } on TimeoutException {
      throw ApiException.timeout();
    } on SocketException {
      throw ApiException.network();
    } on http.ClientException {
      throw ApiException.network();
    } on HandshakeException {
      throw ApiException.network();
    }

    Object? decoded;
    if (res.body.isNotEmpty) {
      try {
        decoded = jsonDecode(res.body);
      } catch (_) {
        decoded = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    }
    throw ApiException.fromBody(res.statusCode, decoded, retryAfter: int.tryParse(res.headers['retry-after'] ?? ''));
  }

  /// Swaps the refresh token for a new pair. Concurrent callers wait on the
  /// same request. Throws `UNAUTHENTICATED` when there is no session left.
  Future<void> refresh() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight.future;
    // Never signed in: nothing to end, so don't report a lost session.
    final rt = tokens.refreshToken;
    if (rt == null) return Future.error(ApiException('UNAUTHENTICATED', 'Please log in first.', status: 401));
    final c = _refreshing = Completer<void>();
    () async {
      try {
        final j = await _raw('POST', '/v1/auth/refresh', body: {'refreshToken': rt});
        await tokens.save(access: j!['accessToken'] as String, refresh: j['refreshToken'] as String, expiresIn: (j['expiresIn'] as num).toInt());
        c.complete();
      } on ApiException catch (e) {
        if (e.status == 401) {
          await tokens.clear();
          onSessionEnded?.call();
        }
        c.completeError(e);
      } catch (e) {
        c.completeError(ApiException('BAD_RESPONSE', 'Something went wrong. Try again.'));
      } finally {
        _refreshing = null;
      }
    }();
    return c.future;
  }
}
