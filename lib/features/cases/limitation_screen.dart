import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/court_service.dart';
import '../../data/api/limitation_service.dart';
import '../courts/court_picker.dart';
import 'case_picker.dart';
import 'saved_calculations_screen.dart';

/// Limitation calculator: rules (`GET /v1/limitation/rules`) or a custom
/// period → `POST /v1/limitation/calculate` → save with "I have reviewed this
/// result" (`POST /v1/limitation/calculations`).
class LimitationScreen extends StatefulWidget {
  const LimitationScreen({super.key, this.caseInfo});

  /// Pre-fills the court and links the saved result to this case.
  final CaseInfo? caseInfo;
  @override
  State<LimitationScreen> createState() => _LimitationScreenState();
}

class _LimitationScreenState extends State<LimitationScreen> {
  late Future<List<LimitationRule>> _rules = LimitationService.instance.rules();
  LimitationRule? rule;
  bool custom = true;

  final amount = TextEditingController();
  int unit = 0; // days, months, years
  final label = TextEditingController();
  bool copyExcludable = false;
  String? orderDate;
  String? copyApplied;
  String? copyReceived;
  late CourtRef? court = widget.caseInfo?.court == null ? null : CourtRef(id: widget.caseInfo!.court!.id, name: widget.caseInfo!.court!.name);

  Map<String, String> errors = {};
  bool busy = false;
  LimitationResult? result;
  LimitationInput? input;

  // Save
  final title = TextEditingController();
  late CaseInfo? linkCase = widget.caseInfo;
  bool addToDiary = true;
  bool reviewed = false;
  bool saving = false;

  static const units = ['days', 'months', 'years'];

  @override
  void dispose() {
    amount.dispose();
    label.dispose();
    title.dispose();
    super.dispose();
  }

  /// Any change to the inputs makes the shown result stale.
  void _edit(VoidCallback f) => setState(() {
        f();
        result = null;
        reviewed = false;
      });

  LimitationInput? _build() {
    final e = <String, String>{};
    int? n;
    if (custom) {
      n = int.tryParse(amount.text.trim());
      const max = [36500, 1200, 100];
      if (n == null || n < 1 || n > max[unit]) e['custom.${units[unit]}'] = 'Enter 1–${max[unit]} ${units[unit]}.';
    } else if (rule == null) {
      e['ruleCode'] = 'Choose a rule or enter a custom period.';
    }
    if (orderDate == null) e['orderDate'] = 'Enter the start date.';
    if (copyReceived != null && copyApplied == null) e['copyAppliedOn'] = 'Enter the date you applied for the copy.';
    if (copyApplied != null && orderDate != null && copyApplied!.compareTo(orderDate!) < 0) e['copyAppliedOn'] = 'Can\'t be before the start date.';
    if (copyApplied != null && copyReceived != null && copyReceived!.compareTo(copyApplied!) < 0) e['copyReceivedOn'] = 'Can\'t be before the date you applied.';
    setState(() => errors = e);
    if (e.isNotEmpty) return null;
    return LimitationInput(
      ruleCode: custom ? null : rule!.code,
      days: custom && unit == 0 ? n : null,
      months: custom && unit == 1 ? n : null,
      years: custom && unit == 2 ? n : null,
      label: custom ? label.text : null,
      copyTimeExcludable: custom && copyExcludable,
      orderDate: orderDate!,
      copyAppliedOn: copyApplied,
      copyReceivedOn: copyReceived,
      courtId: court?.id,
    );
  }

  Future<void> _calculate() async {
    final i = _build();
    if (i == null) return;
    setState(() => busy = true);
    try {
      final r = await LimitationService.instance.calculate(i);
      if (!mounted) return;
      setState(() {
        result = r;
        input = i;
        reviewed = false;
        if (title.text.isEmpty) title.text = r.name;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => errors = e.fields);
      if (e.code == 'LIMITATION_RULE_UNKNOWN') {
        // The rule went away: reload the list and offer a custom period.
        setState(() {
          _rules = LimitationService.instance.rules();
          rule = null;
          custom = true;
        });
        showToast(context, e.message, icon: LucideIcons.circleAlert);
      } else if (e.fields.isEmpty) {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final i = input;
    if (i == null || !reviewed) return;
    setState(() => saving = true);
    try {
      final c = await LimitationService.instance.save(i, reviewedAck: true, title: title.text, caseId: linkCase?.id, addToDiary: addToDiary);
      if (!mounted) return;
      showToast(context, addToDiary ? 'Saved. "Last date" added to your diary.' : 'Saved');
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CalculationDetailScreen(id: c.id, initial: c)));
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.fields['reviewedAck'] != null ? 'Tick "I have reviewed this result" first.' : (e.fields['title'] ?? apiErrorText(e)), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<String?> _date(String? current, {String? first}) async {
    final d = await pickDay(context, initial: current == null ? null : Fmt.day(current), first: first == null ? null : Fmt.day(first));
    return d == null ? null : Fmt.ymd(d);
  }

  Widget _err(String key) => errors[key] == null
      ? const SizedBox.shrink()
      : Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[key]!, style: AppText.caption.copyWith(color: AppColors.oxblood))));

  @override
  Widget build(BuildContext context) {
    final unitErr = errors['custom.days'] ?? errors['custom.months'] ?? errors['custom.years'];
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.bookmarkCheck, onTap: () => push(context, const SavedCalculationsScreen()))]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Limitation'),
          if (widget.caseInfo != null) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 6, Space.gutter, 0), child: Text('For ${widget.caseInfo!.title}', style: AppText.bodySm)),
          const SizedBox(height: Space.lg),
          FutureBuilder<List<LimitationRule>>(
            future: _rules,
            builder: (context, snap) {
              final rules = snap.data ?? const [];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (snap.connectionState != ConnectionState.done) const LoadingBlock(padding: EdgeInsets.all(Space.sm)),
                  if (snap.hasError) NoteBox('Couldn\'t load standard periods. You can still enter the period yourself.', icon: LucideIcons.circleAlert, tone: AppColors.ink2),
                  if (snap.hasData && rules.isEmpty) const NoteBox('Standard periods are coming soon. Enter the period yourself.', icon: LucideIcons.info),
                  if (rules.isNotEmpty) ...[
                    Segmented(items: const ['Standard rule', 'Custom period'], index: custom ? 1 : 0, onChanged: (i) => _edit(() => custom = i == 1)),
                    const SizedBox(height: Space.md),
                    if (!custom) ...[
                      SelectField(label: 'Proceeding', value: rule?.title ?? 'Choose a rule', onTap: () => _pickRule(rules)),
                      if (rule != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text([rule!.statuteRef, rule!.periodText].where((s) => s.isNotEmpty).join(' · '), style: AppText.caption)),
                      _err('ruleCode'),
                    ],
                  ],
                  if (snap.connectionState == ConnectionState.done && rules.isNotEmpty && errors['ruleCode'] != null && custom) _err('ruleCode'),
                ]),
              );
            },
          ),
          if (custom) ...[
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(width: 110, child: AppField(label: 'Period', controller: amount, hint: '30', keyboard: TextInputType.number, onChanged: (_) => _edit(() {}))),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 3), child: Segmented(items: const ['Days', 'Months', 'Years'], index: unit, onChanged: (i) => _edit(() => unit = i)))),
                ]),
                if (unitErr != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(unitErr, style: AppText.caption.copyWith(color: AppColors.oxblood))),
                const SizedBox(height: Space.md),
                AppField(label: 'Label (optional)', controller: label, hint: 'Appeal (custom)', error: errors['custom.label'], onChanged: (_) => _edit(() {})),
                const SizedBox(height: Space.sm),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Certified-copy time can be left out', style: AppText.titleSm),
                      Text('s.12(2): only if the law allows it for this period', style: AppText.caption),
                    ]),
                  ),
                  AppSwitch(value: copyExcludable, onChanged: (v) => _edit(() => copyExcludable = v)),
                ]),
              ]),
            ),
          ],
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectField(
                label: 'Start date (judgment / order / cause of action)',
                value: orderDate == null ? 'Pick date' : Fmt.dateLong(orderDate!),
                icon: LucideIcons.calendar,
                onTap: () async {
                  final d = await _date(orderDate);
                  if (d != null) _edit(() => orderDate = d);
                },
              ),
              _err('orderDate'),
              const SizedBox(height: Space.md),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(children: [
                    SelectField(
                      label: 'Copy applied on',
                      value: copyApplied == null ? 'Optional' : Fmt.date(copyApplied!),
                      icon: copyApplied == null ? LucideIcons.calendar : LucideIcons.x,
                      onTap: () async {
                        if (copyApplied != null) return _edit(() => copyApplied = null);
                        final d = await _date(null, first: orderDate);
                        if (d != null) _edit(() => copyApplied = d);
                      },
                    ),
                    _err('copyAppliedOn'),
                  ]),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(children: [
                    SelectField(
                      label: 'Copy received on',
                      value: copyReceived == null ? 'Optional' : Fmt.date(copyReceived!),
                      icon: copyReceived == null ? LucideIcons.calendar : LucideIcons.x,
                      onTap: () async {
                        if (copyReceived != null) return _edit(() => copyReceived = null);
                        final d = await _date(null, first: copyApplied ?? orderDate);
                        if (d != null) _edit(() => copyReceived = d);
                      },
                    ),
                    _err('copyReceivedOn'),
                  ]),
                ),
              ]),
              const SizedBox(height: Space.md),
              SelectField(
                label: 'Court (strongly advised)',
                value: court?.name ?? 'Choose court',
                leading: LucideIcons.landmark,
                onTap: () async {
                  final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true), fullscreen: true);
                  if (c != null) _edit(() => court = c.id.isEmpty ? null : CourtRef(id: c.id, name: c.name));
                },
              ),
              if (court == null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Without a court, holidays and weekends are not checked.', style: AppText.caption.copyWith(color: AppColors.amber))),
              const SizedBox(height: Space.lg),
              AppButton(busy ? 'Calculating…' : 'Calculate', icon: LucideIcons.calculator, onTap: busy ? null : _calculate),
            ]),
          ),
          if (result != null) ...[
            const SizedBox(height: Space.xl),
            LimitationResultView(r: result!),
            const SectionHeader('Save'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AppField(label: 'Title', controller: title, hint: 'Appeal against decree'),
                const SizedBox(height: Space.md),
                SelectField(
                  label: 'Case',
                  value: linkCase?.title ?? 'Not linked',
                  leading: LucideIcons.briefcase,
                  onTap: () async {
                    final c = await push<CaseInfo>(context, CasePickerScreen(selectedId: linkCase?.id, allowNone: true), fullscreen: true);
                    if (c != null) setState(() => linkCase = c.id.isEmpty ? null : c);
                  },
                ),
                const SizedBox(height: Space.sm),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Add "Last date" to diary', style: AppText.titleSm),
                      Text('10:00 AM on the last date, with reminders 15, 7 and 2 days before', style: AppText.caption),
                    ]),
                  ),
                  AppSwitch(value: addToDiary, onChanged: (v) => setState(() => addToDiary = v)),
                ]),
                const SizedBox(height: Space.sm),
                CheckRow(value: reviewed, label: 'I have reviewed this result', onChanged: (v) => setState(() => reviewed = v)),
                const SizedBox(height: Space.sm),
                AppButton(saving ? 'Saving…' : 'Save', icon: LucideIcons.bookmarkPlus, onTap: reviewed && !saving ? _save : null),
              ]),
            ),
          ],
        ],
      ),
    );
  }

  void _pickRule(List<LimitationRule> rules) => showAppSheet(
        context,
        title: 'Proceeding',
        child: Builder(
          builder: (ctx) => SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: GroupedList(children: [
              for (final r in rules)
                ListRow(
                  title: r.title,
                  subtitle: [r.statuteRef, r.periodText].where((s) => s.isNotEmpty).join(' · '),
                  trailing: r.code == rule?.code ? const Icon(LucideIcons.check, size: 18, color: AppColors.navy) : null,
                  chevron: false,
                  onTap: () {
                    _edit(() => rule = r);
                    Navigator.of(ctx).pop();
                  },
                ),
            ]),
          ),
        ),
      );
}

/// The result, laid out by the guide's legal UI rules (§4.3):
/// warnings shown in full, both dates when uncertain, numbered steps,
/// "How this was counted" closed by default, and the disclaimer always.
class LimitationResultView extends StatelessWidget {
  const LimitationResultView({super.key, required this.r});
  final LimitationResult r;

  /// Plain text for sharing; always carries the disclaimer.
  static String shareText(LimitationResult r, {String? title}) {
    final b = StringBuffer();
    if (title != null) b.writeln(title);
    b.writeln(r.certain
        ? 'Last date: ${Fmt.dateLong(r.adjustedDeadline)}'
        : 'Last date: between ${Fmt.dateLong(r.adjustedDeadline)} and ${Fmt.dateLong(r.latestPossibleDeadline ?? r.adjustedDeadline)}. File by the earlier date.');
    b.writeln('Start: ${Fmt.date(r.orderDate)} · ${r.name}${r.periodLabel.isEmpty ? '' : ' (${r.periodLabel})'}${r.court == null ? '' : ' · ${r.court!.name}'}');
    for (final w in r.warnings) {
      b.writeln('! $w');
    }
    for (final (i, s) in r.breakdown.indexed) {
      b.writeln('${i + 1}. ${s.text}');
    }
    b.writeln(r.disclaimer);
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final left = r.daysRemaining;
    final leftText = left < 0 ? 'Passed ${-left} day${left == -1 ? '' : 's'} ago' : (left == 0 ? 'Last day is today' : '$left day${left == 1 ? '' : 's'} left');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(color: left < 0 ? AppColors.oxbloodDeep : AppColors.navy, borderRadius: Radii.rXl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.certain ? 'LAST DATE TO FILE' : 'FILE BY THE EARLIER DATE', style: AppText.overline.copyWith(color: Colors.white54)),
            const SizedBox(height: 10),
            Text(Fmt.dateLong(r.adjustedDeadline), style: AppText.h2.copyWith(color: Colors.white)),
            if (!r.certain && r.latestPossibleDeadline != null) ...[
              const SizedBox(height: 6),
              Text(
                'Between ${Fmt.date(r.adjustedDeadline)} and ${Fmt.date(r.latestPossibleDeadline!)} (could be as late as ${Fmt.date(r.latestPossibleDeadline!)}). File by ${Fmt.date(r.adjustedDeadline)}.',
                style: AppText.bodySm.copyWith(color: Colors.white),
              ),
            ],
            const SizedBox(height: Space.md),
            Row(children: [
              Expanded(child: Text(leftText, style: AppText.titleSm.copyWith(color: Colors.white))),
              Pill(left < 0 ? 'Passed' : (left < 30 ? 'Act soon' : 'On track'), tone: left < 0 ? Tone.red : (left < 30 ? Tone.amber : Tone.green)),
            ]),
          ]),
        ),
      ),
      if (r.warnings.isNotEmpty) ...[
        const SizedBox(height: Space.sm),
        for (final w in r.warnings) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xs), child: WarningBox(w)),
      ],
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            KeyValue('Period', [r.name, if (r.periodLabel.isNotEmpty) r.periodLabel].join(' · ')),
            if (r.ruleStatuteRef != null) KeyValue('Rule', r.ruleStatuteRef!),
            KeyValue('Start date', Fmt.date(r.orderDate)),
            KeyValue('End of period', Fmt.date(r.periodEnd)),
            KeyValue('Copy time left out', '${r.copyDaysExcluded} day${r.copyDaysExcluded == 1 ? '' : 's'}'),
            KeyValue('Before court holidays', Fmt.date(r.rawDeadline)),
            KeyValue('Court', r.court?.name ?? 'Not chosen'),
          ]),
        ),
      ),
      const SectionHeader('Steps'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          child: Column(children: [
            for (final (i, s) in r.breakdown.indexed)
              Padding(
                padding: EdgeInsets.only(bottom: i == r.breakdown.length - 1 ? 0 : 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: s.step == 'uncertain' ? AppColors.amberSoft : AppColors.navySoft, shape: BoxShape.circle),
                    child: Text('${i + 1}', style: AppText.caption.copyWith(color: s.step == 'uncertain' ? AppColors.amber : AppColors.navy, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s.text, style: AppText.bodySm.copyWith(color: AppColors.ink))),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: false,
              title: Text('How this was counted', style: AppText.titleSm),
              childrenPadding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
              children: [
                for (final a in r.assumptions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('•  ', style: AppText.bodySm),
                      Expanded(child: Text(a, style: AppText.bodySm)),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: NoteBox(r.disclaimer, icon: LucideIcons.scale, tone: AppColors.ink, bg: AppColors.surfaceSunk),
      ),
      const SizedBox(height: Space.xs),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppButton('Copy summary', compact: true, icon: LucideIcons.copy, tone: ButtonTone.ghost, onTap: () {
          Clipboard.setData(ClipboardData(text: shareText(r)));
          showToast(context, 'Summary copied (with the disclaimer)', icon: LucideIcons.copy);
        }),
      ),
    ]);
  }
}
