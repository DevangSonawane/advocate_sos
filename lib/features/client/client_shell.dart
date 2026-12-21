import '../profile/account_security.dart';
import '../profile/appearance_setting.dart';

import '../../core/ui.dart';
import '../../data/api/client_case_service.dart';
import '../../data/api/consultation_service.dart';
import '../../data/api/open_request_service.dart';
import '../../services/live_updates.dart';
import '../notifications/notification_settings_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/account_widgets.dart';
import '../profile/edit_profile_screen.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import 'client_case_screen.dart';
import 'advocate_profile_screen.dart';
import 'create_lead_screen.dart';
import 'my_requests_screen.dart';
import '../consultations/consultation_screen.dart';
import '../consultations/consultations_screen.dart';
import '../diary/updates_screen.dart';
import '../chat/chat_screen.dart';
import '../onboarding/auth_flow.dart';
import '../nearby/blocked_users_screen.dart';
import '../nearby/find_advocates_view.dart';
import '../sos/contact_invites_screen.dart';
import '../sos/sos_history_screen.dart';
import '../sos/sos_screen.dart';
import '../sos/sos_settings_screen.dart';
import '../sos/trusted_contacts_screen.dart';

class ClientShell extends StatefulWidget {
  const ClientShell({super.key, this.initial = 0});
  final int initial;
  @override
  State<ClientShell> createState() => _ClientShellState();
}

class _ClientShellState extends State<ClientShell> {
  late int index = widget.initial;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) startLiveUpdates(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: index, children: [
        ClientHome(onNavigate: (i) => setState(() => index = i)),
        const FindAdvocatesView(),
        const SosScreen(),
        const _ClientCases(),
        const _ClientAccount(),
      ]),
      bottomNavigationBar: AppTabBar(
        index: index,
        onTap: (i) => setState(() => index = i),
        items: const [
          (LucideIcons.house, 'Home'),
          (LucideIcons.search, 'Find'),
          (LucideIcons.siren, 'SOS'),
          (LucideIcons.briefcase, 'My cases'),
          (LucideIcons.circleUser, 'Account'),
        ],
        sosIndex: 2,
      ),
    );
  }
}

/// Posts a request, then shows it.
Future<void> postClientRequest(BuildContext context) async {
  final r = await push<MyOpenRequest>(context, const CreateLeadScreen(), fullscreen: true);
  if (r != null && context.mounted) push(context, MyRequestScreen(requestId: r.id, initial: r));
}

/// The client's home (`GET /v1/client/home`).
class ClientHome extends StatefulWidget {
  const ClientHome({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> with LiveRefresh {
  ClientHomeData? home;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'consultation:updated', 'chat:thread', 'notification:new', 'connect'}, (_) => _load());
  }

  Future<void> _load() async {
    try {
      final h = await ClientCaseService.instance.home();
      if (mounted) {
        setState(() {
          home = h;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && home == null) setState(() => error = e);
    }
  }

  Future<void> _go(Widget page) async {
    await push(context, page);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final h = home;
    final next = h?.nextHearing;
    final name = Session.instance.user?.fullName ?? 'Kunal Bhosale';
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            child: Row(children: [
              const MyAvatar(size: 46, fallbackName: 'Kunal Bhosale', showVerified: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Welcome back', style: AppText.caption.copyWith(fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(name, style: AppText.title.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              ListenableBuilder(
                listenable: Session.instance,
                builder: (_, _) => Row(children: [
                  CircleIconButton(LucideIcons.messageCircle, size: 44, badge: Session.instance.counts.unreadChat > 0, onTap: () => _go(const MessagesScreen())),
                  const SizedBox(width: 8),
                  CircleIconButton(LucideIcons.bell, size: 44, badge: Session.instance.user == null || Session.instance.counts.notifications > 0, onTap: () => push(context, const NotificationsScreen())),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: Space.xl),
          if (h == null && error != null) ErrorBlock(error: error!, onRetry: _load),
          if (h == null && error == null) const LoadingBlock(),
          if (next != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Pressable(
                onTap: () => _go(ClientCaseScreen(caseId: next.caseId)),
                scale: 0.985,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.28), blurRadius: 30, offset: const Offset(0, 14))],
                  ),
                  child: Stack(children: [
                    Positioned.fill(child: Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover)),
                    Positioned(right: -26, bottom: -18, child: Opacity(opacity: 0.18, child: Monogram(width: 180))),
                    SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Your next hearing', style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
                          const SizedBox(height: 12),
                          Text(Fmt.relative(next.date), style: AppText.h2.copyWith(color: Colors.white, fontSize: 27)),
                          const SizedBox(height: 4),
                          Text([?next.court, ?next.courtroom].join(' · '), style: AppText.bodySm.copyWith(color: Colors.white.withValues(alpha: 0.75))),
                          const SizedBox(height: 16),
                          Text([next.caseTitle, ?next.purpose].join(' · '), style: AppText.label.copyWith(color: const Color(0xFFE6CD98))),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          if (h != null && h.openRequests > 0) ...[
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                onTap: () => _go(const ConsultationsScreen()),
                child: Row(children: [
                  const IconTile(LucideIcons.calendarClock, bg: AppColors.amberSoft, fg: AppColors.amber, size: 44),
                  const SizedBox(width: 12),
                  Expanded(child: Text(h.openRequests == 1 ? '1 consultation request open' : '${h.openRequests} consultation requests open', style: AppText.titleSm)),
                  const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                ]),
              ),
            ),
          ],
          if (h != null && h.advocates.isNotEmpty) ...[
            SectionHeader(h.advocates.length == 1 ? 'Your advocate' : 'Your advocates'),
            for (final a in h.advocates)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                child: AppCard(
                  onTap: () => _go(AdvocateProfileScreen(advocateId: a.id)),
                  child: Row(children: [
                    Avatar(a.name, size: 48, verified: true, photoUrl: a.photoUrl),
                    const SizedBox(width: 12),
                    Expanded(child: Text(a.name, style: AppText.titleSm)),
                    if (a.chatThreadId != null) CircleIconButton(LucideIcons.messageCircle, onTap: () => _go(ChatScreen(threadId: a.chatThreadId!, title: a.name))),
                  ]),
                ),
              ),
          ],
          if (h != null && h.latestDocuments.isNotEmpty) ...[
            SectionHeader('Shared with you', action: h.documentCount > h.latestDocuments.length ? 'All ${h.documentCount}' : 'All', onAction: () => push(context, const ClientDocumentsScreen())),
            GroupedList(inset: 68, children: [for (final d in h.latestDocuments) ClientDocRow(d: d)]),
          ],
          const SectionHeader('Need urgent or legal help?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              color: AppColors.oxbloodSoft,
              borderColor: AppColors.oxblood.withValues(alpha: 0.25),
              onTap: () => widget.onNavigate(2),
              child: Row(children: [
                const IconTile(LucideIcons.siren, bg: AppColors.oxblood, fg: Colors.white, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Emergency Legal SOS', style: AppText.titleSm.copyWith(color: AppColors.oxblood)),
                    Text('Connect instantly with the nearest verified advocate', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.oxblood),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: () => postClientRequest(context),
              child: Row(children: [
                const IconTile(LucideIcons.filePlus2, bg: AppColors.brassSoft, fg: AppColors.brass, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Post a legal request', style: AppText.titleSm),
                    Text('Up to 3 verified advocates nearby can accept it', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: () => widget.onNavigate(1),
              child: Row(children: [
                const IconTile(LucideIcons.userSearch, bg: AppColors.navySoft, fg: AppColors.navy, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Find a verified advocate', style: AppText.titleSm),
                    Text('Every advocate is checked against the Bar Council roll', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: () => push(context, const UpdatesScreen()),
              child: Row(children: [
                const IconTile(LucideIcons.newspaper, bg: AppColors.greenSoft, fg: AppColors.green, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Legal news, digests & Bare Acts', style: AppText.titleSm),
                    Text('Daily news by state, weekly/monthly/yearly digests, blogs & videos', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
              ]),
            ),
          ),
          const LegalUpdatesSection(),
        ],
      ),
      ),
    );
  }
}

/// Cases shared with me, my open requests and my consultations.
class _ClientCases extends StatefulWidget {
  const _ClientCases();
  @override
  State<_ClientCases> createState() => _ClientCasesState();
}

class _ClientCasesState extends State<_ClientCases> with LiveRefresh {
  List<ClientCase>? cases;
  List<MyOpenRequest> requests = const [];
  List<Consultation> consultations = const [];
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'consultation:updated', 'open_request:updated', 'notification:new', 'connect'}, (_) => _load());
  }

  Future<void> _load() async {
    // Each part stands on its own: one failing keeps the others.
    Future<void> part(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (mounted && cases == null) error = e;
      }
    }

    await Future.wait([
      part(() async {
        final r = (await ClientCaseService.instance.cases(limit: 5)).$1;
        cases = r;
        error = null;
      }),
      part(() async => requests = (await OpenRequestService.instance.mine(limit: 5)).$1),
      part(() async => consultations = [
            ...(await ConsultationService.instance.list(status: 'open', limit: 5)).$1,
            for (final c in (await ConsultationService.instance.list(status: 'accepted', limit: 5)).$1)
              if (!c.started) c,
          ]),
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _go(Widget page) async {
    await push(context, page);
    if (mounted) _load();
  }

  Widget _card(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: w);

  @override
  Widget build(BuildContext context) {
    final list = cases;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: Space.dock),
          children: [
            PageHeading(
              'My cases',
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
              trailing: CircleIconButton(
                LucideIcons.plus,
                onTap: () async {
                  await postClientRequest(context);
                  if (mounted) _load();
                },
              ),
            ),
            const SizedBox(height: Space.lg),
            if (list == null) error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock(),
            if (list != null && list.isEmpty) const EmptyBlock('No cases shared with you', icon: LucideIcons.briefcase, detail: 'When your advocate shares your case, it appears here.'),
            for (final c in list ?? const <ClientCase>[]) _card(ClientCaseCard(c: c, onTap: () => _go(ClientCaseScreen(caseId: c.id)))),
            if (list != null) Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: Align(alignment: Alignment.centerLeft, child: TextLink('All cases', onTap: () => _go(const ClientCasesScreen())))),
            SectionHeader('My requests', action: 'See all', onAction: () => _go(const MyRequestsScreen())),
            if (requests.isEmpty)
              _card(AppCard(
                onTap: () => postClientRequest(context),
                child: Row(children: [
                  const IconTile(LucideIcons.filePlus2, bg: AppColors.brassSoft, fg: AppColors.brass),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Post a request to advocates nearby', style: AppText.titleSm)),
                  const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                ]),
              )),
            for (final r in requests) _card(MyRequestCard(r: r, onTap: () => _go(MyRequestScreen(requestId: r.id, initial: r)))),
            SectionHeader('Consultations', action: 'See all', onAction: () => _go(const ConsultationsScreen())),
            if (consultations.isEmpty) _card(Text('No open consultations.', style: AppText.bodySm)),
            for (final c in consultations) _card(ConsultationCard(c: c, client: true, onTap: () => _go(ConsultationDetailScreen(id: c.id, initial: c)))),
          ],
        ),
      ),
    );
  }
}

class _ClientAccount extends StatelessWidget {
  const _ClientAccount();
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          const PageHeading('Account', padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0)),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              onTap: Session.instance.user == null ? null : () => push(context, const EditProfileScreen()),
              child: Row(children: [
                const MyAvatar(size: 52, fallbackName: 'Kunal Bhosale', showVerified: false),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Session.instance.user?.fullName ?? 'Kunal Bhosale', style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(_contact(Session.instance.user?.phone, Session.instance.user?.email), style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
            ),
          ),
          const SectionHeader('Safety'),
          GroupedList(inset: 52, children: [
            ListRow(leading: const Icon(LucideIcons.heartHandshake, size: 20, color: AppColors.ink2), title: 'Trusted contacts', onTap: () => push(context, const TrustedContactsScreen())),
            ListRow(leading: const Icon(LucideIcons.siren, size: 20, color: AppColors.ink2), title: 'SOS settings', onTap: () => push(context, const SosSettingsScreen())),
            ListRow(leading: const Icon(LucideIcons.history, size: 20, color: AppColors.ink2), title: 'SOS history', onTap: () => push(context, const SosHistoryScreen())),
            ListRow(leading: const Icon(LucideIcons.userCheck, size: 20, color: AppColors.ink2), title: 'Contact requests', onTap: () => push(context, const ContactInvitesScreen())),
          ]),
          const SectionHeader('Appearance'),
          const AppearanceSetting(),
          const SectionHeader('Settings'),
          GroupedList(inset: 52, children: [
            ListRow(leading: const Icon(LucideIcons.bell, size: 20, color: AppColors.ink2), title: 'Notifications', onTap: () => push(context, const NotificationSettingsScreen())),
            ListRow(leading: const Icon(LucideIcons.lock, size: 20, color: AppColors.ink2), title: 'Privacy & blocked users', onTap: () => push(context, const BlockedUsersScreen())),
            ListRow(leading: const Icon(LucideIcons.monitorSmartphone, size: 20, color: AppColors.ink2), title: 'Logged-in devices', onTap: () => push(context, const DevicesScreen())),
            const ListRow(leading: Icon(LucideIcons.circleHelp, size: 20, color: AppColors.ink2), title: 'Help'),
            ListRow(
              leading: const Icon(LucideIcons.repeat, size: 20, color: AppColors.ink2),
              title: 'Switch to advocate view (demo)',
              onTap: () {
                Session.instance.setRole(Role.advocate);
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const AdvocateShell()),
                  (_) => false,
                );
              },
            ),
            ListRow(
              leading: const Icon(LucideIcons.logOut, size: 20, color: AppColors.oxblood),
              title: 'Sign out',
              titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood),
              chevron: false,
              onTap: () => signOut(context),
            ),
            ListRow(
              leading: const Icon(LucideIcons.trash2, size: 20, color: AppColors.oxblood),
              title: 'Delete account',
              titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood),
              onTap: () => push(context, const DeleteAccountScreen()),
            ),
          ]),
        ],
      ),
    );
  }
}

/// `+919822041187` → `+91 98220 41187`; email when there's no phone.
String _contact(String? phone, String? email) {
  if (phone != null && phone.length == 13) return '${phone.substring(0, 3)} ${phone.substring(3, 8)} ${phone.substring(8)}';
  return phone ?? email ?? '+91 98220 41187';
}
