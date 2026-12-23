/// An error from the API, in its `{ "error": { code, message, details } }`
/// shape, or a local one (`NETWORK`, `TIMEOUT`, `BAD_RESPONSE`).
class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status, this.fields = const {}, this.details, this.requestId, this.retryAfter});

  /// Branch on this, never on [message].
  final String code;

  /// Written for users; safe to show as-is.
  final String message;
  final int? status;

  /// For `VALIDATION_FAILED`: field path → message (e.g. `phone` → "Enter a 10-digit…").
  final Map<String, String> fields;
  final Map<String, dynamic>? details;
  final String? requestId;

  /// For `RATE_LIMITED`: seconds from the `Retry-After` header.
  final int? retryAfter;

  bool get isNetwork => code == 'NETWORK' || code == 'TIMEOUT';

  factory ApiException.fromBody(int status, Object? body, {int? retryAfter}) {
    if (body is Map && body['error'] is Map) {
      final e = (body['error'] as Map).cast<String, dynamic>();
      final details = e['details'] is Map ? (e['details'] as Map).cast<String, dynamic>() : null;
      final fields = <String, String>{};
      final list = details?['fields'];
      if (list is List) {
        for (final f in list) {
          if (f is Map && f['path'] != null && f['message'] != null) fields.putIfAbsent('${f['path']}', () => '${f['message']}');
        }
      }
      return ApiException(
        '${e['code'] ?? 'UNKNOWN'}',
        '${e['message'] ?? 'Something went wrong. Try again.'}',
        status: status,
        fields: fields,
        details: details,
        requestId: e['requestId'] as String?,
        retryAfter: retryAfter,
      );
    }
    return ApiException('BAD_RESPONSE', 'Something went wrong on our side. Try again.', status: status, retryAfter: retryAfter);
  }

  static ApiException network() => ApiException('NETWORK', 'No connection. Check your internet and try again.');

  /// The person stopped it; nothing to tell them.
  static ApiException cancelled() => ApiException('CANCELLED', 'Cancelled.');
  static ApiException timeout() => ApiException('TIMEOUT', 'The server took too long to answer. Try again.');

  @override
  String toString() => 'ApiException($code, $status, $message${requestId == null ? '' : ', requestId: $requestId'})';
}
