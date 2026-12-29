import 'api_client.dart';
import 'demo_backend.dart';
import 'json.dart';

/// Court `kind` → label. The API can add kinds: an unknown one shows the
/// generic "Court".
const courtKinds = <String, String>{
  'supreme_court': 'Supreme Court',
  'high_court': 'High Court',
  'district_court': 'District Court',
  'sessions_court': 'Sessions Court',
  'civil_judge_senior': 'Civil Judge, Senior Division',
  'civil_judge_junior': 'Civil Judge, Junior Division',
  'civil_court': 'Civil Court',
  'magistrate_court': 'Magistrate Court',
  'family_court': 'Family Court',
  'tribunal': 'Tribunal',
  'consumer_commission': 'Consumer Commission',
  'commercial': 'Commercial Court',
  'fast_track': 'Fast Track Court',
  'juvenile_justice_board': 'Juvenile Justice Board',
  'labour_industrial': 'Labour / Industrial Court',
  'gram_nyayalaya': 'Gram Nyayalaya',
  'small_causes': 'Small Causes Court',
  'cooperative': 'Co-operative Court',
  'special_court': 'Special Court',
  'railway': 'Railway Court',
  'court_complex': 'Court Complex',
  'other': 'Other',
};

String courtKindLabel(String? k) => courtKinds[k] ?? 'Court';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

class CourtRef {
  const CourtRef({required this.id, required this.name});
  final String id;
  final String name;

  static CourtRef? fromJson(Object? v) {
    final j = _map(v);
    return j == null ? null : CourtRef(id: '${j['id']}', name: '${j['name']}');
  }
}

/// The `Court` item used everywhere a court appears (list, case, profile,
/// diary). `district`, `city` and `highCourt` may be null: hide them.
class Court {
  const Court({required this.id, required this.name, this.kind, this.district, this.state, this.city, this.taluka, this.highCourt, this.hasJudgeData});
  final String id;
  final String name;
  final String? kind;
  final String? district;
  final String? state;
  final String? city;
  final String? taluka;
  final CourtRef? highCourt;

  /// Courtroom judges are listed (M17). Only in `GET /v1/courts`; null elsewhere.
  final bool? hasJudgeData;

  String get kindLabel => courtKindLabel(kind);
  String get place => [?(city ?? taluka ?? district), ?state].join(', ');

  factory Court.fromJson(Map<String, dynamic> j) => Court(
        id: '${j['id']}',
        name: '${j['name']}',
        kind: j['kind'] as String?,
        district: _str(j['district']),
        state: _str(j['state']),
        city: _str(j['city']),
        taluka: _str(j['taluka']),
        highCourt: CourtRef.fromJson(j['highCourt']),
        hasJudgeData: j['hasJudgeData'] as bool?,
      );
}

/// A court I asked for because it wasn't listed.
class CourtRequest {
  const CourtRequest({required this.id, required this.name, required this.state, this.district, this.city, this.note, this.status = 'pending', this.court, this.rejectReason, this.createdAt});
  final String id;
  final String name;
  final String state;
  final String? district;
  final String? city;
  final String? note;

  /// pending, approved, merged, rejected
  final String status;

  /// Approved or merged: the court to pick.
  final Court? court;
  final String? rejectReason;
  final DateTime? createdAt;

  factory CourtRequest.fromJson(Map<String, dynamic> j) {
    final c = _map(j['court']);
    return CourtRequest(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      state: '${j['state'] ?? ''}',
      district: _str(j['district']),
      city: _str(j['city']),
      note: _str(j['note']),
      status: '${j['status'] ?? 'pending'}',
      court: c == null ? null : Court.fromJson(c),
      rejectReason: _str(j['rejectReason']),
      createdAt: jTime(j['createdAt']),
    );
  }
}

/// One official link group. Every link may be null: hide that button.
class CourtLinkGroup {
  const CourtLinkGroup({this.id, this.name, this.website, this.ecourts, this.causeList, this.displayBoard});
  final String? id;
  final String? name;
  final String? website;
  final String? ecourts;
  final String? causeList;
  final String? displayBoard;

  /// (label, url) for every link that is set.
  List<(String, String)> get links => [
        if (website != null) ('Website', website!),
        if (ecourts != null) ('eCourts', ecourts!),
        if (causeList != null) ('Cause list', causeList!),
        if (displayBoard != null) ('Display board', displayBoard!),
      ];

  static CourtLinkGroup? fromJson(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    return CourtLinkGroup(
      id: j['id'] as String?,
      name: j['name'] as String?,
      website: _str(j['website']),
      ecourts: _str(j['ecourts']),
      causeList: _str(j['causeList']),
      displayBoard: _str(j['displayBoard']),
    );
  }
}

class CourtLinks {
  const CourtLinks({this.court, this.highCourt, this.supremeCourt});
  final CourtLinkGroup? court;
  final CourtLinkGroup? highCourt;
  final CourtLinkGroup? supremeCourt;

  factory CourtLinks.fromJson(Map<String, dynamic>? j) => CourtLinks(
        court: CourtLinkGroup.fromJson(j?['court']),
        highCourt: CourtLinkGroup.fromJson(j?['highCourt']),
        supremeCourt: CourtLinkGroup.fromJson(j?['supremeCourt']),
      );
}

/// `GET /v1/courts/{id}`.
class CourtDetail extends Court {
  const CourtDetail({
    required super.id,
    required super.name,
    super.kind,
    super.district,
    super.state,
    super.city,
    super.highCourt,
    this.address,
    this.pincode,
    this.phone,
    this.lat,
    this.lng,
    this.links = const CourtLinks(),
    this.linksVerifiedAt,
  });
  final String? address;
  final String? pincode;
  final String? phone;
  final double? lat;
  final double? lng;
  final CourtLinks links;
  final DateTime? linksVerifiedAt;

  bool get hasLocation => lat != null && lng != null;

  factory CourtDetail.fromJson(Map<String, dynamic> j) {
    final c = Court.fromJson(j);
    final loc = _map(j['location']);
    return CourtDetail(
      id: c.id,
      name: c.name,
      kind: c.kind,
      district: c.district,
      state: c.state,
      city: c.city,
      highCourt: c.highCourt,
      address: _str(j['address']),
      pincode: _str(j['pincode']),
      phone: _str(j['phone']),
      lat: (loc?['lat'] as num?)?.toDouble(),
      lng: (loc?['lng'] as num?)?.toDouble(),
      links: CourtLinks.fromJson(_map(j['links'])),
      linksVerifiedAt: j['linksVerifiedAt'] == null ? null : DateTime.tryParse('${j['linksVerifiedAt']}'),
    );
  }
}

/// A holiday or vacation. Dates are India days (`YYYY-MM-DD`).
class Holiday {
  const Holiday({
    required this.id,
    required this.date,
    this.endDate,
    required this.name,
    this.kind = 'holiday',
    this.scope = 'national',
    this.state,
    this.courtId,
    this.appliesTo = 'all',
    this.filingOpen,
    this.sourceUrl,
  });
  final String id;
  final String date;
  final String? endDate;
  final String name;

  /// holiday | vacation
  final String kind;

  /// national | state | court
  final String scope;
  final String? state;
  final String? courtId;

  /// all | high_court | subordinate
  final String appliesTo;

  /// Vacations: true open, false closed, null not known. Never assume.
  final bool? filingOpen;
  final String? sourceUrl;

  bool get isVacation => kind == 'vacation';

  String get scopeLabel => switch (scope) { 'national' => 'National', 'state' => 'State', 'court' => 'This court', _ => scope };
  String get appliesToLabel => switch (appliesTo) { 'high_court' => 'High Court only', 'subordinate' => 'District courts', _ => 'All courts' };
  static String filingLabel(bool? open) => open == null ? 'Filing: not known' : (open ? 'Filing open' : 'Filing closed');

  factory Holiday.fromJson(Map<String, dynamic> j) => Holiday(
        id: '${j['id']}',
        date: '${j['date']}',
        endDate: j['endDate'] as String?,
        name: '${j['name']}',
        kind: '${j['kind'] ?? 'holiday'}',
        scope: '${j['scope'] ?? 'national'}',
        state: j['state'] as String?,
        courtId: j['courtId'] as String?,
        appliesTo: '${j['appliesTo'] ?? 'all'}',
        filingOpen: j['filingOpen'] as bool?,
        sourceUrl: _str(j['sourceUrl']),
      );
}

/// Module 5: courts and holidays. Readable by clients and advocates.
/// Answers are cached with their `ETag` (5 min courts, 1 h holidays).
class CourtService {
  CourtService._();
  static final instance = CourtService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Court names seen so far, so a saved court id can be shown.
  final names = <String, String>{};

  /// Active courts A→Z. [kinds] may hold several kinds. [q] needs 2+
  /// characters (shorter is ignored); every word must match.
  Future<(List<Court>, String?)> courts({String? q, String? state, String? district, List<String> kinds = const [], String? highCourtId, String? cursor, int limit = 20}) async {
    final j = (await api.getCached('/v1/courts', query: {
      'q': searchText(q),
      'state': state,
      'district': district,
      'kind': kinds.isEmpty ? null : kinds.join(','),
      'highCourtId': highCourtId,
      'cursor': cursor,
      'limit': '$limit',
    }))!;
    final items = [for (final c in (j['items'] as List? ?? const [])) Court.fromJson((c as Map).cast<String, dynamic>())];
    for (final c in items) {
      names[c.id] = c.name;
    }
    return (items, j['nextCursor'] as String?);
  }

  /// "Court not listed": asks Advo360 to add one. 409 `COURT_REQUEST_EXISTS`
  /// while the same court is already waiting; at most 10 a day.
  Future<CourtRequest> requestCourt({required String name, required String state, String? district, String? city, String? note}) async => CourtRequest.fromJson((await api.create('/v1/court-requests', body: {
        'name': name.trim(),
        'state': state.trim(),
        'district': ?trimmed(district),
        'city': ?trimmed(city),
        'note': ?trimmed(note),
      }))!);

  /// My requests. No push is sent when one is decided.
  Future<(List<CourtRequest>, String?)> myRequests({String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/court-requests/mine', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) CourtRequest.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// 404 `NOT_FOUND` for an unknown or inactive court.
  Future<CourtDetail> court(String id) async {
    final c = CourtDetail.fromJson((await api.getCached('/v1/courts/$id'))!);
    names[c.id] = c.name;
    return c;
  }

  /// One court's year, national and state holidays included. Empty while
  /// the data isn't loaded: show "Holiday list not available yet".
  Future<List<Holiday>> courtHolidays(String courtId, {int? year}) async {
    final j = (await api.getCached('/v1/courts/$courtId/holidays', query: {'year': year?.toString()}))!;
    return [for (final h in (j['items'] as List? ?? const [])) Holiday.fromJson((h as Map).cast<String, dynamic>())];
  }

  /// A date range (at most 366 days). Without [state] or [courtId] only
  /// national rows come back.
  Future<List<Holiday>> holidays({required String from, required String to, String? state, String? courtId}) async {
    final j = (await api.getCached('/v1/holidays', query: {'from': from, 'to': to, 'state': state, 'courtId': courtId}))!;
    return [for (final h in (j['items'] as List? ?? const [])) Holiday.fromJson((h as Map).cast<String, dynamic>())];
  }
}
