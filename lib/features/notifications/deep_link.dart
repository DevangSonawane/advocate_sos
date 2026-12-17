import '../../core/ui.dart';
import '../../state/nav.dart';
import '../../state/session.dart';
import '../cases/case_detail_screen.dart';
import '../cases/saved_calculations_screen.dart';
import '../diary/diary_screen.dart';
import '../diary/leads_screen.dart';
import '../diary/notes_screen.dart';
import '../onboarding/auth_flow.dart';
import '../onboarding/enrolment_screen.dart';
import '../profile/digital_id_screen.dart';
import '../sos/contact_invites_screen.dart';
import '../sos/incident_report_screen.dart';
import '../sos/incoming_sos_screen.dart';
import '../sos/sos_call_screen.dart';
import '../sos/sos_incident_screen.dart';
import 'notifications_screen.dart';

/// The `advo360://…` link for a push: its `deepLink`, else one built from
/// `data.type` + ids (guide M11 §11.f, M12 §12.f, M13 §13.f).
String deepLinkForPush(Map<String, String> data) {
  final link = data['deepLink'];
  if (link != null && link.isNotEmpty) return link;
  final sos = data['incidentId'];
  return switch (data['type']) {
    'sos.incoming' when sos != null => 'advo360://sos/$sos/incoming',
    'sos.update' when sos != null => 'advo360://sos/$sos',
    'sos.contact_alert' when sos != null => 'advo360://sos/$sos',
    'sos.ended' when sos != null => 'advo360://sos/$sos/report',
    'sos.call' when sos != null && data['callId'] != null => 'advo360://sos/$sos/calls/${data['callId']}',
    'sos.contact_invite' => 'advo360://sos/contact-invites',
    'lead.new' || 'lead.follow_up' when data['leadId'] != null => 'advo360://leads/${data['leadId']}',
    'note.reminder' when data['noteId'] != null => 'advo360://notes/${data['noteId']}',
    _ => 'advo360://notifications',
  };
}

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
    // ---- SOS (M11) ----
    case 'sos' when id == 'contact-invites':
      return const ContactInvitesScreen();
    case 'sos' when id != null && segs.length >= 3 && segs[2] == 'incoming':
      return IncomingSosScreen(incidentId: id);
    case 'sos' when id != null && segs.length >= 4 && segs[2] == 'calls':
      return SosCallScreen(incidentId: id, callId: segs[3], incoming: true);
    case 'sos' when id != null && segs.length >= 3 && segs[2] == 'report':
      return IncidentReportScreen(incidentId: id);
    case 'sos' when id != null:
      return SosIncidentScreen(incidentId: id);
    // ---- Leads (M12) and My notes (M13) ----
    case 'leads' when id != null:
      return LeadDetailScreen(leadId: id);
    case 'leads':
      return const LeadsScreen();
    case 'notes' when id != null:
      return NoteEditorScreen(noteId: id);
    case 'notes':
      return const NotesScreen();
  }
  return const NotificationsScreen();
}
