import '../../core/ui.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/pager.dart';

/// Settings → Blocked users (`GET /v1/me/blocks`, unblock with
/// `DELETE /v1/users/{id}/block`). Blocked users disappear from each
/// other's Nearby, search, profile and SOS.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});
  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final pager = Pager<BlockedUser>((c) => NearbyService.instance.blocks(cursor: c));
  final busy = <String>{};

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _unblock(BlockedUser b) async {
    final ok = await confirm(context, title: 'Unblock ${b.name}?', message: 'You\'ll see each other again in Nearby, search and profiles.', action: 'Unblock', destructive: false);
    if (!ok) return;
    setState(() => busy.add(b.userId));
    try {
      await NearbyService.instance.unblock(b.userId);
      pager.replaceWhere((x) => x.userId == b.userId, (_) => null);
      if (mounted) showToast(context, '${b.name} is unblocked.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy.remove(b.userId));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => RefreshIndicator(
            onRefresh: () => pager.load(reset: true),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 300) pager.more();
                return false;
              },
              child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                const PageHeading('Blocked users', subtitle: 'They can\'t find you in Nearby, search, profiles or SOS, and you can\'t find them.'),
                const SizedBox(height: Space.md),
                if (pager.items.isEmpty && pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                else if (pager.items.isEmpty && pager.loading)
                  const LoadingBlock()
                else if (pager.items.isEmpty)
                  const EmptyBlock('No one is blocked', icon: LucideIcons.ban)
                else
                  GroupedList(children: [
                    for (final b in pager.items)
                      ListRow(
                        leading: Avatar(b.name, size: 40, photoUrl: b.photoUrl),
                        title: b.name,
                        subtitle: 'Blocked ${Fmt.date(Fmt.ymd(Fmt.toIst(b.blockedAt)))}',
                        trailing: AppButton('Unblock', tone: ButtonTone.secondary, compact: true, expand: false, onTap: busy.contains(b.userId) ? null : () => _unblock(b)),
                      ),
                  ]),
                if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
              ]),
            ),
          ),
        ),
      );
}
