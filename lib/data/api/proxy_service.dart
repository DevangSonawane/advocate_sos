import 'api_client.dart';
import 'court_service.dart' show CourtRef;
import 'demo_backend.dart';
import 'diary_service.dart';
import 'json.dart';
import 'submit_keys.dart';

const proxyKinds = <String, String>{'pass_over': 'Pass-over', 'appearance': 'Appearance', 'mention': 'Mention'};

const proxyStatuses = <String, String>{
  'open': 'Open',
  'accepted': 'Accepted',
  'completed': 'Done',
  'cancelled': 'Cancelled',
  'expired': 'Expired',
  'no_show': 'Not attended',
};

const proxyReportReasons = <String, String>{'spam': 'Spam', 'fake': 'Fake', 'solicitation': 'Solicitation', 'abuse': 'Abuse', 'other': 'Other'};

/// `neededAt` must be this far ahead (422 `NEEDED_AT_OUT_OF_RANGE`).
const proxyMinAhead = Duration(minutes: 30);
const proxyMaxAhead = Duration(days: 60);

/// The responder can withdraw until this long before (409 `TOO_LATE_TO_WITHDRAW`).
const proxyWithdrawUntil = Duration(hours: 2);

/// "Not attended" can be marked this long after.
const proxyNoShowWithin = Duration(hours: 48);

/// The requester or the responder. [id] is null for a deleted account.
class ProxyPerson {
  const ProxyPerson({this.id, required this.name, this.photoUrl, this.enrolmentYear, this.primaryCourt});
  final String? id;
  final String name;
  final String? photoUrl;
  final int? enrolmentYear;
  final CourtRef? primaryCourt;

  static ProxyPerson? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    final id = jStr(j['id']);
    return ProxyPerson(
      id: id,
      name: jStr(j['name']) ?? (id == null ? 'Deleted user' : 'Advocate'),
      photoUrl: jStr(j['photoUrl']),
      enrolmentYear: jInt(j['enrolmentYear']),
      primaryCourt: CourtRef.fromJson(j['primaryCourt']),
    );
  }
}

/// Only for the requester, and the responder after accepting.
class ProxyDetails {
  const ProxyDetails({this.caseNo, this.caseTitle, this.courtroom, this.itemNo, this.instructions, this.hearingId, this.chatThreadId});
  final String? caseNo;
  final String? caseTitle;
  final String? courtroom;
  final int? itemNo;
  final String? instructions;

  /// Requester only.
  final String? hearingId;
  final String? chatThreadId;

  static ProxyDetails? fromJson(Object? v) {
    final j = jMap(v);
    return j == null
        ? null
        : ProxyDetails(
            caseNo: jStr(j['caseNo']),
            caseTitle: jStr(j['caseTitle']),
            courtroom: jStr(j['courtroom']),
            itemNo: jInt(j['itemNo']),
            instructions: jStr(j['instructions']),
            hearingId: jStr(j['hearingId']),
            chatThreadId: jStr(j['chatThreadId']),
          );
  }
}

class ProxyRequest {
  const ProxyRequest({
    required this.id,
    required this.status,
    required this.kind,
    required this.neededAt,
    required this.courtName,
    this.courtDistrict,
    this.distanceKm,
    this.stage,
    this.caseType,
    required this.matter,
    this.feePaise,
    required this.requester,
    this.responder,
    required this.myRole,
    this.details,
    this.acceptedAt,
    this.createdAt,
  });
  final String id;

  /// A key of [proxyStatuses].
  final String status;
  final String kind;
  final DateTime neededAt;
  final String courtName;
  final String? courtDistrict;

  /// Whole km from me to the court; null when unknown.
  final int? distanceKm;
  final String? stage;
  final String? caseType;
  final String matter;

  /// Display only. null = mutual favour.
  final int? feePaise;
  final ProxyPerson requester;
  final ProxyPerson? responder;

  /// requester | responder | viewer
  final String myRole;

  /// null until accepted (always set for the requester).
  final ProxyDetails? details;
  final DateTime? acceptedAt;
  final DateTime? createdAt;

  bool get open => status == 'open';
  bool get accepted => status == 'accepted';
  bool get isRequester => myRole == 'requester';
  bool get isResponder => myRole == 'responder';
  bool get past => !neededAt.isAfter(DateTime.now());
  String get kindLabel => proxyKinds[kind] ?? 'Appearance';
  String get statusLabel => proxyStatuses[status] ?? status;

  // ---- What I can do now (guide M18 §2, Actions) ----
  bool get canAccept => open && !past && myRole == 'viewer';
  bool get canEdit => open && !past && isRequester;
  bool get canRelease => accepted && !past && isRequester;
  bool get canCancel => (open || accepted) && !past && isRequester;
  bool get canWithdraw => accepted && isResponder && neededAt.difference(DateTime.now()) >= proxyWithdrawUntil;
  bool get canComplete => accepted && past && isRequester;
  bool get canNoShow => canComplete && DateTime.now().difference(neededAt) <= proxyNoShowWithin;
  bool get canReport => !isRequester;

  factory ProxyRequest.fromJson(Map<String, dynamic> j) {
    final court = jMap(j['court']);
    return ProxyRequest(
      id: '${j['id']}',
      status: '${j['status']}',
      kind: '${j['kind']}',
      neededAt: jTime(j['neededAt']) ?? DateTime.now(),
      courtName: jStr(court?['name']) ?? 'Court',
      courtDistrict: jStr(court?['district']),
      distanceKm: jInt(j['distanceKm']),
      stage: jStr(j['stage']),
      caseType: jStr(j['caseType']),
      matter: '${j['matter'] ?? ''}',
      feePaise: jInt(j['feePaise']),
      requester: ProxyPerson.fromJson(j['requester']) ?? const ProxyPerson(name: 'Deleted user'),
      responder: ProxyPerson.fromJson(j['responder']),
      myRole: '${j['myRole'] ?? 'viewer'}',
      details: ProxyDetails.fromJson(j['details']),
      acceptedAt: jTime(j['acceptedAt']),
      createdAt: jTime(j['createdAt']),
    );
  }
}

/// Module 18a: proxy counsel. Verified advocates only (403
/// `ADVOCATE_NOT_VERIFIED`); not visible → 404.
class ProxyService {
  ProxyService._();
  static final instance = ProxyService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  static const _path = '/v1/proxy-requests';
  final _keys = SubmitKeys();

  /// Open requests I can take, soonest first. `locationNeeded`: I have
  /// neither a primary court nor a location.
  Future<({List<ProxyRequest> items, String? next, bool locationNeeded})> near({String? cursor, int limit = 20}) async {
    final j = await api.get(_path, query: {'scope': 'near', 'cursor': cursor, 'limit': '$limit'});
    return (items: [for (final i in jItems(j)) ProxyRequest.fromJson(i)], next: j?['nextCursor'] as String?, locationNeeded: j?['locationNeeded'] == true);
  }

  /// Requested or accepted by me ([role]: requested | accepted), newest first.
  Future<(List<ProxyRequest>, String?)> mine({String? role, String? status, String? cursor, int limit = 20}) async {
    final j = await api.get(_path, query: {'scope': 'mine', 'role': role, 'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) ProxyRequest.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<ProxyRequest> get(String id) async => ProxyRequest.fromJson((await api.get('$_path/$id'))!);

  /// With [hearingId] the server fills court, date (11:00 IST unless
  /// [neededAt] is sent), stage, case type, courtroom, item no. and, with
  /// [shareCaseDetails], the case number and title. Without it [courtId] and
  /// [neededAt] are required. [feePaise] null = mutual favour.
  Future<ProxyRequest> create({
    String? hearingId,
    String? courtId,
    DateTime? neededAt,
    required String kind,
    required String matter,
    String? stage,
    String? caseType,
    String? courtroom,
    int? itemNo,
    String? instructions,
    int? feePaise,
    bool shareCaseDetails = true,
  }) {
    final body = {
      'hearingId': ?hearingId,
      'courtId': ?courtId,
      'neededAt': ?neededAt?.toUtc().toIso8601String(),
      'kind': kind,
      'matter': matter.trim(),
      'stage': ?trimmed(stage),
      'caseType': ?caseType,
      'courtroom': ?trimmed(courtroom),
      'itemNo': ?itemNo,
      'instructions': ?trimmed(instructions),
      'feePaise': feePaise,
      if (hearingId != null) 'shareCaseDetails': shareCaseDetails,
    };
    return _keys.run('create', body, (k) async => ProxyRequest.fromJson((await api.create(_path, body: body, key: k))!));
  }

  /// Only what changed; `null` clears. While open (409 `PROXY_NOT_OPEN`).
  Future<ProxyRequest> update(String id, Map<String, Object?> fields) async => ProxyRequest.fromJson((await api.patch('$_path/$id', body: fields))!);

  /// First accept wins (409 `PROXY_TAKEN`). Adds a diary entry with a
  /// reminder and opens the chat.
  Future<ProxyRequest> accept(String id) => _keys.run('accept:$id', null, (k) async => _diary(await api.create('$_path/$id/accept', key: k)));

  Future<ProxyRequest> release(String id) => _act(id, 'release');
  Future<ProxyRequest> withdraw(String id) => _act(id, 'withdraw');
  Future<ProxyRequest> cancel(String id) => _act(id, 'cancel');
  Future<ProxyRequest> complete(String id) => _act(id, 'complete');
  Future<ProxyRequest> noShow(String id) => _act(id, 'no-show');

  Future<ProxyRequest> _act(String id, String what) async => _diary(await api.post('$_path/$id/$what', auth: true, body: const {}));

  /// These also add or remove a diary entry: the diary reloads.
  ProxyRequest _diary(Map<String, dynamic>? j) {
    DiaryService.instance.version++;
    return ProxyRequest.fromJson(j!);
  }

  Future<void> report(String id, String reason, {String? note}) => api.post('$_path/$id/report', auth: true, body: {'reason': reason, 'note': ?trimmed(note)});
}
