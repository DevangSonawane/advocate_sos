import 'api_client.dart';
import 'case_service.dart' show Page;
import 'court_service.dart';
import 'demo_backend.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<String> _strings(Object? v) => [for (final s in (v as List? ?? const [])) '$s'];

/// An approved rule from `GET /v1/limitation/rules` (empty until rules are
/// reviewed and approved; never hard-coded in the app).
class LimitationRule {
  const LimitationRule({required this.code, required this.title, this.statuteRef = '', this.periodDays, this.periodMonths, this.periodText = '', this.startEvent, this.copyTimeExcludable = false, this.notes});
  final String code;
  final String title;
  final String statuteRef;
  final int? periodDays;
  final int? periodMonths;
  final String periodText;
  final String? startEvent;
  final bool copyTimeExcludable;
  final String? notes;

  factory LimitationRule.fromJson(Map<String, dynamic> j) {
    final p = _map(j['period']);
    return LimitationRule(
      code: '${j['code']}',
      title: '${j['title']}',
      statuteRef: '${j['statuteRef'] ?? ''}',
      periodDays: (p?['days'] as num?)?.toInt(),
      periodMonths: (p?['months'] as num?)?.toInt(),
      periodText: '${p?['text'] ?? ''}',
      startEvent: j['startEvent'] as String?,
      copyTimeExcludable: j['copyTimeExcludable'] == true,
      notes: j['notes'] as String?,
    );
  }
}

/// What to calculate: either a [ruleCode] or a custom period (exactly one
/// of days, months or years).
class LimitationInput {
  const LimitationInput({
    this.ruleCode,
    this.days,
    this.months,
    this.years,
    this.label,
    this.copyTimeExcludable = false,
    required this.orderDate,
    this.copyAppliedOn,
    this.copyReceivedOn,
    this.courtId,
  });
  final String? ruleCode;
  final int? days;
  final int? months;
  final int? years;
  final String? label;
  final bool copyTimeExcludable;
  final String orderDate;
  final String? copyAppliedOn;
  final String? copyReceivedOn;
  final String? courtId;

  Map<String, Object?> toJson() => {
        if (ruleCode != null)
          'ruleCode': ruleCode
        else
          'custom': {
            'days': ?days,
            'months': ?months,
            'years': ?years,
            if (label != null && label!.trim().isNotEmpty) 'label': label!.trim(),
            if (copyTimeExcludable) 'copyTimeExcludable': true,
          },
        'orderDate': orderDate,
        'copyAppliedOn': ?copyAppliedOn,
        'copyReceivedOn': ?copyReceivedOn,
        'courtId': ?courtId,
      };
}

class BreakdownLine {
  const BreakdownLine({required this.step, required this.text, this.date, this.days});

  /// start | period | s12_1 | s12_2 | s4 | uncertain
  final String step;
  final String text;
  final String? date;
  final int? days;

  factory BreakdownLine.fromJson(Map<String, dynamic> j) =>
      BreakdownLine(step: '${j['step']}', text: '${j['text']}', date: j['date'] as String?, days: (j['days'] as num?)?.toInt());
}

/// `POST /v1/limitation/calculate`, and the base of a saved calculation.
/// Read by field name: the key order can differ when saved.
class LimitationResult {
  const LimitationResult({
    this.ruleCode,
    this.ruleTitle,
    this.ruleStatuteRef,
    this.custom = false,
    this.customLabel,
    this.customDays,
    this.customMonths,
    this.customYears,
    this.court,
    required this.orderDate,
    this.copyAppliedOn,
    this.copyReceivedOn,
    required this.periodEnd,
    this.copyDaysExcluded = 0,
    required this.rawDeadline,
    required this.adjustedDeadline,
    this.latestPossibleDeadline,
    this.certain = true,
    this.daysRemaining = 0,
    this.breakdown = const [],
    this.assumptions = const [],
    this.warnings = const [],
    this.disclaimer = '',
  });
  final String? ruleCode;
  final String? ruleTitle;
  final String? ruleStatuteRef;
  final bool custom;
  final String? customLabel;
  final int? customDays;
  final int? customMonths;
  final int? customYears;
  final CourtRef? court;
  final String orderDate;
  final String? copyAppliedOn;
  final String? copyReceivedOn;
  final String periodEnd;
  final int copyDaysExcluded;
  final String rawDeadline;

  /// **The last date**, moved to the next working day if needed.
  final String adjustedDeadline;

  /// Only when [certain] is false. Never show it alone.
  final String? latestPossibleDeadline;
  final bool certain;

  /// From today (IST); negative = passed.
  final int daysRemaining;
  final List<BreakdownLine> breakdown;
  final List<String> assumptions;
  final List<String> warnings;

  /// Always shown, on screen and in any share.
  final String disclaimer;

  /// "30 days", "1 month", "3 years".
  String get periodLabel {
    String u(int n, String s) => '$n $s${n == 1 ? '' : 's'}';
    if (customDays != null) return u(customDays!, 'day');
    if (customMonths != null) return u(customMonths!, 'month');
    if (customYears != null) return u(customYears!, 'year');
    return '';
  }

  String get name => ruleTitle ?? customLabel ?? 'Custom period';

  static LimitationResult parse(Map<String, dynamic> j) {
    final rule = _map(j['rule']);
    final cp = _map(j['customPeriod']);
    return LimitationResult(
      ruleCode: rule?['code'] as String?,
      ruleTitle: rule?['title'] as String?,
      ruleStatuteRef: rule?['statuteRef'] as String?,
      custom: j['custom'] == true,
      customLabel: cp?['label'] as String?,
      customDays: (cp?['days'] as num?)?.toInt(),
      customMonths: (cp?['months'] as num?)?.toInt(),
      customYears: (cp?['years'] as num?)?.toInt(),
      court: CourtRef.fromJson(j['court']),
      orderDate: '${j['orderDate']}',
      copyAppliedOn: j['copyAppliedOn'] as String?,
      copyReceivedOn: j['copyReceivedOn'] as String?,
      periodEnd: '${j['periodEnd']}',
      copyDaysExcluded: (j['copyDaysExcluded'] as num?)?.toInt() ?? 0,
      rawDeadline: '${j['rawDeadline']}',
      adjustedDeadline: '${j['adjustedDeadline']}',
      latestPossibleDeadline: j['latestPossibleDeadline'] as String?,
      certain: j['certain'] != false,
      daysRemaining: (j['daysRemaining'] as num?)?.toInt() ?? 0,
      breakdown: [for (final b in (j['breakdown'] as List? ?? const [])) if (b is Map) BreakdownLine.fromJson(b.cast<String, dynamic>())],
      assumptions: _strings(j['assumptions']),
      warnings: _strings(j['warnings']),
      disclaimer: '${j['disclaimer'] ?? 'For reference only — verify before relying on it.'}',
    );
  }
}

/// A saved calculation: a snapshot of the result plus its own fields.
class LimitationCalculation {
  const LimitationCalculation({required this.id, required this.title, this.caseId, this.reviewedAck = true, this.remindersAt = const [], this.diaryEventId, required this.result, this.createdAt});
  final String id;
  final String title;
  final String? caseId;
  final bool reviewedAck;

  /// Reminder dates (YYYY-MM-DD), 15, 7 and 2 days before; past ones skipped.
  final List<String> remindersAt;
  final String? diaryEventId;
  final LimitationResult result;
  final DateTime? createdAt;

  factory LimitationCalculation.fromJson(Map<String, dynamic> j) => LimitationCalculation(
        id: '${j['id']}',
        title: '${j['title']}',
        caseId: j['caseId'] as String?,
        reviewedAck: j['reviewedAck'] == true,
        remindersAt: _strings(j['remindersAt']),
        diaryEventId: j['diaryEventId'] as String?,
        result: LimitationResult.parse(j),
        createdAt: j['createdAt'] == null ? null : DateTime.tryParse('${j['createdAt']}'),
      );
}

/// Module 8: the limitation calculator. Advocates only.
class LimitationService {
  LimitationService._();
  static final instance = LimitationService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after every change (the diary follows saved calculations).
  int version = 0;

  Future<List<LimitationRule>> rules({String? q}) async {
    final j = await api.get('/v1/limitation/rules', query: {'q': q?.trim()});
    return [for (final r in (j?['items'] as List? ?? const [])) LimitationRule.fromJson((r as Map).cast<String, dynamic>())];
  }

  /// Nothing is saved.
  Future<LimitationResult> calculate(LimitationInput input) async => LimitationResult.parse((await api.post('/v1/limitation/calculate', auth: true, body: input.toJson()))!);

  /// Needs [reviewedAck] true ("I have reviewed this result"). With
  /// [addToDiary] a "Last date" reminder is put in the diary at 10:00 IST.
  Future<LimitationCalculation> save(LimitationInput input, {required bool reviewedAck, String? title, String? caseId, bool addToDiary = true}) async {
    final c = LimitationCalculation.fromJson((await api.create('/v1/limitation/calculations', body: {
      ...input.toJson(),
      'reviewedAck': reviewedAck,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      'caseId': ?caseId,
      'addToDiary': addToDiary,
    }))!);
    version++;
    return c;
  }

  Future<Page<LimitationCalculation>> saved({String? caseId, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/limitation/calculations', query: {'caseId': caseId, 'cursor': cursor, 'limit': '$limit'});
    return Page([for (final c in (j?['items'] as List? ?? const [])) LimitationCalculation.fromJson((c as Map).cast<String, dynamic>())], j?['nextCursor'] as String?);
  }

  Future<LimitationCalculation> get(String id) async => LimitationCalculation.fromJson((await api.get('/v1/limitation/calculations/$id'))!);

  /// Only `title` and/or `caseId` (`null` unlinks). The diary entry follows.
  Future<LimitationCalculation> update(String id, Map<String, Object?> fields) async {
    final c = LimitationCalculation.fromJson((await api.patch('/v1/limitation/calculations/$id', body: fields))!);
    version++;
    return c;
  }

  /// Also removes the diary entry and the reminders.
  Future<void> delete(String id) async {
    await api.delete('/v1/limitation/calculations/$id');
    version++;
  }
}
