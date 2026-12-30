import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/client_case_service.dart';
import '../../data/api/limitation_service.dart';
import '../../data/api/pager.dart';
import '../../data/api/proxy_service.dart';
import '../chat/chat_screen.dart';
import '../courtdata/court_tab.dart';
import '../courts/court_detail_screen.dart';
import '../courts/live_links.dart';
import '../network/proxy_detail_screen.dart';
import '../network/proxy_form_screen.dart';
import 'case_form_screen.dart';
import 'cases_screen.dart' show hearingStatusPill;
import 'document_vault_screen.dart';
import 'limitation_screen.dart';
import 'saved_calculations_screen.dart';

/// Case detail (`GET /v1/cases/{id}`) with tabs Overview, Hearings, Notes,
/// Fees, Documents, Limitation and From court.
class CaseDetailScreen extends StatefulWidget {
  const CaseDetailScreen({super.key, required this.caseId, this.initial, this.initialTab = 0});
  final String caseId;

  /// The list item, so the header shows at once.
  final CaseInfo? initial;
  final int initialTab;

  /// [initialTab] of "From court" (M17).
  static const courtTab = 6;
  @override
  State<CaseDetailScreen> createState() => _CaseDetailScreenState();
}

class _CaseDetailScreenState extends State<CaseDetailScreen> {
  static const tabs = ['Overview', 'Hearings', 'Notes', 'Fees', 'Documents', 'Limitation', 'From court'];
  late int tab = widget.initialTab;
  CaseDetail? d;
  Object? error;

  /// Bumped to make the tabs reload after a change made here.
  int rev = 0;

  CaseInfo? get info => d?.info ?? widget.initial;
  String get id => widget.caseId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final x = await CaseService.instance.detail(id);
      if (mounted) {
        setState(() {
          d = x;
          error = null;
          rev++;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.code == 'NOT_FOUND') {
        showApiError(context, e, popOnNotFound: true);
        return;
      }
      setState(() => error = e);
    }
  }

  Future<void> _menu() async {
    final c = info;
    if (c == null) return;
    final action = await showAppSheet<String>(
      context,
      title: c.title,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Builder(
          builder: (ctx) => GroupedList(inset: 56, children: [
            ListRow(leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), title: 'Edit case', onTap: () => Navigator.of(ctx).pop('edit')),
            ListRow(
              leading: Icon(c.disposed ? LucideIcons.archiveRestore : LucideIcons.archive, size: 18, color: AppColors.ink2),
              title: c.disposed ? 'Reopen case' : 'Mark disposed',
              onTap: () => Navigator.of(ctx).pop('dispose'),
            ),
            ListRow(leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), title: 'Delete case', titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood), onTap: () => Navigator.of(ctx).pop('delete')),
          ]),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        final saved = await push<CaseInfo>(context, CaseFormScreen(edit: c), fullscreen: true);
        if (saved != null) _reload();
      case 'dispose':
        c.disposed ? await _reopen() : await _dispose();
      case 'delete':
        if (!await confirm(context, title: 'Delete case?', message: 'It moves to Recently deleted. You can restore it for 30 days.')) return;
        try {
          await CaseService.instance.delete(id);
          if (!mounted) return;
          showToast(context, 'Case deleted. Restore it from Recently deleted.', icon: LucideIcons.trash2);
          Navigator.of(context).pop();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
    }
  }

  Future<void> _dispose() async {
    final stage = TextEditingController(text: 'Disposed');
    final ok = await showAppSheet<bool>(
      context,
      title: 'Mark disposed',
      subtitle: 'The case leaves Active and its hearing reminders stop. You can reopen it later.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Stage', controller: stage, hint: 'Disposed: acquitted'),
            const SizedBox(height: Space.md),
            AppButton('Mark disposed', onTap: () => Navigator.of(ctx).pop(true)),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await CaseService.instance.setDisposed(id, true, stage: stage.text.trim().isEmpty ? null : stage.text.trim());
      if (mounted) showToast(context, 'Case marked disposed');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _reopen() async {
    try {
      await CaseService.instance.setDisposed(id, false);
      if (mounted) showToast(context, 'Case reopened');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = info;
    return Scaffold(
      appBar: TopBar(actions: [if (c != null) CircleIconButton(LucideIcons.ellipsis, onTap: _menu)]),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            if (c == null && error == null) const LoadingBlock(),
            if (c == null && error != null) ErrorBlock(error: error!, onRetry: _reload),
            if (c != null) ..._header(c),
            if (c != null) ...[
              const SizedBox(height: Space.md),
              UnderlineTabs(items: tabs, index: tab, onChanged: (i) => setState(() => tab = i)),
              const SizedBox(height: Space.md),
              switch (tab) {
                0 => d == null ? (error != null ? ErrorBlock(error: error!, onRetry: _reload) : const LoadingBlock()) : _Overview(d: d!, onChanged: _reload, onCourt: () => setState(() => tab = CaseDetailScreen.courtTab)),
                1 => _HearingsTab(key: ValueKey('h$rev'), caseId: id, title: c.title, courtName: c.court?.name, disposed: c.disposed, onChanged: _reload, onReopen: _reopen),
                2 => _NotesTab(key: ValueKey('n$rev'), caseId: id),
                3 => _FeesTab(key: ValueKey('f$rev'), caseId: id, onChanged: _reload),
                4 => CaseDocumentsTab(key: ValueKey('d$rev'), caseId: id, onChanged: _reload),
                CaseDetailScreen.courtTab => CourtTab(key: ValueKey('c$rev'), caseInfo: c, onChanged: _reload),
                _ => _CalcsTab(key: ValueKey('l$rev'), caseInfo: c),
              },
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _header(CaseInfo c) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(c.typeLabel, tone: c.type == 'criminal' ? Tone.red : Tone.navy),
              if (c.stage != null) Pill(c.stage!),
              if (c.disposed) const Pill('Disposed', icon: LucideIcons.archive),
            ]),
            const SizedBox(height: 14),
            Text(c.title, style: AppText.h1.copyWith(fontSize: 28)),
            const SizedBox(height: 8),
            Row(children: [
              Flexible(child: Text([?c.caseNo, ?c.court?.name].join(' · '), style: AppText.body)),
              if (c.court != null && c.court!.isLive) ...[const SizedBox(width: 4), LiveButton(c.court!)],
            ]),
            if (c.cnr != null) ...[
              const SizedBox(height: 14),
              Pressable(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: c.cnr!));
                  showToast(context, 'CNR copied', icon: LucideIcons.copy);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('CNR', style: AppText.overline.copyWith(fontSize: 10)),
                    const SizedBox(width: 8),
                    Text(c.cnr!, style: AppText.mono.copyWith(color: AppColors.ink)),
                    const SizedBox(width: 8),
                    const Icon(LucideIcons.copy, size: 13, color: AppColors.ink3),
                  ]),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: Space.lg),
        if (c.disposed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(Space.md, 10, 10, 10),
              child: Row(children: [
                const Icon(LucideIcons.archive, size: 18, color: AppColors.ink2),
                const SizedBox(width: 10),
                Expanded(child: Text('This case is closed. Reopen it to add hearings.', style: AppText.bodySm)),
                AppButton('Reopen', compact: true, expand: false, tone: ButtonTone.secondary, onTap: _reopen),
              ]),
            ),
          )
        else if (c.nextHearing != null)
          Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: _NextHearing(c: c, onRecord: () => setState(() => tab = 1))),
      ];
}

class _NextHearing extends StatelessWidget {
  const _NextHearing({required this.c, required this.onRecord});
  final CaseInfo c;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final nh = c.nextHearing!;
    final day = Fmt.day(nh.date);
    final overdue = c.overdue;
    return Container(
      padding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: overdue ? AppColors.oxbloodDeep : AppColors.navy,
        borderRadius: BorderRadius.circular(22),
        image: overdue ? null : const DecorationImage(image: AssetImage('assets/images/welcome_bg.jpg'), fit: BoxFit.cover),
      ),
      child: Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(DateFormat('MMM').format(day).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 9.5)),
            const SizedBox(height: 2),
            Text(DateFormat('d').format(day), style: AppText.h2.copyWith(fontSize: 21, height: 1, color: AppColors.navyDeep)),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(overdue ? 'Hearing passed · outcome not recorded' : 'Next hearing · ${Fmt.relative(nh.date)}',
                style: AppText.caption.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(nh.purpose ?? 'Listed', style: AppText.titleSm.copyWith(color: Colors.white)),
            if (c.courtroom != null) ...[const SizedBox(height: 2), Text('Courtroom ${c.courtroom}', style: AppText.caption.copyWith(color: Colors.white70))],
          ]),
        ),
        if (overdue)
          Pressable(
            onTap: onRecord,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
              child: Text('Record outcome', style: AppText.label.copyWith(color: AppColors.oxbloodDeep)),
            ),
          ),
      ]),
    );
  }
}

Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: w);

// ───────────────────────────── Overview ─────────────────────────────

class _Overview extends StatefulWidget {
  const _Overview({required this.d, required this.onChanged, required this.onCourt});
  final CaseDetail d;

  /// Shows the "From court" tab.
  final VoidCallback onCourt;
  final Future<void> Function() onChanged;
  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  late bool shared = widget.d.info.sharedWithClient;
  late bool feesShared = widget.d.info.feesSharedWithClient;

  Future<void> _toggle(String key, bool v) async {
    setState(() => key == 'sharedWithClient' ? shared = v : feesShared = v);
    try {
      await CaseService.instance.update(widget.d.info.id, {key: v});
    } catch (e) {
      if (!mounted) return;
      setState(() => key == 'sharedWithClient' ? shared = !v : feesShared = !v);
      showApiError(context, e);
    }
  }

  Future<void> _message(CaseClient c) async {
    try {
      final t = await ChatService.instance.openWith(c.accountId!);
      if (mounted) push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _unlink(CaseClient c) async {
    final ok = await confirm(context, title: 'Remove ${c.accountName ?? c.name ?? 'this client'}?', message: 'They can\'t see this case any more. Linking them again needs a new consultation request. To only hide the case, turn off sharing instead.', action: 'Remove client');
    if (!ok || !mounted) return;
    try {
      await ClientCaseService.instance.unlinkClient(widget.d.info.id);
      if (!mounted) return;
      showToast(context, 'Client removed');
      widget.onChanged();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final c = d.info;
    final client = c.client;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _pad(Row(children: [
        _QuickAction(
          icon: LucideIcons.phone,
          label: 'Call client',
          onTap: client?.phone == null ? null : () => openExternal(context, 'tel:${client!.phone}'),
        ),
        _QuickAction(
          icon: LucideIcons.calendarPlus,
          label: 'Add hearing',
          onTap: c.disposed
              ? () => showToast(context, 'Reopen the case first.', icon: LucideIcons.circleAlert)
              : () async {
                  if (await addHearingSheet(context, c.id) != null) widget.onChanged();
                },
        ),
        _QuickAction(icon: LucideIcons.landmark, label: 'Court', onTap: c.court == null ? null : () => push(context, CourtDetailScreen(courtId: c.court!.id, initialName: c.court!.name))),
        _QuickAction(
          icon: LucideIcons.calculator,
          label: 'Limitation',
          onTap: () => push(context, LimitationScreen(caseInfo: c)),
        ),
      ])),
      const SizedBox(height: Space.lg),
      _pad(AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
        child: Column(children: [
          KeyValue('Client', client?.name ?? '—'),
          if (client?.phone != null) KeyValue('Mobile', client!.phone!),
          KeyValue('Opposite party', c.opponent ?? '—'),
          KeyValue('Provisions', c.act ?? '—'),
          KeyValue('Court', c.court?.name ?? '—'),
          KeyValue('Courtroom', c.courtroom ?? '—'),
          KeyValue('Coram', c.judge ?? '—'),
          KeyValue('Filed on', c.filedOn == null ? '—' : Fmt.date(c.filedOn!)),
          KeyValue('Documents', '${d.documentCount}'),
        ]),
      )),
      const SizedBox(height: Space.sm),
      _pad(AppCard(
        padding: const EdgeInsets.all(Space.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Fee balance', style: AppText.caption),
              const SizedBox(height: 4),
              Text(Fmt.rupees(d.fees.balance), style: AppText.numeral(24)),
            ]),
          ),
          Text('${Fmt.rupees(d.fees.received)} of ${Fmt.rupees(d.fees.total)}', style: AppText.caption),
        ]),
      )),
      const SizedBox(height: Space.sm),
      GroupedList(children: [
        ListRow(leading: const IconTile(LucideIcons.landmark, bg: AppColors.navySoft, fg: AppColors.navy), title: 'From court', subtitle: 'Next date, orders, judges and sections by CNR', onTap: widget.onCourt),
      ]),
      if (d.notes.isNotEmpty) ...[
        const SectionHeader('Latest note'),
        _pad(AppCard(child: Text(d.notes.first.body, maxLines: 4, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(color: AppColors.ink)))),
      ],
      const SizedBox(height: Space.sm),
      _pad(AppCard(
        padding: const EdgeInsets.fromLTRB(Space.md, 6, 6, 6),
        child: Column(children: [
          Row(children: [
            const Icon(LucideIcons.userCheck, size: 18, color: AppColors.ink2),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Share case with client', style: AppText.titleSm),
                Text(client?.accountId != null ? 'They see hearings and shared notes and documents' : 'Works once the client is linked through their own consultation request', style: AppText.caption),
              ]),
            ),
            AppSwitch(value: shared, onChanged: (v) => _toggle('sharedWithClient', v)),
          ]),
          Row(children: [
            const Icon(LucideIcons.indianRupee, size: 18, color: AppColors.ink2),
            const SizedBox(width: 12),
            Expanded(child: Text('Share fees with client', style: AppText.titleSm)),
            AppSwitch(value: feesShared, onChanged: (v) => _toggle('feesSharedWithClient', v)),
          ]),
        ]),
      )),
      // The client's own account (never their phone or email from there).
      if (client?.accountId != null) ...[
        const SectionHeader('Client account'),
        GroupedList(children: [
          ListRow(leading: Avatar(client!.accountName ?? client.name ?? 'Client', size: 40, photoUrl: client.accountPhotoUrl), title: client.accountName ?? client.name ?? 'Client', subtitle: shared ? 'Can see this case' : 'Can\'t see this case now', chevron: false),
          ListRow(title: 'Message client', leading: const Icon(LucideIcons.messageCircle, size: 20, color: AppColors.navy), onTap: () => _message(client)),
          ListRow(title: 'Remove client', titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood), leading: const Icon(LucideIcons.userMinus, size: 20, color: AppColors.oxblood), chevron: false, onTap: () => _unlink(client)),
        ]),
      ],
    ]);
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: Pressable(
            onTap: onTap,
            child: Column(children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, boxShadow: Shadows.soft),
                child: Icon(icon, size: 19, color: AppColors.navy),
              ),
              const SizedBox(height: 8),
              Text(label, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      );
}

// ───────────────────────────── Hearings ─────────────────────────────

/// Add a hearing (`POST /v1/cases/{id}/hearings`); only the date is required.
/// Returns the new hearing, or null.
Future<HearingItem?> addHearingSheet(BuildContext context, String caseId, {String title = 'Add hearing', String? purposeHint}) =>
    showAppSheet<HearingItem>(context, title: title, child: _HearingForm(caseId: caseId, purposeHint: purposeHint));

class _HearingForm extends StatefulWidget {
  const _HearingForm({required this.caseId, this.edit, this.purposeHint});
  final String caseId;
  final HearingItem? edit;
  final String? purposeHint;
  @override
  State<_HearingForm> createState() => _HearingFormState();
}

class _HearingFormState extends State<_HearingForm> {
  late String? date = widget.edit?.date;
  late final purpose = TextEditingController(text: widget.edit?.purpose);
  late final courtroom = TextEditingController(text: widget.edit?.courtroom);
  late final itemNo = TextEditingController(text: widget.edit?.itemNo?.toString());
  Map<String, String> errors = {};
  bool busy = false;

  Future<void> _save() async {
    if (date == null) {
      setState(() => errors = {'date': 'Pick the hearing date.'});
      return;
    }
    final item = itemNo.text.trim().isEmpty ? null : int.tryParse(itemNo.text.trim());
    if (itemNo.text.trim().isNotEmpty && item == null) {
      setState(() => errors = {'itemNo': 'Use a whole number.'});
      return;
    }
    setState(() {
      busy = true;
      errors = {};
    });
    try {
      final HearingItem h;
      if (widget.edit == null) {
        h = await CaseService.instance.addHearing(widget.caseId, date: date!, purpose: purpose.text, courtroom: courtroom.text, itemNo: item);
      } else {
        String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
        h = await CaseService.instance.updateHearing(widget.caseId, widget.edit!.id, {'date': date, 'purpose': t(purpose), 'courtroom': t(courtroom), 'itemNo': item});
      }
      if (mounted) Navigator.of(context).pop(h);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => errors = e.fields);
      if (e.fields.isEmpty) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SelectField(
            label: 'Date',
            value: date == null ? 'Pick date' : Fmt.dateLong(date!),
            icon: LucideIcons.calendar,
            onTap: () async {
              final d = await pickDay(context, initial: date == null ? null : Fmt.day(date!));
              if (d != null) setState(() => date = Fmt.ymd(d));
            },
          ),
          if (errors['date'] != null) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors['date']!, style: AppText.caption.copyWith(color: AppColors.oxblood)))),
          const SizedBox(height: Space.md),
          AppField(label: 'Purpose', controller: purpose, hint: widget.purposeHint ?? 'Arguments', error: errors['purpose']),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(child: AppField(label: 'Courtroom', controller: courtroom, hint: '4', error: errors['courtroom'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Item no.', controller: itemNo, hint: '12', keyboard: TextInputType.number, error: errors['itemNo'])),
          ]),
          const SizedBox(height: Space.lg),
          AppButton(busy ? 'Saving…' : 'Save hearing', onTap: busy ? null : _save),
        ]),
      );
}

class _HearingsTab extends StatefulWidget {
  const _HearingsTab({super.key, required this.caseId, required this.title, this.courtName, required this.disposed, required this.onChanged, required this.onReopen});
  final String caseId;
  final String title;
  final String? courtName;
  final bool disposed;
  final Future<void> Function() onChanged;
  final Future<void> Function() onReopen;
  @override
  State<_HearingsTab> createState() => _HearingsTabState();
}

class _HearingsTabState extends State<_HearingsTab> {
  late final upcoming = Pager<HearingItem>((c) async {
    final p = await CaseService.instance.hearings(widget.caseId, when: 'upcoming', cursor: c);
    return (p.items, p.nextCursor);
  });
  late final past = Pager<HearingItem>((c) async {
    final p = await CaseService.instance.hearings(widget.caseId, when: 'past', cursor: c);
    return (p.items, p.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    upcoming.load(reset: true);
    past.load(reset: true);
  }

  @override
  void dispose() {
    upcoming.dispose();
    past.dispose();
    super.dispose();
  }

  Future<void> _changed() async {
    await widget.onChanged();
  }

  Future<void> _add() async {
    if (widget.disposed) {
      showToast(context, 'Reopen the case first.', icon: LucideIcons.circleAlert);
      return;
    }
    try {
      if (await addHearingSheet(context, widget.caseId) != null) _changed();
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Overdue flow: outcome → "Next date?" → reload the case.
  Future<void> _recordOutcome(HearingItem h) async {
    final text = TextEditingController();
    final saved = await showAppSheet<bool>(
      context,
      title: 'Record outcome',
      subtitle: '${Fmt.dateLong(h.date)}${h.purpose == null ? '' : ' · ${h.purpose}'}',
      child: _OutcomeForm(caseId: widget.caseId, hearing: h, controller: text),
    );
    if (saved != true || !mounted) return;
    showToast(context, 'Outcome saved');
    if (!widget.disposed) {
      final next = await addHearingSheet(context, widget.caseId, title: 'Next date?', purposeHint: 'e.g. Arguments');
      if (next != null && mounted) showToast(context, 'Next hearing on ${Fmt.date(next.date)}');
    }
    _changed();
  }

  Future<void> _actions(HearingItem h) async {
    final canRecord = !h.held && Fmt.day(h.date).compareTo(Fmt.todayIst()) <= 0;
    final canProxy = !h.held && !widget.disposed && Fmt.day(h.date).compareTo(Fmt.todayIst()) >= 0;
    final a = await showAppSheet<String>(
      context,
      title: Fmt.dateLong(h.date),
      subtitle: h.purpose,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Builder(
          builder: (ctx) => GroupedList(inset: 56, children: [
            if (canRecord) ListRow(leading: const Icon(LucideIcons.gavel, size: 18, color: AppColors.navy), title: 'Record outcome', onTap: () => Navigator.of(ctx).pop('outcome')),
            if (canProxy)
              VerifiedGate(
                child: ListRow(leading: const Icon(LucideIcons.userSearch, size: 18, color: AppColors.navy), title: 'Request proxy', subtitle: 'Ask an advocate nearby to appear', onTap: () => Navigator.of(ctx).pop('proxy')),
              ),
            if (h.held) ListRow(leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), title: 'Edit outcome', onTap: () => Navigator.of(ctx).pop('outcome')),
            if (h.held) ListRow(leading: const Icon(LucideIcons.undo2, size: 18, color: AppColors.ink2), title: 'Re-open hearing', subtitle: 'Clears the outcome', onTap: () => Navigator.of(ctx).pop('reopen')),
            ListRow(leading: const Icon(LucideIcons.calendarClock, size: 18, color: AppColors.ink2), title: 'Edit or move', onTap: () => Navigator.of(ctx).pop('edit')),
            ListRow(leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), title: 'Delete hearing', subtitle: 'Only if it was added by mistake', onTap: () => Navigator.of(ctx).pop('delete')),
          ]),
        ),
      ),
    );
    if (!mounted || a == null) return;
    try {
      switch (a) {
        case 'outcome':
          await _recordOutcome(h);
        case 'proxy':
          final r = await push<ProxyRequest>(
            context,
            ProxyFormScreen(hearing: ProxyHearing(id: h.id, date: h.date, title: widget.title, courtName: widget.courtName, courtroom: h.courtroom, itemNo: h.itemNo, purpose: h.purpose)),
            fullscreen: true,
          );
          if (r != null && mounted) push(context, ProxyDetailScreen(id: r.id, initial: r));
        case 'reopen':
          await CaseService.instance.updateHearing(widget.caseId, h.id, {'outcome': null});
          _changed();
        case 'edit':
          final x = await showAppSheet<HearingItem>(context, title: 'Edit hearing', child: _HearingForm(caseId: widget.caseId, edit: h));
          if (x != null) _changed();
        case 'delete':
          if (!await confirm(context, title: 'Delete hearing?', message: '${Fmt.dateLong(h.date)} will be removed with its reminders.')) return;
          await CaseService.instance.deleteHearing(widget.caseId, h.id);
          _changed();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _list(String title, Pager<HearingItem> p, {required String empty}) => ListenableBuilder(
        listenable: p,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(title, padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm)),
          if (p.items.isNotEmpty)
            _pad(AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (var i = 0; i < p.items.length; i++) ...[
                  if (i > 0) const Hairline(indent: Space.md),
                  _HearingRow(h: p.items[i], onTap: () => _actions(p.items[i])),
                ],
              ]),
            )),
          if (p.error != null) ErrorBlock(error: p.error!, onRetry: () => p.load(reset: p.items.isEmpty)),
          if (p.loading) const LoadingBlock(padding: EdgeInsets.all(Space.md)),
          if (p.loaded && p.items.isEmpty && p.error == null) _pad(Text(empty, style: AppText.bodySm)),
          if (p.hasMore && !p.loading) _pad(AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: p.more)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pad(widget.disposed
            ? AppButton('Reopen to add hearings', icon: LucideIcons.archiveRestore, tone: ButtonTone.secondary, onTap: widget.onReopen)
            : AppButton('Add hearing', icon: LucideIcons.calendarPlus, tone: ButtonTone.secondary, onTap: _add)),
        _list('Upcoming', upcoming, empty: 'No upcoming hearings.'),
        _list('Past', past, empty: 'No past hearings.'),
        const SizedBox(height: Space.md),
        _pad(const NoteBox('You get a hearing reminder at 7 pm the evening before and 8 am on the day.', icon: LucideIcons.bellDot)),
      ]);
}

class _OutcomeForm extends StatefulWidget {
  const _OutcomeForm({required this.caseId, required this.hearing, required this.controller});
  final String caseId;
  final HearingItem hearing;
  final TextEditingController controller;
  @override
  State<_OutcomeForm> createState() => _OutcomeFormState();
}

class _OutcomeFormState extends State<_OutcomeForm> {
  late final c = widget.controller..text = widget.hearing.outcome ?? '';
  String? error;
  bool busy = false;

  Future<void> _save() async {
    if (c.text.trim().isEmpty) {
      setState(() => error = 'Write what happened.');
      return;
    }
    setState(() => busy = true);
    try {
      await CaseService.instance.updateHearing(widget.caseId, widget.hearing.id, {'outcome': c.text.trim()});
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => error = e.code == 'HEARING_NOT_HELD_YET' ? e.message : (e.fields['outcome'] ?? apiErrorText(e)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Outcome', controller: c, hint: 'Cross-examination done. Adjourned for arguments.', maxLines: 4, error: error),
          const SizedBox(height: Space.lg),
          AppButton(busy ? 'Saving…' : 'Save outcome', onTap: busy ? null : _save),
        ]),
      );
}

class _HearingRow extends StatelessWidget {
  const _HearingRow({required this.h, required this.onTap});
  final HearingItem h;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final today = Fmt.todayIst();
    final day = Fmt.day(h.date);
    final status = h.held ? 'done' : (day.isBefore(today) ? 'overdue' : (day == today ? 'today' : 'upcoming'));
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(Fmt.dateLong(h.date), style: AppText.label)),
            if (h.fromCourt) ...[const Pill('From court', tone: Tone.navy, icon: LucideIcons.landmark), const SizedBox(width: 6)],
            if (status == 'done') const Pill('Done', tone: Tone.green) else hearingStatusPill(status),
          ]),
          const SizedBox(height: 4),
          Text([h.purpose ?? 'Listed', if (h.courtroom != null) 'Courtroom ${h.courtroom}', if (h.itemNo != null) 'Item ${h.itemNo}'].join(' · '), style: AppText.bodySm.copyWith(color: AppColors.ink)),
          if (h.outcome != null) ...[const SizedBox(height: 4), Text(h.outcome!, style: AppText.caption)],
        ]),
      ),
    );
  }
}

// ───────────────────────────── Notes ─────────────────────────────

class _NotesTab extends StatefulWidget {
  const _NotesTab({super.key, required this.caseId});
  final String caseId;
  @override
  State<_NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<_NotesTab> {
  late final notes = Pager<NoteItem>((c) async {
    final p = await CaseService.instance.notes(widget.caseId, cursor: c);
    return (p.items, p.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    notes.load(reset: true);
  }

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  Future<void> _edit([NoteItem? n]) async {
    final saved = await showAppSheet<NoteItem>(context, title: n == null ? 'New note' : 'Edit note', child: _NoteForm(caseId: widget.caseId, edit: n));
    if (saved != null) notes.load(reset: true);
  }

  Future<void> _delete(NoteItem n) async {
    if (!await confirm(context, title: 'Delete note?', message: 'This can\'t be undone.')) return;
    try {
      await CaseService.instance.deleteNote(widget.caseId, n.id);
      notes.replaceWhere((x) => x.id == n.id, (_) => null);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: notes,
        builder: (context, _) => Column(children: [
          _pad(Pressable(
            onTap: () => _edit(),
            scale: 0.99,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
              child: Row(children: [
                const Icon(LucideIcons.penLine, size: 16, color: AppColors.ink3),
                const SizedBox(width: 10),
                Text('Add a note…', style: AppText.body.copyWith(color: AppColors.ink4)),
              ]),
            ),
          )),
          const SizedBox(height: Space.sm),
          for (final n in notes.items)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: AppCard(
                onTap: () => _edit(n),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        [if (n.createdAt != null) DateFormat('d MMM y, h:mm a').format(Fmt.toIst(n.createdAt!)), ?n.authorName].join(' · '),
                        style: AppText.caption,
                      ),
                    ),
                    n.internal ? const Pill('Internal', icon: LucideIcons.lock) : const Pill('For client', tone: Tone.green),
                    const SizedBox(width: 4),
                    CircleIconButton(LucideIcons.trash2, size: 30, filled: false, onTap: () => _delete(n)),
                  ]),
                  const SizedBox(height: 8),
                  Text(n.body, style: AppText.body.copyWith(color: AppColors.ink)),
                ]),
              ),
            ),
          if (notes.error != null) ErrorBlock(error: notes.error!, onRetry: () => notes.load(reset: notes.items.isEmpty)),
          if (notes.loading) const LoadingBlock(),
          if (notes.loaded && notes.items.isEmpty && notes.error == null) _pad(Text('No notes yet.', style: AppText.body)),
          if (notes.hasMore && !notes.loading) _pad(AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: notes.more)),
          const SizedBox(height: Space.sm),
          _pad(const NoteBox('Notes are stored encrypted, so they can\'t be searched.', icon: LucideIcons.lock)),
        ]),
      );
}

class _NoteForm extends StatefulWidget {
  const _NoteForm({required this.caseId, this.edit});
  final String caseId;
  final NoteItem? edit;
  @override
  State<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<_NoteForm> {
  late final body = TextEditingController(text: widget.edit?.body);
  late bool internal = widget.edit?.internal ?? true;
  String? error;
  bool busy = false;

  Future<void> _save() async {
    if (body.text.trim().isEmpty) {
      setState(() => error = 'Write something first.');
      return;
    }
    if (body.text.length > 5000) {
      setState(() => error = 'At most 5000 characters.');
      return;
    }
    setState(() => busy = true);
    try {
      final n = widget.edit == null
          ? await CaseService.instance.addNote(widget.caseId, body.text, internal: internal)
          : await CaseService.instance.updateNote(widget.caseId, widget.edit!.id, body: body.text, internal: internal);
      if (mounted) Navigator.of(context).pop(n);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => error = e.fields['body']);
      if (e.fields.isEmpty) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Note', controller: body, hint: 'Client to bring the original sale deed.', maxLines: 6, error: error),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Internal', style: AppText.titleSm),
                Text('Only you see internal notes', style: AppText.caption),
              ]),
            ),
            AppSwitch(value: internal, onChanged: (v) => setState(() => internal = v)),
          ]),
          const SizedBox(height: Space.md),
          AppButton(busy ? 'Saving…' : 'Save note', onTap: busy ? null : _save),
        ]),
      );
}

// ───────────────────────────── Fees ─────────────────────────────

class _FeesTab extends StatefulWidget {
  const _FeesTab({super.key, required this.caseId, required this.onChanged});
  final String caseId;
  final Future<void> Function() onChanged;
  @override
  State<_FeesTab> createState() => _FeesTabState();
}

class _FeesTabState extends State<_FeesTab> {
  FeeTotals totals = const FeeTotals();
  late final fees = Pager<FeeItem>((c) async {
    final (p, t) = await CaseService.instance.fees(widget.caseId, cursor: c);
    totals = t;
    return (p.items, p.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    fees.load(reset: true);
  }

  @override
  void dispose() {
    fees.dispose();
    super.dispose();
  }

  Future<void> _edit([FeeItem? f]) async {
    final saved = await showAppSheet<FeeItem>(context, title: f == null ? 'Add fee entry' : 'Edit fee entry', child: _FeeForm(caseId: widget.caseId, edit: f));
    if (saved != null) fees.load(reset: true);
  }

  Future<void> _actions(FeeItem f) async {
    final a = await showAppSheet<String>(
      context,
      title: f.label,
      subtitle: '${Fmt.rupees(f.amountPaise)} · ${Fmt.date(f.date)}',
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Builder(
          builder: (ctx) => GroupedList(inset: 56, children: [
            ListRow(
              leading: Icon(f.received ? LucideIcons.circleDashed : LucideIcons.circleCheck, size: 18, color: AppColors.green),
              title: f.received ? 'Mark pending' : 'Mark received',
              onTap: () => Navigator.of(ctx).pop('toggle'),
            ),
            ListRow(leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), title: 'Edit', onTap: () => Navigator.of(ctx).pop('edit')),
            ListRow(leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), title: 'Delete', onTap: () => Navigator.of(ctx).pop('delete')),
          ]),
        ),
      ),
    );
    if (!mounted || a == null) return;
    try {
      switch (a) {
        case 'toggle':
          await CaseService.instance.updateFee(widget.caseId, f.id, {'received': !f.received});
          fees.load(reset: true);
        case 'edit':
          await _edit(f);
        case 'delete':
          if (!await confirm(context, title: 'Delete fee entry?', message: '${f.label} · ${Fmt.rupees(f.amountPaise)}')) return;
          await CaseService.instance.deleteFee(widget.caseId, f.id);
          fees.load(reset: true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: fees,
        builder: (context, _) => Column(children: [
          _pad(AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Balance', style: AppText.caption),
              const SizedBox(height: 4),
              Text(Fmt.rupees(totals.balance), style: AppText.numeral(30)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: totals.total == 0 ? 0 : totals.received / totals.total, minHeight: 6, color: AppColors.green, backgroundColor: AppColors.surfaceSunk),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text('Total ${Fmt.rupees(totals.total)}', style: AppText.caption)),
                Text('Received ${Fmt.rupees(totals.received)}', style: AppText.caption.copyWith(color: AppColors.green, fontWeight: FontWeight.w600)),
              ]),
            ]),
          )),
          const SizedBox(height: Space.sm),
          if (fees.items.isNotEmpty)
            _pad(AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < fees.items.length; i++) ...[
                  if (i > 0) const Hairline(indent: Space.md),
                  ListRow(
                    title: fees.items[i].label,
                    subtitle: Fmt.date(fees.items[i].date),
                    onTap: () => _actions(fees.items[i]),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(Fmt.rupees(fees.items[i].amountPaise), style: AppText.titleSm),
                      const SizedBox(height: 3),
                      fees.items[i].received ? const Pill('Received', tone: Tone.green) : const Pill('Pending', tone: Tone.amber),
                    ]),
                  ),
                ],
              ]),
            )),
          if (fees.error != null) ErrorBlock(error: fees.error!, onRetry: () => fees.load(reset: fees.items.isEmpty)),
          if (fees.loading) const LoadingBlock(),
          if (fees.loaded && fees.items.isEmpty && fees.error == null) _pad(Text('No fee entries yet.', style: AppText.body)),
          if (fees.hasMore && !fees.loading) _pad(AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: fees.more)),
          const SizedBox(height: Space.md),
          _pad(AppButton('Add fee entry', icon: LucideIcons.plus, tone: ButtonTone.secondary, onTap: () => _edit())),
        ]),
      );
}

class _FeeForm extends StatefulWidget {
  const _FeeForm({required this.caseId, this.edit});
  final String caseId;
  final FeeItem? edit;
  @override
  State<_FeeForm> createState() => _FeeFormState();
}

class _FeeFormState extends State<_FeeForm> {
  late String date = widget.edit?.date ?? Fmt.ymd(Fmt.todayIst());
  late final label = TextEditingController(text: widget.edit?.label);
  late final amount = TextEditingController(text: widget.edit == null ? null : (widget.edit!.amountPaise / 100).toStringAsFixed(widget.edit!.amountPaise % 100 == 0 ? 0 : 2));
  late bool received = widget.edit?.received ?? false;
  Map<String, String> errors = {};
  bool busy = false;

  Future<void> _save() async {
    final paise = Fmt.parsePaise(amount.text);
    final e = {
      if (label.text.trim().isEmpty) 'label': 'Add a label, e.g. Retainer.',
      if (label.text.trim().length > 120) 'label': 'At most 120 characters.',
      if (paise == null) 'amountPaise': 'Enter an amount, e.g. 25000 or 3000.50.',
    };
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final f = widget.edit == null
          ? await CaseService.instance.addFee(widget.caseId, date: date, label: label.text, amountPaise: paise!, received: received)
          : await CaseService.instance.updateFee(widget.caseId, widget.edit!.id, {'date': date, 'label': label.text.trim(), 'amountPaise': paise, 'received': received});
      if (mounted) Navigator.of(context).pop(f);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => errors = err.fields);
      if (err.fields.isEmpty) showApiError(context, err);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Label', controller: label, hint: 'Retainer', error: errors['label']),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: AppField(
                label: 'Amount',
                controller: amount,
                hint: '25,000',
                prefix: Text('₹', style: AppText.body),
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                error: errors['amountPaise'],
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: SelectField(
                label: 'Date',
                value: Fmt.date(date),
                icon: LucideIcons.calendar,
                onTap: () async {
                  final d = await pickDay(context, initial: Fmt.day(date));
                  if (d != null) setState(() => date = Fmt.ymd(d));
                },
              ),
            ),
          ]),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(child: Text('Received', style: AppText.titleSm)),
            AppSwitch(value: received, onChanged: (v) => setState(() => received = v)),
          ]),
          const SizedBox(height: Space.md),
          AppButton(busy ? 'Saving…' : 'Save', onTap: busy ? null : _save),
        ]),
      );
}

// ───────────────────────────── Limitation ─────────────────────────────

class _CalcsTab extends StatefulWidget {
  const _CalcsTab({super.key, required this.caseInfo});
  final CaseInfo caseInfo;
  @override
  State<_CalcsTab> createState() => _CalcsTabState();
}

class _CalcsTabState extends State<_CalcsTab> {
  late final calcs = Pager<LimitationCalculation>((c) async {
    final p = await LimitationService.instance.saved(caseId: widget.caseInfo.id, cursor: c);
    return (p.items, p.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    calcs.load(reset: true);
  }

  @override
  void dispose() {
    calcs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: calcs,
        builder: (context, _) => Column(children: [
          for (final c in calcs.items)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: CalculationCard(
                c: c,
                onTap: () async {
                  await push(context, CalculationDetailScreen(id: c.id, initial: c));
                  calcs.load(reset: true);
                },
              ),
            ),
          if (calcs.error != null) ErrorBlock(error: calcs.error!, onRetry: () => calcs.load(reset: true)),
          if (calcs.loading) const LoadingBlock(),
          if (calcs.loaded && calcs.items.isEmpty && calcs.error == null) _pad(Text('No saved calculations for this case.', style: AppText.body)),
          if (calcs.hasMore && !calcs.loading) _pad(AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: calcs.more)),
          const SizedBox(height: Space.sm),
          _pad(AppButton('New calculation', icon: LucideIcons.calculator, tone: ButtonTone.secondary, onTap: () async {
            await push(context, LimitationScreen(caseInfo: widget.caseInfo));
            calcs.load(reset: true);
          })),
        ]),
      );
}
