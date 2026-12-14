import 'package:uuid/uuid.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'auth_service.dart';
import 'me_service.dart';

/// State Bar Councils: send the code, show the name. No endpoint; kept here.
const stateBarCouncils = <String, String>{
  'AP': 'Andhra Pradesh',
  'ASM': 'Assam, Nagaland, Mizoram & Arunachal Pradesh',
  'BIH': 'Bihar',
  'CG': 'Chhattisgarh',
  'DEL': 'Delhi',
  'GUJ': 'Gujarat',
  'HP': 'Himachal Pradesh',
  'JK': 'Jammu & Kashmir and Ladakh',
  'JH': 'Jharkhand',
  'KAR': 'Karnataka',
  'KER': 'Kerala',
  'MP': 'Madhya Pradesh',
  'MAH': 'Maharashtra & Goa',
  'MN': 'Manipur',
  'ML': 'Meghalaya',
  'OR': 'Odisha',
  'PH': 'Punjab & Haryana',
  'RAJ': 'Rajasthan',
  'SK': 'Sikkim',
  'TN': 'Tamil Nadu & Puducherry',
  'TS': 'Telangana',
  'TR': 'Tripura',
  'UP': 'Uttar Pradesh',
  'UK': 'Uttarakhand',
  'WB': 'West Bengal',
};

/// Practice areas the enrolment accepts (1–6, no repeats).
const practiceAreas = <String, String>{
  'criminal': 'Criminal',
  'civil': 'Civil',
  'family': 'Family',
  'property': 'Property',
  'consumer': 'Consumer',
  'labour': 'Labour',
};

/// The server's clean-up of an enrolment number, so the field can show
/// `MAH/1234/2015` as the user types `mah 1234 2015`.
String normaliseEnrolmentNo(String s) =>
    s.trim().toUpperCase().replaceAll(RegExp(r'[\s\-.\\_|]+'), '/').replaceAll(RegExp(r'/+'), '/');

/// `CODE/NUMBER/YEAR`: 1–6 letters, 1–6 digits (+ one optional letter), 2 or 4 digits.
bool enrolmentNoValid(String s) => RegExp(r'^[A-Z]{1,6}/\d{1,6}[A-Z]?/(\d{2}|\d{4})$').hasMatch(normaliseEnrolmentNo(s));

/// Enrolment step names as the API spells them (`missingSteps`, `fieldsToFix`).
enum VStep {
  photo('photo'),
  details('details'),
  certificate('certificate'),
  idCard('idCard');

  const VStep(this.key);
  final String key;
  static VStep? parse(Object? s) => values.where((v) => v.key == s).firstOrNull;
}

class VerificationDetails {
  const VerificationDetails({
    this.complete = false,
    this.rollName,
    this.stateBarCouncil,
    this.enrolmentNo,
    this.enrolmentYear,
    this.primaryCourtId,
    this.barAssociation,
    this.practiceAreas = const [],
  });
  final bool complete;
  final String? rollName;
  final String? stateBarCouncil;
  final String? enrolmentNo;
  final int? enrolmentYear;
  final String? primaryCourtId;
  final String? barAssociation;
  final List<String> practiceAreas;

  factory VerificationDetails.fromJson(Map<String, dynamic>? j) => VerificationDetails(
        complete: j?['complete'] == true,
        rollName: j?['rollName'] as String?,
        stateBarCouncil: j?['stateBarCouncil'] as String?,
        enrolmentNo: j?['enrolmentNo'] as String?,
        enrolmentYear: (j?['enrolmentYear'] as num?)?.toInt(),
        primaryCourtId: j?['primaryCourtId'] as String?,
        barAssociation: j?['barAssociation'] as String?,
        practiceAreas: [for (final a in (j?['practiceAreas'] as List? ?? const [])) '$a'],
      );
}

class TimelineItem {
  const TimelineItem({required this.key, required this.label, this.at});
  final String key;
  final String label;
  final DateTime? at;

  factory TimelineItem.fromJson(Map<String, dynamic> j) =>
      TimelineItem(key: '${j['key']}', label: '${j['label']}', at: j['at'] == null ? null : DateTime.tryParse('${j['at']}')?.toLocal());
}

/// `GET /v1/advocates/me/verification`, and the answer to every step PUT and
/// the submit.
class Verification {
  const Verification({
    required this.status,
    this.submissionStatus,
    this.completedSteps = 0,
    this.totalSteps = 4,
    this.photoFileId,
    this.details = const VerificationDetails(),
    this.certificateFileId,
    this.idFrontFileId,
    this.idBackFileId,
    this.done = const {},
    this.submittedAt,
    this.reviewedAt,
    this.rejectReason,
    this.fieldsToFix = const {},
    this.lastDecision,
    this.lastDecisionAt,
    this.timeline = const [],
  });

  /// Same as `user.advocateStatus`: not_started, pending, verified, rejected, suspended.
  final String status;

  /// null, draft, submitted, in_review, approved or rejected.
  final String? submissionStatus;
  final int completedSteps;
  final int totalSteps;
  final String? photoFileId;
  final VerificationDetails details;
  final String? certificateFileId;
  final String? idFrontFileId;
  final String? idBackFileId;
  final Set<VStep> done;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final String? rejectReason;
  final Set<VStep> fieldsToFix;

  /// `approved` or `rejected`; null before the first review.
  final String? lastDecision;
  final DateTime? lastDecisionAt;
  final List<TimelineItem> timeline;

  /// Steps can be saved and the enrolment submitted.
  bool get editable => status == 'not_started' || status == 'rejected';
  bool get allDone => completedSteps >= totalSteps;

  static DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  factory Verification.fromJson(Map<String, dynamic> j) {
    final steps = (j['steps'] as Map?)?.cast<String, dynamic>() ?? const {};
    Map<String, dynamic>? step(String k) => (steps[k] as Map?)?.cast<String, dynamic>();
    final last = (j['lastDecision'] as Map?)?.cast<String, dynamic>();
    return Verification(
      status: '${j['status'] ?? 'not_started'}',
      submissionStatus: j['submissionStatus'] as String?,
      completedSteps: (j['completedSteps'] as num?)?.toInt() ?? 0,
      totalSteps: (j['totalSteps'] as num?)?.toInt() ?? 4,
      photoFileId: step('photo')?['fileId'] as String?,
      details: VerificationDetails.fromJson(step('details')),
      certificateFileId: step('certificate')?['fileId'] as String?,
      idFrontFileId: step('idCard')?['frontFileId'] as String?,
      idBackFileId: step('idCard')?['backFileId'] as String?,
      done: {for (final s in VStep.values) if (step(s.key)?['complete'] == true) s},
      submittedAt: _t(j['submittedAt']),
      reviewedAt: _t(j['reviewedAt']),
      rejectReason: j['rejectReason'] as String?,
      fieldsToFix: {for (final f in (j['fieldsToFix'] as List? ?? const [])) ?VStep.parse(f)},
      lastDecision: last?['status'] as String?,
      lastDecisionAt: _t(last?['reviewedAt']),
      timeline: [for (final t in (j['timeline'] as List? ?? const [])) TimelineItem.fromJson((t as Map).cast<String, dynamic>())],
    );
  }
}

class Court {
  const Court({required this.id, required this.name, this.kind, this.district, this.state});
  final String id;
  final String name;
  final String? kind;
  final String? district;
  final String? state;

  String get place => [?district, ?state].join(', ');

  factory Court.fromJson(Map<String, dynamic> j) =>
      Court(id: '${j['id']}', name: '${j['name']}', kind: j['kind'] as String?, district: j['district'] as String?, state: j['state'] as String?);
}

/// Digital Advocate ID, for verified advocates.
class DigitalId {
  const DigitalId({required this.idNumber, required this.qrUrl, this.issuedAt, this.status = 'active', this.walletPassUrl});
  final String idNumber;

  /// Draw a QR of this exact string; never build it.
  final String qrUrl;
  final DateTime? issuedAt;
  final String status;
  final String? walletPassUrl;

  factory DigitalId.fromJson(Map<String, dynamic> j) => DigitalId(
        idNumber: '${j['idNumber']}',
        qrUrl: '${j['qrUrl']}',
        issuedAt: DateTime.tryParse('${j['issuedAt']}')?.toLocal(),
        status: '${j['status'] ?? 'active'}',
        walletPassUrl: j['walletPassUrl'] as String?,
      );
}

/// Modules 3 and 4: enrolment, the court list and the Digital ID.
class AdvocateService {
  AdvocateService._();
  static final instance = AdvocateService._();

  ApiClient get api => AuthService.instance.api;
  static const _base = '/v1/advocates/me/verification';

  /// Court names seen in the picker, so a saved `primaryCourtId` can be shown.
  final courtNames = <String, String>{};

  Future<Verification> verification() async => Verification.fromJson((await api.get(_base))!);

  Future<Verification> savePhoto(String fileId) async => Verification.fromJson((await api.put('$_base/photo', body: {'fileId': fileId}))!);

  Future<Verification> saveCertificate(String fileId) async => Verification.fromJson((await api.put('$_base/certificate', body: {'fileId': fileId}))!);

  Future<Verification> saveIdCard({required String frontFileId, required String backFileId}) async =>
      Verification.fromJson((await api.put('$_base/id-card', body: {'frontFileId': frontFileId, 'backFileId': backFileId}))!);

  Future<Verification> saveDetails({
    required String rollName,
    required String stateBarCouncil,
    required String enrolmentNo,
    required String primaryCourtId,
    required String barAssociation,
    required List<String> practiceAreas,
  }) async =>
      Verification.fromJson((await api.put('$_base/details', body: {
        'rollName': rollName.trim(),
        'stateBarCouncil': stateBarCouncil,
        'enrolmentNo': enrolmentNo.trim(),
        'primaryCourtId': primaryCourtId,
        'barAssociation': barAssociation.trim(),
        'practiceAreas': practiceAreas,
      }))!);

  String? _submitKey;

  /// Submit for review. One key per tap: a retry of the same tap reuses it,
  /// so a double tap or lost answer never submits twice. Then refreshes
  /// `GET /v1/me` so the new status shows everywhere.
  Future<Verification> submit() async {
    final key = _submitKey ??= const Uuid().v4();
    final Map<String, dynamic>? j;
    try {
      j = await api.post('$_base/submit', auth: true, headers: {'Idempotency-Key': key});
    } on ApiException catch (e) {
      // Keep the key only when we don't know whether the server got it.
      if (!e.isNetwork && e.code != 'IDEMPOTENCY_IN_PROGRESS') _submitKey = null;
      rethrow;
    }
    _submitKey = null;
    final v = Verification.fromJson(j!);
    await MeService.instance.refreshQuietly();
    return v;
  }

  /// Forget the submit key after a definite failure, so the next tap is new.
  void resetSubmit() => _submitKey = null;

  /// Active courts A→Z, matching [q] against name, district or state.
  Future<(List<Court>, String?)> courts({String? q, String? cursor, int limit = 20}) async {
    final j = (await api.get('/v1/courts', query: {'q': q?.trim(), 'cursor': cursor, 'limit': '$limit'}))!;
    final items = [for (final c in (j['items'] as List? ?? const [])) Court.fromJson((c as Map).cast<String, dynamic>())];
    for (final c in items) {
      courtNames[c.id] = c.name;
    }
    return (items, j['nextCursor'] as String?);
  }

  DigitalId? lastDigitalId;

  /// 403 `ADVOCATE_NOT_VERIFIED` until approved; 404 while it's being prepared.
  Future<DigitalId> digitalId() async => lastDigitalId = DigitalId.fromJson((await api.get('/v1/advocates/me/digital-id'))!);
}
