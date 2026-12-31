import '../../core/ui.dart';
import '../../data/api/network_service.dart';
import '../../services/sos_runtime.dart';
import '../../state/nav.dart';
import '../../state/session.dart';
import '../cases/case_detail_screen.dart';
import '../cases/client_requests_screen.dart';
import '../cases/credits_screen.dart';
import '../cases/saved_calculations_screen.dart';
import '../chat/chat_screen.dart';
import '../client/client_case_screen.dart';
import '../client/my_requests_screen.dart';
import '../consultations/consultation_screen.dart';
import '../consultations/consultations_screen.dart';
import '../courtdata/court_order_screen.dart';
import '../diary/bar_association_screen.dart';
import '../diary/diary_screen.dart';
import '../diary/leads_screen.dart';
import '../diary/notes_screen.dart';
import '../diary/updates_screen.dart';
import '../network/careers_screen.dart';
import '../network/network_lists.dart';
import '../network/network_screen.dart';
import '../network/post_screen.dart';
import '../network/proxy_screen.dart';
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
    'sos.message' when sos != null => 'advo360://sos/$sos',
    'sos.contact_alert' when sos != null => 'advo360://sos/$sos',
    'sos.ended' when sos != null => 'advo360://sos/$sos/report',
    'sos.call' when sos != null && data['callId'] != null => 'advo360://sos/$sos/calls/${data['callId']}',
    'sos.contact_invite' => 'advo360://sos/contact-invites',
    'lead.new' || 'lead.follow_up' when data['leadId'] != null => 'advo360://leads/${data['leadId']}',
    // ---- Modules 15–20 ----
    'consultation.new' ||
    'consultation.accepted' ||
    'consultation.declined' ||
    'consultation.proposed' ||
    'consultation.confirmed' ||
    'consultation.expired' ||
    'consultation.cancelled' ||
    'consultation.completed' ||
    'consultation.no_show' ||
    'consultation.reminder' ||
    'consultation.reschedule_proposed' ||
    'consultation.reschedule_rejected' ||
    'consultation.rescheduled' => data['consultationId'] == null ? 'advo360://consultations' : 'advo360://consultations/${data['consultationId']}',
    'case.shared' => data['caseId'] == null ? 'advo360://client/cases' : 'advo360://client/cases/${data['caseId']}',
    'chat.message' => data['threadId'] == null ? 'advo360://chats' : 'advo360://chats/${data['threadId']}',
    'job.approved' || 'job.rejected' || 'job.removed' => 'advo360://jobs/mine',
    'job.application_received' => data['jobId'] == null ? 'advo360://jobs/mine' : 'advo360://jobs/${data['jobId']}/applications',
    'job.application_updated' => 'advo360://jobs/applications',
    'credits.added' || 'credits.refunded' => 'advo360://credits',
    'open_request.nearby' => 'advo360://open-requests',
    'open_request.accepted' || 'open_request.expired' => switch (data['requestId'] ?? data['openRequestId']) {
        null => 'advo360://open-requests/mine',
        final id => 'advo360://open-requests/mine/$id',
      },
    // ---- Proxy counsel and network (M18) ----
    'proxy.nearby' || 'proxy.accepted' || 'proxy.updated' || 'proxy.expired' => switch (data['proxyRequestId'] ?? data['proxyId'] ?? data['requestId'] ?? data['id']) {
        null => 'advo360://proxy',
        final id => 'advo360://proxy/$id',
      },
    'network.likes' || 'network.comments' || 'post.removed' => 'advo360://network/activity',
    'network.follow' => 'advo360://network/followers',
    'network.connection_request' || 'network.connection_accepted' => 'advo360://connections',
    // ---- Court data (M17) ----
    'court.order_ai_ready' when data['orderId'] != null => 'advo360://court-orders/${data['orderId']}',
    final String t when t.startsWith('court.') && data['caseId'] != null => 'advo360://cases/${data['caseId']}',
    'updates.new' => data['updateId'] == null ? 'advo360://updates' : 'advo360://updates/${data['updateId']}',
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
  // A call opens on top of its SOS (guide 11v §1d).
  final call = RegExp(r'^(?:advo360://|/+)?sos/([^/?]+)/calls/([^/?]+)').firstMatch(link ?? '');
  if (call != null) return SosRuntime.instance.openCall(SosCallScreen(incidentId: call[1]!, callId: call[2]!, incoming: true), tapped: true);
  // That SOS is open underneath: go back to it, with its latest message.
  final sos = RegExp(r'^(?:advo360://|/+)?sos/([^/?]+)/?$').firstMatch(link ?? '')?[1];
  if (sos != null && sos != 'contact-invites' && SosRuntime.instance.reveal(sos)) {
    SosRuntime.instance.refreshMessage(sos);
    return;
  }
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

bool get _client => Session.instance.role == Role.client;

/// The screen for [link], or null for home / unknown (the caller decides).
Widget? pageForDeepLink(String? link) {
  // Some links come without the scheme (`proxy/<id>`).
  final uri = link == null ? null : Uri.tryParse(link.contains('://') ? link : 'advo360://${link.replaceFirst(RegExp('^/+'), '')}');
  if (uri == null || uri.scheme != 'advo360') return const NotificationsScreen();
  // `advo360://cases/123`: host is `cases`, path is `/123`.
  final segs = [uri.host, ...uri.pathSegments].where((s) => s.isNotEmpty).toList();
  if (segs.isEmpty) return const NotificationsScreen();
  final id = segs.length > 1 ? segs[1] : null;
  switch (segs.first) {
    case 'cases' when id != null:
      // A client opens the shared view of the case.
      return _client ? ClientCaseScreen(caseId: id) : CaseDetailScreen(caseId: id);
    // ---- Court data (M17): advocates only ----
    case 'court-orders' when id != null && !_client:
      return CourtOrderScreen(orderId: id);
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
    // ---- Consultations and client cases (M15a–c) ----
    case 'consultations' when id != null:
      return ConsultationDetailScreen(id: id);
    case 'consultations':
      return const ConsultationsScreen();
    case 'client' when id == 'cases' && segs.length > 2:
      return ClientCaseScreen(caseId: segs[2]);
    case 'client' when id == 'cases':
      return const ClientCasesScreen();
    case 'client' when id == 'home':
      return null;
    // ---- Chat (M16) ----
    case 'chats' || 'chat' when id != null:
      return ChatScreen(threadId: id);
    case 'chats' || 'chat':
      return const MessagesScreen();
    // ---- Careers (M19) ----
    case 'jobs' || 'careers' when id == 'mine':
      return const MyListingsScreen();
    case 'jobs' || 'careers' when id == 'applications':
      return const MyApplicationsScreen();
    case 'jobs' || 'careers' when id != null && segs.length > 2 && segs[2] == 'applications':
      return ApplicantsScreen(jobId: id);
    case 'jobs' || 'careers' when id != null:
      return JobDetailScreen(jobId: id);
    case 'jobs' || 'careers':
      return const CareersScreen();
    case 'resume':
      return const ResumeScreen();
    // ---- Open requests and credits (M15d) ----
    case 'credits':
      return const CreditsScreen();
    case 'open-requests' when id == 'mine' && segs.length > 2:
      return MyRequestScreen(requestId: segs[2]);
    case 'open-requests' when id == 'mine':
      return const MyRequestsScreen();
    case 'open-requests' when id == null || id == 'feed' || id == 'home':
      return _client ? const MyRequestsScreen() : const ClientRequestsScreen();
    case 'open-requests' when id == 'accepted':
      return const ClientRequestsScreen(initialTab: 1);
    case 'open-requests' when id != null:
      return _client ? MyRequestScreen(requestId: id) : OpenRequestScreen(requestId: id);
    // ---- Legal updates (M20a) and bar association (judges, 17-6) ----
    case 'updates' when id == 'saved':
      return const SavedUpdatesScreen();
    case 'updates' when id != null:
      return ArticleScreen(updateId: id);
    case 'updates':
      return const UpdatesScreen();
    case 'bar-directory':
      return const BarAssociationScreen();
    // ---- Proxy counsel and network (M18): advocates only ----
    case 'proxy' || 'proxy-requests' when !_client:
      return id == null ? const ProxyScreen() : ProxyDetailScreen(id: id);
    case 'post' || 'posts' when !_client && id != null:
      return PostScreen(postId: id);
    case 'connections' when !_client:
      return const ConnectionsScreen();
    case 'network' when !_client:
      return switch (id) {
        'activity' => UserPostsScreen.mine(),
        'followers' => PeopleScreen.followers(userId: NetworkService.myId),
        'following' => PeopleScreen.following(userId: NetworkService.myId),
        'saved' => const SavedPostsScreen(),
        'connections' => const ConnectionsScreen(),
        _ => NetworkAccess.instance.on ? const Scaffold(body: NetworkScreen()) : const NotificationsScreen(),
      };
  }
  return const NotificationsScreen();
}
