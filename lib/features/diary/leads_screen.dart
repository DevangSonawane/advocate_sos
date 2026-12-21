import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/lead_service.dart';
import '../../data/api/me_service.dart';
import '../../data/api/pager.dart';
import '../cases/client_requests_screen.dart';
import '../cases/credits_screen.dart';
import 'lead_detail_screen.dart';

export 'lead_detail_screen.dart' show LeadDetailScreen;

Tone leadStageTone(String s) => switch (s) {
      'new' => Tone.red,
      'contacted' => Tone.amber,
      'consultation' => Tone.navy,
      'quoted' => Tone.brass,
      'retained' => Tone.green,
      _ => Tone.neutral,
    };

String matterLabel(String? m) => m == null ? '' : (caseTypes[m] ?? '${m[0].toUpperCase()}${m.substring(1)}');

/// Leads (guide §12.b "Leads tab"). Verified advocates only: unverified →
/// a locked view. Summary counters, stage chips, source / matter filters,
/// search, "+" to add, ⋮ → Recently deleted. Opening it refreshes the
/// `counts.newLeads` badge.
class LeadsScreen extends StatefulWidget {
  const LeadsScreen({super.key});
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  static const _stages = ['open', 'new', 'contacted', 'consultation', 'quoted', 'retained', 'closed', 'all'];
  int leadType = 0; // 0 = My leads, 1 = Client requests
  int stage = 0;
  String? source;
  String? matter;

  /// direct, open_request
  String? origin;
  String? query;
  LeadSummary? summary;
  String? locked;
  final q = TextEditingController();
  Timer? _debounce;
  int _version = LeadService.instance.version;

  late final pager = Pager<Lead>((c) => LeadService.instance.list(stage: _stages[stage], q: query, source: source, matterType: matter, origin: origin, cursor: c));

  @override
  void initState() {
    super.initState();
    _reload();
    MeService.instance.refreshQuietly();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _version = LeadService.instance.version;
    try {
      final s = await LeadService.instance.summary();
      if (mounted) setState(() => summary = s);
    } on ApiException catch (e) {
      if (e.code == 'ADVOCATE_NOT_VERIFIED' || e.code == 'FORBIDDEN') {
        if (mounted) setState(() => locked = e.code == 'FORBIDDEN' ? 'Leads are for advocates.' : (e.message.isEmpty ? 'This is available once your enrolment is verified.' : e.message));
        return;
      }
    } catch (_) {}
    await pager.load(reset: true);
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final t = v.trim();
      final next = t.length >= 2 ? t : null;
      if (next == query) return;
      query = next;
      pager.load(reset: true);
    });
  }

  Future<void> _afterOpen() async {
    if (LeadService.instance.version != _version) {
      await _reload();
      MeService.instance.fetch().ignore();
    }
  }

  Future<void> _add() async {
    final l = await showAppSheet<Lead>(context, title: 'Add a lead', child: const LeadForm());
    if (l == null || !mounted) return;
    await push(context, LeadDetailScreen(leadId: l.id, initial: l));
    _afterOpen();
  }

  Future<void> _filters() async {
    await showAppSheet(
      context,
      title: 'Filter leads',
      child: StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Source', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('Any', selected: source == null, onTap: () => set(() => source = null)),
              for (final e in {...leadSources, 'client_app': 'Advo360 client app'}.entries) ChoiceChipX(e.value, selected: source == e.key, onTap: () => set(() => source = e.key)),
            ]),
            const SizedBox(height: Space.md),
            Text('Matter', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('Any', selected: matter == null, onTap: () => set(() => matter = null)),
              for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: matter == e.key, onTap: () => set(() => matter = e.key)),
            ]),
            const SizedBox(height: Space.md),
            Text('Came from', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in const <String?, String>{null: 'Any', 'direct': 'Direct', 'open_request': 'Client requests'}.entries) ChoiceChipX(e.value, selected: origin == e.key, onTap: () => set(() => origin = e.key)),
            ]),
            const SizedBox(height: Space.md),
            AppButton('Show leads', onTap: () => Navigator.of(ctx).pop()),
          ]),
        ),
      ),
    );
    setState(() {});
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    if (locked != null) {
      return Scaffold(
        appBar: const TopBar(title: 'Leads'),
        body: EmptyBlock('Leads are locked', icon: LucideIcons.lock, detail: locked),
      );
    }
    final s = summary;
    return Scaffold(
      appBar: TopBar(actions: [
        if (leadType == 0) ...[
          CircleIconButton(LucideIcons.slidersHorizontal, badge: source != null || matter != null || origin != null, onTap: _filters),
          CircleIconButton(LucideIcons.ellipsis, onTap: () async {
            await push(context, const DeletedLeadsScreen());
            _afterOpen();
          }),
          CircleIconButton(LucideIcons.plus, onTap: _add),
        ] else
          const CreditsChip(),
      ]),
      body: Column(children: [
        const PageHeading('Leads'),
        const SizedBox(height: Space.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Segmented(
            items: const ['My leads', 'Client requests'],
            index: leadType,
            onChanged: (i) => setState(() => leadType = i),
          ),
        ),
        const SizedBox(height: Space.sm),
        Expanded(
          child: leadType == 1
              ? const ClientRequestsView(embedded: true)
              : ListenableBuilder(
                  listenable: pager,
                  builder: (context, _) => RefreshIndicator(
                    onRefresh: _reload,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n.metrics.extentAfter < 400) pager.more();
                        return false;
                      },
                      child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                        const SizedBox(height: Space.xs),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                          child: Row(children: [
                            Expanded(child: Text('Manual walk-ins, calls & referrals', style: AppText.caption)),
                            AppButton('Add lead manually', icon: LucideIcons.plus, compact: true, expand: false, onTap: _add),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                          child: AppCard(
                            child: Row(children: [
                              _Stat(s == null ? '–' : '${s.open}', 'Open'),
                              _Stat(s == null ? '–' : '${s.byStage['new'] ?? 0}', 'New', hot: (s?.byStage['new'] ?? 0) > 0),
                              _Stat(s == null ? '–' : '${s.retained}', 'Retained'),
                              _Stat(s == null ? '–' : Fmt.rupees(s.feesQuotedPaise), 'Quoted'),
                            ]),
                          ),
                        ),
                        const SizedBox(height: Space.md),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                          child: SearchField(hint: 'Name, phone, enquiry or area', controller: q, onChanged: _query),
                        ),
                        const SizedBox(height: Space.md),
                        ChipRow(
                          labels: [for (final x in _stages) x == 'open' ? 'Open' : (x == 'all' ? 'All' : leadStageLabel(x))],
                          counts: [for (final x in _stages) x == 'open' ? s?.open : (x == 'all' ? null : s?.byStage[x])],
                          selected: stage,
                          onSelect: (i) {
                            setState(() => stage = i);
                            pager.load(reset: true);
                          },
                        ),
                        const SizedBox(height: Space.md),
                        if (pager.items.isEmpty && pager.error != null)
                          ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                        else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                          const LoadingBlock()
                        else if (pager.items.isEmpty)
                          EmptyBlock(query != null ? 'No leads match' : 'No leads here', icon: LucideIcons.inbox, detail: 'Add walk-ins, calls and referrals with +.')
                        else
                          for (final l in pager.items)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                              child: LeadCard(lead: l, onTap: () async {
                                await push(context, LeadDetailScreen(leadId: l.id, initial: l));
                                _afterOpen();
                              }),
                            ),
                        if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
                      ]),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.hot = false});
  final String value;
  final String label;
  final bool hot;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          FittedBox(child: Text(value, style: AppText.h3.copyWith(color: hot ? AppColors.oxblood : AppColors.ink))),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption),
        ]),
      );
}

/// One lead in a list.
class LeadCard extends StatelessWidget {
  const LeadCard({super.key, required this.lead, this.onTap, this.trailing});
  final Lead lead;
  final VoidCallback? onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final l = lead;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(l.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Pill(l.closed ? leadClosedLabel(l.closedReason) : leadStageLabel(l.stage), tone: leadStageTone(l.stage)),
        ]),
        const SizedBox(height: 4),
        Text(
          [if (l.matterType != null) matterLabel(l.matterType), if (l.area != null) l.area!, l.sourceText].join(' · '),
          style: AppText.caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (l.enquiry != null && l.enquiry!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(l.enquiry!, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 8),
        Row(children: [
          if (l.nextStep != null && l.deletedAt == null) ...[
            const Icon(LucideIcons.arrowRight, size: 13, color: AppColors.navy),
            const SizedBox(width: 4),
            Expanded(child: Text(l.nextStep!, style: AppText.label.copyWith(color: AppColors.navy, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ] else
            const Spacer(),
          if (l.feeQuotedPaise != null) Text(Fmt.rupees(l.feeQuotedPaise!), style: AppText.label),
          ?trailing,
        ]),
      ]),
    );
  }
}

/// Add / edit a lead. Pops the saved [Lead].
class LeadForm extends StatefulWidget {
  const LeadForm({super.key, this.lead});
  final Lead? lead;
  @override
  State<LeadForm> createState() => _LeadFormState();
}

class _LeadFormState extends State<LeadForm> {
  late final name = TextEditingController(text: widget.lead?.name);
  late final phone = TextEditingController(text: widget.lead?.phone);
  late final email = TextEditingController(text: widget.lead?.email);
  late final area = TextEditingController(text: widget.lead?.area);
  late final detail = TextEditingController(text: widget.lead?.sourceDetail);
  late final enquiry = TextEditingController(text: widget.lead?.enquiry);
  late String source = widget.lead?.source ?? 'walk_in';
  late String? matter = widget.lead?.matterType;
  Map<String, String> errors = const {};
  bool saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, email, area, detail, enquiry]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final p = phone.text.replaceAll(RegExp(r'[\s-]'), '');
    final e = <String, String>{
      if (name.text.trim().isEmpty) 'name': 'Name is required.',
      if (p.isNotEmpty && !RegExp(r'^(\+91)?[6-9]\d{9}$').hasMatch(p)) 'phone': 'Enter a valid Indian mobile number.',
      if (_v(email) != null && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_v(email)!)) 'email': 'Enter a valid email.',
    };
    if (e.isNotEmpty) return setState(() => errors = e);
    setState(() {
      saving = true;
      errors = const {};
    });
    try {
      final l = widget.lead;
      final Lead r;
      if (l == null) {
        r = await LeadService.instance.add(name: name.text.trim(), source: source, phone: p.isEmpty ? null : p, email: _v(email), matterType: matter, area: _v(area), sourceDetail: _v(detail), enquiry: _v(enquiry));
      } else {
        r = await LeadService.instance.update(l.id, {
          if (name.text.trim() != l.name) 'name': name.text.trim(),
          if ((p.isEmpty ? null : p) != l.phone) 'phone': p.isEmpty ? null : p,
          if (_v(email) != l.email) 'email': _v(email),
          if (matter != l.matterType) 'matterType': matter,
          if (_v(area) != l.area) 'area': _v(area),
          if (_v(detail) != l.sourceDetail) 'sourceDetail': _v(detail),
          if (_v(enquiry) != l.enquiry) 'enquiry': _v(enquiry),
        });
      }
      if (mounted) Navigator.of(context).pop(r);
    } catch (err) {
      if (!mounted) return;
      final f = fieldErrors(err);
      f.isEmpty ? showApiError(context, err) : setState(() => errors = f);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppField(label: 'Name', controller: name, error: errors['name'], textInputAction: TextInputAction.next),
          const SizedBox(height: Space.sm),
          AppField(label: 'Mobile (optional)', controller: phone, keyboard: TextInputType.phone, hint: '98xxxxxxxx', error: errors['phone']),
          const SizedBox(height: Space.sm),
          AppField(label: 'Email (optional)', controller: email, keyboard: TextInputType.emailAddress, error: errors['email']),
          if (widget.lead == null) ...[
            const SizedBox(height: Space.md),
            Text('Source', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in leadSources.entries) ChoiceChipX(e.value, selected: source == e.key, onTap: () => setState(() => source = e.key)),
            ]),
          ],
          const SizedBox(height: Space.sm),
          AppField(label: source == 'referral' ? 'Referred by (optional)' : 'Source detail (optional)', controller: detail, error: errors['sourceDetail']),
          const SizedBox(height: Space.md),
          Text('Matter (optional)', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: matter == e.key, onTap: () => setState(() => matter = matter == e.key ? null : e.key)),
          ]),
          const SizedBox(height: Space.md),
          AppField(label: 'Area (optional)', controller: area, hint: 'e.g. Hadapsar', error: errors['area']),
          const SizedBox(height: Space.sm),
          AppField(label: 'Enquiry (optional)', controller: enquiry, maxLines: 3, hint: 'What do they need help with?', error: errors['enquiry']),
          const SizedBox(height: Space.md),
          AppButton(saving ? 'Saving…' : (widget.lead == null ? 'Add lead' : 'Save'), onTap: saving ? null : _save),
        ]),
      );
}

/// Leads tab ⋮ → Recently deleted (`GET /v1/leads?deleted=true`). Each
/// shows "Deletes forever on …" (deletedAt + 30 days, IST); Restore.
class DeletedLeadsScreen extends StatefulWidget {
  const DeletedLeadsScreen({super.key});
  @override
  State<DeletedLeadsScreen> createState() => _DeletedLeadsScreenState();
}

class _DeletedLeadsScreenState extends State<DeletedLeadsScreen> {
  final pager = Pager<Lead>((c) => LeadService.instance.list(deleted: true, cursor: c));
  final busy = <String>{};

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _restore(Lead l) async {
    setState(() => busy.add(l.id));
    try {
      await LeadService.instance.restore(l.id);
      pager.replaceWhere((x) => x.id == l.id, (_) => null);
      if (mounted) showToast(context, '${l.name} is back in your leads.');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        showToast(context, 'This lead can no longer be restored.', icon: LucideIcons.circleAlert);
        pager.load(reset: true);
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy.remove(l.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => RefreshIndicator(
            onRefresh: () => pager.load(reset: true),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 300) pager.more();
                return false;
              },
              child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                const PageHeading('Recently deleted', subtitle: 'Deleted leads stay here for 30 days, then they\'re gone for good.'),
                const SizedBox(height: Space.md),
                if (pager.items.isEmpty && pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                  const LoadingBlock()
                else if (pager.items.isEmpty)
                  const EmptyBlock('Nothing deleted', icon: LucideIcons.trash2)
                else
                  for (final l in pager.items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(l.name, style: AppText.titleSm)),
                            Pill(leadStageLabel(l.stage), tone: leadStageTone(l.stage)),
                          ]),
                          const SizedBox(height: 4),
                          Text(l.sourceText, style: AppText.caption),
                          const SizedBox(height: 6),
                          if (l.purgeAt != null) Text('Deletes forever on ${Fmt.date(Fmt.ymd(Fmt.toIst(l.purgeAt!)))}', style: AppText.caption.copyWith(color: AppColors.oxblood)),
                          const SizedBox(height: Space.sm),
                          AppButton('Restore', tone: ButtonTone.secondary, icon: LucideIcons.undo2, compact: true, onTap: busy.contains(l.id) ? null : () => _restore(l)),
                        ]),
                      ),
                    ),
                if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
              ]),
            ),
          ),
        ),
      );
}
