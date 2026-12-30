import 'package:flutter/foundation.dart';

import '../../services/availability_tracker.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'json.dart';
import 'nearby_service.dart' show AdvocateCard;

const requestUrgencies = <String, String>{'today': 'Today', 'this_week': 'This week', 'flexible': 'Flexible'};

/// How long a request stays open, by urgency.
const requestOpenFor = <String, String>{'today': '24 hours', 'this_week': '3 days', 'flexible': '7 days'};
const requestReportReasons = <String, String>{'fake': 'Not a real request', 'spam': 'Spam', 'offensive': 'Offensive', 'other': 'Something else'};
const requestCloseReasons = <String, String>{'found_advocate': 'I found an advocate', 'not_needed': 'I don\'t need one any more', 'other': 'Another reason'};

/// When an advocate's list of nearby requests may have changed.
const nearbyRequestEvents = {'connect', 'open_request:updated', 'open_request:nearby', AvailabilityTracker.placeChanged};

/// The server announces new requests only by push, and not to everyone (none
/// at night, few a day): the lists also ask by themselves.
const nearbyRequestsEvery = Duration(minutes: 1);

/// The radius when none is chosen.
const nearbyRequestsKm = 10;

String requestStatusLabel(String s) => switch (s) {
      'open' => 'Open',
      'full' => 'Full',
      'closed' => 'Closed',
      'expired' => 'Expired',
      'removed' => 'Removed',
      _ => s,
    };

/// What an advocate sees. Before accepting there is no client name and no
/// exact place; phone and email are never sent.
class OpenRequest {
  const OpenRequest({
    required this.id,
    required this.matterType,
    required this.description,
    required this.areaText,
    required this.urgency,
    required this.preferredMode,
    this.distanceKm,
    required this.postedAt,
    this.expiresAt,
    this.status = 'open',
    this.acceptCount = 0,
    this.maxAccepts = 3,
    this.costCredits = 1,
    this.myState = 'new',
    this.clientName,
    this.clientPhotoUrl,
    this.chatThreadId,
    this.consultationId,
    this.leadId,
    this.creditsPaid,
    this.acceptedAt,
    this.refundedAt,
  });
  final String id;
  final String matterType;
  final String description;
  final String areaText;
  final String urgency;
  final String preferredMode;

  /// Whole km, or null.
  final int? distanceKm;
  final DateTime postedAt;
  final DateTime? expiresAt;

  /// open, full, closed, expired, removed
  final String status;
  final int acceptCount;
  final int maxAccepts;
  final int costCredits;

  /// new, seen, hidden, accepted
  final String myState;

  // After accepting:
  final String? clientName;
  final String? clientPhotoUrl;
  final String? chatThreadId;
  final String? consultationId;
  final String? leadId;
  final int? creditsPaid;
  final DateTime? acceptedAt;
  final DateTime? refundedAt;

  bool get accepted => myState == 'accepted';
  bool get hidden => myState == 'hidden';
  int get spotsLeft => (maxAccepts - acceptCount).clamp(0, maxAccepts);

  factory OpenRequest.fromJson(Map<String, dynamic> j) {
    final c = jMap(j['client']);
    return OpenRequest(
      id: '${j['id']}',
      matterType: '${j['matterType'] ?? 'other'}',
      description: '${j['description'] ?? ''}',
      areaText: '${j['areaText'] ?? ''}',
      urgency: '${j['urgency'] ?? 'flexible'}',
      preferredMode: '${j['preferredMode'] ?? 'in_person'}',
      distanceKm: jInt(j['distanceKm']),
      postedAt: jTime(j['postedAt']) ?? DateTime.now(),
      expiresAt: jTime(j['expiresAt']),
      status: '${j['status'] ?? 'open'}',
      acceptCount: jInt(j['acceptCount']) ?? 0,
      maxAccepts: jInt(j['maxAccepts']) ?? 3,
      costCredits: jInt(j['costCredits']) ?? 1,
      myState: '${j['myState'] ?? 'seen'}',
      clientName: c == null ? null : (jStr(c['name']) ?? 'Deleted user'),
      clientPhotoUrl: jStr(c?['photoUrl']),
      chatThreadId: jStr(j['chatThreadId']),
      consultationId: jStr(j['consultationId']),
      leadId: jStr(j['leadId']),
      creditsPaid: jInt(j['creditsPaid']),
      acceptedAt: jTime(j['acceptedAt']),
      refundedAt: jTime(j['refundedAt']),
    );
  }
}

/// An advocate who accepted my request.
class RequestAdvocate {
  const RequestAdvocate({required this.card, this.chatThreadId, this.consultationId, this.acceptedAt});
  final AdvocateCard card;
  final String? chatThreadId;
  final String? consultationId;
  final DateTime? acceptedAt;
}

/// My own request (client).
class MyOpenRequest {
  const MyOpenRequest({
    required this.id,
    required this.matterType,
    required this.description,
    required this.areaText,
    required this.urgency,
    required this.preferredMode,
    this.status = 'open',
    this.acceptCount = 0,
    this.maxAccepts = 3,
    required this.postedAt,
    this.expiresAt,
    this.closedReason,
    this.chosenAdvocateId,
    this.advocates = const [],
  });
  final String id;
  final String matterType;
  final String description;
  final String areaText;
  final String urgency;
  final String preferredMode;
  final String status;
  final int acceptCount;
  final int maxAccepts;
  final DateTime postedAt;
  final DateTime? expiresAt;
  final String? closedReason;
  final String? chosenAdvocateId;
  final List<RequestAdvocate> advocates;

  bool get live => status == 'open' || status == 'full';

  /// Editable until the first advocate accepts.
  bool get editable => status == 'open' && acceptCount == 0;

  factory MyOpenRequest.fromJson(Map<String, dynamic> j) => MyOpenRequest(
        id: '${j['id']}',
        matterType: '${j['matterType'] ?? 'other'}',
        description: '${j['description'] ?? ''}',
        areaText: '${j['areaText'] ?? ''}',
        urgency: '${j['urgency'] ?? 'flexible'}',
        preferredMode: '${j['preferredMode'] ?? 'in_person'}',
        status: '${j['status'] ?? 'open'}',
        acceptCount: jInt(j['acceptCount']) ?? 0,
        maxAccepts: jInt(j['maxAccepts']) ?? 3,
        postedAt: jTime(j['createdAt']) ?? DateTime.now(),
        expiresAt: jTime(j['expiresAt']),
        closedReason: jStr(j['closedReason']),
        chosenAdvocateId: jStr(j['chosenAdvocateId']),
        advocates: [
          for (final a in jItems(j, 'advocates'))
            RequestAdvocate(card: AdvocateCard.fromJson(jMap(a['advocate']) ?? const {}), chatThreadId: jStr(a['chatThreadId']), consultationId: jStr(a['consultationId']), acceptedAt: jTime(a['acceptedAt'])),
        ],
      );
}

class OpenRequestHome {
  const OpenRequestHome({this.items = const [], this.total = 0, this.creditBalance = 0, this.locationNeeded = false});
  final List<OpenRequest> items;
  final int total;
  final int creditBalance;

  /// No live location and no chamber: ask for the chamber location.
  final bool locationNeeded;
}

class RequestFilter {
  const RequestFilter({this.matterTypes = const {}, this.radiusKm, this.urgency, this.postedWithin, this.hidden = false, this.sort = 'newest'});
  final Set<String> matterTypes;
  final int? radiusKm;
  final String? urgency;

  /// 24h, 3d, 7d
  final String? postedWithin;
  final bool hidden;

  /// newest or distance
  final String sort;

  bool get active => matterTypes.isNotEmpty || radiusKm != null || urgency != null || postedWithin != null || hidden || sort != 'newest';
}

/// Modules 15d-2 / 15d-3: open client requests, both sides.
class OpenRequestService {
  OpenRequestService._();
  static final instance = OpenRequestService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  static const _path = '/v1/open-requests';

  (List<OpenRequest>, String?) _page(Map<String, dynamic>? j) => ([for (final i in jItems(j)) OpenRequest.fromJson(i)], j?['nextCursor'] as String?);

  // ---- advocate ----

  Future<OpenRequestHome> home() async {
    final j = await api.get('$_path/home');
    final h = OpenRequestHome(items: _page(j).$1, total: jInt(j?['total']) ?? 0, creditBalance: jInt(j?['creditBalance']) ?? 0, locationNeeded: j?['locationNeeded'] == true);
    CreditService.instance.setBalance(h.creditBalance);
    return h;
  }

  Future<({List<OpenRequest> items, String? next, bool locationNeeded})> feed(RequestFilter f, {String? cursor, int limit = 20}) async {
    final j = await api.get('$_path/feed', query: {
      'matterType': f.matterTypes.isEmpty ? null : f.matterTypes.join(','),
      'radiusKm': f.radiusKm?.toString(),
      'urgency': f.urgency,
      'postedWithin': f.postedWithin,
      'hidden': f.hidden ? 'true' : null,
      'sort': f.sort == 'newest' ? null : f.sort,
      'cursor': cursor,
      'limit': '$limit',
    });
    final (items, next) = _page(j);
    return (items: items, next: next, locationNeeded: j?['locationNeeded'] == true);
  }

  Future<(List<OpenRequest>, String?)> accepted({String? cursor, int limit = 20}) async => _page(await api.get('$_path/accepted', query: {'cursor': cursor, 'limit': '$limit'}));

  Future<OpenRequest> get(String id) async => OpenRequest.fromJson((await api.get('$_path/$id'))!);

  Future<OpenRequest> hide(String id) async => OpenRequest.fromJson((await api.post('$_path/$id/hide', auth: true, body: const {}))!);
  Future<void> unhide(String id) => api.delete('$_path/$id/hide');

  /// Gone for good.
  Future<void> dismiss(String id) => api.post('$_path/$id/dismiss', auth: true, body: const {});

  /// [credits]: the `costCredits` the user saw (409 `PRICE_CHANGED` if it
  /// moved). Accepting the same one again costs nothing.
  Future<OpenRequest> accept(String id, int credits) async {
    final r = OpenRequest.fromJson((await api.create('$_path/$id/accept', body: {'credits': credits}))!);
    CreditService.instance.refreshQuietly();
    return r;
  }

  Future<void> report(String id, String reason, {String? note}) => api.create('$_path/$id/report', body: {'reason': reason, 'note': ?trimmed(note)});

  // ---- client ----

  Future<MyOpenRequest> post({required String matterType, required String description, required String areaText, required String preferredMode, required String urgency, required double lat, required double lng}) async =>
      MyOpenRequest.fromJson((await api.create(_path, body: {
        'matterType': matterType,
        'description': description.trim(),
        'areaText': areaText.trim(),
        'preferredMode': preferredMode,
        'urgency': urgency,
        'lat': lat,
        'lng': lng,
      }))!);

  /// [status]: active, ended, all.
  Future<(List<MyOpenRequest>, String?)> mine({String status = 'active', String? cursor, int limit = 20}) async {
    final j = await api.get('$_path/mine', query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) MyOpenRequest.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<MyOpenRequest> mineById(String id) async => MyOpenRequest.fromJson((await api.get('$_path/mine/$id'))!);

  /// Until the first accept (409 `OPEN_REQUEST_LOCKED`). Urgency can't change.
  Future<MyOpenRequest> update(String id, {required String matterType, required String description, required String areaText, required String preferredMode}) async =>
      MyOpenRequest.fromJson((await api.patch('$_path/$id', body: {'matterType': matterType, 'description': description.trim(), 'areaText': areaText.trim(), 'preferredMode': preferredMode}))!);

  /// [advocateId] only with `found_advocate`, one who accepted.
  Future<MyOpenRequest> close(String id, String reason, {String? advocateId}) async =>
      MyOpenRequest.fromJson((await api.post('$_path/$id/close', auth: true, body: {'reason': reason, if (reason == 'found_advocate') 'advocateId': ?advocateId}))!);
}

/// One immutable wallet row.
class CreditEntry {
  const CreditEntry({required this.id, required this.kind, required this.delta, required this.balanceAfter, this.openRequestId, required this.createdAt});
  final String id;
  final String kind;
  final int delta;
  final int balanceAfter;
  final String? openRequestId;
  final DateTime createdAt;

  String get label => switch (kind) {
        'starting' => 'Starting credits',
        'accept' => 'Accepted a client request',
        'refund' => 'Credits returned',
        'admin_adjust' => delta < 0 ? 'Adjusted by Advo360' : 'Added by Advo360',
        'purchase' => 'Credits added',
        'purchase_reversal' => 'Credits reversed',
        _ => 'Credits',
      };

  factory CreditEntry.fromJson(Map<String, dynamic> j) => CreditEntry(
        id: '${j['id']}',
        kind: '${j['kind'] ?? ''}',
        delta: jInt(j['delta']) ?? 0,
        balanceAfter: jInt(j['balanceAfter']) ?? 0,
        openRequestId: jStr(j['openRequestId']),
        createdAt: jTime(j['createdAt']) ?? DateTime.now(),
      );
}

/// Module 15d-1: the credits wallet. Credits can't be bought: the app shows
/// no price and no buy button.
class CreditService extends ChangeNotifier {
  CreditService._();
  static final instance = CreditService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// null until the first answer.
  int? balance;
  int costPerAccept = 1;

  /// Bumped whenever the wallet may have changed, so the history reloads.
  int version = 0;

  void setBalance(int v) {
    if (v == balance) return;
    balance = v;
    notifyListeners();
  }

  /// Sign-out: the next account must not see this balance.
  void clear() {
    balance = null;
    notifyListeners();
  }

  Future<int> load() async {
    final j = await api.get('/v1/credits');
    costPerAccept = jInt(j?['costPerAccept']) ?? costPerAccept;
    balance = jInt(j?['balance']) ?? 0;
    version++;
    notifyListeners();
    return balance!;
  }

  Future<void> refreshQuietly() async {
    try {
      await load();
    } on ApiException catch (_) {}
  }

  Future<(List<CreditEntry>, String?)> ledger({String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/credits/ledger', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) CreditEntry.fromJson(i)], j?['nextCursor'] as String?);
  }
}
