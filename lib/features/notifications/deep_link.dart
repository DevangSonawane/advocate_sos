import '../../core/ui.dart';
import '../../state/nav.dart';
import '../../state/session.dart';
import '../cases/case_detail_screen.dart';
import '../cases/saved_calculations_screen.dart';
import '../diary/diary_screen.dart';
import '../onboarding/auth_flow.dart';
import '../onboarding/enrolment_screen.dart';
import '../profile/digital_id_screen.dart';
import 'notifications_screen.dart';

/// Opens an `advo360://…` route from a push, a socket event or a bell row
/// (guide M9 §1.5). Unknown or missing links open the bell list; this never
/// throws. Screens load their own data over REST.
void openDeepLink(String? link, {BuildContext? context}) {
  final nav = context != null ? Navigator.of(context) : navigatorKey.currentState;
  if (nav == null) return;
  Widget? page;
  try {
    page = pageForDeepLink(link);
  } catch (_) {
    page = null;
  }
  if (page == null && link == 'advo360://home') {
    final u = Session.instance.user;
    if (u != null) nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => homeFor(u)), (_) => false);
    return;
  }
  nav.push(MaterialPageRoute(builder: (_) => page ?? const NotificationsScreen()));
}

/// The screen for [link], or null for home / unknown (the caller decides).
Widget? pageForDeepLink(String? link) {
  final uri = link == null ? null : Uri.tryParse(link);
  if (uri == null || uri.scheme != 'advo360') return const NotificationsScreen();
  // `advo360://cases/123`: host is `cases`, path is `/123`.
  final segs = [uri.host, ...uri.pathSegments].where((s) => s.isNotEmpty).toList();
  if (segs.isEmpty) return const NotificationsScreen();
  final id = segs.length > 1 ? segs[1] : null;
  switch (segs.first) {
    case 'cases' when id != null:
      return CaseDetailScreen(caseId: id);
    case 'diary':
      final date = id != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(id) ? id : null;
      return DiaryScreen(standalone: true, initialDate: date, highlightId: uri.queryParameters['event']);
    case 'limitation' when id != null:
      return CalculationDetailScreen(id: id);
    case 'profile' when id == 'verification':
      return Session.instance.user?.advocateStatus == 'pending' ? const VerificationStatusScreen() : const EnrolmentScreen();
    case 'digital-id':
      return const DigitalIdScreen();
    case 'home':
      return null;
    case 'notifications':
      return const NotificationsScreen();
  }
  return const NotificationsScreen();
}
