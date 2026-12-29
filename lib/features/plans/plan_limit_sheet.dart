import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/json.dart';
import '../../data/api/plan_service.dart';
import 'plans_screen.dart';

/// What a plan limit counts, for "You've used 3 of 3 …".
const _counted = <String, String>{
  'consultationRequestsPerMonth': 'consultation requests this month',
  'openRequestsPerMonth': 'open requests this month',
  'storageMb': 'MB of storage',
  'jobPostsPerMonth': 'job posts this month',
  'proxyRequestsPerMonth': 'proxy requests this month',
  videoPostsFeature: 'video posts this month',
  'courtRefreshesPerMonth': 'court data refreshes this month',
  'courtOrderDownloadsPerMonth': 'court order downloads this month',
  'courtCaseSearchesPerMonth': 'court case searches this month',
  'actSectionLookupsPerMonth': 'act section lookups this month',
  'orderAiSummariesPerMonth': 'AI order summaries this month',
  'firPdfDownloadsPerMonth': 'FIR copies this month',
};

const _notIncluded = <String, String>{
  'consultationRequestsPerMonth': 'Consultation requests',
  'openRequestsPerMonth': 'Open requests',
  'storageMb': 'Storage',
  'activeCasesMax': 'Active cases',
  'jobPostsPerMonth': 'Job posts',
  'proxyRequestsPerMonth': 'Proxy requests',
  'linkedCourtCasesMax': 'Cases linked to court data',
  'courtRefreshesPerMonth': 'Court data refreshes',
  'courtOrderDownloadsPerMonth': 'Court order downloads',
  'courtCaseSearchesPerMonth': 'Court case searches',
  'actSectionLookupsPerMonth': 'Act section lookups',
  'orderAiSummariesPerMonth': 'AI order summaries',
  'firPdfDownloadsPerMonth': 'FIR copies',
};

/// One line about a 402 `PLAN_LIMIT_REACHED`; the server's words for a limit
/// this version doesn't know.
String planLimitText(ApiException e) {
  final feature = '${e.details?['feature']}';
  final limit = jInt(e.details?['limit']), used = jInt(e.details?['used']);
  // Also when the plan doesn't name them at all.
  if (feature == videoPostsFeature && (limit ?? 0) == 0) return 'Video posts aren\'t in your plan';
  if (limit == null || used == null) return e.message;
  if (limit == 0) return _notIncluded[feature] == null ? e.message : '${_notIncluded[feature]} aren\'t included in your plan'.replaceFirst('Storage aren\'t', 'Storage isn\'t');
  if (feature == 'activeCasesMax') return 'You have $used of $limit active cases';
  if (feature == 'linkedCourtCasesMax') return 'You have $used of $limit cases linked to court data';
  final what = _counted[feature];
  return what == null ? e.message : 'You\'ve used $used of $limit $what';
}

/// The same sheet before asking the server: [u] is known to be used up or
/// not part of the plan.
Future<void> showUsageLimit(BuildContext context, PlanUsage u, {String? planName}) => showPlanLimit(
      context,
      ApiException('PLAN_LIMIT_REACHED', '', status: 402, details: {'feature': u.feature, 'limit': u.limit, 'used': u.used, 'resetsAt': u.resetsAt?.toIso8601String(), if (planName != null) 'plan': {'name': planName}}),
    );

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
          AppButton(e.details?['feature'] == videoPostsFeature ? 'OK' : 'Not now', tone: ButtonTone.ghost, onTap: () => Navigator.of(ctx).pop(false)),
        ]),
      ),
    ),
  );
  if (see == true && context.mounted) await push(context, const PlansScreen());
}
