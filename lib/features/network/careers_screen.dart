import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/advocate_service.dart' show practiceAreas;
import '../../data/api/api_error.dart';
import '../../data/api/court_service.dart';
import '../../data/api/job_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import '../client/advocate_profile_screen.dart';
import '../consultations/slot_form.dart' show askReport;
import '../courts/court_picker.dart';
import '../nearby/nearby_widgets.dart' show practiceLabel;
import 'job_screens.dart';

export 'job_screens.dart';

/// Careers (modules 19a / 19b). Advocates only: clients get 403.
class CareersScreen extends StatelessWidget {
  const CareersScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(appBar: TopBar(title: 'Careers'), body: CareersView());
}

class CareersView extends StatefulWidget {
  const CareersView({super.key});
  @override
  State<CareersView> createState() => _CareersViewState();
}

class _CareersViewState extends State<CareersView> {
  static const _kinds = <String?, String>{null: 'All', ...jobKinds};
  final search = TextEditingController();
  JobFilter filter = const JobFilter();
  Timer? _debounce;
  late final pager = Pager<JobListing>((c) => JobService.instance.list(filter, cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    search.dispose();
    pager.dispose();
    super.dispose();
  }

  void _set(JobFilter f) {
    setState(() => filter = f);
    pager.load(reset: true);
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = v.trim().length < 2 ? '' : v.trim();
      if (n != (filter.q ?? '')) _set(filter.copyWith(q: n));
    });
  }

  Future<void> _filters() async {
    final f = await showAppSheet<JobFilter>(context, title: 'Filter listings', child: _JobFilterForm(initial: filter));
    if (f != null && mounted) _set(f);
  }

  Widget _tile(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: AppCard(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Row(children: [IconTile(icon, size: 36), const SizedBox(width: 10), Expanded(child: Text(label, maxLines: 2, style: AppText.label))]),
        ),
      );

  @override
  Widget build(BuildContext context) => PagedList<JobListing>(
        pager: pager,
        bottom: Space.dock,
        empty: filter.active || (filter.q ?? '').isNotEmpty ? 'No listings match' : 'No listings yet',
        emptyIcon: LucideIcons.briefcaseBusiness,
        header: [
          const SizedBox(height: Space.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(children: [
              Row(children: [
                _tile(LucideIcons.fileUser, 'My résumé', () => push(context, const ResumeScreen())),
                const SizedBox(width: Space.sm),
                _tile(LucideIcons.send, 'My applications', () => push(context, const MyApplicationsScreen())),
              ]),
              const SizedBox(height: Space.sm),
              Row(children: [
                _tile(LucideIcons.briefcaseBusiness, 'My listings', () => push(context, const MyListingsScreen())),
                const SizedBox(width: Space.sm),
                _tile(LucideIcons.plus, 'Post an opening', () => postJob(context)),
              ]),
              const SizedBox(height: Space.md),
              Row(children: [
                Expanded(child: SearchField(hint: 'Title, chamber or city', controller: search, onChanged: _query)),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.slidersHorizontal, badge: filter.active, onTap: _filters),
              ]),
            ]),
          ),
          const SizedBox(height: Space.md),
          ChipRow(
            labels: _kinds.values.toList(),
            selected: _kinds.keys.toList().indexOf(filter.kind),
            onSelect: (i) => _set(filter.copyWith(kind: _kinds.keys.elementAt(i), anyKind: i == 0)),
          ),
          const SizedBox(height: Space.md),
        ],
        builder: (context, j) => JobCard(
          j: j,
          onTap: () async {
            final r = await push<JobListing>(context, JobDetailScreen(jobId: j.id, initial: j));
            if (r != null && mounted) pager.replaceWhere((x) => x.id == r.id, (_) => r);
          },
        ),
      );
}

/// Opens the form and then my listings, where the review shows.
Future<void> postJob(BuildContext context) async {
  final j = await push<JobListing>(context, const PostJobScreen(), fullscreen: true);
  if (j != null && context.mounted) push(context, const MyListingsScreen());
}

class _JobFilterForm extends StatefulWidget {
  const _JobFilterForm({required this.initial});
  final JobFilter initial;
  @override
  State<_JobFilterForm> createState() => _JobFilterFormState();
}

class _JobFilterFormState extends State<_JobFilterForm> {
  late final areas = {...widget.initial.practiceAreas};
  late final city = TextEditingController(text: widget.initial.city);
  late Court? court = widget.initial.court;
  late String? mode = widget.initial.workMode;

  @override
  void dispose() {
    city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Practice area', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in practiceAreas.entries) ChoiceChipX(e.value, selected: areas.contains(e.key), onTap: () => setState(() => areas.contains(e.key) ? areas.remove(e.key) : areas.add(e.key)))]),
          const SizedBox(height: Space.md),
          Text('Work mode', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChipX('Any', selected: mode == null, onTap: () => setState(() => mode = null)),
            for (final e in jobWorkModes.entries) ChoiceChipX(e.value, selected: mode == e.key, onTap: () => setState(() => mode = e.key)),
          ]),
          const SizedBox(height: Space.md),
          AppField(label: 'City', controller: city, hint: 'e.g. Pune'),
          const SizedBox(height: Space.md),
          SelectField(
            label: 'Court',
            value: court?.name ?? 'Any court',
            onTap: () async {
              final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true));
              if (c != null && mounted) setState(() => court = c.id.isEmpty ? null : c);
            },
          ),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(child: AppButton('Clear', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop(JobFilter(kind: widget.initial.kind, q: widget.initial.q)))),
            const SizedBox(width: Space.sm),
            Expanded(
              child: AppButton(
                'Show listings',
                onTap: () => Navigator.of(context).pop(JobFilter(
                  kind: widget.initial.kind,
                  q: widget.initial.q,
                  practiceAreas: areas,
                  city: city.text.trim().isEmpty ? null : city.text.trim(),
                  court: court,
                  workMode: mode,
                )),
              ),
            ),
          ]),
        ]),
      );
}

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.j, this.onTap, this.footer});
  final JobListing j;
  final VoidCallback? onTap;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(11)),
              child: Text(j.orgName.isEmpty ? '·' : j.orgName.characters.first.toUpperCase(), style: AppText.h3.copyWith(color: AppColors.navy)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(j.title, style: AppText.titleSm),
                const SizedBox(height: 2),
                Text('${j.orgName} · ${j.place}', style: AppText.caption),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(j.kindLabel, tone: j.kind == 'internship' ? Tone.brass : Tone.navy),
            if (j.workMode != 'on_site') Pill(j.workModeLabel),
            if (j.payText != null) Pill(j.payText!),
            if (j.experienceText != null) Pill(j.experienceText!),
            if (j.applied) Pill(applicationStatusLabel(j.myApplicationStatus!), tone: applicationTone(j.myApplicationStatus!)),
          ]),
          if (j.publishedAt != null || j.applyBy != null) ...[
            const SizedBox(height: 12),
            Text([if (j.publishedAt != null) 'Posted ${Fmt.ago(j.publishedAt!)}', if (j.applyBy != null) 'apply by ${Fmt.date(j.applyBy!)}'].join(' · '), style: AppText.caption),
          ],
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ]),
      );
}

/// One listing. Pops the loaded [JobListing].
class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.jobId, this.initial});
  final String jobId;
  final JobListing? initial;
  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> with LiveRefresh {
  late JobListing? j = widget.initial;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'application:updated', 'jobs:updated'}, (e) {
      if (e.data['jobId'] == widget.jobId) _load();
    });
  }

  Future<void> _load() async {
    try {
      final r = await JobService.instance.get(widget.jobId);
      if (mounted) {
        setState(() {
          j = r;
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 404) {
        showToast(context, 'This listing isn\'t available any more.', icon: LucideIcons.info);
        Navigator.of(context).pop();
      } else if (j == null) {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted && j == null) setState(() => error = e);
    }
  }

  Future<void> _report() async {
    final r = await askReport(context, title: 'Report this listing', reasons: jobReportReasons);
    if (r == null || !mounted) return;
    try {
      await JobService.instance.report(widget.jobId, r.$1, note: r.$2);
      if (mounted) showToast(context, 'Reported. Thank you.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _apply() async {
    final a = await showAppSheet<MyApplication>(context, title: 'Apply', subtitle: '${j!.title} · ${j!.orgName}', child: ApplyForm(jobId: widget.jobId));
    if (a == null || !mounted) return;
    showToast(context, 'Application sent');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final x = j;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop(j);
      },
      child: Scaffold(
        appBar: TopBar(actions: [if (x != null && !x.isMine) CircleIconButton(LucideIcons.flag, onTap: _report)]),
        body: x == null ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()) : RefreshIndicator(onRefresh: _load, child: _body(x)),
        bottomNavigationBar: x == null ? null : _bar(x),
      ),
    );
  }

  Widget _body(JobListing x) {
    final p = x.poster;
    final live = x.status == 'live';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
      children: [
        Text(x.orgName.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
        const SizedBox(height: 10),
        Text(x.title, style: AppText.h1),
        const SizedBox(height: 8),
        Text([x.place, if (x.publishedAt != null) 'posted ${Fmt.ago(x.publishedAt!)}'].join(' · '), style: AppText.body),
        if (!live) ...[const SizedBox(height: Space.md), NoteBox(x.status == 'closed' ? 'This listing is closed.' : '${jobStatusLabel(x.status)}.', icon: LucideIcons.info)],
        if (x.applied) ...[const SizedBox(height: Space.md), Align(alignment: Alignment.centerLeft, child: Pill(applicationStatusLabel(x.myApplicationStatus!), tone: applicationTone(x.myApplicationStatus!)))],
        const SizedBox(height: Space.lg),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            KeyValue('Type', x.kindLabel),
            KeyValue('Work mode', x.workModeLabel),
            if (x.payText != null) KeyValue('Pay', x.payText!),
            if (x.experienceText != null) KeyValue('Experience', x.experienceText!),
            if (x.practiceAreas.isNotEmpty) KeyValue('Practice', x.practiceAreas.map(practiceLabel).join(', ')),
            if (x.court != null) KeyValue('Court', x.court!.name),
            if (x.applyBy != null) KeyValue('Apply by', Fmt.date(x.applyBy!)),
          ]),
        ),
        if (x.description != null) ...[
          const SectionHeader('About the role', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          Text(x.description!, style: AppText.body.copyWith(color: AppColors.ink)),
        ],
        if (p != null) ...[
          const SizedBox(height: Space.lg),
          AppCard(
            onTap: x.isMine ? null : () => push(context, AdvocateProfileScreen(advocateId: p.id)),
            child: Row(children: [
              Avatar(p.name, size: 40, verified: p.verified, photoUrl: p.photoUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.isMine ? 'Posted by you' : p.name, style: AppText.label),
                  if (p.yearsAtBar != null) Text('${p.yearsAtBar} years at the Bar', style: AppText.caption),
                ]),
              ),
            ]),
          ),
        ],
      ],
    );
  }

  Widget? _bar(JobListing x) {
    if (x.isMine) return BottomActionBar(child: AppButton('See applicants${x.applicantCount == null ? '' : ' (${x.applicantCount})'}', onTap: () => push(context, ApplicantsScreen(jobId: x.id, title: x.title))));
    if (x.applied) return BottomActionBar(child: AppButton('My applications', tone: ButtonTone.secondary, onTap: () => push(context, const MyApplicationsScreen())));
    if (x.status != 'live') return null;
    return BottomActionBar(child: AppButton('Apply with résumé', onTap: _apply));
  }
}

/// Post a listing, or edit one (an edit goes back to review). Pops the saved
/// [JobListing].
class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key, this.edit});
  final JobListing? edit;
  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  late final e = widget.edit;
  late String kind = e?.kind ?? 'full_time';
  late String mode = e?.workMode ?? 'on_site';
  late final areas = {...?e?.practiceAreas};
  late final title = TextEditingController(text: e?.title);
  late final org = TextEditingController(text: e?.orgName ?? (Session.instance.user == null ? null : 'Chambers of ${Session.instance.user!.fullName}'));
  late final city = TextEditingController(text: e?.city);
  late final location = TextEditingController(text: e?.location);
  late final pay = TextEditingController(text: e?.payText);
  late final exp = TextEditingController(text: e?.experienceText);
  late final desc = TextEditingController(text: e?.description);
  late Court? court = e?.court;
  late String? applyBy = e?.applyBy;
  Map<String, String> errors = const {};
  bool busy = false;

  @override
  void dispose() {
    for (final c in [title, org, city, location, pay, exp, desc]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Map<String, Object?> get _fields => {
        'title': title.text.trim(),
        'orgName': org.text.trim(),
        'kind': kind,
        'description': desc.text.trim(),
        'practiceAreas': [for (final k in practiceAreas.keys) if (areas.contains(k)) k],
        'payText': _v(pay),
        'experienceText': _v(exp),
        'location': _v(location),
        'city': _v(city),
        'courtId': court?.id,
        'workMode': mode,
        'applyBy': applyBy,
      };

  /// What the listing holds now, to send only what changed.
  Map<String, Object?> _before(JobListing j) => {
        'title': j.title,
        'orgName': j.orgName,
        'kind': j.kind,
        'description': j.description,
        'practiceAreas': [for (final k in practiceAreas.keys) if (j.practiceAreas.contains(k)) k],
        'payText': j.payText,
        'experienceText': j.experienceText,
        'location': j.location,
        'city': j.city,
        'courtId': j.court?.id,
        'workMode': j.workMode,
        'applyBy': j.applyBy,
      };

  Future<void> _save() async {
    final x = {
      if (_v(title) == null) 'title': 'Add a title.',
      if (_v(org) == null) 'orgName': 'Add the chamber or firm.',
      if (_v(desc) == null) 'description': 'Describe the role.',
    };
    setState(() => errors = x);
    if (x.isNotEmpty) return;
    final Map<String, Object?> body;
    if (e == null) {
      body = _fields..removeWhere((_, v) => v == null);
    } else {
      final was = _before(e!);
      body = {for (final f in _fields.entries) if ('${f.value}' != '${was[f.key]}') f.key: f.value};
      if (body.isEmpty) return Navigator.of(context).pop();
    }
    setState(() => busy = true);
    try {
      final r = e == null ? await JobService.instance.create(body) : await JobService.instance.update(e!.id, body);
      if (!mounted) return;
      showToast(context, r.status == 'pending_review' ? 'Sent for review' : 'Saved');
      Navigator.of(context).pop(r);
    } catch (err) {
      if (!mounted) return;
      final f = fieldErrors(err);
      f.isEmpty ? showApiError(context, err) : setState(() => errors = f);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: Space.md);
    return Scaffold(
      appBar: TopBar(title: e == null ? 'Post an opening' : 'Edit listing', showBack: false, actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          if (e?.rejectReason != null) ...[NoteBox('Needs changes: ${e!.rejectReason}', icon: LucideIcons.circleAlert), gap],
          Segmented(items: jobKinds.values.toList(), index: jobKinds.keys.toList().indexOf(kind), onChanged: (i) => setState(() => kind = jobKinds.keys.elementAt(i))),
          const SizedBox(height: Space.lg),
          AppField(label: 'Title', controller: title, hint: 'e.g. Junior Associate, Litigation', error: errors['title']),
          gap,
          AppField(label: 'Chamber or firm', controller: org, error: errors['orgName']),
          gap,
          Text('Work mode', style: AppText.label),
          const SizedBox(height: Space.xs),
          Segmented(items: jobWorkModes.values.toList(), index: jobWorkModes.keys.toList().indexOf(mode), onChanged: (i) => setState(() => mode = jobWorkModes.keys.elementAt(i))),
          gap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AppField(label: 'City', controller: city, hint: 'e.g. Pune', error: errors['city'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Area (optional)', controller: location, hint: 'e.g. Shivajinagar', error: errors['location'])),
          ]),
          gap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AppField(label: 'Pay (optional)', controller: pay, hint: '₹25,000 a month', error: errors['payText'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Experience (optional)', controller: exp, hint: '0–2 years', error: errors['experienceText'])),
          ]),
          gap,
          Text('Practice areas (optional)', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final a in practiceAreas.entries) ChoiceChipX(a.value, selected: areas.contains(a.key), onTap: () => setState(() => areas.contains(a.key) ? areas.remove(a.key) : areas.add(a.key)))]),
          gap,
          SelectField(
            label: 'Court (optional)',
            value: court?.name ?? 'No court',
            onTap: () async {
              final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true));
              if (c != null && mounted) setState(() => court = c.id.isEmpty ? null : c);
            },
          ),
          gap,
          SelectField(
            label: 'Apply by (optional)',
            value: applyBy == null ? '30 days after it goes live' : Fmt.date(applyBy!),
            icon: LucideIcons.calendar,
            onTap: () async {
              final d = await pickApplyBy(context, applyBy);
              if (d != null && mounted) setState(() => applyBy = d);
            },
          ),
          if (errors['applyBy'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(errors['applyBy']!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
          gap,
          AppField(label: 'Description', controller: desc, hint: 'Responsibilities, courts, expectations', maxLines: 6, error: errors['description']),
          gap,
          NoteBox(e?.live == true ? 'An edit goes back to review and is hidden until approved. Changing only the last date doesn\'t.' : 'A moderator reviews listings before they go live.', icon: LucideIcons.shieldCheck),
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'Sending…' : 'Submit for review', onTap: busy ? null : _save)),
    );
  }
}

/// Today to 90 days ahead, as `YYYY-MM-DD`.
Future<String?> pickApplyBy(BuildContext context, String? initial) async {
  final today = Fmt.todayIst();
  final d = await pickDay(context, initial: initial == null ? today.add(const Duration(days: 30)) : Fmt.day(initial), first: today, last: today.add(const Duration(days: jobApplyByMaxDays)));
  return d == null ? null : Fmt.ymd(d);
}
