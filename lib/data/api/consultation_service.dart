import 'api_client.dart';
import 'demo_backend.dart';
import 'json.dart';

/// How the client would like to talk (`preferredMode`).
const preferredModes = <String, String>{'in_person': 'In person', 'call': 'Call', 'video': 'Video', 'chat': 'Chat'};

String preferredModeLabel(String? m) => preferredModes[m] ?? 'Any';

String consultationStatusLabel(String s) => switch (s) {
      'pending' => 'Waiting for reply',
      'proposed' => 'Time proposed',
      'accepted' => 'Accepted',
      'declined' => 'Declined',
      'withdrawn' => 'Withdrawn',
      'expired' => 'Expired',
      'cancelled' => 'Cancelled',
      'completed' => 'Completed',
      'no_show' => 'Missed',
      _ => 'Consultation',
    };

class ConsultationPerson {
  const ConsultationPerson({this.id, required this.name, this.photoUrl, this.area});

  /// null when the account was deleted.
  final String? id;
  final String name;
  final String? photoUrl;

  /// Advocates only.
  final String? area;

  factory ConsultationPerson.fromJson(Map<String, dynamic>? j) =>
      ConsultationPerson(id: jStr(j?['id']), name: jStr(j?['name']) ?? 'Deleted user', photoUrl: jStr(j?['photoUrl']), area: jStr(j?['area']));
}

/// An open proposal to move a booked consultation. The booked time stays
/// until the other side confirms.
class ConsultationReschedule {
  const ConsultationReschedule({required this.startsAt, required this.durationMin, required this.mode, this.place, required this.byAdvocate});
  final DateTime startsAt;
  final int durationMin;
  final String mode;
  final String? place;
  final bool byAdvocate;

  static ConsultationReschedule? fromJson(Object? v) {
    final j = jMap(v);
    final at = jTime(j?['startsAt']);
    if (j == null || at == null) return null;
    return ConsultationReschedule(startsAt: at, durationMin: jInt(j['durationMin']) ?? 30, mode: '${j['mode'] ?? 'in_person'}', place: jStr(j['place']), byAdvocate: j['proposedBy'] == 'advocate');
  }
}

class Consultation {
  const Consultation({
    required this.id,
    required this.status,
    required this.matterType,
    this.description,
    this.preferredMode,
    this.preferredAt,
    this.startsAt,
    this.durationMin,
    this.mode,
    this.place,
    this.expiresAt,
    required this.client,
    required this.advocate,
    this.distanceKm,
    this.chatThreadId,
    this.leadId,
    this.declineReason,
    this.endReason,
    this.endedBy,
    this.videoAvailable = false,
    required this.createdAt,
    this.reschedule,
  });

  final String id;

  /// pending, proposed, accepted, declined, withdrawn, expired, cancelled,
  /// completed, no_show
  final String status;
  final String matterType;
  final String? description;
  final String? preferredMode;
  final DateTime? preferredAt;

  /// Proposed or booked time; null when accepted without a time.
  final DateTime? startsAt;
  final int? durationMin;
  final String? mode;
  final String? place;
  final DateTime? expiresAt;
  final ConsultationPerson client;
  final ConsultationPerson advocate;
  final double? distanceKm;

  /// The chat opened on accept: show "Chat" only when set.
  final String? chatThreadId;

  /// Advocates only.
  final String? leadId;
  final String? declineReason;
  final String? endReason;

  /// client, advocate or system
  final String? endedBy;
  final bool videoAvailable;
  final DateTime createdAt;
  final ConsultationReschedule? reschedule;

  bool get pending => status == 'pending';
  bool get proposed => status == 'proposed';
  bool get accepted => status == 'accepted';
  bool get open => pending || proposed || accepted;
  bool get booked => accepted && startsAt != null;
  bool get started => startsAt != null && !startsAt!.isAfter(DateTime.now());

  factory Consultation.fromJson(Map<String, dynamic> j) => Consultation(
        id: '${j['id']}',
        status: '${j['status'] ?? 'pending'}',
        matterType: '${j['matterType'] ?? 'other'}',
        description: jStr(j['description']),
        preferredMode: jStr(j['preferredMode']),
        preferredAt: jTime(j['preferredAt']),
        startsAt: jTime(j['startsAt']),
        durationMin: jInt(j['durationMin']),
        mode: jStr(j['mode']),
        place: jStr(j['place']),
        expiresAt: jTime(j['expiresAt']),
        client: ConsultationPerson.fromJson(jMap(j['client'])),
        advocate: ConsultationPerson.fromJson(jMap(j['advocate'])),
        distanceKm: jNum(j['distanceKm']),
        chatThreadId: jStr(j['chatThreadId']),
        leadId: jStr(j['leadId']),
        declineReason: jStr(j['declineReason']),
        endReason: jStr(j['endReason']),
        endedBy: jStr(j['endedBy']),
        videoAvailable: j['videoAvailable'] == true,
        createdAt: jTime(j['createdAt']) ?? DateTime.now(),
        reschedule: ConsultationReschedule.fromJson(j['reschedule']),
      );
}

/// Modules 15a / 15b: consultation requests and bookings, both sides.
class ConsultationService {
  ConsultationService._();
  static final instance = ConsultationService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  static const _path = '/v1/consultations';

  /// [status]: open, pending, proposed, accepted, ended, all.
  Future<(List<Consultation>, String?)> list({String status = 'open', String? cursor, int limit = 20}) async {
    final j = await api.get(_path, query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) Consultation.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<Consultation> get(String id) async => Consultation.fromJson((await api.get('$_path/$id'))!);

  /// Clients only. 409 `CONSULTATION_ALREADY_OPEN` carries the open one in
  /// `details.consultation`.
  Future<Consultation> request({required String advocateId, required String matterType, required String description, required String preferredMode, DateTime? preferredAt, double? lat, double? lng}) async =>
      Consultation.fromJson((await api.create(_path, body: {
        'advocateId': advocateId,
        'matterType': matterType,
        'description': description.trim(),
        'preferredMode': preferredMode,
        'preferredAt': ?preferredAt?.toUtc().toIso8601String(),
        if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
      }))!);

  Future<Consultation> _act(String id, String action, [Map<String, Object?> body = const {}]) async => Consultation.fromJson((await api.post('$_path/$id/$action', auth: true, body: body))!);

  static Map<String, Object?> _slot(DateTime? startsAt, int? durationMin, String? mode, String? place) => {
        'startsAt': ?startsAt?.toUtc().toIso8601String(),
        'durationMin': ?durationMin,
        'mode': ?mode,
        'place': ?trimmed(place),
      };

  /// Without [startsAt]: accepted, time to be agreed later. With it: booked.
  Future<Consultation> accept(String id, {DateTime? startsAt, int? durationMin, String? mode, String? place}) =>
      _act(id, 'accept', startsAt == null ? const {} : _slot(startsAt, durationMin, mode, place));

  Future<Consultation> propose(String id, {required DateTime startsAt, required int durationMin, required String mode, String? place}) => _act(id, 'propose', _slot(startsAt, durationMin, mode, place));

  Future<Consultation> decline(String id, {String? reason}) => _act(id, 'decline', {'reason': ?trimmed(reason)});
  Future<Consultation> confirm(String id) => _act(id, 'confirm');
  Future<Consultation> withdraw(String id, {String? reason}) => _act(id, 'withdraw', {'reason': ?trimmed(reason)});

  Future<Consultation> reschedule(String id, {required DateTime startsAt, int? durationMin, String? mode, String? place}) => _act(id, 'reschedule', _slot(startsAt, durationMin, mode, place));
  Future<Consultation> confirmReschedule(String id) => _act(id, 'reschedule/confirm');
  Future<Consultation> rejectReschedule(String id) => _act(id, 'reschedule/reject');

  /// Either side, before the start.
  Future<Consultation> cancel(String id, {String? reason}) => _act(id, 'cancel', {'reason': ?trimmed(reason)});

  /// Advocate, after the start.
  Future<Consultation> complete(String id) => _act(id, 'complete');
  Future<Consultation> noShow(String id) => _act(id, 'no-show');
}
