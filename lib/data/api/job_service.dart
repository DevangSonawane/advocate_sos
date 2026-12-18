import 'api_client.dart';
import 'chat_service.dart';
import 'court_service.dart';
import 'demo_backend.dart';
import 'json.dart';

const jobKinds = <String, String>{'full_time': 'Full time', 'associate': 'Associate', 'internship': 'Internship'};
const jobWorkModes = <String, String>{'on_site': 'On site', 'hybrid': 'Hybrid', 'remote': 'Remote'};
const jobReportReasons = <String, String>{'spam': 'Spam', 'fake': 'Fake listing', 'offensive': 'Offensive', 'discrimination': 'Discrimination', 'other': 'Something else'};
const resumeVisibilities = <String, String>{'only_me': 'Only me', 'verified': 'Verified advocates', 'everyone': 'Everyone with the link'};

/// Listings close at most this many days ahead.
const jobApplyByMaxDays = 90;

String jobStatusLabel(String s) => switch (s) {
      'pending_review' => 'In review',
      'live' => 'Live',
      'rejected' => 'Needs changes',
      'closed' => 'Closed',
      _ => s,
    };

String applicationStatusLabel(String s) => switch (s) {
      'submitted' => 'Applied',
      'shortlisted' => 'Shortlisted',
      'rejected' => 'Not selected',
      'hired' => 'Hired',
      'withdrawn' => 'Withdrawn',
      _ => s,
    };

class JobPoster {
  const JobPoster({required this.id, required this.name, this.photoUrl, this.verified = false, this.yearsAtBar});
  final String id;
  final String name;
  final String? photoUrl;
  final bool verified;
  final int? yearsAtBar;

  static JobPoster? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : JobPoster(id: '${j['id']}', name: jStr(j['name']) ?? 'Advocate', photoUrl: jStr(j['photoUrl']), verified: j['verified'] == true, yearsAtBar: jInt(j['yearsAtBar']));
  }
}

class JobListing {
  const JobListing({
    required this.id,
    required this.title,
    required this.orgName,
    required this.kind,
    this.city,
    this.location,
    this.workMode = 'on_site',
    this.practiceAreas = const [],
    this.payText,
    this.experienceText,
    this.applyBy,
    this.publishedAt,
    this.status = 'live',
    this.closedReason,
    this.isMine = false,
    this.myApplicationStatus,
    this.poster,
    this.description,
    this.court,
    this.createdAt,
    this.rejectReason,
    this.applicantCount,
  });
  final String id;
  final String title;
  final String orgName;
  final String kind;
  final String? city;
  final String? location;
  final String workMode;
  final List<String> practiceAreas;
  final String? payText;
  final String? experienceText;

  /// `YYYY-MM-DD`
  final String? applyBy;
  final DateTime? publishedAt;

  /// pending_review, live, rejected, closed
  final String status;
  /// poster, filled, expired, removed (by a moderator: can't be reopened)
  final String? closedReason;
  final bool isMine;
  final String? myApplicationStatus;
  final JobPoster? poster;

  /// Detail and my listings only.
  final String? description;
  final Court? court;
  final DateTime? createdAt;

  /// My listings only.
  final String? rejectReason;
  final int? applicantCount;

  bool get live => status == 'live';
  bool get removed => closedReason == 'removed';
  String get kindLabel => jobKinds[kind] ?? 'Job';
  String get workModeLabel => jobWorkModes[workMode] ?? workMode;
  String get place => location ?? city ?? court?.name ?? workModeLabel;

  /// Applied and not withdrawn.
  bool get applied => myApplicationStatus != null && myApplicationStatus != 'withdrawn';

  factory JobListing.fromJson(Map<String, dynamic> j) {
    final c = jMap(j['court']);
    return JobListing(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      orgName: '${j['orgName'] ?? ''}',
      kind: '${j['kind'] ?? 'full_time'}',
      city: jStr(j['city']),
      location: jStr(j['location']),
      workMode: '${j['workMode'] ?? 'on_site'}',
      practiceAreas: jStrings(j['practiceAreas']),
      payText: jStr(j['payText']),
      experienceText: jStr(j['experienceText']),
      applyBy: jStr(j['applyBy']),
      publishedAt: jTime(j['publishedAt']),
      status: '${j['status'] ?? 'live'}',
      closedReason: jStr(j['closedReason']),
      isMine: j['isMine'] == true,
      myApplicationStatus: jStr(j['myApplicationStatus']),
      poster: JobPoster.fromJson(j['poster']),
      description: jStr(j['description']),
      court: c == null ? null : Court.fromJson(c),
      createdAt: jTime(j['createdAt']),
      rejectReason: jStr(j['rejectReason']),
      applicantCount: jInt(j['applicantCount']),
    );
  }
}

/// A file id to open with `GET /v1/files/{id}/url`.
class ResumeFile {
  const ResumeFile({required this.id, this.mime = 'application/pdf', this.sizeBytes = 0});
  final String id;
  final String mime;
  final int sizeBytes;

  static ResumeFile? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : ResumeFile(id: '${j['id']}', mime: '${j['mime'] ?? 'application/pdf'}', sizeBytes: jInt(j['sizeBytes']) ?? 0);
  }
}

/// My application to a listing.
class MyApplication {
  const MyApplication({required this.id, required this.status, this.note, this.resume, required this.appliedAt, this.statusAt, required this.job});
  final String id;
  final String status;
  final String? note;
  final ResumeFile? resume;
  final DateTime appliedAt;
  final DateTime? statusAt;
  final JobListing job;

  bool get canWithdraw => status == 'submitted' || status == 'shortlisted';

  factory MyApplication.fromJson(Map<String, dynamic> j) => MyApplication(
        id: '${j['id']}',
        status: '${j['status'] ?? 'submitted'}',
        note: jStr(j['note']),
        resume: ResumeFile.fromJson(j['resume']),
        appliedAt: jTime(j['appliedAt']) ?? DateTime.now(),
        statusAt: jTime(j['statusAt']),
        job: JobListing.fromJson(jMap(j['job']) ?? const {}),
      );
}

/// Someone who applied to my listing. Never phone or email.
class JobApplicant {
  const JobApplicant({required this.id, required this.jobId, required this.status, this.note, this.resume, required this.appliedAt, required this.personId, required this.name, this.photoUrl, this.verified = false, this.yearsAtBar, this.practiceAreas = const [], this.court});
  final String id;
  final String jobId;
  final String status;
  final String? note;
  final ResumeFile? resume;
  final DateTime appliedAt;
  final String personId;
  final String name;
  final String? photoUrl;
  final bool verified;
  final int? yearsAtBar;
  final List<String> practiceAreas;
  final String? court;

  /// rejected and hired are final.
  bool get decided => status == 'rejected' || status == 'hired';

  factory JobApplicant.fromJson(Map<String, dynamic> j) {
    final a = jMap(j['applicant']);
    return JobApplicant(
      id: '${j['id']}',
      jobId: '${j['jobId'] ?? ''}',
      status: '${j['status'] ?? 'submitted'}',
      note: jStr(j['note']),
      resume: ResumeFile.fromJson(j['resume']),
      appliedAt: jTime(j['appliedAt']) ?? DateTime.now(),
      personId: '${a?['id'] ?? ''}',
      name: jStr(a?['name']) ?? 'Advocate',
      photoUrl: jStr(a?['photoUrl']),
      verified: a?['verified'] == true,
      yearsAtBar: jInt(a?['yearsAtBar']),
      practiceAreas: jStrings(a?['practiceAreas']),
      court: jStr(jMap(a?['primaryCourt'])?['name']),
    );
  }
}

/// My saved résumé.
class MyResume {
  const MyResume({required this.file, required this.visibility, this.shareUrl, this.updatedAt});
  final ResumeFile file;

  /// only_me, verified, everyone
  final String visibility;

  /// Only while [visibility] is everyone.
  final String? shareUrl;
  final DateTime? updatedAt;

  static MyResume? fromJson(Object? v) {
    final j = jMap(v);
    final f = ResumeFile.fromJson(j?['file']);
    return j == null || f == null ? null : MyResume(file: f, visibility: '${j['visibility'] ?? 'only_me'}', shareUrl: jStr(j['shareUrl']), updatedAt: jTime(j['updatedAt']));
  }
}

class JobFilter {
  const JobFilter({this.kind, this.practiceAreas = const {}, this.city, this.court, this.workMode, this.q});
  final String? kind;
  final Set<String> practiceAreas;
  final String? city;
  final Court? court;
  final String? workMode;
  final String? q;

  bool get active => practiceAreas.isNotEmpty || city != null || court != null || workMode != null;

  JobFilter copyWith({String? kind, bool anyKind = false, String? q}) =>
      JobFilter(kind: anyKind ? null : (kind ?? this.kind), practiceAreas: practiceAreas, city: city, court: court, workMode: workMode, q: q ?? this.q);
}

/// Modules 19a / 19b: careers, applications and my résumé. Advocates only.
class JobService {
  JobService._();
  static final instance = JobService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  (List<JobListing>, String?) _jobs(Map<String, dynamic>? j) => ([for (final i in jItems(j)) JobListing.fromJson(i)], j?['nextCursor'] as String?);

  Future<(List<JobListing>, String?)> list(JobFilter f, {String? cursor, int limit = 20}) async => _jobs(await api.get('/v1/jobs', query: {
        'kind': f.kind,
        'practiceArea': f.practiceAreas.isEmpty ? null : f.practiceAreas.join(','),
        'city': trimmed(f.city),
        'courtId': f.court?.id,
        'workMode': f.workMode,
        'q': searchText(f.q),
        'cursor': cursor,
        'limit': '$limit',
      }));

  Future<(List<JobListing>, String?)> mine({String? status, String? cursor, int limit = 20}) async => _jobs(await api.get('/v1/jobs/mine', query: {'status': status, 'cursor': cursor, 'limit': '$limit'}));

  Future<JobListing> get(String id) async => JobListing.fromJson((await api.get('/v1/jobs/$id'))!);

  /// Goes to review; a push says when it is live.
  Future<JobListing> create(Map<String, Object?> fields) async => JobListing.fromJson((await api.create('/v1/jobs', body: fields))!);

  /// Sends a live or rejected listing back to review (only `applyBy` on a
  /// live one doesn't).
  Future<JobListing> update(String id, Map<String, Object?> fields) async => JobListing.fromJson((await api.patch('/v1/jobs/$id', body: fields))!);

  Future<void> delete(String id) => api.delete('/v1/jobs/$id');

  Future<JobListing> close(String id, {required bool filled}) async => JobListing.fromJson((await api.post('/v1/jobs/$id/close', auth: true, body: {'reason': filled ? 'filled' : 'poster'}))!);

  /// Back to review.
  Future<JobListing> reopen(String id, {String? applyBy}) async => JobListing.fromJson((await api.post('/v1/jobs/$id/reopen', auth: true, body: {'applyBy': ?applyBy}))!);

  Future<void> report(String id, String reason, {String? note}) => api.create('/v1/jobs/$id/report', body: {'reason': reason, 'note': ?trimmed(note)});

  // ---- applications ----

  /// Without [resumeFileId] my saved résumé is sent.
  Future<MyApplication> apply(String jobId, {String? resumeFileId, String? note}) async =>
      MyApplication.fromJson((await api.create('/v1/jobs/$jobId/apply', body: {'resumeFileId': ?resumeFileId, 'note': ?trimmed(note)}))!);

  Future<(List<MyApplication>, String?)> myApplications({String? status, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/jobs/applications/mine', query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) MyApplication.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<MyApplication> withdraw(String applicationId) async => MyApplication.fromJson((await api.post('/v1/jobs/applications/$applicationId/withdraw', auth: true, body: const {}))!);

  Future<(List<JobApplicant>, String?)> applicants(String jobId, {String? status, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/jobs/$jobId/applications', query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) JobApplicant.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// [status]: shortlisted, rejected, hired.
  Future<JobApplicant> setStatus(String applicationId, String status) async => JobApplicant.fromJson((await api.post('/v1/jobs/applications/$applicationId/status', auth: true, body: {'status': status}))!);

  Future<ChatThreadInfo> chatWithApplicant(String applicationId) async => ChatThreadInfo.fromJson((await api.post('/v1/jobs/applications/$applicationId/chat', auth: true, body: const {}))!);

  // ---- résumé ----

  Future<MyResume?> resume() async => MyResume.fromJson((await api.get('/v1/resume'))?['resume']);

  /// `everyone` makes a public link: warn first. Leaving it kills the link.
  Future<MyResume?> saveResume(String fileId, String visibility) async => MyResume.fromJson((await api.put('/v1/resume', body: {'fileId': fileId, 'visibility': visibility}))?['resume']);

  Future<void> deleteResume() => api.delete('/v1/resume');

  /// A new public link; the old one stops working.
  Future<MyResume?> newResumeLink() async => MyResume.fromJson((await api.post('/v1/resume/link', auth: true, body: const {}))?['resume']);

  /// Another advocate's shared résumé (a link that works for a few minutes).
  Future<String> advocateResumeUrl(String advocateId) async => '${(await api.get('/v1/advocates/$advocateId/resume'))!['url']}';
}
