import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/consultation_service.dart' show preferredModeLabel;
import '../../data/api/open_request_service.dart';
import '../../data/api/pager.dart';
import '../chat/chat_screen.dart';
import '../consultations/consultation_screen.dart';
import '../diary/leads_screen.dart' show matterLabel;
import 'advocate_profile_screen.dart';
import 'create_lead_screen.dart';

Tone requestTone(String s) => switch (s) { 'open' => Tone.green, 'full' => Tone.navy, 'removed' => Tone.red, _ => Tone.neutral };

class MyRequestCard extends StatelessWidget {
  const MyRequestCard({super.key, required this.r, this.onTap});
  final MyOpenRequest r;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(matterLabel(r.matterType), style: AppText.titleSm)),
            Pill(requestStatusLabel(r.status), tone: requestTone(r.status)),
          ]),
          const SizedBox(height: 4),
          Text(r.description, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 10),
          Row(children: [
            Icon(LucideIcons.users, size: 14, color: r.acceptCount > 0 ? AppColors.green : AppColors.ink3),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                [
                  r.acceptCount == 0 ? 'No advocate yet' : '${r.acceptCount} of ${r.maxAccepts} advocates',
                  if (r.live) ?Fmt.left(r.expiresAt) else Fmt.ago(r.postedAt),
                ].join(' · '),
                style: AppText.caption,
              ),
            ),
          ]),
        ]),
      );
}

/// Requests I posted (`GET /v1/open-requests/mine`).
class MyRequestsScreen extends StatefulWidget {
  const MyRequestsScreen({super.key});
  @override
  State<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends State<MyRequestsScreen> with LiveRefresh {
  int tab = 0;
  late final pager = Pager<MyOpenRequest>((c) => OpenRequestService.instance.mine(status: const ['active', 'ended'][tab], cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'open_request:updated', 'connect'}, (_) => pager.load(reset: true));
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final r = await push<MyOpenRequest>(context, const CreateLeadScreen(), fullscreen: true);
    if (r == null || !mounted) return;
    setState(() => tab = 0);
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [CircleIconButton(LucideIcons.plus, onTap: _post)]),
        body: PagedList<MyOpenRequest>(
          pager: pager,
          empty: tab == 0 ? 'No open requests' : 'No past requests',
          emptyIcon: LucideIcons.filePlus2,
          emptyDetail: tab == 0 ? 'Post a request and up to 3 advocates nearby can accept it.' : null,
          header: [
            const PageHeading('My requests'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Segmented(
                items: const ['Active', 'Past'],
                index: tab,
                onChanged: (i) {
                  setState(() => tab = i);
                  pager.load(reset: true);
                },
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, r) => MyRequestCard(
            r: r,
            onTap: () async {
              await push(context, MyRequestScreen(requestId: r.id, initial: r));
              if (mounted) pager.load(reset: true);
            },
          ),
        ),
      );
}

/// One of my requests with the advocates who accepted it.
class MyRequestScreen extends StatefulWidget {
  const MyRequestScreen({super.key, required this.requestId, this.initial});
  final String requestId;
  final MyOpenRequest? initial;
  @override
  State<MyRequestScreen> createState() => _MyRequestScreenState();
}

class _MyRequestScreenState extends State<MyRequestScreen> with LiveRefresh {
  late MyOpenRequest? r = widget.initial;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'open_request:updated', 'connect'}, (_) => _load());
  }

  Future<void> _load() async {
    try {
      final x = await OpenRequestService.instance.mineById(widget.requestId);
      if (mounted) {
        setState(() {
          r = x;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && r == null) setState(() => error = e);
    }
  }

  Future<void> _edit() async {
    final x = await push<MyOpenRequest>(context, CreateLeadScreen(edit: r), fullscreen: true);
    if (mounted) x == null ? _load() : setState(() => r = x);
  }

  Future<void> _close() async {
    final x = r!;
    var reason = x.advocates.isNotEmpty ? 'found_advocate' : 'not_needed';
    String? who;
    final ok = await showAppSheet<bool>(
      context,
      title: 'Close this request?',
      subtitle: 'No more advocates can accept it. Chats you already have stay open.',
      child: StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [for (final e in requestCloseReasons.entries) ChoiceChipX(e.value, selected: reason == e.key, onTap: () => set(() => reason = e.key))]),
            if (reason == 'found_advocate' && x.advocates.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              Text('Who did you choose? (optional)', style: AppText.label),
              const SizedBox(height: Space.xs),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final a in x.advocates) ChoiceChipX(a.card.name, selected: who == a.card.id, onTap: () => set(() => who = who == a.card.id ? null : a.card.id))]),
            ],
            const SizedBox(height: Space.md),
            AppButton('Close request', tone: ButtonTone.danger, onTap: () => Navigator.of(ctx).pop(true)),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final n = await OpenRequestService.instance.close(x.id, reason, advocateId: who);
      if (!mounted) return;
      setState(() => r = n);
      showToast(context, 'Request closed');
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409) _load();
    }
  }

  String? _line(MyOpenRequest x) => switch (x.status) {
        'open' => x.acceptCount == 0 ? 'Waiting for an advocate nearby. ${Fmt.left(x.expiresAt) ?? ''}' : 'Up to ${x.maxAccepts} advocates can accept. ${Fmt.left(x.expiresAt) ?? ''}',
        'full' => '${x.maxAccepts} advocates accepted. Choose who you want to work with.',
        'expired' => 'This request has expired. You can post a new one.',
        'closed' => 'You closed this request.',
        'removed' => 'A moderator removed this request.',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final x = r;
    return Scaffold(
      appBar: TopBar(actions: [if (x != null && x.editable) CircleIconButton(LucideIcons.pencil, onTap: _edit)]),
      body: x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, pageBottom(context)),
                children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [Pill(requestStatusLabel(x.status), tone: requestTone(x.status)), if (x.live) Pill(requestUrgencies[x.urgency] ?? x.urgency, tone: Tone.amber)]),
                  const SizedBox(height: Space.md),
                  Text('${matterLabel(x.matterType)} request', style: AppText.h1),
                  if (_line(x) case final String l) ...[const SizedBox(height: Space.md), NoteBox(l.trim(), icon: LucideIcons.info)],
                  if (x.advocates.isNotEmpty) ...[
                    const SectionHeader('Advocates who accepted', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                    for (final a in x.advocates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.sm),
                        child: AppCard(
                          onTap: () => push(context, AdvocateProfileScreen(advocateId: a.card.id, initial: a.card)),
                          child: Column(children: [
                            Row(children: [
                              Avatar(a.card.name, size: 46, verified: a.card.verified, photoUrl: a.card.photoUrl),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(a.card.name, style: AppText.titleSm),
                                  Text([?a.card.area, if (a.card.yearsAtBar != null) '${a.card.yearsAtBar} yrs'].join(' · '), style: AppText.caption),
                                ]),
                              ),
                              if (x.chosenAdvocateId == a.card.id) const Pill('Chosen', tone: Tone.green),
                            ]),
                            const SizedBox(height: Space.sm),
                            Row(children: [
                              if (a.consultationId != null) Expanded(child: AppButton('Consultation', compact: true, tone: ButtonTone.secondary, onTap: () => push(context, ConsultationDetailScreen(id: a.consultationId!)))),
                              if (a.consultationId != null && a.chatThreadId != null) const SizedBox(width: Space.sm),
                              if (a.chatThreadId != null) Expanded(child: AppButton('Chat', compact: true, icon: LucideIcons.messageCircle, onTap: () => push(context, ChatScreen(threadId: a.chatThreadId!, title: a.card.name)))),
                            ]),
                          ]),
                        ),
                      ),
                  ],
                  const SectionHeader('Your request', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                  Text(x.description, style: AppText.body.copyWith(color: AppColors.ink)),
                  const SizedBox(height: Space.md),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                    child: Column(children: [
                      KeyValue('Area', x.areaText),
                      KeyValue('Preferred', preferredModeLabel(x.preferredMode)),
                      KeyValue('Posted', Fmt.when(x.postedAt)),
                      if (x.live && x.expiresAt != null) KeyValue('Open until', Fmt.when(x.expiresAt!)),
                    ]),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: x != null && x.live ? BottomActionBar(child: AppButton('Close request', tone: ButtonTone.secondary, onTap: _close)) : null,
    );
  }
}
