import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/pager.dart';
import 'case_detail_screen.dart';
import 'cases_screen.dart' show CaseCard;

/// Recently deleted (`GET /v1/cases?status=deleted`) → restore within 30 days
/// (`POST /v1/cases/{id}/restore`).
class RecentlyDeletedScreen extends StatefulWidget {
  const RecentlyDeletedScreen({super.key});
  @override
  State<RecentlyDeletedScreen> createState() => _RecentlyDeletedScreenState();
}

class _RecentlyDeletedScreenState extends State<RecentlyDeletedScreen> {
  late final pager = Pager<CaseInfo>((cursor) async {
    final p = await CaseService.instance.list(status: 'deleted', cursor: cursor);
    return (p.items, p.nextCursor);
  });
  final restoring = <String>{};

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

  Future<void> _restore(CaseInfo c) async {
    setState(() => restoring.add(c.id));
    try {
      final back = await CaseService.instance.restore(c.id);
      if (!mounted) return;
      pager.replaceWhere((x) => x.id == c.id, (_) => null);
      showToast(context, 'Restored "${back.title}"');
      push(context, CaseDetailScreen(caseId: back.id, initial: back));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'CASE_CNR_EXISTS') {
        showToast(context, 'Another case now uses this CNR. Change that case\'s CNR, then restore.', icon: LucideIcons.circleAlert);
      } else {
        showApiError(context, e);
        if (e.code == 'NOT_FOUND') pager.load(reset: true);
      }
    } finally {
      if (mounted) setState(() => restoring.remove(c.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Recently deleted'),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => RefreshIndicator(
            onRefresh: () => pager.load(reset: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(0, Space.sm, 0, pageBottom(context)),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: NoteBox('Deleted cases stay here for 30 days. Their hearings, entries and reminders come back when you restore.', icon: LucideIcons.archiveRestore),
                ),
                const SizedBox(height: Space.md),
                for (final c in pager.items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                    child: Column(children: [
                      CaseCard(c: c),
                      const SizedBox(height: Space.xs),
                      AppButton(restoring.contains(c.id) ? 'Restoring…' : 'Restore', compact: true, icon: LucideIcons.undo2, tone: ButtonTone.secondary, onTap: restoring.contains(c.id) ? null : () => _restore(c)),
                    ]),
                  ),
                if (pager.error != null) ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true)),
                if (pager.loading) const LoadingBlock(),
                if (pager.loaded && pager.items.isEmpty && pager.error == null) const EmptyBlock('Nothing deleted in the last 30 days.', icon: LucideIcons.trash2),
                if (pager.hasMore && !pager.loading) AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: pager.more),
              ],
            ),
          ),
        ),
      );
}
