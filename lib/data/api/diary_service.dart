import 'api_client.dart';
import 'court_service.dart';
import 'demo_backend.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, String key) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];

/// The longest range `GET /v1/diary` accepts, both days included.
const diaryMaxDays = 92;

/// Reminder choices (minutes before). The API takes 0–10080, at most 3.
const remindChoices = <int, String>{0: 'At the time', 15: '15 min before', 60: '1 hour before', 1440: '1 day before', 10080: '7 days before'};

String remindLabel(int m) => remindChoices[m] ?? (m % 1440 == 0 ? '${m ~/ 1440} days before' : (m % 60 == 0 ? '${m ~/ 60} h before' : '$m min before'));

class DiaryCaseRef {
  const DiaryCaseRef({required this.id, required this.title, this.caseNo});
  final String id;
  final String title;
  final String? caseNo;

  static DiaryCaseRef? fromJson(Object? v) {
    final j = _map(v);
    return j == null ? null : DiaryCaseRef(id: '${j['id']}', title: '${j['title']}', caseNo: j['caseNo'] as String?);
  }
}

class DiaryHearing {
  const DiaryHearing({this.purpose, this.courtroom, this.itemNo, this.outcome, this.status = 'upcoming', this.court});
  final String? purpose;
  final String? courtroom;
  final int? itemNo;
  final String? outcome;

  /// done | overdue | today | upcoming
  final String status;
  final CourtRef? court;

  static String statusLabel(String s) => switch (s) { 'done' => 'Done', 'overdue' => 'Update outcome', 'today' => 'Today', _ => 'Upcoming' };

  static DiaryHearing? fromJson(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    return DiaryHearing(
      purpose: j['purpose'] as String?,
      courtroom: j['courtroom'] as String?,
      itemNo: (j['itemNo'] as num?)?.toInt(),
      outcome: j['outcome'] as String?,
      status: '${j['status'] ?? 'upcoming'}',
      court: CourtRef.fromJson(j['court']),
    );
  }
}

class DiaryHoliday {
  const DiaryHoliday({this.holidayKind = 'holiday', this.scope = 'national', this.state, this.appliesTo = 'all', this.filingOpen, this.courts = const []});
  final String holidayKind;
  final String scope;
  final String? state;
  final String appliesTo;
  final bool? filingOpen;

  /// Which of my courts it applies to.
  final List<CourtRef> courts;

  static DiaryHoliday? fromJson(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    return DiaryHoliday(
      holidayKind: '${j['holidayKind'] ?? 'holiday'}',
      scope: '${j['scope'] ?? 'national'}',
      state: j['state'] as String?,
      appliesTo: '${j['appliesTo'] ?? 'all'}',
      filingOpen: j['filingOpen'] as bool?,
      courts: [for (final c in (j['courts'] as List? ?? const [])) ?CourtRef.fromJson(c)],
    );
  }
}

/// One item of `GET /v1/diary` and `/v1/diary/today`. Every item has the
/// same shape; only the part for its [kind] is set.
class DiaryItem {
  const DiaryItem({
    required this.kind,
    required this.id,
    required this.date,
    required this.startsAt,
    this.allDay = false,
    this.endDate,
    required this.title,
    this.durationMin,
    this.place,
    this.note,
    this.caseRef,
    this.hearing,
    this.remindBeforeMin,
    this.limitationCalcId,
    this.leadId,
    this.noteId,
    this.holiday,
  });

  /// hearing | appointment | reminder | holiday
  final String kind;

  /// Hearing id for hearings, entry id for appointments and reminders.
  final String id;

  /// The India day: place the item on the calendar by this, never by
  /// [startsAt].
  final String date;

  /// UTC. All-day items carry midnight IST.
  final DateTime startsAt;
  final bool allDay;

  /// Vacations; may start before the range asked for.
  final String? endDate;
  final String title;
  final int? durationMin;
  final String? place;
  final String? note;
  final DiaryCaseRef? caseRef;
  final DiaryHearing? hearing;

  /// Set for appointments and reminders (the `event` part).
  final List<int>? remindBeforeMin;

  /// Set for a saved limitation calculation's "Last date" entry: open the
  /// calculation; no edit or delete here.
  final String? limitationCalcId;

  /// Set on a lead's follow-up / consultation (opens the lead).
  final String? leadId;

  /// Set on a note's reminder (opens the note).
  final String? noteId;
  final DiaryHoliday? holiday;

  bool get isEvent => kind == 'appointment' || kind == 'reminder';
  bool get isLimitation => limitationCalcId != null;

  /// Covers [ymd] (a vacation spans several days).
  bool on(String ymd) => endDate == null ? date == ymd : (date.compareTo(ymd) <= 0 && endDate!.compareTo(ymd) >= 0);

  static String kindLabel(String k) => switch (k) { 'hearing' => 'Hearing', 'appointment' => 'Appointment', 'reminder' => 'Reminder', 'holiday' => 'Holiday', _ => k };

  factory DiaryItem.fromJson(Map<String, dynamic> j) {
    final ev = _map(j['event']);
    return DiaryItem(
      kind: '${j['kind']}',
      id: '${j['id']}',
      date: '${j['date']}',
      startsAt: DateTime.parse('${j['startsAt']}'),
      allDay: j['allDay'] == true,
      endDate: j['endDate'] as String?,
      title: '${j['title']}',
      durationMin: (j['durationMin'] as num?)?.toInt(),
      place: j['place'] as String?,
      note: j['note'] as String?,
      caseRef: DiaryCaseRef.fromJson(j['case']),
      hearing: DiaryHearing.fromJson(j['hearing']),
      remindBeforeMin: ev == null ? null : [for (final m in (ev['remindBeforeMin'] as List? ?? const [])) (m as num).toInt()],
      limitationCalcId: ev?['limitationCalcId'] as String?,
      leadId: (ev?['leadId'] ?? j['leadId']) as String?,
      noteId: (ev?['noteId'] ?? j['noteId']) as String?,
      holiday: DiaryHoliday.fromJson(j['holiday']),
    );
  }
}

/// `GET /v1/diary/today`. Empty lists = a free day.
class DiaryToday {
  const DiaryToday({required this.date, this.hearings = const [], this.events = const [], this.holidays = const []});
  final String date;

  /// Sorted by court name, then item number.
  final List<DiaryItem> hearings;
  final List<DiaryItem> events;
  final List<DiaryItem> holidays;

  bool get free => hearings.isEmpty && events.isEmpty && holidays.isEmpty;
  List<DiaryItem> get all => [...holidays, ...hearings, ...events];

  factory DiaryToday.fromJson(Map<String, dynamic> j) => DiaryToday(
        date: '${j['date']}',
        hearings: [for (final i in _items(j, 'hearings')) DiaryItem.fromJson(i)],
        events: [for (final i in _items(j, 'events')) DiaryItem.fromJson(i)],
        holidays: [for (final i in _items(j, 'holidays')) DiaryItem.fromJson(i)],
      );
}

/// An appointment or reminder (`/v1/diary/events`).
class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.startsAt,
    this.durationMin,
    this.place,
    this.note,
    this.caseRef,
    this.remindBeforeMin = const [],
    this.limitationCalcId,
    this.leadId,
    this.noteId,
  });
  final String id;

  /// appointment | reminder (can't change later)
  final String kind;
  final String title;
  final DateTime startsAt;
  final int? durationMin;
  final String? place;
  final String? note;
  final DiaryCaseRef? caseRef;
  final List<int> remindBeforeMin;
  final String? limitationCalcId;

  /// Set on a lead's follow-up / consultation (opens the lead).
  final String? leadId;

  /// Set on a note's reminder (opens the note).
  final String? noteId;

  factory DiaryEntry.fromJson(Map<String, dynamic> j) => DiaryEntry(
        id: '${j['id']}',
        kind: '${j['kind']}',
        title: '${j['title']}',
        startsAt: DateTime.parse('${j['startsAt']}'),
        durationMin: (j['durationMin'] as num?)?.toInt(),
        place: j['place'] as String?,
        note: j['note'] as String?,
        caseRef: DiaryCaseRef.fromJson(j['case']),
        remindBeforeMin: [for (final m in (j['remindBeforeMin'] as List? ?? const [])) (m as num).toInt()],
        limitationCalcId: j['limitationCalcId'] as String?,
        leadId: j['leadId'] as String?,
        noteId: j['noteId'] as String?,
      );
}

/// Module 7: the diary. Advocates only.
class DiaryService {
  DiaryService._();
  static final instance = DiaryService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after every change.
  int version = 0;

  /// Hearings, appointments, reminders and holidays between two India days
  /// (both included, at most [diaryMaxDays]). Longer ranges are refused here,
  /// before any request.
  Future<List<DiaryItem>> range({required String from, required String to, List<String> kinds = const [], String? caseId}) async {
    final days = DateTime.parse(to).difference(DateTime.parse(from)).inDays + 1;
    if (days > diaryMaxDays || days < 1) throw ArgumentError('Diary range must be 1–$diaryMaxDays days (got $days).');
    final j = await api.get('/v1/diary', query: {'from': from, 'to': to, 'kind': kinds.isEmpty ? null : kinds.join(','), 'caseId': caseId});
    return [for (final i in _items(j, 'items')) DiaryItem.fromJson(i)];
  }

  Future<DiaryToday> today() async => DiaryToday.fromJson((await api.get('/v1/diary/today'))!);

  /// [startsAt] with its offset (`2027-01-20T10:30:00+05:30`). Left out,
  /// [remindBeforeMin] defaults on the server to `[0]` (reminder) or `[60]`
  /// (appointment); `[]` = no reminder.
  Future<DiaryEntry> add({
    required String kind,
    required String title,
    required String startsAt,
    int? durationMin,
    String? place,
    String? note,
    String? caseId,
    List<int>? remindBeforeMin,
  }) async {
    final e = DiaryEntry.fromJson((await api.create('/v1/diary/events', body: {
      'kind': kind,
      'title': title.trim(),
      'startsAt': startsAt,
      'durationMin': ?durationMin,
      if (place != null && place.trim().isNotEmpty) 'place': place.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'caseId': ?caseId,
      'remindBeforeMin': ?remindBeforeMin,
    }))!);
    version++;
    return e;
  }

  Future<DiaryEntry> entry(String id) async => DiaryEntry.fromJson((await api.get('/v1/diary/events/$id'))!);

  /// Any field but `kind`; `null` clears.
  Future<DiaryEntry> update(String id, Map<String, Object?> fields) async {
    final e = DiaryEntry.fromJson((await api.patch('/v1/diary/events/$id', body: fields))!);
    version++;
    return e;
  }

  /// Its reminders are cancelled too.
  Future<void> delete(String id) async {
    await api.delete('/v1/diary/events/$id');
    version++;
  }
}
