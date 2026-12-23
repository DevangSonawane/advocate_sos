import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/plan_service.dart';
import 'my_plan_screen.dart';

/// "22 Jan 2027" in IST.
String planDate(DateTime utc) => DateFormat('d MMM y').format(Fmt.toIst(utc));

/// "Free", else "₹199".
String planPrice(Plan p) => p.isFree ? 'Free' : Fmt.price(p.pricePaise);

/// What to say about [e] on the plans and payment screens (guide M22 §5).
String planErrorText(Object e) {
  if (e is! ApiException) return 'Something went wrong. Try again.';
  return switch (e.code) {
    'FORBIDDEN' => 'Something went wrong. Try again.',
    'NOT_FOUND' || 'PLAN_NOT_FOR_SALE' => 'This plan isn\'t available any more.',
    'RATE_LIMITED' => 'Please wait a moment.',
    'SUBSCRIPTION_ACTIVE' => switch (DateTime.tryParse('${e.details?['validUntil']}') ?? PlanService.instance.mine?.validUntil) {
        final DateTime until => 'You already have an active plan until ${planDate(until)}.',
        _ => 'You already have an active plan.',
      },
    _ => apiErrorText(e),
  };
}

/// Price and period on one line: "₹199 / month".
class PlanPrice extends StatelessWidget {
  const PlanPrice(this.plan, {super.key, this.color = AppColors.ink, this.faint = AppColors.ink3});
  final Plan plan;
  final Color color;
  final Color faint;
  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
        TextSpan(text: planPrice(plan), style: AppText.h1.copyWith(color: color)),
        if (!plan.isFree && plan.period.isNotEmpty) TextSpan(text: ' ${plan.period}', style: AppText.bodySm.copyWith(color: faint)),
      ]));
}

/// Every limit of a plan in plain words.
class PlanFeatures extends StatelessWidget {
  const PlanFeatures(this.plan, {super.key});
  final Plan plan;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (label, value) in plan.features)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Icon(value == 'Not included' ? LucideIcons.minus : LucideIcons.check, size: 16, color: value == 'Not included' ? AppColors.ink4 : AppColors.green),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: AppText.bodySm)),
              const SizedBox(width: 10),
              Text(value, style: AppText.label.copyWith(color: value == 'Not included' ? AppColors.ink3 : AppColors.ink)),
            ]),
          ),
      ]);
}

/// My plan on the profile and account pages.
class MyPlanCard extends StatefulWidget {
  const MyPlanCard({super.key});
  @override
  State<MyPlanCard> createState() => _MyPlanCardState();
}

class _MyPlanCardState extends State<MyPlanCard> {
  @override
  void initState() {
    super.initState();
    PlanService.instance.refreshQuietly();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PlanService.instance,
        builder: (context, _) {
          final m = PlanService.instance.mine;
          return AppCard(
            color: AppColors.brassSoft,
            borderColor: AppColors.brass.withValues(alpha: 0.25),
            onTap: () => push(context, const MyPlanScreen()),
            child: Row(children: [
              const Icon(LucideIcons.crown, color: AppColors.brass, size: 20),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m == null ? 'My plan' : 'My plan: ${m.plan.name}', style: AppText.titleSm),
                  Text(m?.validUntil == null ? 'Limits, usage and other plans' : 'Valid until ${planDate(m!.validUntil!)}', style: AppText.caption),
                ]),
              ),
              const Icon(LucideIcons.chevronRight, color: AppColors.ink3, size: 18),
            ]),
          );
        },
      );
}
