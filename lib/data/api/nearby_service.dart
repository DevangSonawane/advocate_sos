import 'api_client.dart';
import 'court_service.dart';
import 'demo_backend.dart';
import 'feed_service.dart';
import 'network_service.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, [String key = 'items']) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v');
double? _num(Object? v) => v is num ? v.toDouble() : null;

/// The only radius values `GET /v1/advocates/nearby` accepts (km).
const nearbyRadii = [2, 5, 10, 25];

/// "2 km", "3.5 km", "within 0.5 km" — the server already rounded it up to
/// 0.5 km steps; never compute a distance in the app.
String kmLabel(double km) {
  if (km <= 0.5) return 'within 0.5 km';
  final s = km == km.roundToDouble() ? km.round().toString() : km.toStringAsFixed(1);
  return '$s km';
}

/// A row of Nearby and search (and the base of the public profile). Never
/// carries a position: only the chamber [area] text and a rounded distance.
class AdvocateCard {
  const AdvocateCard({
    required this.id,
    required this.name,
    this.photoUrl,
    this.verified = true,
    this.yearsAtBar,
    this.practiceAreas = const [],
    this.primaryCourt,
    this.area,
    this.available = false,
    this.distanceKm,
  });
  final String id;
  final String name;
  final String? photoUrl;
  final bool verified;
  final int? yearsAtBar;

  /// Codes (`civil`, …); labels from `practiceAreas` in advocate_service.
  final List<String> practiceAreas;
  final Court? primaryCourt;

  /// Chamber area, or the court's city when no chamber is set.
  final String? area;
  final bool available;

  /// null for area-only results: hide the distance chip.
  final double? distanceKm;

  factory AdvocateCard.fromJson(Map<String, dynamic> j) {
    final c = _map(j['primaryCourt']);
    return AdvocateCard(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      photoUrl: j['photoUrl'] as String?,
      verified: j['verified'] != false,
      yearsAtBar: (j['yearsAtBar'] as num?)?.toInt(),
      practiceAreas: [for (final a in (j['practiceAreas'] as List? ?? const [])) '$a'],
      primaryCourt: c == null ? null : Court.fromJson(c),
      area: j['area'] as String?,
      available: j['available'] == true,
      distanceKm: _num(j['distanceKm']),
    );
  }
}

/// `GET /v1/advocates/{id}`: the card plus bio, languages, bar association.
/// Never phone, email or coordinates.
class AdvocatePublic extends AdvocateCard {
  const AdvocatePublic({
    required super.id,
    required super.name,
    super.photoUrl,
    super.verified,
    super.yearsAtBar,
    super.practiceAreas,
    super.primaryCourt,
    super.area,
    super.available,
    super.distanceKm,
    this.bio,
    this.languages = const [],
    this.barAssociation,
    this.sosResponded = 0,
    this.openToWork,
    this.hasResume,
  });
  final String? bio;
  final List<String> languages;
  final String? barAssociation;
  final int sosResponded;

  /// Sent only when the viewer is a verified advocate; null otherwise.
  final bool? openToWork;
  final bool? hasResume;

  factory AdvocatePublic.fromJson(Map<String, dynamic> j) {
    final c = AdvocateCard.fromJson(j);
    return AdvocatePublic(
      id: c.id,
      name: c.name,
      photoUrl: c.photoUrl,
      verified: c.verified,
      yearsAtBar: c.yearsAtBar,
      practiceAreas: c.practiceAreas,
      primaryCourt: c.primaryCourt,
      area: c.area,
      available: c.available,
      distanceKm: c.distanceKm,
      bio: j['bio'] as String?,
      languages: [for (final l in (j['languages'] as List? ?? const [])) '$l'],
      barAssociation: j['barAssociation'] as String?,
      sosResponded: ((_map(j['stats'])?['sosResponded']) as num?)?.toInt() ?? 0,
      openToWork: j['openToWork'] as bool?,
      hasResume: j['hasResume'] as bool?,
    );
  }
}

/// The one "Available" switch (Nearby **and** SOS alerts) and the live
/// location state. `sosRadiusKm` is stored but unused: never shown.
class Availability {
  const Availability({this.available = false, this.sosRadiusKm = 10, this.locationSharing = true, this.liveLocationFreshUntil});
  final bool available;
  final int sosRadiusKm;
  final bool locationSharing;

  /// null when no live point was sent in the last 30 min (or sharing is off).
  final DateTime? liveLocationFreshUntil;

  bool get fresh => liveLocationFreshUntil != null && liveLocationFreshUntil!.isAfter(DateTime.now());

  factory Availability.fromJson(Map<String, dynamic> j) => Availability(
        available: j['available'] == true,
        sosRadiusKm: (j['sosRadiusKm'] as num?)?.toInt() ?? 10,
        locationSharing: j['locationSharing'] != false,
        liveLocationFreshUntil: _time(j['liveLocationFreshUntil']),
      );
}

/// Where the advocate's chamber is, for Nearby when there is no fresh live
/// point. `area` is shown to others; coordinates only to the owner.
class ChamberLocation {
  const ChamberLocation({required this.lat, required this.lng, required this.area, this.city, this.placeId});
  final double lat;
  final double lng;
  final String area;
  final String? city;
  final String? placeId;

  static ChamberLocation? fromJson(Object? v) {
    final j = _map(v);
    if (j == null || j['lat'] == null) return null;
    return ChamberLocation(lat: _num(j['lat'])!, lng: _num(j['lng'])!, area: '${j['area'] ?? ''}', city: j['city'] as String?, placeId: j['placeId'] as String?);
  }

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'area': area.trim(), if (city != null && city!.trim().isNotEmpty) 'city': city!.trim(), 'placeId': ?placeId};

  String get label => [area, if (city != null && city!.isNotEmpty && city != area) city].join(', ');
}

/// Someone I blocked (`GET /v1/me/blocks`).
class BlockedUser {
  const BlockedUser({required this.userId, required this.name, this.photoUrl, required this.blockedAt});
  final String userId;
  final String name;
  final String? photoUrl;
  final DateTime blockedAt;

  factory BlockedUser.fromJson(Map<String, dynamic> j) =>
      BlockedUser(userId: '${j['userId']}', name: '${j['name'] ?? ''}', photoUrl: j['photoUrl'] as String?, blockedAt: _time(j['blockedAt']) ?? DateTime.now());
}

/// A page of Nearby (with `total` on page 1).
class NearbyPage {
  const NearbyPage(this.items, this.nextCursor, {this.total});
  final List<AdvocateCard> items;
  final String? nextCursor;
  final int? total;
}

/// Filters shared by Nearby and search (they combine with AND).
class AdvocateFilters {
  const AdvocateFilters({this.q, this.practiceAreas = const [], this.courtId, this.language});
  final String? q;
  final List<String> practiceAreas;
  final String? courtId;
  final String? language;

  bool get any => (q?.trim().length ?? 0) >= 2 || practiceAreas.isNotEmpty || courtId != null || (language?.isNotEmpty ?? false);

  AdvocateFilters copyWith({Object? q = _same, List<String>? practiceAreas, Object? courtId = _same, Object? language = _same}) => AdvocateFilters(
        q: identical(q, _same) ? this.q : q as String?,
        practiceAreas: practiceAreas ?? this.practiceAreas,
        courtId: identical(courtId, _same) ? this.courtId : courtId as String?,
        language: identical(language, _same) ? this.language : language as String?,
      );

  Map<String, String?> get query => {
        // The name filter only counts from 2 characters.
        'q': (q?.trim().length ?? 0) >= 2 ? q!.trim() : null,
        'practiceArea': practiceAreas.isEmpty ? null : practiceAreas.join(','),
        'courtId': courtId,
        'language': (language?.trim().length ?? 0) >= 2 ? language!.trim() : null,
      };
}

const _same = Object();

/// Module 14: Nearby advocates, the Available switch, live location and
/// blocking.
class NearbyService {
  NearbyService._();
  static final instance = NearbyService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after a block / unblock, so lists drop or bring back people.
  int version = 0;

  // ---- Available switch + live location (verified advocates) ----

  Future<Availability> availability() async => Availability.fromJson((await api.get('/v1/advocates/me/availability'))!);

  /// Any of the three. `locationSharing: false` deletes the live point at once.
  Future<Availability> setAvailability({bool? available, bool? locationSharing}) async =>
      Availability.fromJson((await api.put('/v1/advocates/me/availability', body: {'available': ?available, 'locationSharing': ?locationSharing}))!);

  /// 12 per minute. Returns `freshUntil`, or null when sharing is off
  /// (`stored: false` — not an error, don't retry).
  Future<DateTime?> sendLocation({required double lat, required double lng, double? accuracyM, DateTime? recordedAt}) async {
    final j = await api.put('/v1/advocates/me/location', body: {
      'lat': lat,
      'lng': lng,
      if (accuracyM != null) 'accuracyM': accuracyM.clamp(0, 5000),
      if (recordedAt != null) 'recordedAt': recordedAt.toUtc().toIso8601String(),
    });
    return j?['stored'] == true ? _time(j?['freshUntil']) : null;
  }

  /// `PATCH /v1/advocates/me { chamberLocation }`; null clears it. Returns
  /// the saved point.
  Future<ChamberLocation?> setChamberLocation(ChamberLocation? loc) async {
    final j = await api.patch('/v1/advocates/me', body: {'chamberLocation': loc?.toJson()});
    return ChamberLocation.fromJson(_map(j?['advocate'] ?? j)?['chamberLocation']);
  }

  /// The owner's chamber point (from `GET /v1/advocates/me`).
  Future<ChamberLocation?> chamberLocation() async {
    final j = await api.get('/v1/advocates/me');
    return ChamberLocation.fromJson(_map(j?['advocate'] ?? j)?['chamberLocation']);
  }

  // ---- Finding advocates ----

  /// Available + verified only, never me or blocked users. Send [lat]+[lng]
  /// (nearest first, with distances) **or** [area] (A → Z, no distances).
  /// [radiusKm] must be one of [nearbyRadii].
  Future<NearbyPage> nearby({double? lat, double? lng, String? area, int radiusKm = 10, String? origin, AdvocateFilters filters = const AdvocateFilters(), String? cursor, int limit = 20}) async {
    assert(nearbyRadii.contains(radiusKm));
    final hasPoint = lat != null && lng != null;
    final j = await api.get('/v1/advocates/nearby', query: {
      if (hasPoint) 'lat': lat.toStringAsFixed(6),
      if (hasPoint) 'lng': lng.toStringAsFixed(6),
      if (hasPoint) 'radiusKm': '$radiusKm',
      if (hasPoint) 'origin': origin,
      'area': (area?.trim().length ?? 0) >= 2 ? area!.trim() : null,
      ...filters.query,
      'cursor': cursor,
      'limit': '$limit',
    });
    return NearbyPage([for (final i in _items(j)) AdvocateCard.fromJson(i)], j?['nextCursor'] as String?, total: (j?['total'] as num?)?.toInt());
  }

  /// All verified advocates (available or not), A → Z. [lat]/[lng] add
  /// distances; [available] filters on the switch.
  Future<(List<AdvocateCard>, String?)> search({AdvocateFilters filters = const AdvocateFilters(), double? lat, double? lng, bool? available, String? area, String? cursor, int limit = 20}) async {
    final hasPoint = lat != null && lng != null;
    final j = await api.get('/v1/advocates/search', query: {
      ...filters.query,
      if (hasPoint) 'lat': lat.toStringAsFixed(6),
      if (hasPoint) 'lng': lng.toStringAsFixed(6),
      'available': available?.toString(),
      'area': (area?.trim().length ?? 0) >= 2 ? area!.trim() : null,
      'cursor': cursor,
      'limit': '$limit',
    });
    return ([for (final i in _items(j)) AdvocateCard.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// 404 when not verified, suspended, deleted, blocked (either way) or me.
  Future<AdvocatePublic> advocate(String id, {double? lat, double? lng}) async => AdvocatePublic.fromJson((await api.get('/v1/advocates/$id', query: {
        if (lat != null && lng != null) 'lat': lat.toStringAsFixed(6),
        if (lat != null && lng != null) 'lng': lng.toStringAsFixed(6),
      }))!);

  // ---- Blocking ----

  Future<BlockedUser> block(String userId) async {
    final b = BlockedUser.fromJson((await api.post('/v1/users/$userId/block', auth: true))!);
    version++;
    // Blocking also ends follows and the connection.
    FeedService.instance.announceBlocked(userId);
    NetworkService.instance.sync(force: true);
    return b;
  }

  /// 204 also when they weren't blocked.
  Future<void> unblock(String userId) async {
    await api.delete('/v1/users/$userId/block');
    version++;
  }

  Future<(List<BlockedUser>, String?)> blocks({String? cursor, int limit = 50}) async {
    final j = await api.get('/v1/me/blocks', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in _items(j)) BlockedUser.fromJson(i)], j?['nextCursor'] as String?);
  }
}
