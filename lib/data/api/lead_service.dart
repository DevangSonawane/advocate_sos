import 'api_client.dart';
import 'demo_backend.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, [String key = 'items']) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Pipeline order. `retained` is final; `closed` can be reopened.
const leadStages = ['new', 'contacted', 'consultation', 'quoted', 'retained', 'closed'];

/// The open stages (what `stage=open` returns).
const openLeadStages = ['new', 'contacted', 'consultation', 'quoted'];

String leadStageLabel(String s) => switch (s) {
      'new' => 'New',
      'contacted' => 'Contacted',
      'consultation' => 'Consultation',
      'quoted' => 'Fee quoted',
      'retained' => 'Retained',
      'closed' => 'Closed',
      _ => s,
    };

/// Sources the app may set (`client_app` is set by the server).
const leadSources = <String, String>{
  'walk_in': 'Walk-in',
  'referral': 'Referral',
  'phone_call': 'Phone call',
  'network': 'Network',
  'other': 'Other',
};

String leadSourceLabel(String s) => s == 'client_app' ? 'Advo360 client app' : (leadSources[s] ?? s);

/// Reasons a lead can be closed by hand (`referred` only through Refer).
const leadCloseReasons = <String, String>{
  'not_a_fit': 'Not a fit',
  'lost': 'Lost',
  'duplicate': 'Duplicate',
  'other': 'Other',
};

String leadClosedLabel(String? r) => r == 'referred' ? 'Referred' : (leadCloseReasons[r] ?? 'Closed');

const consultationModes = <String, String>{'in_person': 'In person', 'call': 'Call', 'video': 'Video'};

class Lead {
  const Lead({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.matterType,
    this.area,
    required this.source,
    this.sourceDetail,
    this.enquiry,
    required this.stage,
    this.nextStep,
    this.feeQuotedPaise,
    this.consultationAt,
    this.consultationMode,
    this.followUpAt,
    this.caseId,
    this.closedReason,
    required this.receivedAt,
    this.updatedAt,
    this.deletedAt,
    this.openRequestId,
    this.activities = const [],
  });
  final String id;
  final String name;

  /// `+91…`
  final String? phone;
  final String? email;
  final String? matterType;
  final String? area;
  final String source;
  final String? sourceDetail;
  final String? enquiry;

  /// new, contacted, consultation, quoted, retained, closed
  final String stage;

  /// Ready-made line to show under the name.
  final String? nextStep;
  final int? feeQuotedPaise;
  final DateTime? consultationAt;
  final String? consultationMode;
  final DateTime? followUpAt;
  final String? caseId;
  final String? closedReason;
  final DateTime receivedAt;
  final DateTime? updatedAt;

  /// Set only in Recently deleted.
  final DateTime? deletedAt;

  /// Set when the lead came from an open client request I accepted.
  final String? openRequestId;

  /// Only on `GET /v1/leads/{id}`, newest first.
  final List<LeadActivity> activities;

  bool get isOpen => openLeadStages.contains(stage);
  bool get retained => stage == 'retained';
  bool get closed => stage == 'closed';

  /// "Deletes forever on" = deletedAt + 30 days.
  DateTime? get purgeAt => deletedAt?.add(const Duration(days: 30));

  String get sourceText => [leadSourceLabel(source), if (sourceDetail != null && sourceDetail!.isNotEmpty) sourceDetail].join(' · ');

  factory Lead.fromJson(Map<String, dynamic> j, {List<LeadActivity>? activities}) => Lead(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        matterType: j['matterType'] as String?,
        area: j['area'] as String?,
        source: '${j['source'] ?? 'other'}',
        sourceDetail: j['sourceDetail'] as String?,
        enquiry: j['enquiry'] as String?,
        stage: '${j['stage'] ?? 'new'}',
        nextStep: j['nextStep'] as String?,
        feeQuotedPaise: (j['feeQuotedPaise'] as num?)?.toInt(),
        consultationAt: _time(j['consultationAt']),
        consultationMode: j['consultationMode'] as String?,
        followUpAt: _time(j['followUpAt']),
        caseId: j['caseId'] as String?,
        closedReason: j['closedReason'] as String?,
        receivedAt: _time(j['receivedAt']) ?? DateTime.now(),
        updatedAt: _time(j['updatedAt']),
        deletedAt: _time(j['deletedAt']),
        openRequestId: j['openRequestId'] as String?,
        activities: activities ?? [for (final a in _items(j, 'activities')) LeadActivity.fromJson(a)],
      );
}

class LeadActivity {
  const LeadActivity({required this.id, required this.kind, this.text, this.data = const {}, this.actorId, required this.at});
  final String id;

  /// created, called, whatsapp, chat, note, stage_changed, consultation_booked,
  /// quote_sent, reminder_set, converted, referred, closed, reopened
  final String kind;
  final String? text;
  final Map<String, dynamic> data;
  final String? actorId;
  final DateTime at;

  factory LeadActivity.fromJson(Map<String, dynamic> j) => LeadActivity(
        id: '${j['id']}',
        kind: '${j['kind']}',
        text: j['text'] as String?,
        data: _map(j['data']) ?? const {},
        actorId: j['actorId'] as String?,
        at: _time(j['at']) ?? DateTime.now(),
      );
}

/// `GET /v1/leads/summary`.
class LeadSummary {
  const LeadSummary({this.open = 0, this.retained = 0, this.feesQuotedPaise = 0, this.byStage = const {}});
  final int open;
  final int retained;

  /// Total quoted on leads that are now in `quoted`.
  final int feesQuotedPaise;
  final Map<String, int> byStage;

  factory LeadSummary.fromJson(Map<String, dynamic> j) => LeadSummary(
        open: (j['open'] as num?)?.toInt() ?? 0,
        retained: (j['retained'] as num?)?.toInt() ?? 0,
        feesQuotedPaise: (j['feesQuotedPaise'] as num?)?.toInt() ?? 0,
        byStage: {for (final e in (_map(j['byStage']) ?? const {}).entries) e.key: (e.value as num).toInt()},
      );
}

/// Module 12: Leads. Verified advocates only; each sees only their own.
class LeadService {
  LeadService._();
  static final instance = LeadService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after every change, so the list and the diary reload.
  int version = 0;
  T _changed<T>(T v) {
    version++;
    return v;
  }

  /// [stage]: open (default), all, or one stage. [deleted]: Recently deleted
  /// (default stage there is `all`). [q] 2–80 chars. [origin]: direct or
  /// open_request.
  Future<(List<Lead>, String?)> list({String? stage, String? q, String? source, String? matterType, String? origin, bool deleted = false, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/leads', query: {
      'stage': stage,
      'q': (q?.trim().length ?? 0) >= 2 ? q!.trim() : null,
      'source': source,
      'matterType': matterType,
      'origin': origin,
      'deleted': deleted ? 'true' : null,
      'cursor': cursor,
      'limit': '$limit',
    });
    return ([for (final i in _items(j)) Lead.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<LeadSummary> summary() async => LeadSummary.fromJson((await api.get('/v1/leads/summary'))!);

  Future<Lead> lead(String id) async => Lead.fromJson((await api.get('/v1/leads/$id'))!);

  Future<Lead> add({required String name, required String source, String? phone, String? email, String? matterType, String? area, String? sourceDetail, String? enquiry}) async {
    String? t(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    return _changed(Lead.fromJson((await api.create('/v1/leads', body: {
      'name': name.trim(),
      'source': source,
      'phone': ?t(phone)?.replaceAll(' ', ''),
      'email': ?t(email),
      'matterType': ?matterType,
      'area': ?t(area),
      'sourceDetail': ?t(sourceDetail),
      'enquiry': ?t(enquiry),
    }))!));
  }

  /// Any create field except `source`; `null` clears. Stage isn't changed here.
  Future<Lead> update(String id, Map<String, Object?> fields) async => _changed(Lead.fromJson((await api.patch('/v1/leads/$id', body: fields))!));

  /// [kind]: called, whatsapp, chat, note ([text] required for note). A
  /// call / WhatsApp / chat on a new lead moves it to contacted.
  Future<LeadActivity> log(String id, String kind, {String? text}) async =>
      _changed(LeadActivity.fromJson((await api.post('/v1/leads/$id/activities', auth: true, body: {'kind': kind, if (text != null && text.trim().isNotEmpty) 'text': text.trim()}))!));

  /// [at] future, within a year; null clears. Open leads only.
  Future<Lead> setReminder(String id, String? at) async => _changed(Lead.fromJson((await api.post('/v1/leads/$id/reminder', auth: true, body: {'at': at}))!));

  /// Books (or moves) the consultation and adds a diary appointment.
  Future<Lead> bookConsultation(String id, {required String startsAt, required int durationMin, required String mode, String? place}) async =>
      _changed(Lead.fromJson((await api.create('/v1/leads/$id/consultation', body: {
        'startsAt': startsAt,
        'durationMin': durationMin,
        'mode': mode,
        if (place != null && place.trim().isNotEmpty) 'place': place.trim(),
      }))!));

  /// Moves to quoted; send again while quoted to change the amount.
  Future<Lead> quote(String id, int amountPaise, {String? note}) async =>
      _changed(Lead.fromJson((await api.post('/v1/leads/$id/quote', auth: true, body: {'amountPaise': amountPaise, if (note != null && note.trim().isNotEmpty) 'note': note.trim()}))!));

  /// Creates a case with the lead as the client; the lead becomes retained.
  /// `clientLinked`: the case is now linked to the client's own account (the
  /// lead came from their consultation request).
  Future<(String caseId, Lead lead, bool clientLinked)> convert(String id, {String? title, String? caseType, String? courtId}) async {
    final j = (await api.create('/v1/leads/$id/convert', body: {
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      'caseType': ?caseType,
      'courtId': ?courtId,
    }))!;
    return ('${j['caseId']}', _changed(Lead.fromJson(_map(j['lead'])!)), j['clientLinked'] == true);
  }

  /// `contacted` (mark contacted / reopen) or `closed` with a [reason].
  Future<Lead> setStage(String id, String stage, {String? reason}) async => _changed(Lead.fromJson((await api.post('/v1/leads/$id/stage', auth: true, body: {'stage': stage, 'reason': ?reason}))!));

  /// To a verified advocate, never yourself. Your lead closes as referred.
  /// 409 `LEAD_HAS_CONSULTATION` (details: consultationId, status) while the
  /// client's consultation is still live.
  Future<Lead> refer(String id, String advocateId, {String? note}) async =>
      _changed(Lead.fromJson((await api.create('/v1/leads/$id/refer', body: {'advocateId': advocateId, if (note != null && note.trim().isNotEmpty) 'note': note.trim()}))!));

  /// Soft delete for 30 days (keep the id for Undo).
  Future<void> delete(String id) async {
    await api.delete('/v1/leads/$id');
    version++;
  }

  Future<Lead> restore(String id) async => _changed(Lead.fromJson((await api.post('/v1/leads/$id/restore', auth: true))!));
}
