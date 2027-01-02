import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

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

  /// Called when the session is over: refresh got 401, a protected call got
  /// `UNAUTHENTICATED` (signed out elsewhere, advocate suspended) or the
  /// account is suspended. [message] is the server's text, if any.
  void Function(String? message)? onSessionEnded;

  /// `ACCOUNT_SUSPENDED`, instead of [onSessionEnded] when set.
  void Function(ApiException e)? onSuspended;

  Future<void> _end(ApiException e) async {
    await tokens.clear();
    e.code == 'ACCOUNT_SUSPENDED' && onSuspended != null ? onSuspended!(e) : onSessionEnded?.call(e.message);
  }

  Completer<void>? _refreshing;

  /// Cached GET answers (courts, holidays): body, `ETag` and fresh-until.
  final _cache = <String, ({Map<String, dynamic>? body, String? etag, DateTime freshUntil})>{};

  /// Forget cached GET answers (sign-out, account switch).
  void clearCache() => _cache.clear();

  /// GET that honours `Cache-Control: max-age` and `ETag` (API guide M5 §1.4):
  /// within max-age the stored copy is used; after it, `If-None-Match` is
  /// sent and a 304 reuses the stored copy.
  Future<Map<String, dynamic>?> getCached(String path, {Map<String, String?>? query}) async {
    final key = _withQuery(path, query);
    final hit = _cache[key];
    if (hit != null && DateTime.now().isBefore(hit.freshUntil)) return hit.body;
    final res = await _sendRes('GET', key, auth: true, headers: {if (hit?.etag != null) 'If-None-Match': hit!.etag!});
    final maxAge = RegExp(r'max-age=(\d+)').firstMatch(res.headers['cache-control'] ?? '')?.group(1);
    final fresh = DateTime.now().add(Duration(seconds: int.tryParse(maxAge ?? '') ?? 0));
    if (res.status == 304 && hit != null) {
      _cache[key] = (body: hit.body, etag: res.headers['etag'] ?? hit.etag, freshUntil: fresh);
      return hit.body;
    }
    final etag = res.headers['etag'];
    if (etag != null || maxAge != null) _cache[key] = (body: res.body, etag: etag, freshUntil: fresh);
    return res.body;
  }

  /// POST that creates something, with an `Idempotency-Key`. On a dropped
  /// connection (or `IDEMPOTENCY_IN_PROGRESS`) it is sent again with the
  /// **same** key, so the server answers once and never makes a duplicate.
  Future<Map<String, dynamic>?> create(String path, {Object? body, String? key}) async {
    final k = key ?? const Uuid().v4();
    for (var i = 0;; i++) {
      try {
        return await post(path, body: body, auth: true, headers: {'Idempotency-Key': k});
      } on ApiException catch (e) {
        final again = e.isNetwork || e.code == 'IDEMPOTENCY_IN_PROGRESS';
        if (!again || i >= 2) rethrow;
        await Future<void>.delayed(Duration(milliseconds: e.code == 'IDEMPOTENCY_IN_PROGRESS' ? 1000 : 600 * (i + 1)));
      }
    }
  }

  /// `POST /v1/sos` must never fail because the access token lapsed (SOS
  /// guide §0): it goes out at once, with no refresh first, carrying the
  /// access token if we have one **and** `X-Refresh-Token`, which the server
  /// checks instead (without rotating it). A dropped connection is retried
  /// with the same `Idempotency-Key`, so one press is one SOS.
  Future<Map<String, dynamic>?> raiseSos(String path, {required Object body, required String key}) async {
    for (var i = 0;; i++) {
      final headers = {'Idempotency-Key': key, if (tokens.refreshToken != null) 'X-Refresh-Token': tokens.refreshToken!};
      try {
        return (await _rawRes('POST', path, body: body, auth: true, headers: headers)).body;
      } on ApiException catch (e) {
        final again = e.isNetwork || e.code == 'IDEMPOTENCY_IN_PROGRESS';
        if (!again || i >= 4) rethrow;
        await Future<void>.delayed(Duration(milliseconds: e.code == 'IDEMPOTENCY_IN_PROGRESS' ? 800 : 500 * (i + 1)));
      }
    }
  }

  Future<Map<String, dynamic>?> get(String path, {Map<String, String?>? query, bool auth = true}) => _send('GET', _withQuery(path, query), auth: auth);
  Future<Map<String, dynamic>?> post(String path, {Object? body, bool auth = false, Map<String, String>? headers}) => _send('POST', path, body: body, auth: auth, headers: headers);
  Future<Map<String, dynamic>?> put(String path, {Object? body, bool auth = true}) => _send('PUT', path, body: body, auth: auth);
  Future<Map<String, dynamic>?> patch(String path, {Object? body, bool auth = true}) => _send('PATCH', path, body: body, auth: auth);
  Future<Map<String, dynamic>?> delete(String path, {Object? body, bool auth = true}) => _send('DELETE', path, body: body, auth: auth);

  static String _withQuery(String path, Map<String, String?>? query) {
    final q = {for (final e in (query ?? const <String, String?>{}).entries) if (e.value != null && e.value!.isNotEmpty) e.key: e.value!};
    return q.isEmpty ? path : '$path?${Uri(queryParameters: q).query}';
  }

  Future<Map<String, dynamic>?> _send(String method, String path, {Object? body, bool auth = false, Map<String, String>? headers}) async =>
      (await _sendRes(method, path, body: body, auth: auth, headers: headers)).body;

  Future<_Res> _sendRes(String method, String path, {Object? body, bool auth = false, Map<String, String>? headers, bool retried = false}) async {
    if (auth && !tokens.accessValid) await refresh();
    try {
      return await _rawRes(method, path, body: body, auth: auth, headers: headers);
    } on ApiException catch (e) {
      if (auth && !retried && e.code == 'TOKEN_EXPIRED') {
        tokens.accessToken = null;
        await refresh();
        return _sendRes(method, path, body: body, auth: auth, headers: headers, retried: true);
      }
      // The session is over (logged out elsewhere, advocate suspended) or the
      // account is suspended: don't refresh, sign out (API guide §3).
      if (auth && ((e.status == 401 && e.code == 'UNAUTHENTICATED') || e.code == 'ACCOUNT_SUSPENDED')) {
        await _end(e);
      }
      rethrow;
    }
  }

  /// A stored file's bytes from its short-lived link: a plain GET.
  Future<Uint8List> getBytes(String url) async {
    final http.Response r;
    try {
      r = await _http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiException.network();
    }
    if (r.statusCode != 200) throw ApiException('LINK_INVALID', 'This file couldn\'t be downloaded. Try again.', status: r.statusCode);
    return r.bodyBytes;
  }

  /// Downloads a short-lived link into [to]. [size] is used for the progress
  /// when the server doesn't say. Nothing is left behind when it fails or is
  /// [cancelled] (`CANCELLED`).
  Future<void> download(String url, File to, {int? size, void Function(double)? onProgress, bool Function()? cancelled}) async {
    IOSink? out;
    try {
      final res = await _http.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) {
        unawaited(res.stream.listen((_) {}).cancel());
        throw ApiException('LINK_INVALID', 'This file couldn\'t be downloaded. Try again.', status: res.statusCode);
      }
      final total = res.contentLength ?? size;
      var got = 0;
      out = to.openWrite();
      await for (final c in res.stream.timeout(const Duration(seconds: 60))) {
        if (cancelled?.call() ?? false) throw ApiException.cancelled();
        out.add(c);
        got += c.length;
        if (total != null && total > 0) onProgress?.call((got / total).clamp(0, 1));
      }
      await out.close();
      if (res.contentLength != null && got != res.contentLength) throw ApiException.network();
    } catch (e) {
      await out?.close().catchError((_) {});
      await to.delete().then<void>((_) {}, onError: (_) {});
      throw switch (e) {
        ApiException() => e,
        TimeoutException() => ApiException.timeout(),
        FileSystemException() => ApiException('NO_SPACE', 'There isn\'t enough space on this phone for the video.'),
        _ => ApiException.network(),
      };
    }
  }

  /// Step 2 of an upload: PUT the raw bytes to the signed [url] with exactly
  /// [headers] and **no** Authorization header. [onProgress] gets 0…1. Once
  /// [cancelled] says so the sending stops with a `CANCELLED` error.
  /// With a [path] the file of [length] bytes there is sent instead.
  Future<void> putBytes(String url, Map<String, String> headers, List<int> bytes, {String? path, int? length, void Function(double)? onProgress, bool Function()? cancelled}) async {
    bool stop() => cancelled?.call() ?? false;
    if (stop()) throw ApiException.cancelled();
    final req = http.StreamedRequest('PUT', Uri.parse(url))..headers.addAll(headers);
    final total = path == null ? bytes.length : length!;
    req.contentLength = total;
    final sending = _http.send(req);
    // A stream, so it waits while the socket is busy: progress tracks what was
    // really sent.
    Stream<List<int>> chunks() async* {
      if (path != null) {
        var sent = 0;
        await for (final c in File(path).openRead()) {
          if (stop()) throw ApiException.cancelled();
          yield c;
          onProgress?.call((sent += c.length) / total);
        }
        return;
      }
      const chunk = 64 * 1024;
      for (var i = 0; i < bytes.length; i += chunk) {
        if (stop()) throw ApiException.cancelled();
        final end = i + chunk < bytes.length ? i + chunk : bytes.length;
        yield bytes.sublist(i, end);
        onProgress?.call(end / bytes.length);
      }
    }

    unawaited(req.sink.addStream(chunks()).then((_) => req.sink.close()).catchError((_) {}));
    final http.Response res;
    try {
      // 3 minutes, and more for a big file on a slow connection (50 KB/s).
      try {
        res = await http.Response.fromStream(await sending.timeout(Duration(minutes: 3, seconds: total ~/ 50000)));
      } catch (_) {
        if (stop()) throw ApiException.cancelled();
        rethrow;
      }
    } on TimeoutException {
      throw ApiException.timeout();
    } on SocketException {
      throw ApiException.network();
    } on http.ClientException {
      throw ApiException.network();
    } on HandshakeException {
      throw ApiException.network();
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    Object? decoded;
    try {
      decoded = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {}
    throw ApiException.fromBody(res.statusCode, decoded, retryAfter: int.tryParse(res.headers['retry-after'] ?? ''));
  }

  Future<Map<String, dynamic>?> _raw(String method, String path, {Object? body, bool auth = false, Map<String, String>? headers}) async =>
      (await _rawRes(method, path, body: body, auth: auth, headers: headers)).body;

  Future<_Res> _rawRes(String method, String path, {Object? body, bool auth = false, Map<String, String>? headers}) async {
    final req = http.Request(method, Uri.parse('$_base$path'))
      ..headers['Accept'] = 'application/json';
    if (headers != null) req.headers.addAll(headers);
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
    if ((res.statusCode >= 200 && res.statusCode < 300) || res.statusCode == 304) {
      return (status: res.statusCode, body: decoded is Map ? decoded.cast<String, dynamic>() : null, headers: res.headers);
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
        if (e.status == 401 || e.code == 'ACCOUNT_SUSPENDED') await _end(e);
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

typedef _Res = ({int status, Map<String, dynamic>? body, Map<String, String> headers});
