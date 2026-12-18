import '../../core/ui.dart';
import '../../data/api/open_request_service.dart';
import '../../data/api/pager.dart';

/// The small balance chip in top bars.
class CreditsChip extends StatefulWidget {
  const CreditsChip({super.key});
  @override
  State<CreditsChip> createState() => _CreditsChipState();
}

class _CreditsChipState extends State<CreditsChip> {
  @override
  void initState() {
    super.initState();
    if (CreditService.instance.balance == null) CreditService.instance.refreshQuietly();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CreditService.instance,
        builder: (context, _) {
          final b = CreditService.instance.balance;
          if (b == null) return const SizedBox.shrink();
          return Pressable(
            onTap: () => push(context, const CreditsScreen()),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.brass.withValues(alpha: 0.3))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.coins, size: 15, color: AppColors.brass),
                const SizedBox(width: 6),
                Text(creditText(b), style: AppText.label.copyWith(color: AppColors.ink)),
              ]),
            ),
          );
        },
      );
}

String creditText(int n) => n == 1 ? '1 credit' : '$n credits';

/// My credits and their history. Credits can't be bought, so there is no
/// price and no buy button.
class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});
  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  final svc = CreditService.instance;
  late final pager = Pager<CreditEntry>((c) => svc.ledger(cursor: c));
  int _seen = 0;
  Object? error;

  @override
  void initState() {
    super.initState();
    _seen = svc.version;
    svc.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    svc.removeListener(_changed);
    pager.dispose();
    super.dispose();
  }

  /// The wallet changed elsewhere (an accept, a refund): reload the history.
  void _changed() {
    if (!mounted) return;
    if (svc.version != _seen) {
      _seen = svc.version;
      pager.load(reset: true);
    }
    setState(() {});
  }

  Future<void> _load() async {
    try {
      await svc.load();
      error = null;
    } catch (e) {
      error = e;
      pager.load(reset: true);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final b = svc.balance;
    return Scaffold(
      appBar: const TopBar(),
      body: PagedList<CreditEntry>(
        pager: pager,
        onRefresh: _load,
        fullWidth: true,
        empty: 'No history yet',
        emptyIcon: LucideIcons.coins,
        header: [
          const PageHeading('Credits'),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(24), image: const DecorationImage(image: AssetImage('assets/images/welcome_bg.jpg'), fit: BoxFit.cover)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Balance', style: AppText.caption.copyWith(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(b == null ? '–' : creditText(b), style: AppText.h1.copyWith(color: Colors.white, fontSize: 32)),
                const SizedBox(height: 8),
                Text('Accepting a client request uses ${creditText(svc.costPerAccept)}.', style: AppText.bodySm.copyWith(color: Colors.white.withValues(alpha: 0.8))),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Credits come back if the client doesn\'t write within 72 hours of your accept, or closes the request before writing.', icon: LucideIcons.rotateCcw),
          ),
          const SectionHeader('History'),
        ],
        builder: (context, e) => ListRow(
          leading: IconTile(e.delta < 0 ? LucideIcons.arrowUpRight : LucideIcons.arrowDownLeft, bg: e.delta < 0 ? AppColors.surfaceSunk : AppColors.greenSoft, fg: e.delta < 0 ? AppColors.ink2 : AppColors.green),
          title: e.label,
          subtitle: '${Fmt.when(e.createdAt)} · balance ${e.balanceAfter}',
          trailing: Text('${e.delta > 0 ? '+' : ''}${e.delta}', style: AppText.titleSm.copyWith(color: e.delta > 0 ? AppColors.green : AppColors.ink)),
        ),
      ),
    );
  }
}
