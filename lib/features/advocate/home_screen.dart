import 'dart:async';

import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/client_lead_service.dart';
import '../../data/api/diary_service.dart';
import '../../data/api/me_service.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../cases/cases_screen.dart';
import '../cases/client_requests_screen.dart';
import '../cases/cnr_lookup_screen.dart';
import '../diary/diary_widgets.dart';
import '../diary/display_board_screen.dart';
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

  int get _version => DiaryService.instance.version;

  Future<void> _reload() async {
    setState(() {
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
                  columns: 3,
                  tools: [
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
            const _ClientRequestsCarousel(),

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

            // Legal Updates (replaces Appearances nearby)
            SectionHeader('Legal updates', action: 'See all', onAction: () => push(context, const UpdatesScreen())),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (final (i, u) in Mock.updates.take(3).indexed) ...[
                    if (i > 0) const Hairline(indent: Space.md),
                    UpdateRow(u: u),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientRequestsCarousel extends StatefulWidget {
  const _ClientRequestsCarousel();
  @override
  State<_ClientRequestsCarousel> createState() => _ClientRequestsCarouselState();
}

class _ClientRequestsCarouselState extends State<_ClientRequestsCarousel> {
  final PageController _controller = PageController(viewportFraction: 0.9);
  Timer? _timer;
  int _page = 0;
  bool _userDragging = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _userDragging || !_controller.hasClients) return;
      final items = ClientLeadService.instance.open;
      if (items.length <= 1) return;
      final next = (_page + 1) % items.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ClientLeadService.instance,
      builder: (context, _) {
        final items = ClientLeadService.instance.open;
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: () => push(context, const ClientRequestsScreen()),
              child: Row(children: [
                const IconTile(LucideIcons.inbox, bg: AppColors.navySoft, fg: AppColors.navy),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('No open client requests', style: AppText.titleSm),
                    Text('Tap to check hidden or accepted requests', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
              ]),
            ),
          );
        }

        final safePage = _page < items.length ? _page : 0;
        return Column(children: [
          SizedBox(
            height: 158,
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
                      onTap: () => push(context, const ClientRequestsScreen()),
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Avatar(r.clientName, size: 36, hue: (i % 5) + 1),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(r.clientName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                              Text('${r.area} · ${r.distanceKm} km away', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                            ]),
                          ),
                          Pill(r.matterType, tone: Tone.navy),
                        ]),
                        const SizedBox(height: 10),
                        Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: AppColors.ink)),
                        const SizedBox(height: 2),
                        Text(r.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
                        const Spacer(),
                        Row(children: [
                          Pill('${r.creditCost} credits to unlock', tone: Tone.brass, icon: LucideIcons.coins),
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
                  decoration: BoxDecoration(
                    color: safePage == i ? AppColors.navy : AppColors.line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
            ]),
          ],
        ]);
      },
    );
  }
}

class QuickTool {
  const QuickTool(this.icon, this.label, this.onTap, {this.badge});
  final Glyph icon;
  /// Small count shown on the icon (e.g. new leads).
  final int? badge;
  final String label;
  final VoidCallback onTap;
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
                SizedBox(
                  width: 50,
                  height: 50,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: 50,
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line)),
                      child: GlyphIcon(t.icon, size: 24, color: AppColors.navy),
                    ),
                    if (t.badge != null && t.badge! > 0)
                      Positioned(
                        right: -4,
                        top: -3,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          height: 18,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.oxblood, borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white, width: 1.5)),
                          child: Text('${t.badge}', style: AppText.caption.copyWith(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, height: 1)),
                        ),
                      ),
                  ]),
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

class UpdateRow extends StatelessWidget {
  const UpdateRow({super.key, required this.u});
  final LegalUpdate u;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => push(context, ArticleScreen(u: u)),
        scale: 0.99,
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(u.category.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
              Text('  ·  ${u.date}', style: AppText.caption),
            ]),
            const SizedBox(height: 6),
            Text(u.title, style: AppText.h3.copyWith(fontSize: 18)),
            const SizedBox(height: 6),
            Text(u.excerpt, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}
