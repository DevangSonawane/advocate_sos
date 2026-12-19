import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../data/api/chat_service.dart';
import '../../data/api/court_service.dart' show CourtRef;
import '../../data/api/feed_service.dart';
import '../../data/api/job_service.dart';
import '../../data/api/network_service.dart';
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import '../consultations/request_form.dart';
import '../nearby/nearby_widgets.dart';
import '../network/network_lists.dart';
import '../network/person_widgets.dart';
import '../network/post_widgets.dart';

/// Public profile of a verified advocate (`GET /v1/advocates/{id}`, guide
/// M14). Never phone, email or coordinates: area and rounded distance only.
/// ⋮ → Block (`POST /v1/users/{id}/block`); 404 → "This profile is not
/// available." and back.
class AdvocateProfileScreen extends StatefulWidget {
  const AdvocateProfileScreen({super.key, required this.advocateId, this.initial, this.near});
  final String advocateId;

  /// The list card, shown while the profile loads.
  final AdvocateCard? initial;

  /// Adds `distanceKm` from this point.
  final GeoPoint? near;
  @override
  State<AdvocateProfileScreen> createState() => _AdvocateProfileScreenState();
}

class _AdvocateProfileScreenState extends State<AdvocateProfileScreen> {
  AdvocatePublic? a;
  Object? error;

  /// 0 about, 1 posts (Network only).
  int tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkService.instance.sync();
  }

  /// Follow, connect and posts: for other advocates while the Network is on.
  bool get network => !mine && !client && NetworkAccess.instance.on;

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await NearbyService.instance.advocate(widget.advocateId, lat: widget.near?.lat, lng: widget.near?.lng);
      if (mounted) setState(() => a = r);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        showToast(context, 'This profile is not available.', icon: LucideIcons.circleAlert);
        Navigator.of(context).maybePop();
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  bool get mine => Session.instance.user?.id == widget.advocateId;

  bool get client => Session.instance.role == Role.client;

  /// Two advocates can always chat. A client's chat comes from an accepted
  /// consultation: without one the API answers 404.
  Future<void> _chat() async {
    try {
      final t = await ChatService.instance.openWith(widget.advocateId);
      if (mounted) push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (client && e.status == 404) {
        showToast(context, 'Chat opens once they accept your consultation request.', icon: LucideIcons.messageCircle);
      } else {
        showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _resume() async {
    try {
      final url = await JobService.instance.advocateResumeUrl(widget.advocateId);
      if (mounted) await openExternal(context, url);
    } on ApiException catch (e) {
      if (!mounted) return;
      e.status == 404 ? showToast(context, 'This résumé isn\'t shared any more.', icon: LucideIcons.info) : showApiError(context, e);
    }
  }

  Future<void> _block() async {
    final name = a?.name ?? widget.initial?.name ?? 'this user';
    final ok = await confirm(
      context,
      title: 'Block $name?',
      message: 'You won\'t see each other in Nearby, search, profiles or SOS. You can unblock from Settings → Blocked users.',
      action: 'Block',
    );
    if (!ok || !mounted) return;
    try {
      await NearbyService.instance.block(widget.advocateId);
      if (!mounted) return;
      showToast(context, '$name is blocked.');
      Navigator.of(context).maybePop();
    } on ApiException catch (e) {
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
                leading: const Icon(LucideIcons.ban, size: 20, color: AppColors.oxblood),
                title: 'Block',
                chevron: false,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _block();
                },
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([NetworkAccess.instance, NetworkService.instance]), builder: (context, _) => _build(context));

  /// The photo, name, numbers and (in the Network) follow and connect.
  List<Widget> _head(AdvocateCard c) => [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(c.name, size: 76, verified: c.verified, photoUrl: c.photoUrl),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 4),
              Text(c.name, style: AppText.h2),
              const SizedBox(height: 4),
              if (c.practiceAreas.isNotEmpty) Text(c.practiceAreas.map(practiceLabel).join(', '), style: AppText.bodySm),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (c.verified) const Pill('Bar Council verified', tone: Tone.brass, icon: LucideIcons.badgeCheck),
                if (c.available) const Pill('Available', tone: Tone.green, dot: true),
                // Sent to verified advocates only.
                if (a?.openToWork == true) const Pill('Open to work', tone: Tone.navy),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: Space.lg),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(children: [
            _Stat(c.yearsAtBar == null ? '–' : '${c.yearsAtBar}', 'Years at Bar'),
            Container(width: 1, height: 30, color: AppColors.line),
            _Stat(a == null ? '–' : '${a!.sosResponded}', 'SOS responded'),
            Container(width: 1, height: 30, color: AppColors.line),
            _Stat(c.distanceKm == null ? '–' : kmLabel(c.distanceKm!), 'From you'),
          ]),
        ),
        if (network) ...[
          const SizedBox(height: Space.sm),
          ..._connect(NetPerson(id: widget.advocateId, name: c.name, photoUrl: c.photoUrl, verified: c.verified, primaryCourt: c.primaryCourt == null ? null : CourtRef(id: c.primaryCourt!.id, name: c.primaryCourt!.name))),
          const SizedBox(height: Space.md),
          Segmented(items: const ['About', 'Posts'], index: tab, onChanged: (i) => setState(() => tab = i)),
        ],
      ];

  List<Widget> _connect(NetPerson p) {
    final asked = NetworkService.instance.connectionWith(p.id);
    final waiting = asked != null && asked.incoming && !asked.connected;
    final first = p.name.replaceFirst('Adv. ', '').split(' ').first;
    return [
      if (waiting) ...[
        NoteBox('$first asked to connect with you.', icon: LucideIcons.userPlus),
        const SizedBox(height: Space.sm),
        AnswerButtons(connection: asked),
        const SizedBox(height: Space.sm),
      ],
      Row(children: [
        if (!waiting) ...[Expanded(child: ConnectButton(person: p)), const SizedBox(width: Space.sm)],
        Expanded(child: FollowButton(userId: p.id)),
      ]),
      const SizedBox(height: Space.sm),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextLink('Followers', onTap: () => push(context, PeopleScreen.followers(userId: p.id, name: first))),
        const SizedBox(width: Space.lg),
        TextLink('Following', onTap: () => push(context, PeopleScreen.following(userId: p.id, name: first))),
      ]),
    ];
  }

  Widget _build(BuildContext context) {
    final AdvocateCard? c = a ?? widget.initial;
    return Scaffold(
      appBar: TopBar(actions: [
        // No Block on your own profile (CANNOT_BLOCK_SELF).
        if (!mine) CircleIconButton(LucideIcons.ellipsis, onTap: _more),
      ]),
      body: c == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : network && tab == 1
              ? PostList(
                  fetch: (x) => FeedService.instance.byUser(widget.advocateId, cursor: x),
                  header: [Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.md), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _head(c)))],
                  empty: 'No posts yet',
                )
              : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xxl),
                children: [
                  ..._head(c),
                  if (a?.hasResume == true) ...[
                    const SizedBox(height: Space.sm),
                    AppCard(
                      onTap: _resume,
                      child: Row(children: [
                        const IconTile(LucideIcons.fileUser, bg: AppColors.navySoft, fg: AppColors.navy),
                        const SizedBox(width: 12),
                        Expanded(child: Text('View résumé', style: AppText.titleSm)),
                        const Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink4),
                      ]),
                    ),
                  ],
                  if (a?.bio != null && a!.bio!.isNotEmpty) ...[
                    const SectionHeader('About', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                    Text(a!.bio!, style: AppText.body.copyWith(color: AppColors.ink)),
                  ],
                  const SectionHeader('Details', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                    child: Column(children: [
                      if (c.primaryCourt != null) KeyValue('Practises at', c.primaryCourt!.name),
                      if (c.area != null) KeyValue('Area', c.area!),
                      if (a?.barAssociation != null) KeyValue('Bar Association', a!.barAssociation!),
                      if (a != null && a!.languages.isNotEmpty) KeyValue('Languages', a!.languages.join(', ')),
                    ]),
                  ),
                  const SizedBox(height: Space.md),
                  const NoteBox('Fees and engagement terms are agreed directly with the advocate.', icon: LucideIcons.info),
                ],
              ),
            ),
      bottomNavigationBar: c == null || mine
          ? null
          : BottomActionBar(
              child: Row(children: [
                if (client) ...[CircleIconButton(LucideIcons.messageCircle, size: 54, onTap: _chat), const SizedBox(width: Space.sm)],
                Expanded(
                  child: client
                      ? AppButton('Request consultation', onTap: () => requestConsultation(context, advocateId: widget.advocateId, name: c.name, near: widget.near))
                      : AppButton('Message', icon: LucideIcons.send, onTap: _chat),
                ),
              ]),
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.v, this.l);
  final String v;
  final String l;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(v, style: AppText.numeral(22)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ]),
      );
}
