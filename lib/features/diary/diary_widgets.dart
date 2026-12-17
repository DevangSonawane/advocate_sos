import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/court_service.dart';
import '../../data/api/diary_service.dart';
import '../cases/case_detail_screen.dart';
import '../cases/case_picker.dart';
import '../cases/saved_calculations_screen.dart';
import 'lead_detail_screen.dart';
import 'notes_screen.dart';

Color diaryColor(String kind) => switch (kind) {
      'hearing' => AppColors.navy,
      'appointment' => AppColors.brass,
      'reminder' => AppColors.ink3,
      _ => AppColors.green,
    };

/// One diary item: time column (IST) or "All day", colour rule, title.
class DiaryItemRow extends StatelessWidget {
  const DiaryItemRow({super.key, required this.item, this.onTap});
  final DiaryItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final ist = Fmt.toIst(i.startsAt);
    final String sub;
    Widget? badge;
    switch (i.kind) {
      case 'hearing':
        final h = i.hearing;
        sub = [?h?.court?.name, if (h?.courtroom != null) 'Room ${h!.courtroom}', if (h?.itemNo != null) 'Item ${h!.itemNo}', ?h?.purpose].join(' · ');
        if (h?.status == 'overdue') badge = const Pill('Update outcome', tone: Tone.red);
        if (h?.status == 'done') badge = const Pill('Done', tone: Tone.green);
      case 'holiday':
        final hol = i.holiday;
        sub = [
          if (i.endDate != null) Fmt.range(i.date, i.endDate),
          if (hol != null && hol.courts.isNotEmpty) hol.courts.map((c) => c.name).join(', '),
          if (hol?.holidayKind == 'vacation') Holiday.filingLabel(hol!.filingOpen),
        ].join(' · ');
      default:
        sub = [
          if (i.durationMin != null) '${i.durationMin} min',
          ?i.place,
          if (i.caseRef != null) i.caseRef!.title,
          if (i.isLimitation) 'Limitation',
        ].join(' · ');
        if (i.isLimitation) badge = const Pill('Last date', tone: Tone.red, icon: LucideIcons.hourglass);
    }
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 56,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.allDay ? 'All day' : DateFormat('h:mm').format(ist), style: AppText.label.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            if (!i.allDay) Text(DateFormat('a').format(ist), style: AppText.caption),
          ]),
        ),
        Container(width: 2.5, height: 38, margin: const EdgeInsets.only(right: 12), decoration: BoxDecoration(color: diaryColor(i.kind), borderRadius: BorderRadius.circular(2))),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.title, style: AppText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text(sub.isEmpty ? DiaryItem.kindLabel(i.kind) : sub, style: AppText.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (badge != null) ...[const SizedBox(height: 6), badge],
          ]),
        ),
      ]),
    );
    return onTap == null ? row : Pressable(onTap: onTap, scale: 0.99, child: row);
  }
}

/// Opens what a diary item points to. Returns after the user comes back.
Future<void> openDiaryItem(BuildContext context, DiaryItem i) async {
  switch (i.kind) {
    case 'hearing':
      if (i.caseRef != null) await push(context, CaseDetailScreen(caseId: i.caseRef!.id, initialTab: 1));
    case 'holiday':
      await _holidaySheet(context, i);
    default:
      // A saved calculation's "Last date" entry opens the calculation; it is
      // never edited or deleted from the diary.
      if (i.limitationCalcId != null) {
        await push(context, CalculationDetailScreen(id: i.limitationCalcId!));
      } else if (i.leadId != null) {
        await push(context, LeadDetailScreen(leadId: i.leadId!));
      } else if (i.noteId != null) {
        await push(context, NoteEditorScreen(noteId: i.noteId!));
      } else {
        await push(context, DiaryEntryScreen(id: i.id));
      }
  }
}

Future<void> _holidaySheet(BuildContext context, DiaryItem i) {
  final h = i.holiday;
  return showAppSheet(
    context,
    title: i.title,
    subtitle: Fmt.range(i.date, i.endDate),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KeyValue('Kind', h?.holidayKind == 'vacation' ? 'Vacation' : 'Holiday'),
          KeyValue('Scope', switch (h?.scope) { 'state' => h?.state ?? 'State', 'court' => 'This court', _ => 'National' }),
          if (h?.holidayKind == 'vacation') KeyValue('Filing', Holiday.filingLabel(h?.filingOpen)),
          if (h != null && h.courts.isNotEmpty) KeyValue('Your courts', h.courts.map((c) => c.name).join('\n')),
        ]),
      ),
    ),
  );
}

// ───────────────────────────── Add / edit entry ─────────────────────────────

/// "Add entry": appointment, reminder, or a hearing (pick a case, then
/// `POST /v1/cases/{id}/hearings`; hearings aren't diary entries).
Future<bool> addDiaryEntry(BuildContext context, {DateTime? day}) async {
  final kind = await showAppSheet<String>(
    context,
    title: 'Add to diary',
    child: Builder(
      builder: (ctx) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: GroupedList(inset: 68, children: [
          ListRow(leading: const IconTile(LucideIcons.users), title: 'Appointment', subtitle: 'Meeting with a time and length', onTap: () => Navigator.of(ctx).pop('appointment')),
          ListRow(leading: const IconTile(LucideIcons.bell), title: 'Reminder', subtitle: 'Something to do at a time', onTap: () => Navigator.of(ctx).pop('reminder')),
          ListRow(leading: const IconTile(LucideIcons.gavel), title: 'Hearing', subtitle: 'Add a date to one of your cases', onTap: () => Navigator.of(ctx).pop('hearing')),
        ]),
      ),
    ),
  );
  if (kind == null || !context.mounted) return false;
  if (kind == 'hearing') {
    final c = await showPageSheet<CaseInfo>(context, const CasePickerScreen(activeOnly: true, title: 'Hearing for which case?'));
    if (c == null || !context.mounted) return false;
    try {
      final h = await addHearingSheet(context, c.id);
      if (h != null && context.mounted) showToast(context, 'Hearing added on ${Fmt.date(h.date)}');
      return h != null;
    } on ApiException catch (e) {
      if (context.mounted) showApiError(context, e);
      return false;
    }
  }
  return await showDiaryEntryForm(context, kind: kind, day: day) != null;
}

/// New / edit appointment or reminder, as a sheet like the other add forms.
Future<DiaryEntry?> showDiaryEntryForm(BuildContext context, {required String kind, DiaryEntry? edit, DateTime? day}) => showAppSheet<DiaryEntry>(
      context,
      title: '${edit == null ? 'New' : 'Edit'} $kind',
      child: DiaryEntryForm(kind: kind, edit: edit, day: day),
    );

/// Create or edit an appointment / reminder (`POST` / `PATCH /v1/diary/events`).
class DiaryEntryForm extends StatefulWidget {
  const DiaryEntryForm({super.key, required this.kind, this.edit, this.day});
  final String kind;
  final DiaryEntry? edit;
  final DateTime? day;
  @override
  State<DiaryEntryForm> createState() => _DiaryEntryFormState();
}

class _DiaryEntryFormState extends State<DiaryEntryForm> {
  DiaryEntry? get e => widget.edit;
  bool get appt => widget.kind == 'appointment';

  late final title = TextEditingController(text: e?.title);
  late final place = TextEditingController(text: e?.place);
  late final note = TextEditingController(text: e?.note);
  late DateTime day = e == null ? (widget.day ?? Fmt.todayIst()) : DateUtils.dateOnly(Fmt.toIst(e!.startsAt));
  late TimeOfDay time = e == null ? const TimeOfDay(hour: 10, minute: 30) : TimeOfDay.fromDateTime(Fmt.toIst(e!.startsAt));
  late int? duration = e?.durationMin ?? (appt ? 30 : null);
  late DiaryCaseRef? caseRef = e?.caseRef;

  /// Server defaults: reminder at the time, appointment 1 hour before.
  late final reminders = <int>{...?e?.remindBeforeMin, if (e == null) appt ? 60 : 0};
  Map<String, String> errors = {};
  bool busy = false;

  @override
  void dispose() {
    for (final c in [title, place, note]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime get wall => DateTime(day.year, day.month, day.day, time.hour, time.minute);

  Future<void> _save() async {
    final local = {
      if (title.text.trim().isEmpty) 'title': 'Title is required.',
      if (reminders.length > 3) 'remindBeforeMin': 'At most 3 reminders.',
    };
    setState(() => errors = local);
    if (local.isNotEmpty) return;
    setState(() => busy = true);
    final starts = Fmt.istIso(wall);
    final rem = reminders.toList()..sort();
    try {
      final DiaryEntry saved;
      if (e == null) {
        saved = await DiaryService.instance.add(
          kind: widget.kind,
          title: title.text,
          startsAt: starts,
          durationMin: appt ? duration : null,
          place: place.text,
          note: note.text,
          caseId: caseRef?.id,
          remindBeforeMin: rem,
        );
      } else {
        String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
        final body = <String, Object?>{
          if (title.text.trim() != e!.title) 'title': title.text.trim(),
          if (!Fmt.toIst(e!.startsAt).isAtSameMomentAs(wall)) 'startsAt': starts,
          if (appt && duration != e!.durationMin) 'durationMin': duration,
          if (t(place) != e!.place) 'place': t(place),
          if (t(note) != e!.note) 'note': t(note),
          if (caseRef?.id != e!.caseRef?.id) 'caseId': caseRef?.id,
          if (rem.join(',') != ([...e!.remindBeforeMin]..sort()).join(',')) 'remindBeforeMin': rem,
        };
        saved = body.isEmpty ? e! : await DiaryService.instance.update(e!.id, body);
      }
      if (!mounted) return;
      showToast(context, e == null ? 'Added to diary' : 'Entry updated');
      Navigator.of(context).pop(saved);
    } on ApiException catch (err) {
      if (!mounted) return;
      // A toast would be hidden behind the sheet, so show it in the form.
      setState(() => errors = err.fields.isEmpty ? {'form': apiErrorText(err)} : err.fields);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _err(String k) => errors[k] == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[k]!, style: AppText.caption.copyWith(color: AppColors.oxblood)));

  @override
  Widget build(BuildContext context) {
    // Part-height: the fields scroll and Save stays in view.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppField(label: 'Title', controller: title, hint: appt ? 'Client meeting: Deshpande' : 'File vakalatnama', error: errors['title']),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: SelectField(
                label: 'Date',
                value: DateFormat('d MMM y').format(day),
                icon: LucideIcons.calendar,
                onTap: () async {
                  final d = await pickDay(context, initial: day);
                  if (d != null) setState(() => day = d);
                },
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: SelectField(
                label: 'Time (IST)',
                value: DateFormat('h:mm a').format(wall),
                icon: LucideIcons.clock,
                onTap: () async {
                  final t = await pickTime(context, initial: time);
                  if (t != null) setState(() => time = t);
                },
              ),
            ),
          ]),
          _err('startsAt'),
          if (appt) ...[
            const SizedBox(height: Space.md),
            Text('Duration', style: AppText.label.copyWith(color: AppColors.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in const [15, 30, 45, 60, 90, 120]) ChoiceChipX(m < 60 ? '$m min' : '${m / 60 == (m ~/ 60) ? m ~/ 60 : m / 60} h', selected: duration == m, onTap: () => setState(() => duration = m)),
            ]),
            _err('durationMin'),
            const SizedBox(height: Space.md),
            AppField(label: 'Place', controller: place, hint: 'Chamber', error: errors['place']),
          ],
          const SizedBox(height: Space.md),
          SelectField(
            label: 'Case (optional)',
            value: caseRef?.title ?? 'Not linked',
            leading: LucideIcons.briefcase,
            onTap: () async {
              final c = await showPageSheet<CaseInfo>(context, CasePickerScreen(selectedId: caseRef?.id, allowNone: true));
              if (c != null) setState(() => caseRef = c.id.isEmpty ? null : DiaryCaseRef(id: c.id, title: c.title, caseNo: c.caseNo));
            },
          ),
          _err('caseId'),
          const SizedBox(height: Space.md),
          Text('Remind me (up to 3)', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in remindChoices.entries)
              ChoiceChipX(r.value, selected: reminders.contains(r.key), onTap: () => setState(() {
                    if (reminders.contains(r.key)) {
                      reminders.remove(r.key);
                    } else if (reminders.length < 3) {
                      reminders.add(r.key);
                    } else {
                      errors = {...errors, 'remindBeforeMin': 'At most 3 reminders.'};
                    }
                  })),
          ]),
          _err('remindBeforeMin'),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(reminders.isEmpty ? 'No reminder.' : 'You\'ll get a notification at each reminder time.', style: AppText.caption)),
          const SizedBox(height: Space.md),
          AppField(label: 'Note', controller: note, hint: 'Bring the sale deed', maxLines: 3, error: errors['note']),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.sm),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _err('form'),
            if (errors['form'] != null) const SizedBox(height: Space.xs),
            AppButton(busy ? 'Saving…' : 'Save', onTap: busy ? null : _save),
          ]),
        ),
      ]),
    );
  }
}

/// Entry detail (`GET /v1/diary/events/{id}`) with edit and delete.
class DiaryEntryScreen extends StatefulWidget {
  const DiaryEntryScreen({super.key, required this.id});
  final String id;
  @override
  State<DiaryEntryScreen> createState() => _DiaryEntryScreenState();
}

class _DiaryEntryScreenState extends State<DiaryEntryScreen> {
  DiaryEntry? e;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await DiaryService.instance.entry(widget.id);
      if (mounted) setState(() => e = x);
    } catch (err) {
      if (!mounted) return;
      if (err is ApiException && err.code == 'NOT_FOUND') return showApiError(context, err, popOnNotFound: true);
      setState(() => error = err);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: 'Delete entry?', message: 'Its reminders are cancelled too.')) return;
    try {
      await DiaryService.instance.delete(widget.id);
      if (!mounted) return;
      showToast(context, 'Entry deleted', icon: LucideIcons.trash2);
      Navigator.of(context).pop();
    } catch (err) {
      if (mounted) showApiError(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = e;
    final limitation = x?.limitationCalcId != null;
    return Scaffold(
      appBar: TopBar(actions: [
        if (x != null && !limitation)
          CircleIconButton(LucideIcons.pencil, onTap: () async {
            final saved = await showDiaryEntryForm(context, kind: x.kind, edit: x);
            if (saved != null && mounted) setState(() => e = saved);
          }),
      ]),
      body: x == null
          ? (error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load))
          : ListView(
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0), child: Align(alignment: Alignment.centerLeft, child: Pill(DiaryItem.kindLabel(x.kind), tone: x.kind == 'appointment' ? Tone.brass : Tone.neutral))),
                PageHeading(x.title, padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0)),
                const SizedBox(height: Space.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                    child: Column(children: [
                      KeyValue('When', DateFormat('EEE, d MMM y · h:mm a').format(Fmt.toIst(x.startsAt))),
                      if (x.durationMin != null) KeyValue('Duration', '${x.durationMin} min'),
                      if (x.place != null) KeyValue('Place', x.place!),
                      KeyValue('Reminders', x.remindBeforeMin.isEmpty ? 'None' : x.remindBeforeMin.map(remindLabel).join(', ')),
                      if (x.caseRef != null) KeyValue('Case', x.caseRef!.title),
                    ]),
                  ),
                ),
                if (x.note != null) ...[
                  const SectionHeader('Note'),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: AppCard(child: Text(x.note!, style: AppText.body.copyWith(color: AppColors.ink)))),
                ],
                const SizedBox(height: Space.md),
                if (x.caseRef != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                    child: AppButton('Open case', icon: LucideIcons.briefcase, tone: ButtonTone.secondary, onTap: () => push(context, CaseDetailScreen(caseId: x.caseRef!.id))),
                  ),
                if (x.leadId != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                    child: AppButton('Open lead', icon: LucideIcons.userPlus, tone: ButtonTone.secondary, onTap: () => push(context, LeadDetailScreen(leadId: x.leadId!))),
                  ),
                if (x.noteId != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                    child: AppButton('Open note', icon: LucideIcons.stickyNote, tone: ButtonTone.secondary, onTap: () => push(context, NoteEditorScreen(noteId: x.noteId!))),
                  ),
                if (limitation)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppButton('Open calculation', icon: LucideIcons.calculator, onTap: () => push(context, CalculationDetailScreen(id: x.limitationCalcId!))),
                  )
                else
                  Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: AppButton('Delete entry', icon: LucideIcons.trash2, tone: ButtonTone.ghost, onTap: _delete)),
              ],
            ),
    );
  }
}
