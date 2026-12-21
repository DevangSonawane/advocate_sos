import 'dart:async';

import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/diary_service.dart';
import '../../data/api/me_service.dart';
import '../../data/api/open_request_service.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../cases/cases_screen.dart';
import '../cases/client_requests_screen.dart';
import '../cases/cnr_lookup_screen.dart';
import '../cases/credits_screen.dart' show creditText;
import '../diary/diary_widgets.dart';
import '../diary/display_board_screen.dart';
import '../consultations/consultations_screen.dart';
import '../diary/leads_screen.dart' show LeadsScreen, matterLabel;
import '../diary/updates_screen.dart';
import '../nearby/nearby_screen.dart';
import '../network/careers_screen.dart';
import '../notifications/notifications_screen.dart';
import '../premium/broadcast_screen.dart';
import '../profile/account_widgets.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// `GET /v1/diary/today`.
  late Future<DiaryToday> today = DiaryService.instance.today();
  int _seen = -1;

  /// Bumped by pull to refresh, so the sections below load again.
  int _loads = 0;

  int get _version => DiaryService.instance.version;

  Future<void> _reload() async {
    setState(() {
      _loads++;
      today = DiaryService.instance.today();
    });
    await Future.wait<Object?>([today, MeService.instance.refreshQuietly()]).catchError((_) => const <Object?>[]);
  }

  Future<void> _go(Future<void> f) async {
    await f;
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    // Something changed elsewhere (an entry): refresh on rebuild.
    if (_seen != -1 && _seen != _version) {
      today = DiaryService.instance.today();
    }
    _seen = _version;
    final now = DateTime.now();
    final greeting = now.hour < 12 ? 'Good morning' : (now.hour < 17 ? 'Good afternoon' : 'Good evening');
    final onNavigate = widget.onNavigate;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: Space.dock),
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
              child: Row(children: [
                Pressable(onTap: () => push(context, const ProfileScreen()), child: const MyAvatar(size: 44, fallbackName: 'Meera Kulkarni', hue: 1)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(greeting, style: AppText.caption),
                    const SizedBox(height: 1),
                    ListenableBuilder(
                      listenable: Session.instance,
                      builder: (_, _) => Text(Session.instance.user?.fullName ?? 'Meera Kulkarni', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.title),
                    ),
                  ]),
                ),
                // Chats badge: unread messages (hidden at 0).
                ListenableBuilder(
                  listenable: Session.instance,
                  builder: (_, _) => CircleIconButton(LucideIcons.messageCircle, size: 42, badge: Session.instance.counts.unreadChat > 0, onTap: () => onNavigate(3)),
                ),
                const SizedBox(width: 8),
                // Bell badge: unread count (hidden at 0); the demo keeps its dot.
                ListenableBuilder(
                  listenable: Session.instance,
                  builder: (_, _) => CircleIconButton(
                    LucideIcons.bell,
                    size: 42,
                    badge: Session.instance.user == null || Session.instance.counts.notifications > 0,
                    onTap: () => push(context, const NotificationsScreen()),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: Space.lg),

            // Search
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(
                  child: Pressable(
                    onTap: () => push(context, const CasesScreen()),
                    scale: 0.99,
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.line)),
                      child: Row(children: [
                        const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Search cases or CNR', style: AppText.bodySm.copyWith(color: AppColors.ink3, fontSize: 14))),
                        GestureDetector(
                          onTap: () => push(context, const CnrLookupScreen()),
                          child: const Icon(LucideIcons.scanLine, size: 18, color: AppColors.ink2),
                        ),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: Space.sm),

            // Quick actions (Bare Acts removed; Proxy moved to Digital Diary; Board -> Roaster)
            const SectionHeader('Quick actions'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
                child: ToolGrid(
                  tools: [
                    QuickTool(Glyph.consult, 'Consults', () => push(context, const ConsultationsScreen())),
                    QuickTool(Glyph.leads, 'Leads', () => push(context, const LeadsScreen()), badge: Session.instance.counts.newLeads),
                    QuickTool(Glyph.cnr, 'CNR', () => push(context, const CnrLookupScreen())),
                    QuickTool(Glyph.board, 'Roaster', () => push(context, const DisplayBoardScreen())),
                    QuickTool(Glyph.nearby, 'Nearby', () => push(context, const NearbyScreen())),
                    QuickTool(Glyph.updates, 'Updates', () => push(context, const UpdatesScreen())),
                    QuickTool(Glyph.broadcast, 'Broadcast', () => push(context, const BroadcastScreen())),
                    QuickTool(Glyph.careers, 'Careers', () => push(context, const CareersScreen())),
                  ],
                ),
              ),
            ),

            // Client requests auto-swiping horizontal carousel
            SectionHeader('Client requests', action: 'See all', onAction: () => push(context, const ClientRequestsScreen())),
            _ClientRequestsCarousel(key: ValueKey('requests$_loads')),

            // Today
            SectionHeader('Today', action: 'See all', onAction: () => onNavigate(1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: FutureBuilder<DiaryToday>(
                future: today,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) return const LoadingBlock();
                  if (snap.hasError) return ErrorBlock(error: snap.error!, onRetry: _reload);
                  final t = snap.data!;
                  if (t.free) {
                    return AppCard(
                      padding: const EdgeInsets.symmetric(vertical: Space.xl),
                      child: Center(
                        child: Column(children: [
                          const Icon(LucideIcons.coffee, size: 22, color: AppColors.ink4),
                          const SizedBox(height: 8),
                          Text('A free day. Nothing in your diary today.', style: AppText.bodySm),
                        ]),
                      ),
                    );
                  }
                  final all = t.all;
                  return AppCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < all.length; i++) ...[
                        if (i > 0) const Hairline(indent: 84),
                        DiaryItemRow(item: all[i], onTap: () => _go(openDiaryItem(context, all[i]))),
                      ],
                    ]),
                  );
                },
              ),
            ),

            LegalUpdatesSection(key: ValueKey('updates$_loads')),
          ],
        ),
      ),
    );
  }
}

class _ClientRequestsCarousel extends StatefulWidget {
  const _ClientRequestsCarousel({super.key});
  @override
  State<_ClientRequestsCarousel> createState() => _ClientRequestsCarouselState();
}

/// `GET /v1/open-requests/home`: the newest few near my chamber.
class _ClientRequestsCarouselState extends State<_ClientRequestsCarousel> with LiveRefresh {
  final PageController _controller = PageController(viewportFraction: 0.9);
  Timer? _timer;
  int _page = 0;
  bool _userDragging = false;
  OpenRequestHome? home;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'connect', 'open_request:updated'}, (_) => _load());
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _userDragging || !_controller.hasClients) return;
      final n = home?.items.length ?? 0;
      if (n <= 1) return;
      _controller.animateToPage((_page + 1) % n, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final h = await OpenRequestService.instance.home();
      if (mounted) {
        setState(() {
          home = h;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = home == null);
    }
  }

  Future<void> _open(OpenRequest r) async {
    await push(context, OpenRequestScreen(requestId: r.id, initial: r));
    if (mounted) _load();
  }

  Widget _note(IconData icon, String title, String sub, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          onTap: onTap,
          child: Row(children: [
            IconTile(icon, bg: AppColors.navySoft, fg: AppColors.navy),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: AppText.titleSm), Text(sub, style: AppText.caption)])),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final h = home;
    void all() => push(context, const ClientRequestsScreen()).then((_) {
          if (mounted) _load();
        });
    if (h == null) return failed ? _note(LucideIcons.inbox, 'Client requests', 'Available once your enrolment is verified', all) : const LoadingBlock();
    if (h.locationNeeded) {
      return _note(LucideIcons.mapPin, 'Set your chamber location', 'To see requests from clients nearby', () async {
        await askChamberLocation(context);
        if (mounted) _load();
      });
    }
    final items = h.items;
    if (items.isEmpty) return _note(LucideIcons.inbox, 'No requests near you', 'See accepted and hidden requests', all);

    final safePage = _page < items.length ? _page : 0;
    return Column(children: [
      SizedBox(
        // Room for larger system text.
        height: 158 + (MediaQuery.textScalerOf(context).scale(100) - 100).clamp(0, 200) * 1.2,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) _userDragging = true;
            if (n is ScrollEndNotification) _userDragging = false;
            return false;
          },
          child: PageView.builder(
            controller: _controller,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) {
              final r = items[i];
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: AppCard(
                  onTap: () => _open(r),
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const IconTile(LucideIcons.fileText, size: 36, bg: AppColors.navySoft, fg: AppColors.navy),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${matterLabel(r.matterType)} matter', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                          Text([r.areaText, if (r.distanceKm != null) r.distanceKm == 0 ? 'under 1 km' : '${r.distanceKm} km away'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                        ]),
                      ),
                      if (r.myState == 'new') const Pill('New', tone: Tone.red),
                    ]),
                    const SizedBox(height: 10),
                    Text(r.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: AppColors.ink)),
                    const Spacer(),
                    Row(children: [
                      Pill(creditText(r.costCredits), tone: Tone.brass, icon: LucideIcons.coins),
                      const Spacer(),
                      Text('Review', style: AppText.label.copyWith(color: AppColors.navy)),
                      const SizedBox(width: 4),
                      const Icon(LucideIcons.arrowRight, size: 14, color: AppColors.navy),
                    ]),
                  ]),
                ),
              );
            },
          ),
        ),
      ),
      if (items.length > 1) ...[
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < items.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: safePage == i ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: safePage == i ? AppColors.navy : AppColors.line, borderRadius: BorderRadius.circular(999)),
            ),
        ]),
      ],
    ]);
  }
}

class QuickTool {
  const QuickTool(this.icon, this.label, this.onTap, {this.badge, this.bg, this.fg});
  final Glyph icon;
  /// Small count shown on the icon (e.g. new leads).
  final int? badge;
  final String label;
  final VoidCallback onTap;
  final Color? bg;
  final Color? fg;
}

class ToolGrid extends StatelessWidget {
  const ToolGrid({super.key, required this.tools, this.columns = 4});
  final List<QuickTool> tools;
  final int columns;
  @override
  Widget build(BuildContext context) {
    final factor = 1 / columns;
    return Wrap(
      runSpacing: 18,
      children: [
        for (final t in tools)
          FractionallySizedBox(
            widthFactor: factor,
            child: Pressable(
              onTap: t.onTap,
              child: Column(children: [
                _ToolIconTile(
                  icon: t.icon,
                  badge: t.badge,
                  size: 50,
                  radius: 16,
                  iconSize: 24,
                  bg: AppColors.surface,
                  fg: AppColors.navy,
                  border: Border.all(color: AppColors.line),
                ),
                const SizedBox(height: 7),
                Text(t.label, textAlign: TextAlign.center, style: AppText.caption.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w500)),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Two-column grid of horizontal quick-action bars (tinted icon tile, label, chevron).
class ToolBarGrid extends StatelessWidget {
  const ToolBarGrid({super.key, required this.tools, this.gap = 10});
  final List<QuickTool> tools;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < tools.length; i += 2) ...[
          if (i > 0) SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _ToolBar(tool: tools[i])),
                SizedBox(width: gap),
                Expanded(child: i + 1 < tools.length ? _ToolBar(tool: tools[i + 1]) : const SizedBox.shrink()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ToolBar extends StatelessWidget {
  const _ToolBar({required this.tool});
  final QuickTool tool;

  @override
  Widget build(BuildContext context) {
    final t = tool;
    return AppCard(
      onTap: t.onTap,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(10, 10, 11, 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 38),
        child: Row(
          children: [
            _ToolIconTile(
              icon: t.icon,
              badge: t.badge,
              size: 38,
              radius: 11,
              iconSize: 20,
              bg: t.bg ?? AppColors.navySoft,
              fg: t.fg ?? AppColors.navy,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(color: AppColors.ink, fontSize: 13, height: 1.2),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronRight, size: 15, color: AppColors.ink3),
          ],
        ),
      ),
    );
  }
}

class _ToolIconTile extends StatelessWidget {
  const _ToolIconTile({
    required this.icon,
    required this.size,
    required this.radius,
    required this.iconSize,
    required this.bg,
    required this.fg,
    this.badge,
    this.border,
  });

  final Glyph icon;
  final int? badge;
  final double size;
  final double radius;
  final double iconSize;
  final Color bg;
  final Color fg;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius), border: border),
            child: GlyphIcon(icon, size: iconSize, color: fg),
          ),
          if (badge != null && badge! > 0)
            Positioned(
              right: -4,
              top: -3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.oxblood,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  '$badge',
                  style: AppText.caption.copyWith(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, height: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Row in an agenda: time column, colour rule, title and place.
class AgendaRow extends StatelessWidget {
  const AgendaRow({super.key, required this.e, this.onTap});
  final DiaryEvent e;
  final VoidCallback? onTap;

  static Color colorFor(EventKind k) => switch (k) {
        EventKind.hearing => AppColors.navy,
        EventKind.appointment => AppColors.brass,
        EventKind.reminder => AppColors.ink3,
        EventKind.holiday => AppColors.green,
      };

  static String labelFor(EventKind k) => switch (k) {
        EventKind.hearing => 'Hearing',
        EventKind.appointment => 'Appointment',
        EventKind.reminder => 'Reminder',
        EventKind.holiday => 'Holiday',
      };

  @override
  Widget build(BuildContext context) {
    final allDay = e.kind == EventKind.holiday;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(allDay ? 'All day' : DateFormat('h:mm').format(e.start), style: AppText.label.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              if (!allDay) Text(DateFormat('a').format(e.start), style: AppText.caption),
            ]),
          ),
          Container(width: 2.5, height: 38, margin: const EdgeInsets.only(right: 12), decoration: BoxDecoration(color: colorFor(e.kind), borderRadius: BorderRadius.circular(2))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, style: AppText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(e.place ?? labelFor(e.kind), style: AppText.caption),
            ]),
          ),
        ],
      ),
    );
    return onTap == null ? row : Pressable(onTap: onTap, scale: 0.99, child: row);
  }
}
