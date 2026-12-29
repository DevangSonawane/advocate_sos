import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'case_service.dart' show CaseService, Page, normaliseCnr;
import 'court_service.dart' show CourtRef;
import 'demo_backend.dart';
import 'diary_service.dart';
import 'json.dart';
import 'submit_keys.dart';

// Source labels (guide M17). Court data is always shown apart from what the
// advocate typed, with one of these.
const courtSourceLabel = 'eCourts (via eCourtsIndia)';
const orderPdfLabel = 'Certified copy (eCourts via eCourtsIndia)';
const actsSourceLabel = 'India Code (via eCourtsIndia)';
const orderAiLabel = 'AI summary — may contain mistakes, read the order';
const firLabel = 'FIR true copy (via eCourtsIndia)';

/// A CNR the court service takes: 4 letters + 12 digits, after clean-up.
bool courtCnrValid(String s) => RegExp(r'^[A-Z]{4}\d{12}$').hasMatch(normaliseCnr(s));

/// A name the case search takes: 2–100 letters, digits, spaces and . , ' & ( ) / -
bool courtNameValid(String s) => RegExp(r"^[\p{L}\p{N} .,'&()/-]{2,100}$", unicode: true).hasMatch(s.trim());

// ───────────────────────────── 17-1 court record ─────────────────────────────

class CourtProvisionRef {
  const CourtProvisionRef({this.act, this.actKey, this.unit, this.number});
  final String? act;
  final String? actKey;
  final String? unit;
  final String? number;

  factory CourtProvisionRef.fromJson(Map<String, dynamic> j) =>
      CourtProvisionRef(act: jStr(j['act'] ?? j['actAsWritten']), actKey: jStr(j['actKey']), unit: jStr(j['unit']), number: jStr(j['number']));
}

class CourtHearing {
  const CourtHearing({this.date, this.nextDate, this.purpose, this.judge});
  final String? date;
  final String? nextDate;
  final String? purpose;
  final String? judge;

  factory CourtHearing.fromJson(Map<String, dynamic> j) =>
      CourtHearing(date: jStr(j['date']), nextDate: jStr(j['nextDate']), purpose: jStr(j['purpose']), judge: jStr(j['judge']));
}

class FirDetails {
  const FirDetails({this.caseNumber, this.policeStation, this.year});
  final String? caseNumber;
  final String? policeStation;
  final String? year;

  static FirDetails? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    final f = FirDetails(caseNumber: jStr(j['caseNumber']), policeStation: jStr(j['policeStation']), year: jStr(j['year']));
    return f.caseNumber == null && f.policeStation == null && f.year == null ? null : f;
  }
}

/// `fromCourt`: what the court says about the case.
class CourtRecord {
  const CourtRecord({
    required this.cnr,
    required this.title,
    this.courtName,
    this.courtNo,
    this.state,
    this.district,
    this.caseType,
    this.status,
    this.stage,
    this.filingNumber,
    this.filingDate,
    this.registrationNumber,
    this.registrationDate,
    this.firstHearingDate,
    this.nextHearingDate,
    this.lastHearingDate,
    this.decisionDate,
    this.disposalType,
    this.judges = const [],
    this.petitioners = const [],
    this.respondents = const [],
    this.petitionerAdvocates = const [],
    this.respondentAdvocates = const [],
    this.actsAndSections,
    this.fir,
    this.hearings = const [],
  });
  final String cnr;
  final String title;
  final String? courtName;
  final String? courtNo;
  final String? state;
  final String? district;
  final String? caseType;
  final String? status;
  final String? stage;
  final String? filingNumber;
  final String? filingDate;
  final String? registrationNumber;
  final String? registrationDate;
  final String? firstHearingDate;
  final String? nextHearingDate;
  final String? lastHearingDate;
  final String? decisionDate;
  final String? disposalType;
  final List<String> judges;
  final List<String> petitioners;
  final List<String> respondents;
  final List<String> petitionerAdvocates;
  final List<String> respondentAdvocates;
  final String? actsAndSections;
  final FirDetails? fir;
  final List<CourtHearing> hearings;

  factory CourtRecord.fromJson(Map<String, dynamic> j) => CourtRecord(
        cnr: '${j['cnr'] ?? ''}',
        title: jStr(j['title']) ?? '${j['cnr'] ?? 'Court case'}',
        courtName: jStr(j['courtName']),
        courtNo: jStr(j['courtNo']),
        state: jStr(j['state']),
        district: jStr(j['district']),
        caseType: jStr(j['caseTypeLabel']) ?? jStr(j['caseType']),
        status: jStr(j['caseStatusLabel']) ?? jStr(j['caseStatus']),
        stage: jStr(j['stage']),
        filingNumber: jStr(j['filingNumber']),
        filingDate: jStr(j['filingDate']),
        registrationNumber: jStr(j['registrationNumber']),
        registrationDate: jStr(j['registrationDate']),
        firstHearingDate: jStr(j['firstHearingDate']),
        nextHearingDate: jStr(j['nextHearingDate']),
        lastHearingDate: jStr(j['lastHearingDate']),
        decisionDate: jStr(j['decisionDate']),
        disposalType: jStr(j['disposalType']),
        judges: jStrings(j['judges']),
        petitioners: jStrings(j['petitioners']),
        respondents: jStrings(j['respondents']),
        petitionerAdvocates: jStrings(j['petitionerAdvocates']),
        respondentAdvocates: jStrings(j['respondentAdvocates']),
        actsAndSections: jStr(j['actsAndSections']),
        fir: FirDetails.fromJson(j['firDetails']),
        hearings: [for (final h in jItems(j, 'hearings')) CourtHearing.fromJson(h)],
      );
}

/// The court record with its sync times.
class CourtData {
  const CourtData({required this.record, this.source = courtSourceLabel, this.lastSyncedAt, this.nextSyncAt, this.refreshStatus = 'none', this.nextRefreshAt});
  final CourtRecord record;
  final String source;
  final DateTime? lastSyncedAt;
  final DateTime? nextSyncAt;

  /// none | pending | completed | failed
  final String refreshStatus;

  /// "Refresh now" works again at this time; null = now.
  final DateTime? nextRefreshAt;

  factory CourtData.fromJson(Map<String, dynamic> j) => CourtData(
        record: CourtRecord.fromJson({'cnr': j['cnr'], ...?jMap(j['fromCourt'])}),
        source: jStr(j['source']) ?? courtSourceLabel,
        lastSyncedAt: jTime(j['lastSyncedAt']),
        nextSyncAt: jTime(j['nextSyncAt']),
        refreshStatus: '${j['refreshStatus'] ?? 'none'}',
        nextRefreshAt: jTime(j['nextRefreshAt']),
      );
}

/// A court the case may belong to.
class CourtCandidate {
  const CourtCandidate({required this.id, required this.name, this.district, this.state});
  final String id;
  final String name;
  final String? district;
  final String? state;

  String get place => [?district, ?state].join(', ');

  factory CourtCandidate.fromJson(Map<String, dynamic> j) => CourtCandidate(id: '${j['id']}', name: '${j['name']}', district: jStr(j['district']), state: jStr(j['state']));

  /// `details.candidates` of a 409 `COURT_MATCH_NEEDED`.
  static List<CourtCandidate> of(ApiException e) => [for (final c in jItems(e.details, 'candidates')) CourtCandidate.fromJson(c)];
}

/// `POST /v1/court-cases/lookup`: the preview before linking.
class CourtLookup {
  const CourtLookup({required this.data, this.matched, this.candidates = const [], this.matchNeeded = false, this.existingCaseId, this.linked = false});
  final CourtData data;
  final CourtCandidate? matched;
  final List<CourtCandidate> candidates;

  /// The advocate picks one of [candidates] first.
  final bool matchNeeded;
  final String? existingCaseId;
  final bool linked;

  factory CourtLookup.fromJson(Map<String, dynamic> j) {
    final c = jMap(j['court']);
    final m = jMap(c?['court']);
    return CourtLookup(
      data: CourtData.fromJson(j),
      matched: m == null ? null : CourtCandidate.fromJson(m),
      candidates: [for (final x in jItems(c, 'candidates')) CourtCandidate.fromJson(x)],
      matchNeeded: c?['status'] == 'needed',
      existingCaseId: jStr(j['existingCaseId']),
      linked: j['linked'] == true,
    );
  }
}

// ───────────────────────────── 17-2 orders ─────────────────────────────

class CourtOrder {
  const CourtOrder({required this.id, required this.cnr, this.kind = 'interim', this.date, this.title, this.hasText = false, this.pdfStored = false, this.pdfSizeBytes, this.pdfLabel = orderPdfLabel, this.caseId, this.text});
  final String id;
  final String cnr;

  /// judgment | interim
  final String kind;
  final String? date;
  final String? title;
  final bool hasText;

  /// Already with us: opening it is free.
  final bool pdfStored;
  final int? pdfSizeBytes;
  final String pdfLabel;

  /// Only from `GET /v1/court/orders/{id}`.
  final String? caseId;

  /// Markdown; null when the court hasn't published it.
  final String? text;

  String get kindLabel => kind == 'judgment' ? 'Judgment' : 'Interim order';

  factory CourtOrder.fromJson(Map<String, dynamic> j) {
    final p = jMap(j['pdf']);
    return CourtOrder(
      id: '${j['id']}',
      cnr: '${j['cnr'] ?? ''}',
      kind: '${j['kind'] ?? 'interim'}',
      date: jStr(j['date']),
      title: jStr(j['title']),
      hasText: j['hasText'] == true,
      pdfStored: p?['stored'] == true,
      pdfSizeBytes: jInt(p?['sizeBytes']),
      pdfLabel: jStr(p?['label']) ?? orderPdfLabel,
      caseId: jStr(j['caseId']),
      text: jStr(j['text']),
    );
  }
}

/// A signed link, valid for 5 minutes: open it at once, never keep it.
class SignedPdf {
  const SignedPdf({required this.url, required this.label, this.sizeBytes, this.expiresAt});
  final String url;
  final String label;
  final int? sizeBytes;
  final DateTime? expiresAt;

  static SignedPdf? fromJson(Map<String, dynamic> j, String label) {
    final url = jStr(j['url']);
    return url == null ? null : SignedPdf(url: url, label: jStr(j['label']) ?? label, sizeBytes: jInt(j['sizeBytes']), expiresAt: jTime(j['expiresAt']));
  }
}

/// 17-8. [status]: none | pending | ready | failed.
class OrderAiSummary {
  const OrderAiSummary({
    required this.status,
    this.label = orderAiLabel,
    this.executive,
    this.plain,
    this.orderNature,
    this.outcome,
    this.judges = const [],
    this.directions = const [],
    this.nextHearingDate,
    this.statutes = const [],
    this.readyAt,
  });
  final String status;
  final String label;
  final String? executive;
  final String? plain;
  final String? orderNature;
  final String? outcome;
  final List<String> judges;
  final List<String> directions;
  final String? nextHearingDate;

  /// (act, section)
  final List<(String?, String?)> statutes;
  final DateTime? readyAt;

  bool get pending => status == 'pending';
  bool get ready => status == 'ready';

  factory OrderAiSummary.fromJson(Map<String, dynamic> j) {
    final s = jMap(j['summary']);
    return OrderAiSummary(
      status: '${j['status'] ?? 'none'}',
      label: jStr(j['label']) ?? orderAiLabel,
      executive: jStr(s?['executiveSummary']),
      plain: jStr(s?['plainSummary']),
      orderNature: jStr(s?['orderNature']),
      outcome: jStr(s?['outcome']),
      judges: jStrings(s?['judges']),
      directions: jStrings(s?['directions']),
      nextHearingDate: jStr(s?['nextHearingDate']),
      statutes: [for (final x in jItems(s, 'statutes')) (jStr(x['act']), jStr(x['section']))],
      readyAt: jTime(j['readyAt']),
    );
  }
}

// ───────────────────────────── 17-3 … 17-6 ─────────────────────────────

/// One of my cases in a day's cause list.
class CourtListing {
  const CourtListing({required this.caseId, required this.title, required this.cnr, required this.date, this.courtNo, this.itemNo, this.judges = const [], this.courtName, this.bench, this.listType, this.listingFor, this.checkedAt});
  final String caseId;
  final String title;
  final String cnr;
  final String date;
  final String? courtNo;
  final int? itemNo;
  final List<String> judges;
  final String? courtName;
  final String? bench;
  final String? listType;
  final String? listingFor;
  final DateTime? checkedAt;

  factory CourtListing.fromJson(Map<String, dynamic> j) => CourtListing(
        caseId: '${j['caseId']}',
        title: jStr(j['caseTitle']) ?? '${j['cnr'] ?? 'Case'}',
        cnr: '${j['cnr'] ?? ''}',
        date: '${j['date'] ?? ''}',
        courtNo: jStr(j['courtNo']),
        itemNo: jInt(j['listingNo']),
        judges: jStrings(j['judges']),
        courtName: jStr(j['courtName']),
        bench: jStr(j['bench']),
        listType: jStr(j['listType']),
        listingFor: jStr(j['listingFor']),
        checkedAt: jTime(j['checkedAt']),
      );
}

class LiveStream {
  const LiveStream({required this.id, required this.title, required this.url, this.kind = 'gov'});
  final String id;
  final String title;
  final String url;

  /// gov | nic | youtube
  final String kind;

  factory LiveStream.fromJson(Map<String, dynamic> j) => LiveStream(id: '${j['id']}', title: jStr(j['title']) ?? 'Live stream', url: '${j['url'] ?? ''}', kind: '${j['kind'] ?? 'gov'}');
}

/// What to search the court records for (17-5).
class CourtSearch {
  const CourtSearch({this.advocate, this.party, this.state, this.district, this.court, this.filingYear, this.status});
  final String? advocate;
  final String? party;
  final CourtFilterOption? state;
  final CourtFilterOption? district;
  final CourtFilterOption? court;
  final int? filingYear;

  /// PENDING | DISPOSED | null (any)
  final String? status;
}

/// A value for the state, district and court pickers.
class CourtFilterOption {
  const CourtFilterOption({required this.value, required this.label, this.stateCode});
  final String value;
  final String label;
  final String? stateCode;

  factory CourtFilterOption.fromJson(Map<String, dynamic> j) => CourtFilterOption(value: '${j['value']}', label: jStr(j['label']) ?? '${j['value']}', stateCode: jStr(j['stateCode']));
}

class CourtSearchHit {
  const CourtSearchHit({
    required this.cnr,
    required this.title,
    this.caseType,
    this.status,
    this.registrationNumber,
    this.filingDate,
    this.nextHearingDate,
    this.decisionDate,
    this.courtName,
    this.judges = const [],
    this.petitionerAdvocates = const [],
    this.respondentAdvocates = const [],
    this.existingCaseId,
  });
  final String cnr;
  final String title;
  final String? caseType;
  final String? status;
  final String? registrationNumber;
  final String? filingDate;
  final String? nextHearingDate;
  final String? decisionDate;
  final String? courtName;
  final List<String> judges;
  final List<String> petitionerAdvocates;
  final List<String> respondentAdvocates;

  /// Set: "Already in your cases".
  final String? existingCaseId;

  CourtSearchHit added(String caseId) => CourtSearchHit(
        cnr: cnr,
        title: title,
        caseType: caseType,
        status: status,
        registrationNumber: registrationNumber,
        filingDate: filingDate,
        nextHearingDate: nextHearingDate,
        decisionDate: decisionDate,
        courtName: courtName,
        judges: judges,
        petitionerAdvocates: petitionerAdvocates,
        respondentAdvocates: respondentAdvocates,
        existingCaseId: caseId,
      );

  factory CourtSearchHit.fromJson(Map<String, dynamic> j) => CourtSearchHit(
        cnr: '${j['cnr']}',
        title: jStr(j['title']) ?? '${j['cnr']}',
        caseType: jStr(j['caseTypeLabel']) ?? jStr(j['caseType']),
        status: jStr(j['caseStatus']),
        registrationNumber: jStr(j['registrationNumber']),
        filingDate: jStr(j['filingDate']),
        nextHearingDate: jStr(j['nextHearingDate']),
        decisionDate: jStr(j['decisionDate']),
        courtName: jStr(j['courtName']),
        judges: jStrings(j['judges']),
        petitionerAdvocates: jStrings(j['petitionerAdvocates']),
        respondentAdvocates: jStrings(j['respondentAdvocates']),
        existingCaseId: jStr(j['existingCaseId']),
      );
}

class CourtSearchPage {
  const CourtSearchPage({this.items = const [], this.nextCursor, this.totalHits, this.fetchedAt});
  final List<CourtSearchHit> items;
  final String? nextCursor;
  final int? totalHits;
  final DateTime? fetchedAt;
}

const judgeNotListed = 'Judge not listed';

class Courtroom {
  const Courtroom({required this.id, this.courtNo, this.courtName, this.division, this.judges = const []});
  final String id;
  final String? courtNo;
  final String? courtName;
  final String? division;
  final List<String> judges;

  /// Vacant or unknown → "Judge not listed".
  String get judgeLabel => judges.isEmpty ? judgeNotListed : judges.join(', ');

  static Courtroom? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : Courtroom(id: '${j['id']}', courtNo: jStr(j['courtNo']), courtName: jStr(j['courtName']), division: jStr(j['division']), judges: jStrings(j['judges']));
  }
}

class CourtBench {
  const CourtBench({required this.id, this.name, this.district, this.courtrooms = const []});
  final String id;
  final String? name;
  final String? district;
  final List<Courtroom> courtrooms;

  factory CourtBench.fromJson(Map<String, dynamic> j) =>
      CourtBench(id: '${j['id']}', name: jStr(j['name']), district: jStr(j['district']), courtrooms: [for (final r in jItems(j, 'courtrooms')) Courtroom.fromJson(r)!]);
}

class CourtJudges {
  const CourtJudges({required this.court, this.hasJudgeData = false, this.lastSyncedAt, this.benches = const []});
  final CourtRef court;
  final bool hasJudgeData;
  final DateTime? lastSyncedAt;
  final List<CourtBench> benches;

  factory CourtJudges.fromJson(Map<String, dynamic> j) => CourtJudges(
        court: CourtRef(id: '${j['courtId']}', name: jStr(j['courtName']) ?? 'Court'),
        hasJudgeData: j['hasJudgeData'] == true,
        lastSyncedAt: jTime(j['lastSyncedAt']),
        benches: [for (final b in jItems(j, 'benches')) CourtBench.fromJson(b)],
      );
}

class CaseJudges {
  const CaseJudges({this.caseJudges = const [], this.hearingJudges = const [], this.courtroom, this.lastSyncedAt});
  final List<String> caseJudges;

  /// (date, judge), newest first.
  final List<(String?, String)> hearingJudges;

  /// The room in the case's court with its current judge.
  final Courtroom? courtroom;
  final DateTime? lastSyncedAt;

  factory CaseJudges.fromJson(Map<String, dynamic> j) => CaseJudges(
        caseJudges: jStrings(j['caseJudges']),
        hearingJudges: [for (final h in jItems(j, 'hearingJudges')) (jStr(h['date']), '${h['judge']}')],
        courtroom: Courtroom.fromJson(j['courtroom']),
        lastSyncedAt: jTime(j['lastSyncedAt']),
      );
}

// ───────────────────────────── 17-7 acts ─────────────────────────────

/// Section kinds: `unit` → label.
const actUnits = <String, String>{'s': 'Section', 'a': 'Article', 'r': 'Rule', 'o': 'Order', 'sch': 'Schedule', 'para': 'Paragraph'};
String actUnitLabel(String? u) => actUnits[u] ?? 'Section';

class ActRef {
  const ActRef({this.key, this.title, this.state, this.year, this.inForce, this.url});
  final String? key;
  final String? title;
  final String? state;
  final int? year;
  final bool? inForce;
  final String? url;

  static ActRef? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : ActRef(key: jStr(j['key']), title: jStr(j['title']), state: jStr(j['state']), year: jInt(j['year']), inForce: j['inForce'] as bool?, url: jStr(j['url']));
  }
}

class ActHit {
  const ActHit({this.key, this.title, this.unit, this.number, this.heading});
  final String? key;
  final String? title;
  final String? unit;
  final String? number;
  final String? heading;

  bool get canOpen => key != null && number != null;

  factory ActHit.fromJson(Map<String, dynamic> j) => ActHit(key: jStr(j['key']), title: jStr(j['title']), unit: jStr(j['unit']), number: jStr(j['number']), heading: jStr(j['heading']));
}

/// The same provision in the old or the new law.
class ActEquivalent {
  const ActEquivalent({this.key, this.title, this.unit, this.number, this.relation, this.direction});
  final String? key;
  final String? title;
  final String? unit;
  final String? number;
  final String? relation;

  /// successor (the new law) | predecessor (the old law)
  final String? direction;

  String get directionLabel => switch (direction) { 'successor' => 'Now', 'predecessor' => 'Earlier', _ => 'Same as' };

  factory ActEquivalent.fromJson(Map<String, dynamic> j) =>
      ActEquivalent(key: jStr(j['key']), title: jStr(j['title']), unit: jStr(j['unit']), number: jStr(j['number']), relation: jStr(j['relation']), direction: jStr(j['direction']));
}

class ActOffence {
  const ActOffence({this.offence, this.cognizable, this.bailable, this.punishment, this.triableBy, this.parts = const []});
  final String? offence;

  /// null = not known: never guessed.
  final bool? cognizable;
  final bool? bailable;
  final String? punishment;
  final String? triableBy;
  final List<ActOffence> parts;

  static ActOffence? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    return ActOffence(
      offence: jStr(j['offence']),
      cognizable: j['cognizable'] as bool?,
      bailable: j['bailable'] as bool?,
      punishment: jStr(j['punishment']),
      triableBy: jStr(j['triableBy']),
      parts: [for (final o in jItems(j, 'offences')) ActOffence.fromJson(o)!],
    );
  }
}

class ActSection {
  const ActSection({this.act, this.unit, this.number, this.heading, this.text, this.offence, this.offenceSource, this.equivalents = const [], this.url});
  final ActRef? act;
  final String? unit;
  final String? number;
  final String? heading;
  final String? text;
  final ActOffence? offence;
  final String? offenceSource;
  final List<ActEquivalent> equivalents;
  final String? url;

  String get name => '${actUnitLabel(unit)} ${number ?? ''}'.trim();

  static ActSection? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    return ActSection(
      act: ActRef.fromJson(j['act']),
      unit: jStr(j['unit']),
      number: jStr(j['number']),
      heading: jStr(j['heading']),
      text: jStr(j['text']),
      offence: ActOffence.fromJson(j['offence']),
      offenceSource: jStr(j['offenceSource']),
      equivalents: [for (final e in jItems(j, 'equivalents')) ActEquivalent.fromJson(e)],
      url: jStr(j['url']),
    );
  }
}

class CaseProvisions {
  const CaseProvisions({this.citations = const [], this.provisions = const []});

  /// What the court record cites.
  final List<CourtProvisionRef> citations;

  /// Each citation with its India Code section (null: not in India Code).
  final List<(CourtProvisionRef, ActSection?)> provisions;

  factory CaseProvisions.fromJson(Map<String, dynamic> j) => CaseProvisions(
        citations: [for (final c in jItems(j, 'citations')) CourtProvisionRef.fromJson(c)],
        provisions: [for (final p in jItems(j, 'provisions')) (CourtProvisionRef.fromJson(p), ActSection.fromJson(p['section']))],
      );
}

// ───────────────────────────── 17-9 FIR ─────────────────────────────

class FirStation {
  const FirStation({this.code, required this.name, this.district});
  final String? code;
  final String name;
  final String? district;

  /// `details.candidates`. The schema leaves their fields open, so the usual
  /// names are all read.
  static List<FirStation> of(ApiException e) {
    String? any(Map<String, dynamic> j, List<String> keys) {
      for (final k in keys) {
        final v = j[k];
        if (v is num) return '$v';
        if (jStr(v) != null) return v as String;
      }
      return null;
    }

    return [
      for (final x in (e.details?['candidates'] as List? ?? const []))
        if (x is Map)
          if ((code: any(x.cast(), const ['stationCode', 'code', 'value', 'id']), name: any(x.cast(), const ['station', 'stationName', 'name', 'label'])) case final s when s.code != null || s.name != null)
            FirStation(code: s.code, name: s.name ?? s.code!, district: any(x.cast(), const ['district', 'districtName']))
          else
            ...const <FirStation>[]
        else if (x is String && x.trim().isNotEmpty)
          FirStation(name: x),
    ];
  }
}

class FirCopy {
  const FirCopy({required this.status, this.lookupStatus, this.details = const [], this.stored = false, this.label = firLabel, this.error, this.pdf, this.retryAfterSec});

  /// none | fetching | ready | unavailable
  final String status;

  /// AVAILABLE | FETCHABLE | FETCHING | NOT_DOWNLOADED | WITHHELD …
  final String? lookupStatus;

  /// (label, value) of the simple values the police portal gave.
  final List<(String, String)> details;
  final bool stored;
  final String label;
  final String? error;

  /// Only from the PDF route, once the copy is there.
  final SignedPdf? pdf;
  final int? retryAfterSec;

  bool get fetching => pdf == null && (status == 'fetching' || lookupStatus == 'FETCHING');
  bool get unavailable => !stored && (status == 'unavailable' || lookupStatus == 'WITHHELD');

  /// What the check found, in plain words.
  String get statusText {
    if (stored || status == 'ready') return 'The copy is ready to open';
    if (fetching) return 'Being fetched from the police portal';
    return switch (lookupStatus) {
      'AVAILABLE' => 'A copy is available',
      'FETCHABLE' => 'Can be fetched from the police portal',
      'NOT_DOWNLOADED' => 'Not fetched from the police portal yet',
      'WITHHELD' => 'The police have withheld this FIR',
      null => status == 'unavailable' ? 'The police portal has no copy of this FIR' : 'Not checked yet',
      final s => s.replaceAll('_', ' ').toLowerCase(),
    };
  }

  factory FirCopy.fromJson(Map<String, dynamic> j) => FirCopy(
        status: '${j['status'] ?? 'none'}',
        lookupStatus: jStr(j['lookupStatus']),
        details: [
          for (final e in (jMap(j['fir']) ?? const <String, dynamic>{}).entries)
            if (e.value is num || jStr(e.value) != null) (_words(e.key), '${e.value}'),
        ],
        stored: j['stored'] == true,
        label: jStr(j['label']) ?? firLabel,
        error: jStr(j['error']),
        pdf: SignedPdf.fromJson(j, firLabel),
        retryAfterSec: jInt(j['retryAfterSec']),
      );

  static String _words(String key) {
    final s = key.replaceAll('_', ' ').replaceAllMapped(RegExp('(?<=[a-z])[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}').trim();
    return s.isEmpty ? key : s[0].toUpperCase() + s.substring(1);
  }
}

// ───────────────────────────── service ─────────────────────────────

/// Parts of Module 17 the server can switch off (422 `COURT_DATA_NOT_ENABLED`).
enum CourtFeature { data, aiSummary, fir }

/// Module 17: court data. Verified advocates only; clients never see it.
/// Notifies when a feature turns out to be switched off (or on again).
class CourtDataService extends ChangeNotifier {
  CourtDataService._();
  static final instance = CourtDataService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();
  final _keys = SubmitKeys();

  /// Feature → when the server said it is off. Asked again after a while, so
  /// switching it on doesn't need a restart.
  final _off = <CourtFeature, DateTime>{};
  static const _recheck = Duration(minutes: 15);

  bool isOff(CourtFeature f) {
    final at = _off[f];
    return at != null && DateTime.now().difference(at) < _recheck;
  }

  /// Sign-out: the next account asks again.
  void clear() {
    _off.clear();
    notifyListeners();
  }

  Future<T> _ask<T>(Future<T> Function() send, [CourtFeature f = CourtFeature.data]) async {
    try {
      final r = await send();
      if (_off.remove(f) != null) notifyListeners();
      return r;
    } on ApiException catch (e) {
      if (e.code == 'COURT_DATA_NOT_ENABLED') {
        _off[f] = DateTime.now();
        notifyListeners();
      }
      rethrow;
    }
  }

  // ---- 17-1 ----

  Future<CourtLookup> lookup(String cnr) => _ask(() async => CourtLookup.fromJson((await api.post('/v1/court-cases/lookup', auth: true, body: {'cnr': normaliseCnr(cnr)}))!));

  /// These 503 / 502 answers are definite: the next tap is a new request.
  static const _definite = {'COURT_DATA_BUSY', 'COURT_DATA_BUDGET_REACHED', 'COURT_DATA_PROVIDER_ERROR'};

  /// A new case from court data. Returns its id. Also makes a hearing (with
  /// its diary entry and reminders) from the next court date.
  Future<String> linkNew(String cnr, {String? courtId}) => _link('/v1/court-cases/link', cnr, courtId);

  /// Links [caseId]; only its empty fields are filled.
  Future<String> linkCase(String caseId, String cnr, {String? courtId}) => _link('/v1/cases/$caseId/court-link', cnr, courtId);

  Future<String> _link(String path, String cnr, String? courtId) {
    final body = {'cnr': normaliseCnr(cnr), 'courtId': ?courtId};
    return _ask(() => _keys.run(path, body, endsOn: _definite, (k) async {
          final j = (await api.create(path, body: body, key: k))!;
          _casesChanged();
          return '${j['caseId']}';
        }));
  }

  /// The case, its notes and hearings stay.
  Future<void> unlink(String caseId) => _ask(() async {
        await api.delete('/v1/cases/$caseId/court-link');
        _casesChanged();
      });

  void _casesChanged() {
    CaseService.instance.version++;
    DiaryService.instance.version++;
  }

  /// Null when the case isn't linked to court data.
  Future<CourtData?> caseData(String caseId) => _ask(() async {
        try {
          return CourtData.fromJson((await api.get('/v1/cases/$caseId/court-data'))!);
        } on ApiException catch (e) {
          if (e.code == 'NOT_FOUND') return null;
          rethrow;
        }
      });

  /// `refresh`: queued | cooldown | pending | unavailable.
  Future<(String, CourtData)> refresh(String caseId) => _ask(() async {
        final j = (await api.post('/v1/cases/$caseId/court-data/refresh', auth: true))!;
        return ('${j['refresh']}', CourtData.fromJson(j));
      });

  // ---- 17-2 ----

  Future<Page<CourtOrder>> orders(String caseId, {String? cursor}) => _ask(() async {
        final j = await api.get('/v1/cases/$caseId/court-orders', query: {'cursor': cursor});
        return Page([for (final o in jItems(j)) CourtOrder.fromJson(o)], jStr(j?['nextCursor']));
      });

  Future<CourtOrder> order(String id) => _ask(() async => CourtOrder.fromJson((await api.get('/v1/court/orders/$id'))!));

  /// A fresh link each time. 503 `COURT_ORDER_PREPARING` (try again after
  /// `retryAfter`), 422 `COURT_ORDER_UNAVAILABLE`.
  Future<SignedPdf> orderPdf(String id) => _ask(() async => _pdf(SignedPdf.fromJson((await api.get('/v1/court/orders/$id/pdf'))!, orderPdfLabel)));
  static SignedPdf _pdf(SignedPdf? p) => p ?? (throw ApiException('BAD_RESPONSE', 'Something went wrong. Try again.'));

  // ---- 17-8 ----

  Future<OrderAiSummary> aiSummary(String orderId) => _ask(() async => OrderAiSummary.fromJson((await api.get('/v1/court/orders/$orderId/ai-summary'))!), CourtFeature.aiSummary);
  Future<OrderAiSummary> askAiSummary(String orderId) => _ask(() async => OrderAiSummary.fromJson((await api.post('/v1/court/orders/$orderId/ai-summary', auth: true))!), CourtFeature.aiSummary);

  // ---- 17-3 / 17-4 ----

  /// [date]: today … today + 7 (India), default today.
  Future<List<CourtListing>> today({String? date}) => _ask(() async => [for (final i in jItems(await api.get('/v1/court-cases/today', query: {'date': date}))) CourtListing.fromJson(i)]);

  /// Official links only; empty = hide the button.
  Future<List<LiveStream>> liveStreams(String courtId) => _ask(() async => [
        for (final i in jItems(await api.get('/v1/courts/$courtId/live-streams')))
          if (Uri.tryParse('${i['url']}')?.scheme == 'https') LiveStream.fromJson(i),
      ]);

  // ---- 17-5 ----

  Future<CourtSearchPage> search(CourtSearch s, {String? cursor}) => _ask(() async {
        final j = await api.get('/v1/court-cases/search', query: {
          'advocate': trimmed(s.advocate),
          'party': trimmed(s.party),
          'stateCode': s.state?.value,
          'districtCode': s.district?.value,
          'courtCode': s.court?.value,
          'filingYear': s.filingYear?.toString(),
          'status': s.status,
          'cursor': cursor,
        });
        return CourtSearchPage(items: [for (final i in jItems(j)) CourtSearchHit.fromJson(i)], nextCursor: jStr(j?['nextCursor']), totalHits: jInt(j?['totalHits']), fetchedAt: jTime(j?['fetchedAt']));
      });

  /// [field]: stateCode | districtCode | courtCode. [q] needs 2+ letters. Free.
  Future<List<CourtFilterOption>> searchFilters(String q, {required String field, String? stateCode}) => _ask(() async => [
        for (final i in jItems(await api.get('/v1/court-cases/search/filters', query: {'q': q.trim(), 'field': field, 'stateCode': stateCode}))) CourtFilterOption.fromJson(i),
      ]);

  // ---- 17-6 ----

  Future<CaseJudges> caseJudges(String caseId) => _ask(() async => CaseJudges.fromJson((await api.get('/v1/cases/$caseId/court-judges'))!));

  /// [judge]: 2+ letters of a name.
  Future<CourtJudges> courtJudges(String courtId, {String? judge}) => _ask(() async => CourtJudges.fromJson((await api.get('/v1/courts/$courtId/judges', query: {'judge': searchText(judge)}))!));

  // ---- 17-7 ----

  Future<CaseProvisions> provisions(String caseId) => _ask(() async => CaseProvisions.fromJson((await api.get('/v1/cases/$caseId/court-provisions'))!));

  Future<(List<ActHit>, int?)> searchActs(String q, {String? state}) => _ask(() async {
        final j = await api.get('/v1/acts/search', query: {'q': q.trim(), 'state': trimmed(state)?.toUpperCase()});
        return ([for (final h in jItems(j, 'hits')) ActHit.fromJson(h)], jInt(j?['total']));
      });

  /// The act when the name is clear, else the ones to choose from.
  Future<(ActRef?, List<ActRef>)> resolveAct(String name, {String? state}) => _ask(() async {
        final j = await api.get('/v1/acts/resolve', query: {'name': name.trim(), 'state': trimmed(state)?.toUpperCase()});
        return (ActRef.fromJson(j?['match']), [for (final c in jItems(j, 'candidates')) ActRef.fromJson(c)!]);
      });

  Future<ActSection> section(String key, String number, {String? unit}) => _ask(() async => ActSection.fromJson(await api.get('/v1/acts/section', query: {'key': key, 'number': number.trim(), 'unit': unit}))!);

  /// Old ↔ new law. Empty = there are none.
  Future<List<ActEquivalent>> equivalents(String key, String number, {String? unit}) =>
      _ask(() async => [for (final e in jItems(await api.get('/v1/acts/section/equivalents', query: {'key': key, 'number': number.trim(), 'unit': unit}), 'equivalents')) ActEquivalent.fromJson(e)]);

  // ---- 17-9 ----

  /// Free. 422 `AMBIGUOUS_STATION` / `UNKNOWN_STATION` with candidates: ask
  /// again with the [stationCode].
  Future<FirCopy> firLookup(String caseId, {String? station, String? stationCode, String? district}) => _ask(
        () async => FirCopy.fromJson((await api.post('/v1/cases/$caseId/fir/lookup', auth: true, body: {'station': ?trimmed(station), 'stationCode': ?trimmed(stationCode), 'district': ?trimmed(district)}))!),
        CourtFeature.fir,
      );

  /// With a link, or `fetching` (a push follows).
  Future<FirCopy> firPdf(String caseId) => _ask(() async => FirCopy.fromJson((await api.get('/v1/cases/$caseId/fir/pdf'))!), CourtFeature.fir);
}
