import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/json.dart';
import 'plans_screen.dart';

/// What a plan limit counts, for "You've used 3 of 3 …".
const _counted = <String, String>{
  'consultationRequestsPerMonth': 'consultation requests this month',
  'openRequestsPerMonth': 'open requests this month',
  'storageMb': 'MB of storage',
  'jobPostsPerMonth': 'job posts this month',
  'proxyRequestsPerMonth': 'proxy requests this month',
};

const _notIncluded = <String, String>{
  'consultationRequestsPerMonth': 'Consultation requests',
  'openRequestsPerMonth': 'Open requests',
  'storageMb': 'Storage',
  'activeCasesMax': 'Active cases',
  'jobPostsPerMonth': 'Job posts',
  'proxyRequestsPerMonth': 'Proxy requests',
};

/// One line about a 402 `PLAN_LIMIT_REACHED`; the server's words for a limit
/// this version doesn't know.
String planLimitText(ApiException e) {
  final feature = '${e.details?['feature']}';
  final limit = jInt(e.details?['limit']), used = jInt(e.details?['used']);
  if (limit == null || used == null) return e.message;
  if (limit == 0) return _notIncluded[feature] == null ? e.message : '${_notIncluded[feature]} aren\'t included in your plan'.replaceFirst('Storage aren\'t', 'Storage isn\'t');
  if (feature == 'activeCasesMax') return 'You have $used of $limit active cases';
  final what = _counted[feature];
  return what == null ? e.message : 'You\'ve used $used of $limit $what';
}

/// The upgrade sheet (guide M22 §3.1). Never shown on SOS screens.
Future<void> showPlanLimit(BuildContext context, ApiException e) async {
  final resets = jTime(e.details?['resetsAt']);
  final plan = jStr(jMap(e.details?['plan'])?['name']);
  final see = await showAppSheet<bool>(
    context,
    title: planLimitText(e),
    subtitle: [if (resets != null) 'Resets on ${Fmt.dayMonth(resets)}', if (plan != null) 'Your plan: $plan'].join(' · '),
    child: Builder(
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton('See plans', onTap: () => Navigator.of(ctx).pop(true)),
          const SizedBox(height: Space.xs),
          AppButton('Not now', tone: ButtonTone.ghost, onTap: () => Navigator.of(ctx).pop(false)),
        ]),
      ),
    ),
  );
  if (see == true && context.mounted) await push(context, const PlansScreen());
}
