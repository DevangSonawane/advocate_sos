import 'dart:async';

import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/notification_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import 'deep_link.dart';
import 'notification_settings_screen.dart';

/// The bell list (guide M9 §3): newest first, cursor-paged, All / Unread.
/// Tapping a row opens its deep link and marks it read.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int tab = 0; // 0 all, 1 unread
  late final pager = Pager<AppNotification>((cursor) => NotificationService.instance.list(cursor: cursor, unreadOnly: tab == 1));
  StreamSubscription<void>? _sub;
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    NotificationService.instance.refreshCount();
    _sub = NotificationService.instance.incoming.listen((_) {
      if (mounted) pager.load(reset: true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    pager.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await Future.wait([pager.load(reset: true), NotificationService.instance.refreshCount()]);
  }

  void _open(AppNotification n) {
    if (n.unread) {
      pager.replaceWhere((x) => x.id == n.id, (x) => tab == 1 ? null : x.markedRead());
      NotificationService.instance.markReadQuietly(n.id);
    }
    openDeepLink(deepLinkForPush({'type': n.type, for (final e in n.data.entries) e.key: '${e.value}', 'deepLink': ?n.deepLink}), context: context);
  }

  Future<void> _markAll() async {
    setState(() => _markingAll = true);
    try {
      await NotificationService.instance.markAllRead();
      if (!mounted) return;
      if (tab == 1) {
        pager.load(reset: true);
      } else {
        pager.replaceWhere((x) => x.unread, (x) => x.markedRead());
      }
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        actions: [
          CircleIconButton(LucideIcons.settings2, onTap: () => push(context, const NotificationSettingsScreen())),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([pager, Session.instance]),
        builder: (context, _) {
          final unread = Session.instance.counts.notifications;
          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 400) pager.more();
              return false;
            },
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: pageBottom(context)),
                children: [
                  PageHeading('Notifications', trailing: unread > 0 && !_markingAll ? TextLink('Mark all as read', onTap: _markAll) : null),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Segmented(
                      items: ['All', unread > 0 ? 'Unread ($unread)' : 'Unread'],
                      index: tab,
                      onChanged: (v) {
                        if (v == tab) return;
                        setState(() => tab = v);
                        pager.load(reset: true);
                      },
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  for (final n in pager.items) ...[NotificationRow(n: n, onTap: () => _open(n)), const Hairline(indent: 72)],
                  if (pager.error != null)
                    ErrorBlock(
                      error: pager.error!,
                      onRetry: () => pager.load(reset: pager.items.isEmpty),
                    )
                  else if (pager.loading)
                    const LoadingBlock()
                  else if (pager.loaded && pager.items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.lg),
                      child: EmptyBlock(
                        tab == 1 ? 'You\'re all caught up' : 'No notifications yet',
                        icon: LucideIcons.bellOff,
                        detail: tab == 1 ? null : 'Hearing, diary and limitation reminders will show here.',
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Icon and colours for an event type; unknown types get a plain bell.
(IconData, Color, Color) notificationStyle(String type) {
  if (type.startsWith('sos.')) return (LucideIcons.siren, AppColors.oxblood, AppColors.oxbloodSoft);
  switch (type.split('.').first) {
    case 'consultation':
      return (LucideIcons.calendarCheck, AppColors.navy, AppColors.navySoft);
    case 'court':
      return (LucideIcons.landmark, AppColors.navy, AppColors.navySoft);
    case 'case':
      return (LucideIcons.briefcase, AppColors.navy, AppColors.navySoft);
    case 'chat':
      return (LucideIcons.messageCircle, AppColors.navy, AppColors.navySoft);
    case 'job':
      return (LucideIcons.briefcaseBusiness, AppColors.brass, AppColors.brassSoft);
    case 'credits':
      return (LucideIcons.coins, AppColors.brass, AppColors.brassSoft);
    case 'open_request':
      return (LucideIcons.inbox, AppColors.navy, AppColors.navySoft);
    case 'proxy':
      return (LucideIcons.gavel, AppColors.navy, AppColors.navySoft);
    case 'network':
      return switch (type) {
        'network.likes' => (LucideIcons.heart, AppColors.oxblood, AppColors.oxbloodSoft),
        'network.comments' => (LucideIcons.messageSquareText, AppColors.navy, AppColors.navySoft),
        'network.connection_accepted' => (LucideIcons.userCheck, AppColors.green, AppColors.greenSoft),
        _ => (LucideIcons.userPlus, AppColors.navy, AppColors.navySoft),
      };
    case 'post':
      return (LucideIcons.fileWarning, AppColors.amber, AppColors.amberSoft);
    case 'updates':
      return (LucideIcons.newspaper, AppColors.brass, AppColors.brassSoft);
  }
  return switch (type) {
    'hearing.reminder' => (LucideIcons.gavel, AppColors.navy, AppColors.navySoft),
    'diary.reminder' => (LucideIcons.calendarClock, AppColors.navy, AppColors.navySoft),
    'limitation.reminder' => (LucideIcons.calculator, AppColors.amber, AppColors.amberSoft),
    'verification.approved' || 'advocate.reinstated' || 'account.restored' => (LucideIcons.badgeCheck, AppColors.green, AppColors.greenSoft),
    'verification.rejected' => (LucideIcons.fileWarning, AppColors.amber, AppColors.amberSoft),
    'verification.in_review' => (LucideIcons.hourglass, AppColors.brass, AppColors.brassSoft),
    'advocate.suspended' => (LucideIcons.ban, AppColors.oxblood, AppColors.oxbloodSoft),
    _ => (LucideIcons.bell, AppColors.ink2, AppColors.surfaceSunk),
  };
}

String _when(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return DateFormat('EEE').format(Fmt.toIst(t));
  return DateFormat('d MMM').format(Fmt.toIst(t));
}

class NotificationRow extends StatelessWidget {
  const NotificationRow({super.key, required this.n, this.onTap});
  final AppNotification n;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, fg, bg) = notificationStyle(n.type);
    final urgent = n.priority == 'critical';
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        color: urgent && n.unread ? AppColors.oxbloodSoft.withValues(alpha: 0.5) : null,
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(icon, bg: bg, fg: fg, size: 40, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.title, style: AppText.titleSm.copyWith(fontWeight: n.unread ? FontWeight.w700 : FontWeight.w500)),
                  if (n.body != null && n.body!.isNotEmpty) ...[const SizedBox(height: 2), Text(n.body!, style: AppText.bodySm)],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_when(n.createdAt), style: AppText.caption),
                if (n.unread) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
