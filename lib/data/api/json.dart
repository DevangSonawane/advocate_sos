/// Small JSON readers shared by the Module 15–20 services. Every reader
/// accepts missing / null values, so an additive API change never throws.
Map<String, dynamic>? jMap(Object? v) => v is Map ? v.cast<String, dynamic>() : null;

List<Map<String, dynamic>> jItems(Map<String, dynamic>? j, [String key = 'items']) => [
      for (final x in (j?[key] as List? ?? const []))
        if (x is Map) x.cast<String, dynamic>(),
    ];

DateTime? jTime(Object? v) => v == null ? null : DateTime.tryParse('$v');
String? jStr(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
int? jInt(Object? v) => v is num ? v.toInt() : null;
double? jNum(Object? v) => v is num ? v.toDouble() : null;
List<String> jStrings(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

/// A link from the server: anything but a web address is dropped.
String? jWeb(Object? v) {
  final s = jStr(v), u = s == null ? null : Uri.tryParse(s);
  return u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty ? s : null;
}

/// Trimmed text, or null when empty (so it is left out of a body).
String? trimmed(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

/// A search text of at least [min] characters, else null (no filter).
String? searchText(String? s, {int min = 2}) => (s?.trim().length ?? 0) >= min ? s!.trim() : null;
