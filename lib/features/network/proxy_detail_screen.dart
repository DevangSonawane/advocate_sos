import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypeLabel;
import '../../data/api/proxy_service.dart';
import '../chat/chat_screen.dart';
import '../client/advocate_profile_screen.dart';
import '../consultations/slot_form.dart' show askReport;
import 'proxy_form_screen.dart';
import 'proxy_screen.dart' show proxyFee, proxyTone;

/// Confirms, then accepts. Null when nothing was accepted. [onStale]: someone
/// was faster or it changed, so reload.
Future<ProxyRequest?> acceptProxy(BuildContext context, ProxyRequest r, {VoidCallback? onStale}) async {
  final ok = await confirm(
    context,
    title: 'Accept this ${r.kindLabel.toLowerCase()}?',
    message: '${r.courtName}, ${Fmt.when(r.neededAt)}. It goes in your diary with a reminder, and a chat with ${r.requester.name} opens.',
    action: 'Accept',
    destructive: false,
  );
  if (!ok || !context.mounted) return null;
  try {
    final x = await ProxyService.instance.accept(r.id);
    if (context.mounted) showToast(context, 'Accepted. It\'s in your diary.');
    return x;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    if (e is ApiException && (e.status == 409 || e.status == 404)) onStale?.call();
  }
  return null;
}

/// One proxy request (`GET /v1/proxy-requests/{id}`). The case number,
/// title, courtroom, item and instructions show only to the requester and,
/// once accepted, the responder.
class ProxyDetailScreen extends StatefulWidget {
  const ProxyDetailScreen({super.key, required this.id, this.initial});
  final String id;
  final ProxyRequest? initial;
  @override
  State<ProxyDetailScreen> createState() => _ProxyDetailScreenState();
}

class _ProxyDetailScreenState extends State<ProxyDetailScreen> with LiveRefresh {
  late ProxyRequest? r = widget.initial;
  Object? error;
  bool busy = false;
  Timer? _tick;

  final svc = ProxyService.instance;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'proxy:updated', 'connect'}, (e) {
      if (e.name == 'connect' || e.data['id'] == widget.id) _load();
    });
    // The buttons change as the time comes and passes.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final x = await svc.get(widget.id);
      if (mounted) {
        setState(() {
          r = x;
          error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // Taken by someone else, withdrawn from me, or gone.
      if (e is ApiException && e.status == 404) {
        setState(() {
          r = null;
          error = ApiException('PROXY_GONE', 'This request isn\'t available any more.', status: 404);
        });
      } else if (r == null) {
        setState(() => error = e);
      }
    }
  }

  Future<void> _run(Future<ProxyRequest> Function() f, {required String done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final x = await f();
      if (!mounted) return;
      setState(() => r = x);
      showToast(context, done);
    } catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e is ApiException && (e.status == 409 || e.status == 404)) await _load();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _confirmed(String title, String message, String action, Future<ProxyRequest> Function() f, {required String done, bool destructive = true}) async {
    if (await confirm(context, title: title, message: message, action: action, destructive: destructive) && mounted) await _run(f, done: done);
  }

  Future<void> _accept() async {
    if (busy) return;
    setState(() => busy = true);
    final x = await acceptProxy(context, r!, onStale: _load);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (x != null) r = x;
    });
  }

  Future<void> _edit() async {
    final x = await push<ProxyRequest>(context, ProxyFormScreen(edit: r), fullscreen: true);
    if (!mounted) return;
    x != null ? setState(() => r = x) : _load();
  }

  Future<void> _report() async {
    final a = await askReport(context, title: 'Report this request', reasons: proxyReportReasons);
    if (a == null) return;
    try {
      await svc.report(widget.id, a.$1, note: a.$2);
      if (mounted) showToast(context, 'Reported. Thank you.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _more() => showAppSheet(
        context,
        title: 'More',
        child: Builder(
          builder: (ctx) => Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: GroupedList(inset: 52, children: [
              ListRow(
                leading: const Icon(LucideIcons.flag, size: 20, color: AppColors.oxblood),
                title: 'Report',
                chevron: false,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _report();
                },
              ),
            ]),
          ),
        ),
      );

  void _chat(ProxyRequest x) => push(context, ChatScreen(threadId: x.details!.chatThreadId!, title: (x.isRequester ? x.responder : x.requester)?.name));

  @override
  Widget build(BuildContext context) {
    final x = r;
    return Scaffold(
      appBar: TopBar(title: 'Proxy request', actions: [if (x != null && x.canReport) CircleIconButton(LucideIcons.ellipsis, onTap: _more)]),
      body: x == null ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()) : RefreshIndicator(onRefresh: _load, child: _body(x)),
      bottomNavigationBar: x == null ? null : _actions(x),
    );
  }

  Widget _person(String label, ProxyPerson p) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: AppCard(
          onTap: p.id == null ? null : () => push(context, AdvocateProfileScreen(advocateId: p.id!)),
          child: Row(children: [
            Avatar(p.name, size: 48, photoUrl: p.photoUrl, verified: p.id != null),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: AppText.caption),
                Text(p.name, style: AppText.titleSm),
                if (p.primaryCourt != null || p.enrolmentYear != null)
                  Text([?p.primaryCourt?.name, if (p.enrolmentYear != null) 'Enrolled ${p.enrolmentYear}'].join(' · '), style: AppText.caption),
              ]),
            ),
          ]),
        ),
      );

  Widget _body(ProxyRequest x) {
    final d = x.details;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, pageBottom(context)),
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          Pill(x.statusLabel, tone: proxyTone(x.status)),
          Pill(x.kindLabel, tone: Tone.navy),
          Pill(proxyFee(x), tone: x.feePaise == null ? Tone.neutral : Tone.brass),
        ]),
        const SizedBox(height: Space.md),
        Text(x.matter, style: AppText.h2),
        if (_statusLine(x) case final String line) ...[const SizedBox(height: Space.sm), NoteBox(line)],
        const SizedBox(height: Space.md),
        if (!x.isRequester) _person('Requested by', x.requester),
        if (x.isRequester && x.responder != null) _person('Appearing for you', x.responder!),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            KeyValue('Court', [x.courtName, if (x.courtDistrict != null && !x.courtName.contains(x.courtDistrict!)) x.courtDistrict!].join(', ')),
            if (x.distanceKm != null && !x.isRequester) KeyValue('Distance', '${x.distanceKm} km'),
            KeyValue('When', Fmt.when(x.neededAt)),
            if (x.stage != null) KeyValue('Stage', x.stage!),
            if (x.caseType != null) KeyValue('Case type', caseTypeLabel(x.caseType)),
            KeyValue('Fee', proxyFee(x)),
          ]),
        ),
        if (d != null) ...[
          const SectionHeader('Case details', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          if (d.caseNo == null && d.caseTitle == null && d.courtroom == null && d.itemNo == null && d.instructions == null)
            Text('No case details were added.', style: AppText.bodySm)
          else
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              child: Column(children: [
                if (d.caseTitle != null) KeyValue('Case', d.caseTitle!),
                if (d.caseNo != null) KeyValue('Case no.', d.caseNo!),
                if (d.courtroom != null) KeyValue('Courtroom', d.courtroom!),
                if (d.itemNo != null) KeyValue('Item no.', '${d.itemNo}'),
                if (d.instructions != null) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Instructions', style: AppText.bodySm.copyWith(color: AppColors.ink3)),
                        const SizedBox(height: 4),
                        Text(d.instructions!, style: AppText.body.copyWith(color: AppColors.ink)),
                      ]),
                    ),
                  ),
                ],
              ]),
            ),
          if (x.isRequester && !x.accepted && x.open) ...[const SizedBox(height: Space.sm), Text('Only the advocate who accepts sees these.', style: AppText.caption)],
        ] else ...[
          const SizedBox(height: Space.sm),
          const NoteBox('The case number, courtroom and instructions show once you accept.', icon: LucideIcons.lock),
        ],
        const SizedBox(height: Space.sm),
        const NoteBox('Fees are settled directly between advocates.'),
      ],
    );
  }

  String? _statusLine(ProxyRequest x) => switch (x.status) {
        'open' when x.past => 'The time has passed.',
        'open' when x.isRequester => 'Advocates near this court can see it. You\'ll be told when someone accepts.',
        'accepted' when x.isRequester => x.past ? 'Mark it done, or not attended. It\'s done automatically after 48 hours.' : null,
        'accepted' when x.isResponder => x.past ? null : (x.canWithdraw ? 'You can withdraw until 2 hours before.' : 'It\'s too late to withdraw. Message them if something came up.'),
        'cancelled' => x.isRequester ? 'You cancelled this request.' : 'The request was cancelled. It\'s out of your diary.',
        'expired' => 'Nobody accepted in time.',
        'no_show' => x.isRequester ? 'You marked this as not attended.' : 'This was marked as not attended.',
        _ => null,
      };

  Widget? _actions(ProxyRequest x) {
    const quiet = ButtonTone.secondary;
    AppButton b(String l, VoidCallback f, {ButtonTone tone = ButtonTone.primary, IconData? icon}) => AppButton(l, tone: tone, icon: icon, onTap: busy ? null : f);
    final rows = <List<Widget>>[
      if (x.canAccept) [b('Accept', _accept, icon: LucideIcons.check)],
      if (x.canWithdraw)
        [b('Withdraw', () => _confirmed('Withdraw?', 'The request opens again for other advocates and leaves your diary.', 'Withdraw', () => svc.withdraw(x.id), done: 'Withdrawn.'), tone: quiet)],
      if (x.canCancel || x.canEdit || x.canRelease)
        [
          if (x.canCancel)
            b(
              'Cancel',
              () => _confirmed('Cancel this request?', x.accepted ? '${x.responder?.name ?? 'The advocate'} is told and it leaves their diary. The chat stays.' : 'Advocates nearby won\'t see it any more.', 'Cancel request', () => svc.cancel(x.id), done: 'Request cancelled.'),
              tone: quiet,
            ),
          if (x.canEdit) b('Edit', _edit, tone: quiet, icon: LucideIcons.pencil),
          if (x.canRelease)
            b(
              'Release',
              () => _confirmed('Release ${x.responder?.name ?? 'this advocate'}?', 'It leaves their diary, and the request goes to advocates nearby again.', 'Release', () => svc.release(x.id), done: 'Open again. Advocates nearby are told.'),
              tone: quiet,
            ),
        ],
      if (x.canComplete)
        [
          if (x.canNoShow) b('Not attended', () => _confirmed('Not attended?', 'This is only recorded. It carries no rating or penalty.', 'Mark not attended', () => svc.noShow(x.id), done: 'Marked as not attended.'), tone: quiet),
          b('Done', () => _run(() => svc.complete(x.id), done: 'Marked as done.')),
        ],
      if (x.details?.chatThreadId != null) [b('Open chat', () => _chat(x), icon: LucideIcons.messageCircle, tone: x.canComplete ? quiet : ButtonTone.primary)],
    ];
    if (rows.isEmpty) return null;
    return BottomActionBar(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: Space.xs),
          Row(children: [
            for (final (k, w) in row.indexed) ...[if (k > 0) const SizedBox(width: Space.sm), Expanded(child: w)],
          ]),
        ],
      ]),
    );
  }
}
