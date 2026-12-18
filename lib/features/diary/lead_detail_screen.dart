import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/court_service.dart';
import '../../data/api/lead_service.dart';
import '../../data/api/nearby_service.dart' show AdvocateCard;
import '../cases/case_detail_screen.dart';
import '../cases/client_requests_screen.dart';
import '../consultations/consultation_screen.dart';
import '../courts/court_picker.dart';
import '../nearby/advocate_picker_screen.dart';
import '../sos/sos_widgets.dart' show TimelineList;
import 'leads_screen.dart';

/// One lead (guide §12.b "Lead detail"): contact, call / WhatsApp (logged),
/// notes, edit, follow-up, the stage buttons valid for its stage (§12.h),
/// refer, delete with Undo. `LEAD_STAGE_INVALID` → message + refetch.
class LeadDetailScreen extends StatefulWidget {
  const LeadDetailScreen({super.key, required this.leadId, this.initial});
  final String leadId;
  final Lead? initial;
  @override
  State<LeadDetailScreen> createState() => _LeadDetailScreenState();
}

class _LeadDetailScreenState extends State<LeadDetailScreen> {
  late Lead? lead = widget.initial;
  Object? error;
  bool busy = false;
  bool loadedFull = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await LeadService.instance.lead(widget.leadId);
      if (mounted) {
        setState(() {
          lead = l;
          loadedFull = true;
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        showToast(context, 'Lead not found.', icon: LucideIcons.circleAlert);
        Navigator.of(context).maybePop();
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// Runs a change; on success shows the new lead and reloads activities.
  Future<void> _run(Future<Lead?> Function() f, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final l = await f();
      if (!mounted) return;
      if (l != null) setState(() => lead = l);
      if (done != null) showToast(context, done);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'LEAD_STAGE_INVALID':
          showToast(context, e.message, icon: LucideIcons.circleAlert);
          _load();
        case 'NOT_FOUND':
          showToast(context, 'Lead not found.', icon: LucideIcons.circleAlert);
          Navigator.of(context).maybePop();
        case 'LEAD_HAS_CONSULTATION':
          final cid = e.details?['consultationId'];
          if (cid == null) return showApiError(context, e);
          final open = await confirm(context, title: 'End the consultation first', message: 'This client has a live consultation with you. End it, then refer the lead.', action: 'Open consultation', destructive: false);
          if (open && mounted) push(context, ConsultationDetailScreen(id: '$cid'));
        case 'LEAD_REFER_SELF':
          showToast(context, 'You can\'t refer a lead to yourself.', icon: LucideIcons.circleAlert);
        case 'LEAD_REFER_TARGET_INVALID':
          showToast(context, 'You can refer a lead only to a verified advocate.', icon: LucideIcons.circleAlert);
        default:
          showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---- contact ----

  Future<void> _call() async {
    final l = lead!;
    final ok = await launchUrl(Uri(scheme: 'tel', path: l.phone)).catchError((_) => false);
    if (ok) _run(() async => (await LeadService.instance.log(l.id, 'called'), null).$2);
  }

  Future<void> _whatsapp() async {
    final l = lead!;
    final digits = l.phone!.replaceAll(RegExp(r'\D'), '');
    final n = digits.length == 10 ? '91$digits' : digits;
    final ok = await launchUrl(Uri.parse('https://wa.me/$n'), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (ok) _run(() async => (await LeadService.instance.log(l.id, 'whatsapp'), null).$2);
  }

  Future<void> _note() async {
    final text = await _askText(title: 'Add a note', label: 'Note', max: 1000, required: true);
    if (text == null) return;
    _run(() async => (await LeadService.instance.log(lead!.id, 'note', text: text), null).$2, done: 'Note added.');
  }

  Future<void> _edit() async {
    final l = await showAppSheet<Lead>(context, title: 'Edit lead', child: LeadForm(lead: lead));
    if (l != null && mounted) {
      setState(() => lead = l);
      _load();
    }
  }

  // ---- stage actions ----

  Future<void> _followUp() async {
    final l = lead!;
    final choice = await showAppSheet<String>(
      context,
      title: 'Follow-up',
      subtitle: 'One reminder per lead. It shows in your diary.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: GroupedList(margin: EdgeInsets.zero, children: [
            ListRow(title: l.followUpAt == null ? 'Set a time' : 'Change the time', leading: const Icon(LucideIcons.bellPlus, size: 18, color: AppColors.navy), onTap: () => Navigator.of(ctx).pop('set')),
            if (l.followUpAt != null) ListRow(title: 'Clear the follow-up', leading: const Icon(LucideIcons.bellOff, size: 18, color: AppColors.oxblood), onTap: () => Navigator.of(ctx).pop('clear')),
          ]),
        ),
      ),
    );
    if (choice == 'clear') return _run(() => LeadService.instance.setReminder(l.id, null), done: 'Follow-up cleared.');
    if (choice != 'set' || !mounted) return;
    final at = await _pickWhen(initial: l.followUpAt);
    if (at == null) return;
    _run(() => LeadService.instance.setReminder(l.id, Fmt.istIso(at)), done: 'Follow-up set.');
  }

  /// IST wall time picked by the user (future).
  Future<DateTime?> _pickWhen({DateTime? initial}) async {
    final start = initial == null ? null : Fmt.toIst(initial);
    final d = await pickDay(context, initial: start ?? Fmt.todayIst(), first: Fmt.todayIst(), last: Fmt.todayIst().add(const Duration(days: 365)));
    if (d == null || !mounted) return null;
    final t = await pickTime(context, initial: start == null ? null : TimeOfDay(hour: start.hour, minute: start.minute));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _consultation() async {
    final l = lead!;
    final r = await showAppSheet<(DateTime, int, String, String?)>(context, title: l.consultationAt == null ? 'Book a consultation' : 'Reschedule consultation', child: _ConsultForm(lead: l, pickWhen: _pickWhen));
    if (r == null) return;
    _run(() => LeadService.instance.bookConsultation(l.id, startsAt: Fmt.istIso(r.$1), durationMin: r.$2, mode: r.$3, place: r.$4), done: 'Consultation booked. It\'s in your diary.');
  }

  Future<void> _quote() async {
    final l = lead!;
    final amount = TextEditingController(text: l.feeQuotedPaise == null ? '' : (l.feeQuotedPaise! / 100).toStringAsFixed(l.feeQuotedPaise! % 100 == 0 ? 0 : 2));
    final note = TextEditingController();
    String? err;
    final ok = await showAppSheet<bool>(
      context,
      title: l.stage == 'quoted' ? 'Update quote' : 'Send a fee quote',
      child: StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Amount (₹)', controller: amount, keyboard: const TextInputType.numberWithOptions(decimal: true), prefix: const Text('₹ '), error: err),
            const SizedBox(height: Space.sm),
            AppField(label: 'Note (optional)', controller: note, hint: 'e.g. Drafting + 3 hearings', maxLines: 2),
            const SizedBox(height: Space.md),
            AppButton('Save quote', onTap: () {
              final p = Fmt.parsePaise(amount.text);
              if (p == null || p < 0 || p > 100000000000) return set(() => err = 'Enter an amount.');
              Navigator.of(ctx).pop(true);
            }),
          ]),
        ),
      ),
    );
    if (ok == true) _run(() => LeadService.instance.quote(l.id, Fmt.parsePaise(amount.text)!, note: note.text), done: 'Quote saved.');
  }

  Future<void> _convert() async {
    final l = lead!;
    final r = await showAppSheet<(String, String, Court?)>(context, title: 'Convert to a case', subtitle: 'Creates a case with ${l.name} as the client. The enquiry becomes an internal case note.', child: _ConvertForm(lead: l));
    if (r == null || busy) return;
    setState(() => busy = true);
    try {
      final (caseId, nl, linked) = await LeadService.instance.convert(l.id, title: r.$1, caseType: r.$2, courtId: r.$3?.id);
      if (!mounted) return;
      setState(() => lead = nl);
      showToast(context, linked ? 'Case created and linked to the client\'s account.' : 'Case created.');
      await push(context, CaseDetailScreen(caseId: caseId));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'LEAD_STAGE_INVALID') {
        showToast(context, e.message, icon: LucideIcons.circleAlert);
        _load();
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _close() async {
    final reason = await showAppSheet<String>(
      context,
      title: 'Close this lead',
      subtitle: 'Why is it closed? A live consultation with this client ends too.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: GroupedList(margin: EdgeInsets.zero, children: [
            for (final e in leadCloseReasons.entries) ListRow(title: e.value, onTap: () => Navigator.of(ctx).pop(e.key)),
          ]),
        ),
      ),
    );
    if (reason != null) _run(() => LeadService.instance.setStage(lead!.id, 'closed', reason: reason), done: 'Lead closed.');
  }

  Future<void> _refer() async {
    final a = await push<AdvocateCard>(context, const AdvocatePickerScreen(title: 'Refer to'));
    if (a == null || !mounted) return;
    final note = await _askText(title: 'Refer to ${a.name}', label: 'Note for them (optional)', max: 1000, action: 'Refer', subtitle: 'They get this as a new lead. Yours closes as referred.');
    if (note == null) return;
    _run(() => LeadService.instance.refer(lead!.id, a.id, note: note), done: 'Referred to ${a.name}.');
  }

  Future<void> _delete() async {
    final l = lead!;
    final ok = await confirm(context, title: 'Delete this lead?', message: 'It stays in Recently deleted for 30 days. Its follow-up and consultation reminders are removed.');
    if (!ok || !mounted) return;
    try {
      await LeadService.instance.delete(l.id);
      if (!mounted) return;
      final nav = Navigator.of(context);
      showUndoToast(context, 'Lead deleted', onUndo: () async {
        try {
          await LeadService.instance.restore(l.id);
          if (nav.mounted) showToast(nav.context, 'Lead restored');
        } catch (e) {
          if (nav.mounted) showApiError(nav.context, e);
        }
      });
      nav.maybePop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<String?> _askText({required String title, required String label, required int max, bool required = false, String action = 'Save', String? subtitle}) {
    final c = TextEditingController();
    String? err;
    return showAppSheet<String>(
      context,
      title: title,
      subtitle: subtitle,
      child: StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: label, controller: c, maxLines: 4, error: err),
            const SizedBox(height: Space.md),
            AppButton(action, onTap: () {
              final t = c.text.trim();
              if (required && t.isEmpty) return set(() => err = 'Write the note.');
              if (t.length > max) return set(() => err = 'Keep it under $max characters.');
              Navigator.of(ctx).pop(t);
            }),
          ]),
        ),
      ),
    );
  }

  // ---- UI ----

  /// Stage → buttons (guide §12.h).
  List<Widget> _stageButtons(Lead l) {
    if (l.retained) {
      return [AppButton('Open case', icon: LucideIcons.briefcase, onTap: l.caseId == null ? null : () => push(context, CaseDetailScreen(caseId: l.caseId!)))];
    }
    if (l.closed) {
      return [AppButton('Reopen', icon: LucideIcons.undo2, tone: ButtonTone.secondary, onTap: busy ? null : () => _run(() => LeadService.instance.setStage(l.id, 'contacted'), done: 'Lead reopened.'))];
    }
    final s = l.stage;
    final rows = <(String, IconData, VoidCallback, bool)>[
      if (s == 'new') ('Mark contacted', LucideIcons.phoneOutgoing, () => _run(() => LeadService.instance.setStage(l.id, 'contacted')), false),
      if (s == 'new' || s == 'contacted') ('Book consultation', LucideIcons.calendarPlus, _consultation, false),
      if (s == 'consultation') ('Reschedule consultation', LucideIcons.calendarClock, _consultation, false),
      if (s != 'quoted') ('Send quote', LucideIcons.indianRupee, _quote, false),
      if (s == 'quoted') ('Update quote', LucideIcons.indianRupee, _quote, false),
      ('Convert to case', LucideIcons.briefcase, _convert, true),
      ('Refer', LucideIcons.forward, _refer, false),
      ('Close', LucideIcons.circleX, _close, false),
    ];
    return [
      for (final r in rows.where((r) => r.$4)) AppButton(r.$1, icon: r.$2, onTap: busy ? null : r.$3),
      const SizedBox(height: Space.sm),
      GroupedList(margin: EdgeInsets.zero, children: [
        for (final r in rows.where((r) => !r.$4)) ListRow(title: r.$1, leading: Icon(r.$2, size: 18, color: r.$1 == 'Close' ? AppColors.oxblood : AppColors.navy), onTap: busy ? null : r.$3),
      ]),
    ];
  }

  String _activityText(LeadActivity a) {
    final d = a.data;
    return switch (a.kind) {
      'created' => 'Lead added',
      'called' => 'Called',
      'whatsapp' => 'WhatsApp message',
      'chat' => 'Chat',
      'note' => 'Note',
      'stage_changed' => 'Moved to ${leadStageLabel('${d['to'] ?? ''}')}',
      'consultation_booked' => 'Consultation booked${d['startsAt'] == null ? '' : ' for ${Fmt.time(DateTime.parse('${d['startsAt']}'))}, ${Fmt.date(Fmt.ymd(Fmt.toIst(DateTime.parse('${d['startsAt']}'))))}'}',
      'quote_sent' => 'Quote ${d['amountPaise'] is num ? Fmt.rupees((d['amountPaise'] as num).toInt()) : ''}',
      'reminder_set' => d['at'] == null ? 'Follow-up cleared' : 'Follow-up set for ${Fmt.time(DateTime.parse('${d['at']}'))}, ${Fmt.date(Fmt.ymd(Fmt.toIst(DateTime.parse('${d['at']}'))))}',
      'converted' => 'Converted to a case',
      'referred' => 'Referred',
      'closed' => 'Closed${d['reason'] == null ? '' : ' · ${leadClosedLabel('${d['reason']}')}'}',
      'reopened' => 'Reopened',
      _ => a.kind,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = lead;
    return Scaffold(
      appBar: TopBar(actions: [
        if (l != null && l.deletedAt == null) ...[
          if (!l.retained) CircleIconButton(LucideIcons.pencil, onTap: _edit),
          CircleIconButton(LucideIcons.trash2, onTap: _delete),
        ],
      ]),
      body: l == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, pageBottom(context)), children: [
                Row(children: [
                  Avatar(l.name, size: 56),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.name, style: AppText.h2),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        Pill(l.closed ? leadClosedLabel(l.closedReason) : leadStageLabel(l.stage), tone: leadStageTone(l.stage)),
                        if (l.matterType != null) Pill(matterLabel(l.matterType)),
                      ]),
                    ]),
                  ),
                ]),
                if (l.nextStep != null && !l.retained) ...[
                  const SizedBox(height: Space.md),
                  NoteBox(l.nextStep!, icon: LucideIcons.arrowRight, tone: AppColors.navy, bg: AppColors.navySoft),
                ],
                if (l.phone != null) ...[
                  const SizedBox(height: Space.md),
                  Row(children: [
                    Expanded(child: AppButton('Call', tone: ButtonTone.secondary, icon: LucideIcons.phone, onTap: _call)),
                    const SizedBox(width: Space.sm),
                    Expanded(child: AppButton('WhatsApp', tone: ButtonTone.secondary, icon: LucideIcons.messageCircle, onTap: _whatsapp)),
                  ]),
                ],
                const SectionHeader('Details', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                  child: Column(children: [
                    if (l.phone != null) KeyValue('Phone', l.phone!),
                    if (l.email != null) KeyValue('Email', l.email!),
                    KeyValue('Source', l.sourceText),
                    if (l.area != null) KeyValue('Area', l.area!),
                    KeyValue('Received', '${Fmt.time(l.receivedAt)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(l.receivedAt)))}'),
                    if (l.consultationAt != null) KeyValue('Consultation', '${Fmt.time(l.consultationAt!)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(l.consultationAt!)))}${l.consultationMode == null ? '' : ' · ${consultationModes[l.consultationMode] ?? l.consultationMode}'}'),
                    if (l.feeQuotedPaise != null) KeyValue('Fee quoted', Fmt.rupees(l.feeQuotedPaise!)),
                    if (l.followUpAt != null) KeyValue('Follow-up', '${Fmt.time(l.followUpAt!)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(l.followUpAt!)))}'),
                  ]),
                ),
                if (l.openRequestId != null) ...[
                  const SizedBox(height: Space.sm),
                  AppButton('See the client request', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.inbox, onTap: () => push(context, OpenRequestScreen(requestId: l.openRequestId!))),
                ],
                if (l.enquiry != null && l.enquiry!.isNotEmpty) ...[
                  const SectionHeader('Enquiry', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                  Text(l.enquiry!, style: AppText.body.copyWith(color: AppColors.ink)),
                ],
                if (l.deletedAt == null) ...[
                  const SectionHeader('Next', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                  ..._stageButtons(l),
                  if (l.isOpen) ...[
                    const SizedBox(height: Space.sm),
                    GroupedList(margin: EdgeInsets.zero, children: [
                      ListRow(title: l.followUpAt == null ? 'Set a follow-up' : 'Follow-up', subtitle: l.followUpAt == null ? null : '${Fmt.time(l.followUpAt!)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(l.followUpAt!)))}', leading: const Icon(LucideIcons.bell, size: 18, color: AppColors.ink2), onTap: busy ? null : _followUp),
                    ]),
                  ],
                ],
                SectionHeader('Activity', action: l.deletedAt == null ? 'Add note' : null, onAction: _note, padding: const EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                if (!loadedFull)
                  const LoadingBlock()
                else if (l.activities.isEmpty)
                  Text('Nothing yet.', style: AppText.bodySm)
                else
                  TimelineList(rows: [
                    for (final a in l.activities)
                      (Fmt.time(a.at), _activityText(a), a.text, a.kind == 'note' ? AppColors.navy : (a.kind == 'converted' ? AppColors.green : null)),
                  ]),
              ]),
            ),
    );
  }
}

class _ConsultForm extends StatefulWidget {
  const _ConsultForm({required this.lead, required this.pickWhen});
  final Lead lead;
  final Future<DateTime?> Function({DateTime? initial}) pickWhen;
  @override
  State<_ConsultForm> createState() => _ConsultFormState();
}

class _ConsultFormState extends State<_ConsultForm> {
  DateTime? when;
  int duration = 30;
  late String mode = widget.lead.consultationMode ?? 'in_person';
  final place = TextEditingController();
  String? err;

  @override
  void dispose() {
    place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectField(
            label: 'When',
            value: when == null ? 'Pick a date and time' : '${Fmt.date(Fmt.ymd(when!))}, ${TimeOfDay.fromDateTime(when!).format(context)}',
            icon: LucideIcons.calendar,
            onTap: () async {
              final w = await widget.pickWhen(initial: widget.lead.consultationAt);
              if (w != null) setState(() => when = w);
            },
          ),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(err!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
          const SizedBox(height: Space.md),
          Text('Length', style: AppText.label),
          const SizedBox(height: Space.xs),
          Segmented(items: const ['15 min', '30 min', '45 min', '1 h'], index: [15, 30, 45, 60].indexOf(duration), onChanged: (i) => setState(() => duration = [15, 30, 45, 60][i])),
          const SizedBox(height: Space.md),
          Text('Mode', style: AppText.label),
          const SizedBox(height: Space.xs),
          Segmented(items: consultationModes.values.toList(), index: consultationModes.keys.toList().indexOf(mode), onChanged: (i) => setState(() => mode = consultationModes.keys.elementAt(i))),
          if (mode == 'in_person') ...[
            const SizedBox(height: Space.md),
            AppField(label: 'Place (optional)', controller: place, hint: 'e.g. Chamber, Shivajinagar'),
          ],
          const SizedBox(height: Space.md),
          AppButton('Book', onTap: () {
            final w = when;
            if (w == null || !w.isAfter(Fmt.toIst(DateTime.now().toUtc()))) return setState(() => err = 'Pick a time in the future.');
            Navigator.of(context).pop((w, duration, mode, mode == 'in_person' ? place.text : null));
          }),
        ]),
      );
}

class _ConvertForm extends StatefulWidget {
  const _ConvertForm({required this.lead});
  final Lead lead;
  @override
  State<_ConvertForm> createState() => _ConvertFormState();
}

class _ConvertFormState extends State<_ConvertForm> {
  late final title = TextEditingController(text: widget.lead.name);
  late String type = caseTypes.containsKey(widget.lead.matterType) ? widget.lead.matterType! : 'other';
  Court? court;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppField(label: 'Case title', controller: title),
          const SizedBox(height: Space.md),
          Text('Case type', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: type == e.key, onTap: () => setState(() => type = e.key)),
          ]),
          const SizedBox(height: Space.md),
          SelectField(
            label: 'Court (optional)',
            value: court?.name ?? 'No court yet',
            onTap: () async {
              final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true));
              if (c != null) setState(() => court = c.id.isEmpty ? null : c);
            },
          ),
          const SizedBox(height: Space.md),
          AppButton('Create case', icon: LucideIcons.briefcase, onTap: () => Navigator.of(context).pop((title.text.trim().isEmpty ? widget.lead.name : title.text.trim(), type, court))),
        ]),
      );
}
