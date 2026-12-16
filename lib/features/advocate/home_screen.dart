import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../data/api/case_service.dart';
import '../../data/api/diary_service.dart';
import '../cases/case_detail_screen.dart';
import '../diary/diary_widgets.dart';
import '../cases/client_requests_screen.dart';
import '../cases/cnr_lookup_screen.dart';
import '../diary/display_board_screen.dart';
import '../diary/library_screen.dart';
import '../diary/updates_screen.dart';
import '../network/careers_screen.dart';
import '../network/proxy_screen.dart';
import '../premium/broadcast_screen.dart';
import '../profile/nearby_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../profile/account_widgets.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// `GET /v1/diary/today`.
  late Future<DiaryToday> today = DiaryService.instance.today();

  /// The soonest hearing: `GET /v1/cases?sort=nextHearing`. Overdue cases
  /// sort first; the card prefers today/upcoming and otherwise asks for the
  /// outcome. The status comes from the server.
  late Future<CaseInfo?> next = _next();
  int _seen = -1;

  static Future<CaseInfo?> _next() async {
    final p = await CaseService.instance.list(sort: 'nextHearing', limit: 10);
    final withDate = p.items.where((c) => c.hearingStatus != 'none').toList();
    return withDate.where((c) => c.hearingStatus != 'overdue').firstOrNull ?? withDate.firstOrNull;
  }

  int get _version => CaseService.instance.version + DiaryService.instance.version;

  Future<void> _reload() async {
    setState(() {
      today = DiaryService.instance.today();
      next = _next();
    });
    await Future.wait<Object?>([today, next, MeService.instance.refreshQuietly()]).catchError((_) => const <Object?>[]);
  }

  Future<void> _go(Future<void> f) async {
    await f;
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    // Something changed elsewhere (a hearing, an entry): refresh on rebuild.
    if (_seen != -1 && _seen != _version) {
      today = DiaryService.instance.today();
      next = _next();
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
          const EnrolmentBanner(),

          // Search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Pressable(
              onTap: () => push(context, const LibraryScreen()),
              scale: 0.99,
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.line)),
                child: Row(children: [
                  const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Search cases, CNR or Bare Acts', style: AppText.bodySm.copyWith(color: AppColors.ink3, fontSize: 14))),
                  const Icon(LucideIcons.scanLine, size: 18, color: AppColors.ink2),
                ]),
              ),
            ),
          ),
          const SizedBox(height: Space.lg),

          Reveal(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: FutureBuilder<CaseInfo?>(
                future: next,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) return const SizedBox(height: 150, child: LoadingBlock());
                  if (snap.hasError) return ErrorBlock(error: snap.error!, onRetry: _reload);
                  final c = snap.data;
                  if (c == null) {
                    return AppCard(
                      child: Row(children: [
                        const Icon(LucideIcons.calendarCheck, color: AppColors.ink3),
                        const SizedBox(width: 12),
                        Expanded(child: Text('No hearings coming up. Add a case or a hearing date to see it here.', style: AppText.bodySm)),
                      ]),
                    );
                  }
                  return _NextHearingCard(c: c, onOpen: () => _go(push(context, CaseDetailScreen(caseId: c.id, initial: c))));
                },
              ),
            ),
          ),

          // Quick actions
          const SectionHeader('Quick actions'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
              child: ToolGrid(tools: [
                QuickTool(Glyph.cnr, 'CNR', () => push(context, const CnrLookupScreen())),
                QuickTool(Glyph.board, 'Board', () => push(context, const DisplayBoardScreen())),
                QuickTool(Glyph.acts, 'Bare Acts', () => push(context, const LibraryScreen())),
                QuickTool(Glyph.proxy, 'Proxy', () => push(context, const ProxyScreen())),
                QuickTool(Glyph.nearby, 'Nearby', () => push(context, const NearbyScreen())),
                QuickTool(Glyph.updates, 'Updates', () => push(context, const UpdatesScreen())),
                QuickTool(Glyph.broadcast, 'Broadcast', () => push(context, const BroadcastScreen())),
                QuickTool(Glyph.careers, 'Careers', () => push(context, const CareersScreen())),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),

          // Client requests
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: () => push(context, const ClientRequestsScreen()),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(children: [
                const SizedBox(
                  width: 68,
                  height: 36,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Avatar('Rahul Gaikwad', size: 36, hue: 3),
                    Positioned(
                      left: 28,
                      top: -2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2))),
                        child: Avatar('Pooja Deshmukh', size: 36, hue: 4),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('2 client requests', style: AppText.titleSm),
                    Text('Property · Cheque bounce', style: AppText.caption),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(999)),
                  child: Text('Review', style: AppText.label.copyWith(color: Colors.white)),
                ),
              ]),
            ),
          ),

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

          // Appearances
          SectionHeader('Appearances nearby', action: 'See all', onAction: () => push(context, const ProxyScreen())),
          SizedBox(
            height: 176,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, 14),
              clipBehavior: Clip.none,
              scrollDirection: Axis.horizontal,
              itemCount: Mock.proxyRequests.length.clamp(0, 3),
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _AppearanceCard(r: Mock.proxyRequests[i]),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard({required this.r});
  final ProxyRequest r;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 236,
        child: AppCard(
          onTap: () => push(context, const ProxyScreen()),
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar(r.by.replaceFirst('Adv. ', ''), size: 34, verified: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.by, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label),
                  Text('${r.distanceKm} km away', style: AppText.caption),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Text(r.purpose, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)),
            const Spacer(),
            Row(children: [
              Pill(r.fee == null ? 'Mutual favour' : inr(r.fee!), tone: r.fee == null ? Tone.navy : Tone.brass),
              const Spacer(),
              Text(DateFormat('EEE, h:mm a').format(r.when), style: AppText.caption),
            ]),
          ]),
        ),
      );
}

class _NextHearingCard extends StatelessWidget {
  const _NextHearingCard({required this.c, required this.onOpen});
  final CaseInfo c;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final date = c.nextHearing?.date ?? c.nextHearingOn!;
    final d = Fmt.day(date);
    final overdue = c.hearingStatus == 'overdue';
    final when = switch (c.hearingStatus) { 'today' => 'Today', 'overdue' => 'Update outcome', _ => Fmt.relative(date) };
    return Pressable(
      onTap: onOpen,
      scale: 0.985,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.25), blurRadius: 26, offset: const Offset(0, 12))],
        ),
        child: Stack(children: [
          Positioned.fill(child: Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover)),
          Positioned(right: -18, top: -6, child: Opacity(opacity: 0.14, child: Monogram(width: 150))),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 54,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Column(children: [
                    Text(DateFormat('MMM').format(d).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 10)),
                    const SizedBox(height: 2),
                    Text(DateFormat('d').format(d), style: AppText.h2.copyWith(fontSize: 22, height: 1, color: AppColors.navyDeep)),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(overdue ? 'Last hearing · $when' : 'Next hearing · $when', style: AppText.caption.copyWith(color: overdue ? const Color(0xFFF2A99B) : const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h3.copyWith(color: Colors.white, fontSize: 17)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: Text(
                    [?c.court?.name, if (c.courtroom != null) 'Room ${c.courtroom}', ?c.nextHearing?.purpose].join('  ·  '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text(overdue ? 'Record outcome' : 'Open', style: AppText.label.copyWith(color: AppColors.navyDeep)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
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
  const ToolGrid({super.key, required this.tools});
  final List<QuickTool> tools;
  @override
  Widget build(BuildContext context) {
    return Wrap(
      runSpacing: 18,
      children: [
        for (final t in tools)
          FractionallySizedBox(
            widthFactor: 0.25,
            child: Pressable(
              onTap: t.onTap,
              child: Column(children: [
                SizedBox(
                  width: 50,
                  height: 50,
                  child: Stack(clipBehavior: Clip.none, children: [
                    // White tile with a crisp line icon, centred at its
                    // own size (unaligned, the icon stretched to the tile).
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
