import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../cases/case_detail_screen.dart';
import '../cases/cases_screen.dart' show relativeDay;
import '../cases/client_requests_screen.dart';
import '../cases/cnr_lookup_screen.dart';
import '../diary/display_board_screen.dart';
import '../diary/library_screen.dart';
import '../diary/updates_screen.dart';
import '../network/careers_screen.dart';
import '../network/proxy_screen.dart';
import '../premium/broadcast_screen.dart';
import '../profile/nearby_screen.dart';
import '../profile/notifications_screen.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final greeting = now.hour < 12 ? 'Good morning' : (now.hour < 17 ? 'Good afternoon' : 'Good evening');
    final next = Mock.cases.first;
    final today = Mock.eventsOn(Mock.today);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            child: Row(children: [
              Pressable(onTap: () => push(context, const ProfileScreen()), child: const Avatar('Meera Kulkarni', size: 44, verified: true, hue: 1)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(greeting, style: AppText.caption),
                  const SizedBox(height: 1),
                  Text('Meera Kulkarni', style: AppText.title),
                ]),
              ),
              CircleIconButton(LucideIcons.bell, size: 42, badge: true, onTap: () => push(context, const NotificationsScreen())),
            ]),
          ),
          const SizedBox(height: Space.lg),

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
              child: _NextHearingCard(c: next),
            ),
          ),

          // Quick actions
          const SectionHeader('Quick actions'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
              child: ToolGrid(tools: [
                QuickTool(LucideIcons.fileSearch, 'CNR', () => push(context, const CnrLookupScreen())),
                QuickTool(LucideIcons.monitor, 'Board', () => push(context, const DisplayBoardScreen())),
                QuickTool(LucideIcons.bookOpen, 'Bare Acts', () => push(context, const LibraryScreen())),
                QuickTool(LucideIcons.handshake, 'Proxy', () => push(context, const ProxyScreen())),
                QuickTool(LucideIcons.mapPin, 'Nearby', () => push(context, const NearbyScreen())),
                QuickTool(LucideIcons.newspaper, 'Updates', () => push(context, const UpdatesScreen())),
                QuickTool(LucideIcons.megaphone, 'Broadcast', () => push(context, const BroadcastScreen())),
                QuickTool(LucideIcons.briefcaseBusiness, 'Careers', () => push(context, const CareersScreen())),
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
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (var i = 0; i < today.length; i++) ...[
                  if (i > 0) const Hairline(indent: 84),
                  AgendaRow(e: today[i], onTap: today[i].caseId == null ? null : () => push(context, CaseDetailScreen(c: Mock.caseById(today[i].caseId!)))),
                ],
              ]),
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
  const _NextHearingCard({required this.c});
  final CaseRecord c;

  @override
  Widget build(BuildContext context) {
    final h = c.nextHearing!;
    final diff = h.difference(DateTime.now());
    final when = diff.isNegative
        ? 'In session'
        : diff.inHours >= 12
            ? relativeDay(h)
            : (diff.inHours > 0 ? 'In ${diff.inHours}h ${diff.inMinutes % 60}m' : 'In ${diff.inMinutes} min');
    return Pressable(
      onTap: () => push(context, CaseDetailScreen(c: c)),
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
                    Text(DateFormat('MMM').format(h).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 10)),
                    const SizedBox(height: 2),
                    Text(DateFormat('d').format(h), style: AppText.h2.copyWith(fontSize: 22, height: 1, color: AppColors.navyDeep)),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Next hearing · $when', style: AppText.caption.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h3.copyWith(color: Colors.white, fontSize: 17)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: Text(
                    '${DateFormat('h:mm a').format(h)}  ·  ${c.courtroom.replaceFirst('Court ', '')}  ·  Item 18',
                    style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text('Open', style: AppText.label.copyWith(color: AppColors.navyDeep)),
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
  final IconData icon;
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
                  width: 46,
                  height: 46,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.line), boxShadow: Shadows.soft),
                      child: Icon(t.icon, size: 19, color: AppColors.ink),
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
