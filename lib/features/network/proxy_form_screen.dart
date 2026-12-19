import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/court_service.dart' show Court;
import '../../data/api/diary_service.dart';
import '../../data/api/proxy_service.dart';
import '../courts/court_picker.dart';

/// A hearing from my diary that the request is for. The server fills in the rest.
class ProxyHearing {
  const ProxyHearing({required this.id, required this.date, required this.title, this.courtName, this.courtroom, this.itemNo, this.purpose});
  final String id;

  /// `YYYY-MM-DD`, an India day.
  final String date;
  final String title;
  final String? courtName;
  final String? courtroom;
  final int? itemNo;
  final String? purpose;

  /// What the server uses when no time is sent.
  DateTime get defaultTime {
    final d = Fmt.day(date);
    return Fmt.fromIst(DateTime(d.year, d.month, d.day, 11));
  }

  factory ProxyHearing.fromDiary(DiaryItem i) =>
      ProxyHearing(id: i.id, date: i.date, title: i.caseRef?.title ?? i.title, courtName: i.hearing?.court?.name, courtroom: i.hearing?.courtroom, itemNo: i.hearing?.itemNo, purpose: i.hearing?.purpose);
}

/// Why [t] can't be asked for, or null.
String? proxyTimeError(DateTime? t) {
  if (t == null) return 'Pick a date and time.';
  final d = t.difference(DateTime.now());
  if (d < proxyMinAhead) return 'Pick a time at least 30 minutes from now.';
  if (d > proxyMaxAhead) return 'Pick a time within the next 60 days.';
  return null;
}

/// Request a proxy from a hearing or by hand, or edit an open request
/// ([edit]). Pops with the saved [ProxyRequest].
class ProxyFormScreen extends StatefulWidget {
  const ProxyFormScreen({super.key, this.hearing, this.edit});
  final ProxyHearing? hearing;
  final ProxyRequest? edit;
  @override
  State<ProxyFormScreen> createState() => _ProxyFormScreenState();
}

class _ProxyFormScreenState extends State<ProxyFormScreen> {
  late ProxyHearing? hearing = widget.hearing;
  late String kind = widget.edit?.kind ?? 'pass_over';
  Court? court;

  /// Null with a hearing = 11:00 on its day.
  late DateTime? when = widget.edit?.neededAt;
  String? caseType;
  bool share = true;
  late bool paid = widget.edit?.feePaise != null;
  late final matter = TextEditingController(text: widget.edit?.matter);
  late final stage = TextEditingController(text: widget.edit?.stage);
  late final courtroom = TextEditingController(text: widget.edit?.details?.courtroom);
  late final itemNo = TextEditingController(text: widget.edit?.details?.itemNo?.toString());
  late final instructions = TextEditingController(text: widget.edit?.details?.instructions);
  late final fee = TextEditingController(text: switch (widget.edit?.feePaise) { final int p => p % 100 == 0 ? '${p ~/ 100}' : (p / 100).toStringAsFixed(2), _ => null });

  Map<String, String> errors = const {};
  bool busy = false;

  bool get editing => widget.edit != null;
  DateTime? get _effective => when ?? hearing?.defaultTime;

  @override
  void dispose() {
    for (final c in [matter, stage, courtroom, itemNo, instructions, fee]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickHearing() async {
    final h = await showPageSheet<ProxyHearing>(context, const _HearingPicker());
    if (h == null || !mounted) return;
    setState(() {
      hearing = h;
      when = null;
      court = null;
      errors = const {};
    });
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final start = Fmt.toIst(_effective != null && _effective!.isAfter(now) ? _effective! : now.add(const Duration(hours: 1)));
    final d = await pickDay(context, initial: start, first: Fmt.todayIst(), last: Fmt.toIst(now.add(proxyMaxAhead)));
    if (d == null || !mounted) return;
    final t = await pickTime(context, initial: TimeOfDay(hour: start.hour, minute: start.minute));
    if (t == null || !mounted) return;
    final w = Fmt.fromIst(DateTime(d.year, d.month, d.day, t.hour, t.minute));
    setState(() {
      when = w;
      final e = proxyTimeError(w);
      errors = {...errors}..remove('neededAt');
      if (e != null) errors = {...errors, 'neededAt': e};
    });
  }

  Future<void> _pickCourt() async {
    final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id));
    if (c == null || !mounted) return;
    setState(() {
      court = c;
      errors = {...errors}..remove('courtId');
    });
  }

  Future<void> _save() async {
    if (busy) return;
    final item = int.tryParse(itemNo.text.trim());
    final paise = paid ? Fmt.parsePaise(fee.text) : null;
    final timeChanged = !editing || when != widget.edit!.neededAt;
    final bad = <String, String>{
      if (matter.text.trim().isEmpty) 'matter': 'Say what the matter is about.',
      if (!editing && hearing == null && court == null) 'courtId': 'Choose the court.',
      if (timeChanged) 'neededAt': ?proxyTimeError(_effective),
      if (itemNo.text.trim().isNotEmpty && (item == null || item < 1 || item > 100000)) 'itemNo': 'Enter a number.',
      if (paid && paise == null) 'feePaise': 'Enter the fee in rupees.',
      if (paise != null && paise > 100000000) 'feePaise': 'The fee can be at most ₹10,00,000.',
    };
    setState(() => errors = bad);
    if (bad.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final ProxyRequest saved;
      if (editing) {
        final e = widget.edit!;
        String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
        final body = <String, Object?>{
          if (timeChanged) 'neededAt': when!.toUtc().toIso8601String(),
          if (matter.text.trim() != e.matter) 'matter': matter.text.trim(),
          if (t(stage) != e.stage) 'stage': t(stage),
          if (t(courtroom) != e.details?.courtroom) 'courtroom': t(courtroom),
          if (item != e.details?.itemNo) 'itemNo': item,
          if (t(instructions) != e.details?.instructions) 'instructions': t(instructions),
          if (paise != e.feePaise) 'feePaise': paise,
        };
        saved = body.isEmpty ? e : await ProxyService.instance.update(e.id, body);
      } else {
        saved = await ProxyService.instance.create(
          hearingId: hearing?.id,
          courtId: court?.id,
          neededAt: when,
          kind: kind,
          matter: matter.text,
          stage: stage.text,
          caseType: caseType,
          courtroom: courtroom.text,
          itemNo: item,
          instructions: instructions.text,
          feePaise: paise,
          shareCaseDetails: share,
        );
      }
      if (!mounted) return;
      showToast(context, editing ? 'Request updated.' : 'Sent to advocates near the court.');
      Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => errors = switch (e.code) {
            'NEEDED_AT_OUT_OF_RANGE' => {'neededAt': e.message},
            'CASE_HAS_NO_COURT' => {'courtId': e.message},
            _ => e.fields,
          });
      if (errors.isEmpty || !_shown.containsAll(errors.keys)) showApiError(context, e);
      // Accepted or expired meanwhile: show its current state.
      if (editing && (e.code == 'PROXY_NOT_OPEN' || e.status == 404)) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Fields with a place for their error.
  static const _shown = {'neededAt', 'courtId', 'matter', 'stage', 'courtroom', 'itemNo', 'instructions', 'feePaise'};

  Widget _err(String k) => errors[k] == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[k]!, style: AppText.caption.copyWith(color: AppColors.oxblood)));
  Widget _label(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: AppText.label.copyWith(color: AppColors.ink2)));

  @override
  Widget build(BuildContext context) {
    final h = hearing;
    const gap = SizedBox(height: Space.md);
    return Scaffold(
      appBar: TopBar(title: editing ? 'Edit request' : 'Request a proxy', showBack: false, actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          if (!editing) ...[
            _label('What do you need?'),
            Segmented(items: proxyKinds.values.toList(), index: proxyKinds.keys.toList().indexOf(kind), onChanged: (i) => setState(() => kind = proxyKinds.keys.elementAt(i))),
            const SizedBox(height: Space.lg),
            SelectField(label: 'Hearing from your diary', value: h == null ? 'None, fill in by hand' : '${h.title} · ${Fmt.relative(h.date)}', leading: LucideIcons.briefcase, onTap: _pickHearing),
            if (h != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(alignment: Alignment.centerLeft, child: TextLink('Fill in by hand instead', onTap: () => setState(() => hearing = null))),
              ),
            gap,
            SelectField(label: 'Court', value: court?.name ?? (h == null ? 'Choose the court' : h.courtName ?? 'From the case'), leading: LucideIcons.landmark, onTap: _pickCourt),
            _err('courtId'),
            gap,
          ],
          SelectField(
            label: 'When (India time)',
            value: _effective == null ? 'Pick a date and time' : '${Fmt.when(_effective!)}${when == null ? ' (usual time)' : ''}',
            leading: LucideIcons.clock,
            icon: LucideIcons.calendar,
            onTap: _pickWhen,
          ),
          _err('neededAt'),
          gap,
          AppField(
            label: 'Matter',
            controller: matter,
            hint: 'Cheque bounce, listed for arguments',
            helper: 'Every advocate near the court sees this. Don\'t name the parties.',
            maxLines: 2,
            error: errors['matter'],
          ),
          gap,
          AppField(label: 'Stage (optional)', controller: stage, hint: h == null ? 'Evidence' : 'From the case', error: errors['stage']),
          if (!editing && h == null) ...[
            gap,
            _label('Case type (optional)'),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: caseType == e.key, onTap: () => setState(() => caseType = caseType == e.key ? null : e.key))]),
            _err('caseType'),
          ],
          const SectionHeader('For the advocate who accepts', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          if (h != null) ...[
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Share case number and title', style: AppText.titleSm),
                  Text('Shown only after they accept.', style: AppText.caption),
                ]),
              ),
              AppSwitch(value: share, onChanged: (v) => setState(() => share = v)),
            ]),
            gap,
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AppField(label: 'Courtroom', controller: courtroom, hint: h?.courtroom ?? 'Optional', error: errors['courtroom'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Item no.', controller: itemNo, hint: h?.itemNo?.toString() ?? 'Optional', keyboard: TextInputType.number, error: errors['itemNo'])),
          ]),
          gap,
          AppField(label: 'Instructions (optional)', controller: instructions, hint: 'What should they say or seek?', maxLines: 3, error: errors['instructions']),
          const SizedBox(height: Space.lg),
          _label('Arrangement'),
          Row(children: [
            Expanded(child: _Option(title: 'Mutual favour', sub: 'No fee', on: !paid, onTap: () => setState(() => paid = false))),
            const SizedBox(width: Space.sm),
            Expanded(child: _Option(title: 'Offer a fee', sub: 'Paid directly', on: paid, onTap: () => setState(() => paid = true))),
          ]),
          if (paid) ...[
            gap,
            AppField(label: 'Fee', controller: fee, hint: '1,500', prefix: Text('₹', style: AppText.bodyStrong), keyboard: const TextInputType.numberWithOptions(decimal: true), error: errors['feePaise']),
          ],
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'Saving…' : (editing ? 'Save changes' : 'Send request'), onTap: busy ? null : _save)),
    );
  }
}

/// My hearings in the next 60 days that still have no outcome.
class _HearingPicker extends StatefulWidget {
  const _HearingPicker();
  @override
  State<_HearingPicker> createState() => _HearingPickerState();
}

class _HearingPickerState extends State<_HearingPicker> {
  List<DiaryItem>? items;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final today = Fmt.todayIst();
      final l = await DiaryService.instance.range(from: Fmt.ymd(today), to: Fmt.ymd(today.add(proxyMaxAhead)), kinds: const ['hearing']);
      if (mounted) setState(() => items = [for (final i in l) if (i.hearing?.outcome == null) i]);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = items;
    return Scaffold(
      appBar: const TopBar(title: 'Choose a hearing', showBack: false),
      body: error != null
          ? ErrorBlock(error: error!, onRetry: _load)
          : l == null
              ? const LoadingBlock()
              : ListView(
                  padding: EdgeInsets.only(top: Space.xs, bottom: pageBottom(context)),
                  children: [
                    if (l.isEmpty) const EmptyBlock('No upcoming hearings', icon: LucideIcons.calendar, detail: 'Fill in the court and time by hand.'),
                    if (l.isNotEmpty)
                      GroupedList(children: [
                        for (final i in l)
                          ListRow(
                            title: i.title,
                            subtitle: [Fmt.relative(i.date), ?i.hearing?.court?.name, ?i.hearing?.purpose].join(' · '),
                            onTap: () => Navigator.of(context).pop(ProxyHearing.fromDiary(i)),
                          ),
                      ]),
                  ],
                ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.title, required this.sub, required this.on, required this.onTap});
  final String title;
  final String sub;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: on ? AppColors.navy : AppColors.line, width: on ? 1.5 : 1)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.titleSm),
                Text(sub, style: AppText.caption),
              ]),
            ),
            Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 18, color: on ? AppColors.ink : AppColors.ink4),
          ]),
        ),
      );
}
