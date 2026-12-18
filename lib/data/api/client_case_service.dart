import 'api_client.dart';
import 'demo_backend.dart';
import 'json.dart';

/// The advocate on a client's case or home.
class ClientAdvocate {
  const ClientAdvocate({required this.id, required this.name, this.photoUrl, this.chatThreadId});
  final String id;
  final String name;
  final String? photoUrl;

  /// Set on the home only: show "Chat" when it is not null.
  final String? chatThreadId;

  static ClientAdvocate? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : ClientAdvocate(id: '${j['id'] ?? ''}', name: jStr(j['name']) ?? 'Advocate', photoUrl: jStr(j['photoUrl']), chatThreadId: jStr(j['chatThreadId']));
  }
}

class ClientDocument {
  const ClientDocument({required this.id, required this.caseId, required this.name, this.kind = 'document', this.folder, this.sizeBytes = 0, this.pages, required this.fileId, this.createdAt});
  final String id;
  final String caseId;
  final String name;
  final String kind;
  final String? folder;
  final int sizeBytes;
  final int? pages;
  final String fileId;
  final DateTime? createdAt;

  factory ClientDocument.fromJson(Map<String, dynamic> j) => ClientDocument(
        id: '${j['id']}',
        caseId: '${j['caseId'] ?? ''}',
        name: '${j['name'] ?? 'Document'}',
        kind: '${j['kind'] ?? 'document'}',
        folder: jStr(j['folder']),
        sizeBytes: jInt(j['sizeBytes']) ?? 0,
        pages: jInt(j['pages']),
        fileId: '${j['fileId'] ?? ''}',
        createdAt: jTime(j['createdAt']),
      );
}

class ClientNextHearing {
  const ClientNextHearing({required this.caseId, required this.caseTitle, required this.date, this.purpose, this.courtroom, this.court});
  final String caseId;
  final String caseTitle;

  /// `YYYY-MM-DD`
  final String date;
  final String? purpose;
  final String? courtroom;
  final String? court;

  static ClientNextHearing? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    return ClientNextHearing(caseId: '${j['caseId']}', caseTitle: '${j['caseTitle'] ?? ''}', date: '${j['date']}', purpose: jStr(j['purpose']), courtroom: jStr(j['courtroom']), court: jStr(jMap(j['court'])?['name']));
  }
}

/// `GET /v1/client/home`.
class ClientHomeData {
  const ClientHomeData({this.nextHearing, this.advocates = const [], this.documentCount = 0, this.latestDocuments = const [], this.openRequests = 0});
  final ClientNextHearing? nextHearing;
  final List<ClientAdvocate> advocates;
  final int documentCount;
  final List<ClientDocument> latestDocuments;

  /// Consultation requests that are still open.
  final int openRequests;

  factory ClientHomeData.fromJson(Map<String, dynamic> j) {
    final d = jMap(j['sharedDocuments']);
    return ClientHomeData(
      nextHearing: ClientNextHearing.fromJson(j['nextHearing']),
      advocates: [for (final a in jItems(j, 'advocates')) ClientAdvocate.fromJson(a)!],
      documentCount: jInt(d?['count']) ?? 0,
      latestDocuments: [for (final x in jItems(d, 'latest')) ClientDocument.fromJson(x)],
      openRequests: jInt(j['openRequests']) ?? 0,
    );
  }
}

class ClientHearing {
  const ClientHearing({required this.id, required this.date, this.purpose, this.outcome, this.courtroom, this.itemNo});
  final String id;
  final String date;
  final String? purpose;
  final String? outcome;
  final String? courtroom;
  final int? itemNo;
}

class ClientCaseNote {
  const ClientCaseNote({required this.id, required this.body, this.author, this.createdAt});
  final String id;
  final String body;
  final String? author;
  final DateTime? createdAt;
}

class ClientFee {
  const ClientFee({required this.date, required this.label, required this.amountPaise, required this.received});
  final String date;
  final String label;
  final int amountPaise;
  final bool received;
}

/// null on the case when the advocate doesn't share fees.
class ClientFees {
  const ClientFees({this.items = const [], this.totalPaise = 0, this.receivedPaise = 0});
  final List<ClientFee> items;
  final int totalPaise;
  final int receivedPaise;

  static ClientFees? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    return ClientFees(
      items: [for (final f in jItems(j)) ClientFee(date: '${f['date']}', label: '${f['label'] ?? ''}', amountPaise: jInt(f['amountPaise']) ?? 0, received: f['received'] == true)],
      totalPaise: jInt(j['totalPaise']) ?? 0,
      receivedPaise: jInt(j['receivedPaise']) ?? 0,
    );
  }
}

/// A case an advocate shares with me (list item; the detail adds the lists).
class ClientCase {
  const ClientCase({
    required this.id,
    required this.title,
    this.caseNo,
    this.cnr,
    this.caseType,
    this.stage,
    this.court,
    this.courtroom,
    this.judge,
    this.opponent,
    this.filedOn,
    this.nextHearingOn,
    this.disposed = false,
    this.advocate,
    this.hearings = const [],
    this.notes = const [],
    this.fees,
    this.documentCount = 0,
  });
  final String id;
  final String title;
  final String? caseNo;
  final String? cnr;
  final String? caseType;
  final String? stage;
  final String? court;
  final String? courtroom;
  final String? judge;
  final String? opponent;
  final String? filedOn;
  final String? nextHearingOn;
  final bool disposed;
  final ClientAdvocate? advocate;
  final List<ClientHearing> hearings;
  final List<ClientCaseNote> notes;
  final ClientFees? fees;
  final int documentCount;

  factory ClientCase.fromJson(Map<String, dynamic> j) => ClientCase(
        id: '${j['id']}',
        title: '${j['title'] ?? ''}',
        caseNo: jStr(j['caseNo']),
        cnr: jStr(j['cnr']),
        caseType: jStr(j['caseType']),
        stage: jStr(j['stage']),
        court: jStr(jMap(j['court'])?['name']),
        courtroom: jStr(j['courtroom']),
        judge: jStr(j['judge']),
        opponent: jStr(j['opponent']),
        filedOn: jStr(j['filedOn']),
        nextHearingOn: jStr(j['nextHearingOn']),
        disposed: j['disposed'] == true,
        advocate: ClientAdvocate.fromJson(j['advocate']),
        hearings: [
          for (final h in jItems(j, 'hearings'))
            ClientHearing(id: '${h['id']}', date: '${h['date']}', purpose: jStr(h['purpose']), outcome: jStr(h['outcome']), courtroom: jStr(h['courtroom']), itemNo: jInt(h['itemNo'])),
        ],
        notes: [for (final n in jItems(j, 'notes')) ClientCaseNote(id: '${n['id']}', body: '${n['body'] ?? ''}', author: jStr(jMap(n['author'])?['name']), createdAt: jTime(n['createdAt']))],
        fees: ClientFees.fromJson(j['fees']),
        documentCount: jInt(j['documentCount']) ?? 0,
      );
}

/// Module 15c: what a client sees. A case that is no longer shared is 404:
/// drop it from the list.
class ClientCaseService {
  ClientCaseService._();
  static final instance = ClientCaseService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  Future<ClientHomeData> home() async => ClientHomeData.fromJson((await api.get('/v1/client/home'))!);

  /// [status]: active, disposed, all.
  Future<(List<ClientCase>, String?)> cases({String status = 'active', String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/client/cases', query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) ClientCase.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<ClientCase> get(String id) async => ClientCase.fromJson((await api.get('/v1/client/cases/$id'))!);

  /// Shared documents of one case, or of every case.
  Future<(List<ClientDocument>, String?)> documents({String? caseId, String? cursor, int limit = 20}) async {
    final j = await api.get(caseId == null ? '/v1/client/documents' : '/v1/client/cases/$caseId/documents', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) ClientDocument.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// The client leaves the case (it disappears from their app).
  Future<void> leave(String id) => api.delete('/v1/client/cases/$id/link');

  /// The advocate removes the client's access.
  Future<void> unlinkClient(String caseId) => api.delete('/v1/cases/$caseId/client-link');
}
