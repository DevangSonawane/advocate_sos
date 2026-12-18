import 'package:flutter/services.dart';

import '../../core/media/open_file.dart';
import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/file_service.dart';
import '../../data/api/job_service.dart';
import '../../data/api/pager.dart';
import '../chat/chat_screen.dart';
import '../client/advocate_profile_screen.dart';
import '../nearby/nearby_widgets.dart' show practiceLabel;
import 'careers_screen.dart';

Tone applicationTone(String s) => switch (s) { 'shortlisted' => Tone.navy, 'hired' => Tone.green, 'rejected' => Tone.red, _ => Tone.neutral };
Tone jobTone(String s) => switch (s) { 'live' => Tone.green, 'pending_review' => Tone.amber, 'rejected' => Tone.red, _ => Tone.neutral };

/// Upload a résumé (PDF or Word, 10 MB) and return its file id.
Future<String?> pickResume(BuildContext context, {bool pdfOnly = false}) async {
  final f = await pickLocalFile(context, pdfOnly ? PickSource.pdf : PickSource.document);
  if (f == null || !context.mounted) return null;
  try {
    return (await FileService.instance.upload(f, 'resume')).id;
  } catch (e) {
    if (context.mounted) {
      final file = fieldErrors(e)['file'];
      file != null ? showToast(context, file, icon: LucideIcons.circleAlert) : showApiError(context, e);
    }
    return null;
  }
}

/// Apply with my saved résumé or another file. Pops the [MyApplication].
class ApplyForm extends StatefulWidget {
  const ApplyForm({super.key, required this.jobId});
  final String jobId;
  @override
  State<ApplyForm> createState() => _ApplyFormState();
}

class _ApplyFormState extends State<ApplyForm> {
  final note = TextEditingController();
  MyResume? saved;
  bool loaded = false, busy = false;

  /// A file picked for this application only.
  String? fileId;
  String? noteError;

  @override
  void initState() {
    super.initState();
    JobService.instance.resume().then((r) => saved = r).catchError((_) => null).whenComplete(() {
      if (mounted) setState(() => loaded = true);
    });
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => busy = true);
    final id = await pickResume(context);
    if (mounted) {
      setState(() {
        busy = false;
        fileId = id ?? fileId;
      });
    }
  }

  Future<void> _send() async {
    setState(() {
      busy = true;
      noteError = null;
    });
    try {
      final a = await JobService.instance.apply(widget.jobId, resumeFileId: fileId, note: note.text);
      if (mounted) Navigator.of(context).pop(a);
    } catch (e) {
      if (!mounted) return;
      final f = fieldErrors(e);
      f['note'] != null ? setState(() => noteError = f['note']) : showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = fileId != null || saved != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            IconTile(LucideIcons.fileUser, bg: ready ? AppColors.greenSoft : AppColors.surfaceSunk, fg: ready ? AppColors.green : AppColors.ink3),
            const SizedBox(width: 12),
            Expanded(child: Text(!loaded ? 'Checking your résumé…' : (fileId != null ? 'New file attached' : (saved != null ? 'My saved résumé' : 'No résumé yet')), style: AppText.titleSm)),
            AppButton(ready ? 'Change' : 'Add', compact: true, expand: false, tone: ButtonTone.secondary, onTap: busy ? null : _pick),
          ]),
        ),
        const SizedBox(height: Space.md),
        AppField(label: 'Note (optional)', controller: note, maxLines: 4, hint: 'Why this role suits you', error: noteError),
        const SizedBox(height: Space.sm),
        Text('The poster sees your résumé, note and public profile.', style: AppText.caption),
        const SizedBox(height: Space.md),
        AppButton(busy ? 'Please wait…' : 'Send application', onTap: busy || !ready ? null : _send),
      ]),
    );
  }
}

/// My applications (`GET /v1/jobs/applications/mine`).
class MyApplicationsScreen extends StatefulWidget {
  const MyApplicationsScreen({super.key});
  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> with LiveRefresh {
  late final pager = Pager<MyApplication>((c) => JobService.instance.myApplications(cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'application:updated', 'connect'}, (_) => pager.load(reset: true));
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _withdraw(MyApplication a) async {
    if (!await confirm(context, title: 'Withdraw your application?', message: 'The poster can\'t open your résumé any more. You can apply again while the listing is open.', action: 'Withdraw')) return;
    try {
      final r = await JobService.instance.withdraw(a.id);
      if (!mounted) return;
      pager.replaceWhere((x) => x.id == a.id, (_) => r);
      showToast(context, 'Application withdrawn');
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409) pager.load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<MyApplication>(
          pager: pager,
          empty: 'No applications yet',
          emptyIcon: LucideIcons.send,
          header: const [PageHeading('My applications'), SizedBox(height: Space.md)],
          builder: (context, a) => AppCard(
            onTap: () => push(context, JobDetailScreen(jobId: a.job.id)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.job.title, style: AppText.titleSm),
                    const SizedBox(height: 2),
                    Text('${a.job.orgName} · applied ${Fmt.ago(a.appliedAt)}', style: AppText.caption),
                  ]),
                ),
                const SizedBox(width: 8),
                Pill(applicationStatusLabel(a.status), tone: applicationTone(a.status)),
              ]),
              if (a.canWithdraw || a.resume != null) ...[
                const SizedBox(height: 10),
                Row(children: [
                  if (a.resume != null) TextLink('Résumé sent', icon: LucideIcons.fileText, onTap: () => openStoredFile(context, a.resume!.id)),
                  const Spacer(),
                  if (a.canWithdraw) TextLink('Withdraw', color: AppColors.oxblood, onTap: () => _withdraw(a)),
                ]),
              ],
            ]),
          ),
        ),
      );
}

/// Listings I posted (`GET /v1/jobs/mine`).
class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});
  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> with LiveRefresh {
  late final pager = Pager<JobListing>((c) => JobService.instance.mine(cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'jobs:updated', 'connect'}, (_) => pager.load(reset: true));
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _run(Future<JobListing?> Function() f, String done, {required String id}) async {
    try {
      final r = await f();
      if (!mounted) return;
      pager.replaceWhere((x) => x.id == id, (_) => r);
      showToast(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409 || e.status == 404) pager.load(reset: true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _more(JobListing j) async {
    final open = j.status == 'live' || j.status == 'pending_review';
    final pick = await showAppSheet<String>(
      context,
      title: j.title,
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label, show) in [
              ('edit', LucideIcons.pencil, 'Edit', j.status != 'closed'),
              ('filled', LucideIcons.circleCheck, 'Close: position filled', open),
              ('close', LucideIcons.circleX, 'Close: no longer hiring', open),
              ('reopen', LucideIcons.refreshCw, 'Reopen', j.status == 'closed' && !j.removed),
              ('delete', LucideIcons.trash2, 'Delete', true),
            ])
              if (show)
                ListRow(
                  leading: Icon(icon, size: 20, color: k == 'delete' ? AppColors.oxblood : AppColors.ink2),
                  title: label,
                  titleStyle: k == 'delete' ? AppText.titleSm.copyWith(color: AppColors.oxblood) : null,
                  chevron: false,
                  onTap: () => Navigator.of(ctx).pop(k),
                ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    final svc = JobService.instance;
    switch (pick) {
      case 'edit':
        final r = await push<JobListing>(context, PostJobScreen(edit: j), fullscreen: true);
        if (r != null && mounted) pager.load(reset: true);
      case 'filled' || 'close':
        _run(() => svc.close(j.id, filled: pick == 'filled'), 'Listing closed', id: j.id);
      case 'reopen':
        final by = await pickApplyBy(context, null);
        if (by != null) _run(() => svc.reopen(j.id, applyBy: by), 'Sent for review', id: j.id);
      case 'delete':
        if (!await confirm(context, title: 'Delete this listing?', message: 'Applicants won\'t see it any more. This can\'t be undone.')) return;
        _run(() async {
          await svc.delete(j.id);
          return null;
        }, 'Listing deleted', id: j.id);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [
          CircleIconButton(LucideIcons.plus, onTap: () async {
            final j = await push<JobListing>(context, const PostJobScreen(), fullscreen: true);
            if (j != null && mounted) pager.load(reset: true);
          }),
        ]),
        body: PagedList<JobListing>(
          pager: pager,
          empty: 'No listings yet',
          emptyIcon: LucideIcons.briefcaseBusiness,
          emptyDetail: 'Post an opening with +.',
          header: const [PageHeading('My listings'), SizedBox(height: Space.md)],
          builder: (context, j) => JobCard(
            j: j,
            onTap: () => push(context, JobDetailScreen(jobId: j.id, initial: j)),
            footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Pill(j.removed ? 'Removed' : (j.closedReason == 'filled' ? 'Filled' : jobStatusLabel(j.status)), tone: j.removed ? Tone.red : jobTone(j.status)),
                const Spacer(),
                if ((j.applicantCount ?? 0) > 0) TextLink('${j.applicantCount} ${j.applicantCount == 1 ? 'applicant' : 'applicants'}', onTap: () => push(context, ApplicantsScreen(jobId: j.id, title: j.title))),
                const SizedBox(width: Space.sm),
                CircleIconButton(LucideIcons.ellipsis, size: 34, onTap: () => _more(j)),
              ]),
              if (j.rejectReason != null && (j.status == 'rejected' || j.removed)) ...[const SizedBox(height: 8), NoteBox(j.rejectReason!, icon: LucideIcons.circleAlert)],
            ]),
          ),
        ),
      );
}

/// Who applied to my listing.
class ApplicantsScreen extends StatefulWidget {
  const ApplicantsScreen({super.key, required this.jobId, this.title});
  final String jobId;
  final String? title;
  @override
  State<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends State<ApplicantsScreen> with LiveRefresh {
  static const _tabs = <String?, String>{null: 'All', 'submitted': 'New', 'shortlisted': 'Shortlisted', 'hired': 'Hired', 'rejected': 'Not selected'};
  String? status;
  late final pager = Pager<JobApplicant>((c) => JobService.instance.applicants(widget.jobId, status: status, cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'jobs:updated', 'connect'}, (e) {
      if (e.name == 'connect' || e.data['jobId'] == widget.jobId) pager.load(reset: true);
    });
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _set(JobApplicant a, String to) async {
    if (to != 'shortlisted') {
      final ok = await confirm(
        context,
        title: to == 'hired' ? 'Mark ${a.name} as hired?' : 'Not selecting ${a.name}?',
        message: 'They are told their application was updated. This can\'t be changed later.',
        action: to == 'hired' ? 'Hired' : 'Not selected',
        destructive: to == 'rejected',
      );
      if (!ok) return;
    }
    try {
      final r = await JobService.instance.setStatus(a.id, to);
      if (mounted) pager.replaceWhere((x) => x.id == a.id, (_) => status == null || status == r.status ? r : null);
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409 || e.status == 404) pager.load(reset: true);
    }
  }

  Future<void> _chat(JobApplicant a) async {
    try {
      final t = await JobService.instance.chatWithApplicant(a.id);
      if (mounted) push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<JobApplicant>(
          pager: pager,
          empty: 'No applicants here',
          emptyIcon: LucideIcons.users,
          header: [
            const PageHeading('Applicants'),
            if (widget.title != null) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 4, Space.gutter, 0), child: Text(widget.title!, style: AppText.bodySm)),
            const SizedBox(height: Space.md),
            ChipRow(
              labels: _tabs.values.toList(),
              selected: _tabs.keys.toList().indexOf(status),
              onSelect: (i) {
                setState(() => status = _tabs.keys.elementAt(i));
                pager.load(reset: true);
              },
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, a) => AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Pressable(
                // Unverified applicants have no public profile.
                onTap: a.verified ? () => push(context, AdvocateProfileScreen(advocateId: a.personId)) : null,
                child: Row(children: [
                  Avatar(a.name, size: 44, verified: a.verified, photoUrl: a.photoUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.name, style: AppText.titleSm),
                      Text([if (a.yearsAtBar != null) '${a.yearsAtBar} yrs', if (a.practiceAreas.isNotEmpty) a.practiceAreas.take(2).map(practiceLabel).join(', '), Fmt.ago(a.appliedAt)].join(' · '), style: AppText.caption),
                    ]),
                  ),
                  Pill(applicationStatusLabel(a.status), tone: applicationTone(a.status)),
                ]),
              ),
              if (a.note != null) ...[const SizedBox(height: 10), Text(a.note!, style: AppText.bodySm.copyWith(color: AppColors.ink))],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: AppButton('Résumé', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.fileText, onTap: a.resume == null ? null : () => openStoredFile(context, a.resume!.id))),
                const SizedBox(width: Space.sm),
                Expanded(child: AppButton('Chat', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.messageCircle, onTap: () => _chat(a))),
              ]),
              if (!a.decided && a.status != 'withdrawn') ...[
                const SizedBox(height: Space.xs),
                Row(children: [
                  Expanded(child: AppButton('Not selected', compact: true, tone: ButtonTone.ghost, onTap: () => _set(a, 'rejected'))),
                  const SizedBox(width: Space.sm),
                  Expanded(child: a.status == 'shortlisted' ? AppButton('Hired', compact: true, onTap: () => _set(a, 'hired')) : AppButton('Shortlist', compact: true, onTap: () => _set(a, 'shortlisted'))),
                ]),
              ],
            ]),
          ),
        ),
      );
}

/// My saved résumé and who can see it (`/v1/resume`).
class ResumeScreen extends StatefulWidget {
  const ResumeScreen({super.key});
  @override
  State<ResumeScreen> createState() => _ResumeScreenState();
}

class _ResumeScreenState extends State<ResumeScreen> {
  static const _help = {
    'only_me': 'Hidden. It is sent only when you apply.',
    'verified': 'Verified advocates can open it from your profile.',
    'everyone': 'Anyone with the link can open it.',
  };
  MyResume? r;
  bool loaded = false, busy = false;
  Object? error;
  bool? openToWork;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final x = await JobService.instance.resume();
      if (mounted) {
        setState(() {
          r = x;
          loaded = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
    try {
      final p = await AdvocateService.instance.profile();
      if (mounted) setState(() => openToWork = p.openToWork);
    } catch (_) {}
  }

  Future<void> _run(Future<MyResume?> Function() f, String done) async {
    setState(() => busy = true);
    try {
      final x = await f();
      if (!mounted) return;
      setState(() => r = x);
      showToast(context, done);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _upload() async {
    setState(() => busy = true);
    final id = await pickResume(context, pdfOnly: true);
    if (!mounted) return;
    setState(() => busy = false);
    if (id != null) _run(() => JobService.instance.saveResume(id, r?.visibility ?? 'only_me'), 'Résumé saved');
  }

  Future<void> _visibility(String v) async {
    final x = r;
    if (x == null || x.visibility == v) return;
    if (v == 'everyone') {
      final ok = await confirm(context, title: 'Make your résumé public?', message: 'Anyone with the link can open it, including the phone number and email written in it.', action: 'Make public', destructive: false);
      if (!ok) return;
    }
    _run(() => JobService.instance.saveResume(x.file.id, v), 'Saved');
  }

  Future<void> _newLink() async {
    if (await confirm(context, title: 'Make a new link?', message: 'The old link stops working.', action: 'New link', destructive: false)) _run(JobService.instance.newResumeLink, 'New link ready');
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: 'Delete your résumé?', message: 'It disappears from your profile and the share link stops working.')) return;
    _run(() async {
      await JobService.instance.deleteResume();
      return null;
    }, 'Résumé deleted');
  }

  Future<void> _openToWork(bool v) async {
    setState(() => openToWork = v);
    try {
      await AdvocateService.instance.updateProfile(openToWork: v);
    } catch (e) {
      if (!mounted) return;
      setState(() => openToWork = !v);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = r;
    final keys = resumeVisibilities.keys.toList();
    return Scaffold(
      appBar: const TopBar(),
      body: !loaded
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : ListView(
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                const PageHeading('My résumé'),
                const SizedBox(height: Space.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: x == null
                      ? Column(children: [const EmptyBlock('No résumé yet', icon: LucideIcons.fileUser, detail: 'Upload a PDF, up to 10 MB.'), const SizedBox(height: Space.md), AppButton(busy ? 'Uploading…' : 'Upload PDF', icon: LucideIcons.upload, onTap: busy ? null : _upload)])
                      : AppCard(
                          onTap: () => openStoredFile(context, x.file.id),
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            const IconTile(LucideIcons.fileText, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood, size: 44),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Résumé', style: AppText.titleSm),
                                Text([Fmt.bytes(x.file.sizeBytes), if (x.updatedAt != null) 'updated ${Fmt.ago(x.updatedAt!)}'].join(' · '), style: AppText.caption),
                              ]),
                            ),
                            AppButton(busy ? '…' : 'Replace', compact: true, expand: false, tone: ButtonTone.secondary, onTap: busy ? null : _upload),
                          ]),
                        ),
                ),
                if (x != null) ...[
                  const SectionHeader('Who can see it'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Segmented(items: const ['Only me', 'Verified', 'Everyone'], index: keys.indexOf(x.visibility).clamp(0, 2), onChanged: (i) => busy ? null : _visibility(keys[i])),
                  ),
                  const SizedBox(height: Space.sm),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: Text(_help[x.visibility] ?? '', style: AppText.caption)),
                  const SizedBox(height: Space.md),
                ] else
                  const SizedBox(height: Space.xl),
                if (x != null || openToWork != null) GroupedList(children: [
                  if (x?.shareUrl != null) ...[
                    ListRow(
                      title: 'Copy share link',
                      subtitle: x!.shareUrl,
                      trailing: const Icon(LucideIcons.copy, size: 17, color: AppColors.ink3),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: x.shareUrl!));
                        showToast(context, 'Link copied', icon: LucideIcons.copy);
                      },
                    ),
                    ListRow(title: 'Make a new link', trailing: const Icon(LucideIcons.refreshCw, size: 17, color: AppColors.ink3), onTap: busy ? null : _newLink),
                  ],
                  if (openToWork != null) ListRow(title: 'Open to work', subtitle: 'Verified advocates see this on your profile', trailing: AppSwitch(value: openToWork!, onChanged: _openToWork)),
                  if (x != null) ListRow(title: 'Delete résumé', titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood), chevron: false, onTap: busy ? null : _delete),
                ]),
              ],
            ),
    );
  }
}
