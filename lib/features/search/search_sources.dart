import '../../core/ui.dart';
import '../../data/api/bar_council_service.dart';
import '../../data/api/case_service.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/consultation_service.dart';
import '../../data/api/court_service.dart';
import '../../data/api/diary_service.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/job_service.dart';
import '../../data/api/lead_service.dart';
import '../../data/api/limitation_service.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/note_service.dart';
import '../../data/api/proxy_service.dart';
import '../../data/api/updates_service.dart';
import '../../data/mock.dart';
import '../cases/case_detail_screen.dart';
import '../cases/cases_screen.dart';
import '../cases/client_requests_screen.dart';
import '../cases/cnr_lookup_screen.dart';
import '../cases/credits_screen.dart';
import '../cases/document_vault_screen.dart';
import '../cases/limitation_screen.dart';
import '../cases/pdf_viewer_screen.dart';
import '../cases/saved_calculations_screen.dart';
import '../chat/chat_screen.dart';
import '../client/advocate_profile_screen.dart';
import '../consultations/consultation_screen.dart';
import '../consultations/consultations_screen.dart';
import '../courts/court_detail_screen.dart';
import '../courtdata/acts_screens.dart';
import '../courtdata/today_in_court.dart';
import '../courts/courts_screen.dart';
import '../courts/holidays_screen.dart';
import '../diary/bar_association_screen.dart';
import '../diary/bar_bench_screen.dart';
import '../diary/bar_elected_screen.dart';
import '../diary/bare_acts_screen.dart';
import '../diary/diary_screen.dart';
import '../diary/diary_widgets.dart' show openDiaryItem;
import '../diary/display_board_screen.dart';
import '../diary/forms_screen.dart';
import '../diary/leads_screen.dart';
import '../diary/notes_screen.dart';
import '../diary/police_admin_screen.dart';
import '../diary/updates_screen.dart';
import '../nearby/nearby_screen.dart';
import '../network/careers_screen.dart';
import '../network/network_lists.dart';
import '../network/post_screen.dart';
import '../network/proxy_screen.dart';
import '../notifications/notification_settings_screen.dart';
import '../notifications/notifications_screen.dart';
import '../plans/my_plan_screen.dart';
import '../plans/plans_screen.dart';
import '../premium/broadcast_screen.dart';
import '../profile/digital_id_screen.dart';
import '../profile/edit_profile_screen.dart';
import '../profile/profile_screen.dart';
import '../sos/sos_history_screen.dart';
import '../sos/sos_screen.dart';
import '../sos/sos_settings_screen.dart';
import '../sos/trusted_contacts_screen.dart';

/// One search result.
class SearchHit {
  const SearchHit(this.title, {this.subtitle = '', required this.open});
  final String title;
  final String subtitle;
  final Future<void> Function(BuildContext context) open;
}

/// One kind of thing the app-wide search looks through.
class SearchSource {
  const SearchSource(this.title, this.icon, this.find);
  final String title;
  final IconData icon;
  final Future<List<SearchHit>> Function(String q) find;
}

/// Every word of [q] must appear somewhere in [parts].
bool searchMatches(String q, List<String?> parts) {
  final hay = parts.whereType<String>().join(' ').toLowerCase();
  return q.toLowerCase().split(RegExp(r'\s+')).every(hay.contains);
}

String _join(List<String?> parts) => [for (final p in parts) if (p != null && p.trim().isNotEmpty) p.trim()].join(' · ');

Future<void> Function(BuildContext) _to(Widget Function() page) => (context) => push(context, page());

/// Up to [pages] pages of a list the server can't search.
Future<List<T>> _all<T>(Future<(List<T>, String?)> Function(String? cursor) fetch, {int pages = 5}) async {
  final out = <T>[];
  String? cursor;
  for (var i = 0; i < pages; i++) {
    final (items, next) = await fetch(cursor);
    out.addAll(items);
    if (next == null) break;
    cursor = next;
  }
  return out;
}

/// Loads a list once per search page; a failed load is tried again next time.
Future<List<T>> Function() _once<T>(Future<List<T>> Function() load) {
  Future<List<T>>? f;
  return () => f ??= load().onError<Object>((e, s) {
        f = null;
        return Error.throwWithStackTrace(e, s);
      });
}

/// What the app-wide search covers. Make one set per search page: lists the
/// server can't search (chats, documents…) are loaded once and kept in it.
List<SearchSource> searchSources() {
  final chats = _once(() => _all((c) => ChatService.instance.threads(cursor: c, limit: 50)));
  final consults = _once(() => _all((c) => ConsultationService.instance.list(status: 'all', cursor: c)));
  final documents = _once(() => _all((c) async {
        final l = await CaseService.instance.documents(cursor: c);
        return (l.items, l.nextCursor);
      }));
  final proxies = _once(() => _all((c) => ProxyService.instance.mine(cursor: c)));
  final posts = _once(() => _all((c) => FeedService.instance.feed('for_you', cursor: c), pages: 3));
  final elected = _once(() => BarCouncilService.instance.elected());
  // The diary answers at most 92 days: 30 back, 60 ahead.
  final diary = _once(() {
    final today = Fmt.todayIst();
    return DiaryService.instance.range(from: Fmt.ymd(today.subtract(const Duration(days: 30))), to: Fmt.ymd(today.add(const Duration(days: 60))));
  });

  return [
    SearchSource('In the app', LucideIcons.layoutGrid, (q) async => [
          for (final (title, words, page) in _pages)
            if (searchMatches(q, [title, words])) SearchHit(title, open: _to(page)),
        ]),
    SearchSource('Cases', LucideIcons.briefcase, (q) async => [
          for (final c in (await CaseService.instance.list(status: 'all', q: q)).items)
            SearchHit(c.title, subtitle: _join([c.caseNo ?? c.cnr, c.court?.name]), open: _to(() => CaseDetailScreen(caseId: c.id, initial: c))),
        ]),
    SearchSource('Diary', LucideIcons.calendarDays, (q) async => [
          for (final i in await diary())
            if (searchMatches(q, [i.title, i.place, i.note, i.caseRef?.title, i.caseRef?.caseNo, DiaryItem.kindLabel(i.kind)]))
              SearchHit(i.title, subtitle: _join([DiaryItem.kindLabel(i.kind), i.date, i.place]), open: (context) => openDiaryItem(context, i)),
        ]),
    SearchSource('Chats', LucideIcons.messageCircle, (q) async => [
          for (final t in await chats())
            if (searchMatches(q, [t.title, t.subtitle, t.preview]))
              SearchHit(t.title, subtitle: t.preview, open: _to(() => ChatScreen(threadId: t.id, title: t.title, thread: t))),
        ]),
    SearchSource('Leads', LucideIcons.funnel, (q) async => [
          for (final l in (await LeadService.instance.list(stage: 'all', q: q)).$1)
            SearchHit(l.name, subtitle: _join([matterLabel(l.matterType), l.area]), open: _to(() => LeadDetailScreen(leadId: l.id, initial: l))),
        ]),
    SearchSource('Consultations', LucideIcons.video, (q) async => [
          for (final c in await consults())
            if (searchMatches(q, [c.client.name, c.advocate.name, c.description, matterLabel(c.matterType)]))
              SearchHit(c.client.name, subtitle: _join([matterLabel(c.matterType), c.description]), open: _to(() => ConsultationDetailScreen(id: c.id, initial: c))),
        ]),
    SearchSource('Notes', LucideIcons.notebookPen, (q) async => [
          for (final n in (await NoteService.instance.list(q: q)).$1)
            SearchHit(n.title.isEmpty ? 'Untitled note' : n.title, subtitle: n.body.replaceAll('\n', ' '), open: _to(() => NoteEditorScreen(noteId: n.id, initial: n))),
        ]),
    SearchSource('Documents', LucideIcons.fileText, (q) async => [
          for (final d in await documents())
            if (searchMatches(q, [d.name, d.folder])) SearchHit(d.name, subtitle: d.folder, open: (context) => openDocument(context, d)),
        ]),
    SearchSource('Advocates', LucideIcons.users, (q) async => [
          for (final a in (await NearbyService.instance.search(filters: AdvocateFilters(q: q))).$1)
            SearchHit(a.name, subtitle: _join([a.primaryCourt?.name, a.area]), open: _to(() => AdvocateProfileScreen(advocateId: a.id, initial: a))),
        ]),
    SearchSource('Courts', LucideIcons.landmark, (q) async => [
          for (final c in (await CourtService.instance.courts(q: q)).$1)
            SearchHit(c.name, subtitle: _join([c.kindLabel, c.place]), open: _to(() => CourtDetailScreen(courtId: c.id, initialName: c.name, hasJudgeData: c.hasJudgeData))),
        ]),
    SearchSource('Proxy requests', LucideIcons.handshake, (q) async => [
          for (final p in await proxies())
            if (searchMatches(q, [p.matter, p.courtName, p.courtDistrict, p.requester.name, p.responder?.name]))
              SearchHit(p.matter, subtitle: p.courtName, open: _to(() => ProxyDetailScreen(id: p.id, initial: p))),
        ]),
    SearchSource('Legal updates', LucideIcons.newspaper, (q) async => [
          for (final u in (await UpdatesService.instance.list(q: q)).$1)
            SearchHit(u.title, subtitle: u.byline, open: _to(() => ArticleScreen(updateId: u.id, initial: u))),
        ]),
    SearchSource('Network posts', LucideIcons.squarePen, (q) async => [
          for (final p in await posts())
            if (searchMatches(q, [p.author.name, p.body, ...p.tags]))
              SearchHit(p.author.name, subtitle: (p.body ?? '').replaceAll('\n', ' '), open: _to(() => PostScreen(postId: p.id, initial: p))),
        ]),
    SearchSource('Careers', LucideIcons.briefcaseBusiness, (q) async => [
          for (final j in (await JobService.instance.list(JobFilter(q: q))).$1)
            SearchHit(j.title, subtitle: _join([j.orgName, j.city]), open: _to(() => JobDetailScreen(jobId: j.id, initial: j))),
        ]),
    SearchSource('Bar elected', LucideIcons.award, (q) async => [
          for (final m in await elected())
            if (searchMatches(q, [m.name, m.designation, m.barName])) SearchHit(m.name, subtitle: _join([m.designation, m.barName]), open: _to(() => const BarElectedScreen())),
        ]),
    SearchSource('Bare Acts', LucideIcons.bookOpen, (q) async => [
          for (final a in Mock.bareActs)
            if (searchMatches(q, [a.name, a.short, a.replaces, '${a.year}']))
              SearchHit(a.name, subtitle: _join([a.short, '${a.year}']), open: _to(() => BareActsScreen(initialQuery: a.short))),
        ]),
    SearchSource('Forms', LucideIcons.filePen, (q) async => [
          for (final (title, court, category) in FormsScreen.index)
            if (searchMatches(q, [title, court, category])) SearchHit(title, subtitle: court, open: _to(() => FormsScreen(initialQuery: title))),
        ]),
    SearchSource('Limitation periods', LucideIcons.hourglass, (q) async => [
          for (final r in await LimitationService.instance.rules(q: q))
            SearchHit(r.title, subtitle: _join([r.periodText, r.statuteRef]), open: _to(() => const LimitationScreen())),
        ]),
  ];
}

/// Pages: title, other words people may type, and the page.
final _pages = <(String, String, Widget Function())>[
  ('Diary', 'calendar hearings reminders appointments schedule', () => const DiaryScreen(standalone: true)),
  ('Case Management', 'cases matters add case', () => const CasesScreen()),
  ('CNR lookup', 'search add case from court ecourts link', () => const CnrLookupScreen()),
  ('Find my cases', 'search court records advocate party ecourts', () => const CnrLookupScreen(initialTab: 1)),
  ('My cases in court', 'today cause list listed court room item', () => const TodayInCourtScreen()),
  ('India Code', 'bare acts sections search old new law ipc bns equivalents', () => const IndiaCodeScreen()),
  ('Client requests', 'nearby clients', () => const ClientRequestsScreen()),
  ('Leads', 'enquiries clients', () => const LeadsScreen()),
  ('Consultations', 'consults appointments video', () => const ConsultationsScreen()),
  ('Messages', 'chats groups', () => const MessagesScreen()),
  ('My Notes', 'voice checklist', () => const NotesScreen()),
  ('My Documents', 'vault files upload', () => const DocumentVaultScreen(title: 'My documents')),
  ('PDF Annotator', 'files documents', () => const PdfAnnotatorScreen()),
  ('Bare Acts', 'law sections bns bnss ipc crpc', () => const BareActsScreen()),
  ('Forms', 'templates drafts vakalatnama', () => const FormsScreen()),
  ('Limitation', 'calculator last date period', () => const LimitationScreen()),
  ('Saved calculations', 'limitation', () => const SavedCalculationsScreen()),
  ('Roaster', 'roster display board bench', () => const DisplayBoardScreen()),
  ('Courts', 'directory', () => const CourtsScreen()),
  ('Court holidays', 'calendar vacation', () => const HolidaysScreen()),
  ('Bar Association', 'bar directory advocates', () => const BarAssociationScreen()),
  ('Bar Elected', 'council members office bearers', () => const BarElectedScreen()),
  ('Bar Bench', 'news', () => const BarBenchScreen()),
  ('Police Admin', 'police stations', () => const PoliceAdminScreen()),
  ('Advocates nearby', 'lawyers map', () => const NearbyScreen()),
  ('Proxy', 'proxy counsel appearance', () => const ProxyScreen()),
  ('Connections', 'network people followers', () => const ConnectionsScreen()),
  ('Saved posts', 'network bookmarks', () => const SavedPostsScreen()),
  ('Careers', 'jobs internships vacancies', () => const CareersScreen()),
  ('Legal updates', 'news blogs judgments articles', () => const UpdatesScreen()),
  ('Saved updates', 'bookmarks news', () => const SavedUpdatesScreen()),
  ('Broadcast', 'announcement', () => const BroadcastScreen()),
  ('Credits', 'balance wallet', () => const CreditsScreen()),
  ('Plans', 'buy upgrade subscription price coupon', () => const PlansScreen()),
  ('My plan', 'subscription limits usage', () => const MyPlanScreen()),
  ('Notifications', 'alerts', () => const NotificationsScreen()),
  ('Notification settings', 'alerts preferences', () => const NotificationSettingsScreen()),
  ('Profile', 'account settings dark mode logout', () => const ProfileScreen()),
  ('Edit profile', 'account photo primary court', () => const EditProfileScreen()),
  ('Digital ID', 'identity card', () => const DigitalIdScreen()),
  ('Raise an SOS', 'emergency help danger', () => const SosScreen(standalone: true)),
  ('SOS settings', 'emergency', () => const SosSettingsScreen()),
  ('SOS history', 'emergency incidents', () => const SosHistoryScreen()),
  ('Trusted contacts', 'sos emergency', () => const TrustedContactsScreen()),
];
