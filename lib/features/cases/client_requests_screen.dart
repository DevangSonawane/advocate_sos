import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/consultation_service.dart' show preferredModeLabel;
import '../../data/api/open_request_service.dart';
import '../../data/api/pager.dart';
import '../../services/availability_tracker.dart';
import '../chat/chat_screen.dart';
import '../consultations/consultation_screen.dart';
import '../consultations/slot_form.dart' show askReport;
import '../diary/lead_detail_screen.dart';
import '../diary/leads_screen.dart' show matterLabel;
import '../nearby/chamber_location_field.dart';
import 'credits_screen.dart';

/// Requests clients nearby posted (modules 15d-2 / 15d-3). Verified
/// advocates only.
class ClientRequestsScreen extends StatelessWidget {
  const ClientRequestsScreen({super.key, this.initialTab = 0});

  /// 0 near me, 1 accepted, 2 hidden
  final int initialTab;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: const TopBar(actions: [CreditsChip()]), body: ClientRequestsView(initialTab: initialTab));
}

/// Asks for the chamber location when the feed can't be matched to a place.
Future<void> askChamberLocation(BuildContext context, {String? subtitle}) => showAppSheet(
      context,
      title: 'Set your chamber location',
      subtitle: subtitle ?? 'Client requests are matched to where you are. Clients never see your exact location.',
      child: const Padding(padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg), child: ChamberLocationField()),
    );

/// Accepts after showing the cost and balance; opens the chat. Returns the
/// fresh request, or null when nothing was accepted. [onStale]: it changed
/// meanwhile, so reload.
Future<OpenRequest?> acceptRequest(BuildContext context, OpenRequest r, {VoidCallback? onStale}) async {
  final credits = CreditService.instance;
  if (credits.balance == null) await credits.refreshQuietly();
  if (!context.mounted) return null;
  final b = credits.balance;
  if (b != null && b < r.costCredits) {
    await showAppSheet(
      context,
      title: 'Not enough credits',
      subtitle: 'This request uses ${creditText(r.costCredits)} and you have ${creditText(b)}.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: AppButton('See my credits', tone: ButtonTone.secondary, onTap: () {
            Navigator.of(ctx).pop();
            push(context, const CreditsScreen());
          }),
        ),
      ),
    );
    return null;
  }
  final ok = await confirm(
    context,
    title: 'Accept for ${creditText(r.costCredits)}?',
    message: '${b == null ? '' : 'You have ${creditText(b)}. '}You see the client\'s name and a chat opens. Credits come back if they don\'t write within 72 hours.',
    action: 'Accept',
    destructive: false,
  );
  if (!ok || !context.mounted) return null;
  try {
    final x = await OpenRequestService.instance.accept(r.id, r.costCredits);
    if (!context.mounted) return x;
    showToast(context, 'Accepted. Say hello to ${x.clientName ?? 'the client'}.');
    if (x.chatThreadId != null) push(context, ChatScreen(threadId: x.chatThreadId!, title: x.clientName));
    return x;
  } on ApiException catch (e) {
    if (!context.mounted) return null;
    showApiError(context, e);
    if (e.code == 'CREDITS_INSUFFICIENT') credits.refreshQuietly();
    if (e.status == 409 || e.status == 404) onStale?.call();
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
  return null;
}

/// The feed, what I accepted and what I hid. Also inside Leads.
class ClientRequestsView extends StatefulWidget {
  const ClientRequestsView({super.key, this.embedded = false, this.initialTab = 0});
  final bool embedded;
  final int initialTab;
  @override
  State<ClientRequestsView> createState() => _ClientRequestsViewState();
}

class _ClientRequestsViewState extends State<ClientRequestsView> with LiveRefresh {
  static const _tabs = ['Near me', 'Accepted', 'Hidden'];
  late int tab = widget.initialTab;
  RequestFilter filter = const RequestFilter();
  bool locationNeeded = false;
  late final pager = Pager<OpenRequest>(_fetch);

  Future<(List<OpenRequest>, String?)> _fetch(String? c) async {
    if (tab == 1) return OpenRequestService.instance.accepted(cursor: c);
    final f = filter;
    final r = await OpenRequestService.instance.feed(
      RequestFilter(matterTypes: f.matterTypes, radiusKm: f.radiusKm, urgency: f.urgency, postedWithin: f.postedWithin, sort: f.sort, hidden: tab == 2),
      cursor: c,
    );
    locationNeeded = r.locationNeeded;
    return (r.items, r.next);
  }

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    CreditService.instance.refreshQuietly();
    listenLive(nearbyRequestEvents, (_) => _again());
    pollLive(nearbyRequestsEvery, () => tab == 0 ? _again() : null);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _again() => pager.refresh((r) => r.id);

  void _drop(OpenRequest r) => pager.replaceWhere((x) => x.id == r.id, (_) => null);

  Future<void> _filters() async {
    final f = await showAppSheet<RequestFilter>(context, title: 'Filter requests', child: _FilterForm(initial: filter));
    if (f == null || !mounted) return;
    setState(() => filter = f);
    pager.load(reset: true);
  }

  Future<void> _hide(OpenRequest r) async {
    _drop(r);
    try {
      await OpenRequestService.instance.hide(r.id);
      if (!mounted) return;
      showUndoToast(context, 'Hidden. You can still accept it from Hidden.', onUndo: () async {
        try {
          await OpenRequestService.instance.unhide(r.id);
          pager.load(reset: true);
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      });
    } catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      pager.load(reset: true);
    }
  }

  Future<void> _unhide(OpenRequest r) async {
    try {
      await OpenRequestService.instance.unhide(r.id);
      if (mounted) _drop(r);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _open(OpenRequest r) async {
    await push(context, OpenRequestScreen(requestId: r.id, initial: r));
    if (mounted) pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: pager,
        builder: (context, _) {
          final ask = locationNeeded && tab == 0 && pager.loaded;
          return PagedList<OpenRequest>(
            pager: pager,
            empty: ask ? 'Where is your chamber?' : switch (tab) { 1 => 'Nothing accepted yet', 2 => 'Nothing hidden', _ => filter.active ? 'No requests match' : 'No requests near you' },
            emptyIcon: ask ? LucideIcons.mapPin : LucideIcons.inbox,
            emptyDetail: ask ? 'Set it to see requests from clients nearby.' : (tab == 0 ? 'New ones appear here by themselves. Clients you already chat with, and requests three advocates took, aren\'t listed.' : null),
            header: [
              if (!widget.embedded) ...[const PageHeading('Client requests'), const SizedBox(height: Space.md)],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Row(children: [
                  Expanded(
                    child: Segmented(
                      items: _tabs,
                      index: tab,
                      onChanged: (i) {
                        setState(() => tab = i);
                        pager.load(reset: true);
                      },
                    ),
                  ),
                  if (tab == 0) ...[const SizedBox(width: 8), CircleIconButton(LucideIcons.slidersHorizontal, badge: filter.active, onTap: _filters)],
                ]),
              ),
              if (tab == 0 && pager.loaded && !ask) _MatchedTo(km: filter.radiusKm ?? nearbyRequestsKm),
              const SizedBox(height: Space.md),
            ],
            footer: [
              if (tab == 0 && !ask && pager.loaded && pager.items.isEmpty && (filter.radiusKm ?? nearbyRequestsKm) < 25)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
                  child: AppButton('Look within 25 km', tone: ButtonTone.secondary, icon: LucideIcons.radar, onTap: () {
                    setState(() => filter = RequestFilter(matterTypes: filter.matterTypes, radiusKm: 25, urgency: filter.urgency, postedWithin: filter.postedWithin, sort: filter.sort));
                    pager.load(reset: true);
                  }),
                ),
              if (ask)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppButton('Set chamber location', icon: LucideIcons.mapPin, onTap: () async {
                    await askChamberLocation(context);
                    if (mounted) pager.load(reset: true);
                  }),
                ),
            ],
            builder: (context, r) => OpenRequestCard(
              r: r,
              onTap: () => _open(r),
              onAccept: () async {
                final x = await acceptRequest(context, r, onStale: () => pager.load(reset: true));
                if (x != null && mounted) _drop(r);
              },
              onHide: tab == 2 ? () => _unhide(r) : () => _hide(r),
            ),
          );
        },
      );
}

/// Where the list is looking: the live location when it is fresh, else the
/// chamber. Tapping sets the chamber.
class _MatchedTo extends StatelessWidget {
  const _MatchedTo({required this.km});
  final int km;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AvailabilityTracker.instance,
        builder: (context, _) {
          final live = AvailabilityTracker.instance.live;
          return Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            child: Row(children: [
              Icon(live ? LucideIcons.locateFixed : LucideIcons.mapPin, size: 14, color: AppColors.ink3),
              const SizedBox(width: 6),
              Expanded(child: Text('Within $km km of ${live ? 'your live location' : 'your chamber'}', style: AppText.caption)),
              if (!live) TextLink('Change', onTap: () => askChamberLocation(context)),
            ]),
          );
        },
      );
}

class _FilterForm extends StatefulWidget {
  const _FilterForm({required this.initial});
  final RequestFilter initial;
  @override
  State<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends State<_FilterForm> {
  late final matters = {...widget.initial.matterTypes};
  late int? radius = widget.initial.radiusKm;
  late String? urgency = widget.initial.urgency;
  late String? within = widget.initial.postedWithin;
  late String sort = widget.initial.sort;

  Widget _group(String label, List<Widget> chips) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: AppText.label), const SizedBox(height: Space.xs), Wrap(spacing: 8, runSpacing: 8, children: chips)]),
      );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _group('Matter', [for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: matters.contains(e.key), onTap: () => setState(() => matters.contains(e.key) ? matters.remove(e.key) : matters.add(e.key)))]),
          _group('Within', [for (final k in const [5, 10, 25]) ChoiceChipX('$k km', selected: (radius ?? 10) == k, onTap: () => setState(() => radius = k == 10 ? null : k))]),
          _group('Needed', [
            ChoiceChipX('Any time', selected: urgency == null, onTap: () => setState(() => urgency = null)),
            for (final e in requestUrgencies.entries) ChoiceChipX(e.value, selected: urgency == e.key, onTap: () => setState(() => urgency = e.key)),
          ]),
          _group('Posted', [for (final e in const <String?, String>{null: 'Any time', '24h': 'Last 24 hours', '3d': 'Last 3 days', '7d': 'Last 7 days'}.entries) ChoiceChipX(e.value, selected: within == e.key, onTap: () => setState(() => within = e.key))]),
          _group('Sort', [for (final e in const {'newest': 'Newest', 'distance': 'Nearest'}.entries) ChoiceChipX(e.value, selected: sort == e.key, onTap: () => setState(() => sort = e.key))]),
          Row(children: [
            Expanded(child: AppButton('Clear', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop(const RequestFilter()))),
            const SizedBox(width: Space.sm),
            Expanded(child: AppButton('Show requests', onTap: () => Navigator.of(context).pop(RequestFilter(matterTypes: matters, radiusKm: radius, urgency: urgency, postedWithin: within, sort: sort)))),
          ]),
        ]),
      );
}

/// Before accepting: matter, area and whole-km distance, never a name.
class OpenRequestCard extends StatelessWidget {
  const OpenRequestCard({super.key, required this.r, this.onTap, this.onAccept, this.onHide});
  final OpenRequest r;
  final VoidCallback? onTap;
  final VoidCallback? onAccept;
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (r.accepted) Avatar(r.clientName ?? 'Client', size: 42, photoUrl: r.clientPhotoUrl) else const IconTile(LucideIcons.fileText, size: 42, bg: AppColors.navySoft, fg: AppColors.navy),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.accepted ? (r.clientName ?? 'Client') : '${matterLabel(r.matterType)} matter', style: AppText.titleSm),
                Text([r.areaText, if (r.distanceKm != null) r.distanceKm == 0 ? 'under 1 km' : '${r.distanceKm} km away'].join(' · '), style: AppText.caption),
              ]),
            ),
            if (r.refundedAt != null) const Pill('Credits returned', tone: Tone.green) else if (r.myState == 'new') const Pill('New', tone: Tone.red),
          ]),
          const SizedBox(height: 10),
          Text(r.description, style: AppText.bodySm.copyWith(color: AppColors.ink), maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (r.accepted) Pill(matterLabel(r.matterType), tone: Tone.navy),
            Pill(preferredModeLabel(r.preferredMode)),
            Pill(requestUrgencies[r.urgency] ?? r.urgency, tone: r.urgency == 'today' ? Tone.red : Tone.amber),
            if (!r.accepted) Pill(r.spotsLeft == 1 ? '1 place left' : '${r.spotsLeft} places left'),
            if (!r.accepted) if (Fmt.left(r.expiresAt) case final String l) Pill(l, icon: LucideIcons.clock),
          ]),
          const SizedBox(height: Space.md),
          if (r.accepted)
            AppButton('Open chat', compact: true, icon: LucideIcons.messageCircle, onTap: r.chatThreadId == null ? null : () => push(context, ChatScreen(threadId: r.chatThreadId!, title: r.clientName)))
          else
            Row(children: [
              Expanded(child: AppButton(r.hidden ? 'Show again' : 'Hide', compact: true, tone: ButtonTone.secondary, onTap: onHide)),
              const SizedBox(width: Space.sm),
              Expanded(flex: 2, child: AppButton('Accept · ${creditText(r.costCredits)}', compact: true, onTap: onAccept)),
            ]),
        ]),
      );
}

/// One request (`GET /v1/open-requests/{id}`).
class OpenRequestScreen extends StatefulWidget {
  const OpenRequestScreen({super.key, required this.requestId, this.initial});
  final String requestId;
  final OpenRequest? initial;
  @override
  State<OpenRequestScreen> createState() => _OpenRequestScreenState();
}

class _OpenRequestScreenState extends State<OpenRequestScreen> {
  late OpenRequest? r = widget.initial;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await OpenRequestService.instance.get(widget.requestId);
      if (mounted) {
        setState(() {
          r = x;
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 404) {
        showToast(context, 'This request isn\'t available any more.', icon: LucideIcons.info);
        Navigator.of(context).pop();
      } else if (r == null) {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted && r == null) setState(() => error = e);
    }
  }

  Future<void> _more() async {
    final x = r!;
    final pick = await showAppSheet<String>(
      context,
      title: 'More',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label, show) in [
              ('hide', LucideIcons.eyeOff, 'Hide', !x.accepted && !x.hidden),
              ('unhide', LucideIcons.eye, 'Show again', x.hidden),
              ('dismiss', LucideIcons.x, 'Dismiss for good', !x.accepted),
              ('report', LucideIcons.flag, 'Report', true),
            ])
              if (show) ListRow(leading: Icon(icon, size: 20, color: AppColors.ink2), title: label, chevron: false, onTap: () => Navigator.of(ctx).pop(k)),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    final svc = OpenRequestService.instance;
    try {
      switch (pick) {
        case 'hide':
          await svc.hide(x.id);
          if (mounted) Navigator.of(context).pop();
        case 'unhide':
          await svc.unhide(x.id);
          await _load();
        case 'dismiss':
          if (!await confirm(context, title: 'Dismiss this request?', message: 'You won\'t see it again and can\'t accept it later.', action: 'Dismiss')) return;
          await svc.dismiss(x.id);
          if (mounted) Navigator.of(context).pop();
        case 'report':
          final p = await askReport(context, title: 'Report this request', reasons: requestReportReasons);
          if (p == null) return;
          await svc.report(x.id, p.$1, note: p.$2);
          if (mounted) showToast(context, 'Reported. Thank you.');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = r;
    return Scaffold(
      appBar: TopBar(actions: [if (x != null) CircleIconButton(LucideIcons.ellipsis, onTap: _more)]),
      body: x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, pageBottom(context)),
                children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [Pill(matterLabel(x.matterType), tone: Tone.navy), Pill(requestUrgencies[x.urgency] ?? x.urgency, tone: Tone.amber), if (x.status != 'open') Pill(requestStatusLabel(x.status))]),
                  const SizedBox(height: Space.md),
                  Text(x.accepted ? (x.clientName ?? 'Client') : '${matterLabel(x.matterType)} matter', style: AppText.h1),
                  const SizedBox(height: Space.md),
                  Text(x.description, style: AppText.body.copyWith(color: AppColors.ink)),
                  const SizedBox(height: Space.lg),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                    child: Column(children: [
                      KeyValue('Area', x.areaText),
                      if (x.distanceKm != null) KeyValue('Distance', x.distanceKm == 0 ? 'Under 1 km' : '${x.distanceKm} km'),
                      KeyValue('Preferred', preferredModeLabel(x.preferredMode)),
                      KeyValue('Posted', Fmt.ago(x.postedAt)),
                      if (!x.accepted && x.expiresAt != null) KeyValue('Open until', Fmt.when(x.expiresAt!)),
                      KeyValue('Advocates', '${x.acceptCount} of ${x.maxAccepts} accepted'),
                      if (x.acceptedAt != null) KeyValue('You accepted', Fmt.when(x.acceptedAt!)),
                      if (x.refundedAt != null) KeyValue('Credits returned', Fmt.when(x.refundedAt!)),
                    ]),
                  ),
                  const SizedBox(height: Space.md),
                  if (!x.accepted) const NoteBox('You see the client\'s name after you accept. Their phone and email are never shown; talk in chat.', icon: LucideIcons.lock),
                  if (x.accepted)
                    Row(children: [
                      if (x.consultationId != null) Expanded(child: AppButton('Consultation', tone: ButtonTone.secondary, onTap: () => push(context, ConsultationDetailScreen(id: x.consultationId!)))),
                      if (x.consultationId != null && x.leadId != null) const SizedBox(width: Space.sm),
                      if (x.leadId != null) Expanded(child: AppButton('Lead', tone: ButtonTone.secondary, onTap: () => push(context, LeadDetailScreen(leadId: x.leadId!)))),
                    ]),
                ],
              ),
            ),
      bottomNavigationBar: x == null
          ? null
          : x.accepted
              ? (x.chatThreadId == null ? null : BottomActionBar(child: AppButton('Open chat', icon: LucideIcons.messageCircle, onTap: () => push(context, ChatScreen(threadId: x.chatThreadId!, title: x.clientName)))))
              : x.status != 'open'
                  ? null
                  : BottomActionBar(
                      child: AppButton('Accept · ${creditText(x.costCredits)}', onTap: () async {
                        final n = await acceptRequest(context, x, onStale: _load);
                        if (n != null && mounted) setState(() => r = n);
                      }),
                    ),
    );
  }
}
