import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'api_error.dart';

/// `Idempotency-Key`s that survive a failed tap. When the connection drops
/// (or the server fails) nobody knows whether the request went through, so
/// tapping again with the same content sends the **same** key and can't make
/// a duplicate. A definite answer (success or 4xx) ends the key.
class SubmitKeys {
  final _open = <String, (String, String)>{};

  /// Runs [send] with the key for [slot] (e.g. `accept:<id>`) and [body].
  /// [endsOn]: 5xx codes that are a definite answer too.
  Future<T> run<T>(String slot, Object? body, Future<T> Function(String key) send, {Set<String> endsOn = const {}}) async {
    final sig = jsonEncode(body);
    final have = _open[slot];
    final key = have != null && have.$1 == sig ? have.$2 : const Uuid().v4();
    _open[slot] = (sig, key);
    try {
      final r = await send(key);
      _open.remove(slot);
      return r;
    } on ApiException catch (e) {
      final s = e.status ?? 0;
      if ((s >= 400 && s < 500 && e.code != 'IDEMPOTENCY_IN_PROGRESS') || endsOn.contains(e.code)) _open.remove(slot);
      rethrow;
    }
  }
}
