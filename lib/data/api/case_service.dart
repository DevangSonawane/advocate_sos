import 'api_client.dart';
import 'court_service.dart';
import 'demo_backend.dart';

/// Case `type` → label.
const caseTypes = <String, String>{
  'civil': 'Civil',
  'criminal': 'Criminal',
  'family': 'Family',
  'property': 'Property',
  'consumer': 'Consumer',
  'labour': 'Labour',
  'other': 'Other',
};

String caseTypeLabel(String? t) => caseTypes[t] ?? 'Case';

/// The server's CNR clean-up: spaces and dashes removed, upper-cased.
/// `MHPU01-001187-2025` → `MHPU010011872025`.
String normaliseCnr(String s) => s.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();

/// Exactly 16 letters or digits after clean-up.
bool cnrValid(String s) => RegExp(r'^[A-Z0-9]{16}$').hasMatch(normaliseCnr(s));

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v');
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, [String key = 'items']) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];

/// A page of a list: `{ items, nextCursor }`.
class Page<T> {
  const Page(this.items, this.nextCursor);
  final List<T> items;
  final String? nextCursor;
  bool get last => nextCursor == null;
}

class CaseClient {
  const CaseClient({this.name, this.phone, this.linked = false, this.invitedAt, this.accountId, this.accountName, this.accountPhotoUrl});
  final String? name;

  /// `+91…`
  final String? phone;
  final bool linked;
  final DateTime? invitedAt;

  /// The linked client's own account (case detail only): the case came from
  /// their consultation request. Never a phone or email.
  final String? accountId;
  final String? accountName;
  final String? accountPhotoUrl;

  static CaseClient? fromJson(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    final a = _map(j['account']);
    return CaseClient(
      name: j['name'] as String?,
      phone: j['phone'] as String?,
      linked: j['linked'] == true,
      invitedAt: _time(j['invitedAt']),
      accountId: a?['id'] as String?,
      accountName: a?['name'] as String?,
      accountPhotoUrl: a?['photoUrl'] as String?,
    );
  }
}

/// `nextHearing`: the earliest hearing with no outcome (may be in the past).
class NextHearing {
  const NextHearing(this.date, this.purpose);
  final String date;
  final String? purpose;
}

/// The `Case` object (create, list, PATCH, restore).
class CaseInfo {
  const CaseInfo({
    required this.id,
    required this.title,
    this.caseNo,
    this.cnr,
    this.court,
    this.courtroom,
    this.judge,
    this.type,
    this.act,
    this.stage,
    this.opponent,
    this.filedOn,
    this.nextHearingOn,
    this.nextHearing,
    this.hearingStatus = 'none',
    this.disposed = false,
    this.sharedWithClient = true,
    this.feesSharedWithClient = false,
    this.client,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });
  final String id;
  final String title;
  final String? caseNo;
  final String? cnr;
  final Court? court;
  final String? courtroom;
  final String? judge;
  final String? type;
  final String? act;
  final String? stage;
  final String? opponent;
  final String? filedOn;
  final String? nextHearingOn;
  final NextHearing? nextHearing;

  /// overdue | today | upcoming | none. Worked out by the server in IST;
  /// never in the app.
  final String hearingStatus;
  final bool disposed;
  final bool sharedWithClient;
  final bool feesSharedWithClient;
  final CaseClient? client;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  String get typeLabel => caseTypeLabel(type);
  bool get overdue => hearingStatus == 'overdue';

  /// Bin: restorable until 30 days after [deletedAt].
  DateTime? get restoreUntil => deletedAt?.add(const Duration(days: 30));

  static CaseInfo parse(Map<String, dynamic> j) {
    final nh = _map(j['nextHearing']);
    final court = _map(j['court']);
    return CaseInfo(
      id: '${j['id']}',
      title: '${j['title']}',
      caseNo: j['caseNo'] as String?,
      cnr: j['cnr'] as String?,
      court: court == null ? null : Court.fromJson(court),
      courtroom: j['courtroom'] as String?,
      judge: j['judge'] as String?,
      type: j['type'] as String?,
      act: j['act'] as String?,
      stage: j['stage'] as String?,
      opponent: j['opponent'] as String?,
      filedOn: j['filedOn'] as String?,
      nextHearingOn: j['nextHearingOn'] as String?,
      nextHearing: nh == null ? null : NextHearing('${nh['date']}', nh['purpose'] as String?),
      hearingStatus: '${j['hearingStatus'] ?? 'none'}',
      disposed: j['disposed'] == true,
      sharedWithClient: j['sharedWithClient'] != false,
      feesSharedWithClient: j['feesSharedWithClient'] == true,
      client: CaseClient.fromJson(j['client']),
      createdAt: _time(j['createdAt']),
      updatedAt: _time(j['updatedAt']),
      deletedAt: _time(j['deletedAt']),
    );
  }
}

class HearingItem {
  const HearingItem({required this.id, required this.caseId, required this.date, this.purpose, this.courtroom, this.itemNo, this.outcome, this.fromCourt = false});
  final String id;
  final String caseId;
  final String date;
  final String? purpose;
  final String? courtroom;
  final int? itemNo;
  final String? outcome;

  /// Made from the next court date (`source: court`), not typed by me.
  final bool fromCourt;

  bool get held => outcome != null;

  factory HearingItem.fromJson(Map<String, dynamic> j) => HearingItem(
        id: '${j['id']}',
        caseId: '${j['caseId']}',
        date: '${j['date']}',
        purpose: j['purpose'] as String?,
        courtroom: j['courtroom'] as String?,
        itemNo: (j['itemNo'] as num?)?.toInt(),
        outcome: j['outcome'] as String?,
        fromCourt: j['source'] == 'court',
      );
}

class NoteItem {
  const NoteItem({required this.id, required this.body, this.internal = true, this.authorId, this.authorName, this.createdAt, this.updatedAt});
  final String id;
  final String body;
  final bool internal;
  final String? authorId;
  final String? authorName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory NoteItem.fromJson(Map<String, dynamic> j) {
    final a = _map(j['author']);
    return NoteItem(
      id: '${j['id']}',
      body: '${j['body']}',
      internal: j['internal'] != false,
      authorId: a?['id'] as String?,
      authorName: a?['fullName'] as String?,
      createdAt: _time(j['createdAt']),
      updatedAt: _time(j['updatedAt']),
    );
  }
}

class FeeItem {
  const FeeItem({required this.id, required this.date, required this.label, required this.amountPaise, this.received = false});
  final String id;
  final String date;
  final String label;
  final int amountPaise;
  final bool received;

  factory FeeItem.fromJson(Map<String, dynamic> j) =>
      FeeItem(id: '${j['id']}', date: '${j['date']}', label: '${j['label']}', amountPaise: (j['amountPaise'] as num).toInt(), received: j['received'] == true);
}

class FeeTotals {
  const FeeTotals({this.total = 0, this.received = 0, this.balance = 0});
  final int total;
  final int received;
  final int balance;

  factory FeeTotals.fromJson(Map<String, dynamic>? j) => FeeTotals(
        total: (j?['feeTotalPaise'] as num?)?.toInt() ?? 0,
        received: (j?['feeReceivedPaise'] as num?)?.toInt() ?? 0,
        balance: (j?['feeBalancePaise'] as num?)?.toInt() ?? 0,
      );
}

/// `GET /v1/cases/{id}`: the case plus the latest hearings, notes and fees.
class CaseDetail {
  const CaseDetail({required this.info, this.hearings = const [], this.notes = const [], this.fees = const FeeTotals(), this.documentCount = 0});
  final CaseInfo info;

  /// Up to 50 upcoming (soonest first), then the last 10 past (newest first).
  final List<HearingItem> hearings;

  /// Latest 5.
  final List<NoteItem> notes;
  final FeeTotals fees;
  final int documentCount;

  factory CaseDetail.fromJson(Map<String, dynamic> j) => CaseDetail(
        info: CaseInfo.parse(j),
        hearings: [for (final h in _items(j, 'hearings')) HearingItem.fromJson(h)],
        notes: [for (final n in _items(j, 'notes')) NoteItem.fromJson(n)],
        fees: FeeTotals.fromJson(_map(j['fees'])),
        documentCount: (j['documentCount'] as num?)?.toInt() ?? 0,
      );
}

/// Fields for create or edit. On edit, only the fields in [set] are sent,
/// and a `null` there clears the field.
class CaseInput {
  CaseInput();
  final set = <String, Object?>{};

  void put(String key, Object? value) => set[key] = value is String && value.trim().isEmpty ? null : (value is String ? value.trim() : value);
}

// ───────────────────────────── Documents ─────────────────────────────

const documentFolders = ['Pleadings', 'Orders', 'Evidence', 'Receipts', 'Other'];

const documentAccess = <String, String>{'private': 'Only me', 'client': 'Shared with client', 'evidence': 'Evidence'};

class CaseDocument {
  const CaseDocument({
    required this.id,
    required this.fileId,
    this.caseId,
    required this.name,
    this.kind = 'other',
    this.folder = 'Pleadings',
    this.access = 'private',
    this.pages,
    this.sizeBytes = 0,
    this.mime = '',
    this.scanStatus = 'pending',
    this.createdAt,
  });
  final String id;
  final String fileId;
  final String? caseId;
  final String name;

  /// pdf | img | docx | audio | video | other
  final String kind;
  final String folder;

  /// private | client | evidence
  final String access;
  final int? pages;
  final int sizeBytes;
  final String mime;

  /// pending | clean | infected (scan not active yet: always pending).
  final String scanStatus;
  final DateTime? createdAt;

  factory CaseDocument.fromJson(Map<String, dynamic> j) => CaseDocument(
        id: '${j['id']}',
        fileId: '${j['fileId']}',
        caseId: j['caseId'] as String?,
        name: '${j['name']}',
        kind: '${j['kind'] ?? 'other'}',
        folder: '${j['folder'] ?? 'Pleadings'}',
        access: '${j['access'] ?? 'private'}',
        pages: (j['pages'] as num?)?.toInt(),
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        mime: '${j['mime'] ?? ''}',
        scanStatus: '${j['scanStatus'] ?? 'pending'}',
        createdAt: _time(j['createdAt']),
      );
}

/// `GET /v1/documents`: folder counts, storage and a page of documents.
class DocumentList {
  const DocumentList({this.folders = const {}, this.usedBytes = 0, this.quotaBytes = 5368709120, this.items = const [], this.nextCursor});
  final Map<String, int> folders;
  final int usedBytes;
  final int quotaBytes;
  final List<CaseDocument> items;
  final String? nextCursor;

  factory DocumentList.fromJson(Map<String, dynamic> j) {
    final f = _map(j['folders']) ?? const {};
    final st = _map(j['storage']);
    return DocumentList(
      folders: {for (final e in f.entries) e.key: (e.value as num).toInt()},
      usedBytes: (st?['usedBytes'] as num?)?.toInt() ?? 0,
      quotaBytes: (st?['quotaBytes'] as num?)?.toInt() ?? 5368709120,
      items: [for (final d in _items(j)) CaseDocument.fromJson(d)],
      nextCursor: j['nextCursor'] as String?,
    );
  }
}

/// Module 6: cases, hearings, notes, fees and documents. Advocates only
/// (403 for clients); another advocate's case is always 404.
class CaseService {
  CaseService._();
  static final instance = CaseService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after every change, so lists elsewhere (home, diary) reload.
  int version = 0;
  T _changed<T>(T v) {
    version++;
    return v;
  }

  // ---- Cases ----

  /// [status]: active (default), disposed, all, deleted. [sort]:
  /// `-createdAt` (default) or `nextHearing`.
  Future<Page<CaseInfo>> list({String status = 'active', String? q, String? courtId, String? type, String sort = '-createdAt', String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/cases', query: {
      'status': status,
      'q': q?.trim(),
      'courtId': courtId,
      'type': type,
      'sort': sort,
      'cursor': cursor,
      'limit': '$limit',
    });
    return Page([for (final c in _items(j)) CaseInfo.parse(c)], j?['nextCursor'] as String?);
  }

  Future<CaseInfo> create(CaseInput input) async => _changed(CaseInfo.parse((await api.create('/v1/cases', body: input.set))!));

  Future<CaseDetail> detail(String id) async => CaseDetail.fromJson((await api.get('/v1/cases/$id'))!);

  /// At least one field. `nextHearingOn` adds a hearing on that date.
  Future<CaseInfo> update(String id, Map<String, Object?> fields) async => _changed(CaseInfo.parse((await api.patch('/v1/cases/$id', body: fields))!));

  /// Dispose (`true`) or reopen (`false`), optionally with a new stage.
  Future<CaseInfo> setDisposed(String id, bool disposed, {String? stage}) => update(id, {'disposed': disposed, 'stage': ?stage});

  /// Soft delete: in the bin for 30 days.
  Future<void> delete(String id) async {
    await api.delete('/v1/cases/$id');
    version++;
  }

  Future<CaseInfo> restore(String id) async => _changed(CaseInfo.parse((await api.create('/v1/cases/$id/restore'))!));

  // ---- Hearings ----

  /// [when]: null (all, newest first), `upcoming` (soonest first) or `past`.
  Future<Page<HearingItem>> hearings(String caseId, {String? when, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/cases/$caseId/hearings', query: {'when': when, 'cursor': cursor, 'limit': '$limit'});
    return Page([for (final h in _items(j)) HearingItem.fromJson(h)], j?['nextCursor'] as String?);
  }

  Future<HearingItem> addHearing(String caseId, {required String date, String? purpose, String? courtroom, int? itemNo}) async => _changed(HearingItem.fromJson((await api.create('/v1/cases/$caseId/hearings', body: {
        'date': date,
        if (purpose != null && purpose.trim().isNotEmpty) 'purpose': purpose.trim(),
        if (courtroom != null && courtroom.trim().isNotEmpty) 'courtroom': courtroom.trim(),
        'itemNo': ?itemNo,
      }))!));

  /// Any of date, purpose, courtroom, itemNo, outcome (`null` re-opens).
  Future<HearingItem> updateHearing(String caseId, String hearingId, Map<String, Object?> fields) async =>
      _changed(HearingItem.fromJson((await api.patch('/v1/cases/$caseId/hearings/$hearingId', body: fields))!));

  Future<void> deleteHearing(String caseId, String hearingId) async {
    await api.delete('/v1/cases/$caseId/hearings/$hearingId');
    version++;
  }

  // ---- Notes ----

  Future<Page<NoteItem>> notes(String caseId, {String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/cases/$caseId/notes', query: {'cursor': cursor, 'limit': '$limit'});
    return Page([for (final n in _items(j)) NoteItem.fromJson(n)], j?['nextCursor'] as String?);
  }

  Future<NoteItem> addNote(String caseId, String body, {bool internal = true}) async =>
      NoteItem.fromJson((await api.create('/v1/cases/$caseId/notes', body: {'body': body, 'internal': internal}))!);

  Future<NoteItem> updateNote(String caseId, String noteId, {String? body, bool? internal}) async =>
      NoteItem.fromJson((await api.patch('/v1/cases/$caseId/notes/$noteId', body: {'body': ?body, 'internal': ?internal}))!);

  Future<void> deleteNote(String caseId, String noteId) => api.delete('/v1/cases/$caseId/notes/$noteId');

  // ---- Fees ----

  /// Entries newest first plus the case totals.
  Future<(Page<FeeItem>, FeeTotals)> fees(String caseId, {String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/cases/$caseId/fees', query: {'cursor': cursor, 'limit': '$limit'});
    return (Page([for (final f in _items(j)) FeeItem.fromJson(f)], j?['nextCursor'] as String?), FeeTotals.fromJson(j));
  }

  Future<FeeItem> addFee(String caseId, {required String date, required String label, required int amountPaise, bool received = false}) async =>
      FeeItem.fromJson((await api.create('/v1/cases/$caseId/fees', body: {'date': date, 'label': label.trim(), 'amountPaise': amountPaise, 'received': received}))!);

  Future<FeeItem> updateFee(String caseId, String feeId, Map<String, Object?> fields) async => FeeItem.fromJson((await api.patch('/v1/cases/$caseId/fees/$feeId', body: fields))!);

  Future<void> deleteFee(String caseId, String feeId) => api.delete('/v1/cases/$caseId/fees/$feeId');

  // ---- Documents ----

  /// Vault (no [caseId]) or one case's documents.
  Future<DocumentList> documents({String? caseId, String? folder, String? access, String? cursor, int limit = 20}) async =>
      DocumentList.fromJson((await api.get('/v1/documents', query: {'caseId': caseId, 'folder': folder, 'access': access, 'cursor': cursor, 'limit': '$limit'}))!);

  /// Step 4 of the upload: turn a completed file into a document. One file =
  /// one document (409 `FILE_IN_USE` if reused).
  Future<CaseDocument> addDocument({required String fileId, String? caseId, required String name, String? folder, String? access}) async =>
      _changed(CaseDocument.fromJson((await api.create('/v1/documents', body: {'fileId': fileId, 'caseId': ?caseId, 'name': name.trim(), 'folder': ?folder, 'access': ?access}))!));

  /// Any of name, folder, access, caseId (`null` detaches). `access: client`
  /// without a case → 422 `DOCUMENT_NEEDS_CASE`.
  Future<CaseDocument> updateDocument(String id, Map<String, Object?> fields) async => _changed(CaseDocument.fromJson((await api.patch('/v1/documents/$id', body: fields))!));

  /// Removes the file too and gives the storage back.
  Future<void> deleteDocument(String id) async {
    await api.delete('/v1/documents/$id');
    version++;
  }

  /// A fresh short-lived link: ask each time the file is opened.
  Future<String> documentUrl(String fileId) async => '${(await api.get('/v1/files/$fileId/url'))!['url']}';
}
