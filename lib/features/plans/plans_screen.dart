import '../../core/ui.dart';
import '../../data/api/plan_service.dart';
import 'plan_checkout_screen.dart';
import 'plan_widgets.dart';

/// The active plans for my role, in the admin's order (`GET /v1/plans`).
/// Everything shown comes from the server.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});
  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  final svc = PlanService.instance;
  List<Plan>? plans;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Which one is mine; the list is still useful without it.
    final mine = svc.refreshQuietly();
    try {
      final p = await svc.plans();
      await mine;
      if (mounted) {
        setState(() {
          plans = p;
          error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e);
      if (plans != null) showToast(context, planErrorText(e), icon: LucideIcons.circleAlert);
    }
  }

  Future<void> _buy(Plan p) async {
    await push(context, PlanCheckoutScreen(plan: p));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: svc,
        builder: (context, _) {
          final list = plans;
          final mine = svc.mine;
          return Scaffold(
            appBar: const TopBar(),
            body: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: pageBottom(context)),
                children: [
                  const PageHeading('Plans'),
                  const SizedBox(height: Space.lg),
                  if (list == null) error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load),
                  if (list != null && list.isEmpty) const EmptyBlock('No plans right now', icon: LucideIcons.crown),
                  for (final p in list ?? const <Plan>[])
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                      child: _PlanCard(plan: p, mine: p.id == mine?.plan.id, onBuy: () => _buy(p)),
                    ),
                  if (list != null && list.any((p) => !p.isFree))
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: NoteBox('Plans don\'t renew by themselves. You pay once for each period.'),
                    ),
                ],
              ),
            ),
          );
        },
      );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.mine, required this.onBuy});
  final Plan plan;
  final bool mine;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) => AppCard(
        borderColor: mine ? AppColors.brass : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(plan.name, style: AppText.title)),
            if (mine) const Pill('Your plan', tone: Tone.brass, icon: LucideIcons.check),
          ]),
          if (!plan.namedFree) ...[const SizedBox(height: 6), PlanPrice(plan)],
          if (plan.description != null) ...[const SizedBox(height: 6), Text(plan.description!, style: AppText.bodySm)],
          if (plan.features.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            const Divider(),
            const SizedBox(height: Space.xs),
            PlanFeatures(plan),
          ],
          if (!plan.isFree && !mine) ...[const SizedBox(height: Space.md), AppButton('Buy', compact: true, onTap: onBuy)],
        ]),
      );
}
