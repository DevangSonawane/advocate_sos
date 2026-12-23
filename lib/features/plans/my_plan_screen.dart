import '../../core/ui.dart';
import '../../data/api/plan_service.dart';
import 'plan_widgets.dart';
import 'plans_screen.dart';

/// My plan, how long it lasts and how much of it is used
/// (`GET /v1/plans/me`).
class MyPlanScreen extends StatefulWidget {
  const MyPlanScreen({super.key});
  @override
  State<MyPlanScreen> createState() => _MyPlanScreenState();
}

class _MyPlanScreenState extends State<MyPlanScreen> {
  final svc = PlanService.instance;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await svc.loadMine();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e);
      if (svc.mine != null) showToast(context, planErrorText(e), icon: LucideIcons.circleAlert);
    }
  }

  static String _until(MyPlan m) => !m.paid ? 'Included with your account' : (m.validUntil == null ? 'No end date' : 'Valid until ${planDate(m.validUntil!)}');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: svc,
        builder: (context, _) {
          final m = svc.mine;
          return Scaffold(
            appBar: const TopBar(),
            body: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: pageBottom(context)),
                children: [
                  const PageHeading('My plan'),
                  const SizedBox(height: Space.lg),
                  if (m == null)
                    error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load)
                  else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: AppCard(
                        color: AppColors.navyDeep,
                        padding: const EdgeInsets.all(22),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(m.plan.name, style: AppText.title.copyWith(color: Colors.white)),
                          if (!m.plan.namedFree) const SizedBox(height: 6),
                          if (!m.plan.namedFree) PlanPrice(m.plan, color: Colors.white, faint: Colors.white70),
                          const SizedBox(height: 8),
                          Text(_until(m), style: AppText.bodySm.copyWith(color: Colors.white70)),
                        ]),
                      ),
                    ),
                    if (m.usage.isNotEmpty) ...[
                      const SectionHeader('Usage'),
                      GroupedList(children: [for (final u in m.usage) _UsageRow(u)]),
                    ],
                    if (m.paid && m.validUntil != null)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                        child: NoteBox('This plan doesn\'t renew by itself. When it ends you\'re back on the free plan, and you can buy again.'),
                      ),
                  ],
                ],
              ),
            ),
            bottomNavigationBar: BottomActionBar(child: AppButton('See plans', onTap: () => push(context, const PlansScreen()))),
          );
        },
      );
}

class _UsageRow extends StatelessWidget {
  const _UsageRow(this.u);
  final PlanUsage u;

  @override
  Widget build(BuildContext context) {
    final limit = u.limit;
    final full = limit != null && limit > 0 && u.used >= limit;
    final text = switch (limit) {
      null => 'Unlimited',
      0 => 'Not included',
      _ => ['${u.used} of $limit used', if (u.resetsAt != null) 'resets ${Fmt.dayMonth(u.resetsAt!)}'].join(' · '),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(u.label, style: AppText.titleSm),
        const SizedBox(height: 2),
        Text(text, style: AppText.caption.copyWith(color: full ? AppColors.oxblood : null)),
        if (limit != null && limit > 0) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: (u.used / limit).clamp(0.0, 1.0), minHeight: 5, color: full ? AppColors.oxblood : AppColors.navy, backgroundColor: AppColors.surfaceSunk),
          ),
        ],
      ]),
    );
  }
}
