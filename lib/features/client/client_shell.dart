import '../profile/account_security.dart';
import '../profile/appearance_setting.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/client_lead_service.dart';
import '../../services/live_updates.dart';
import '../notifications/notification_settings_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/account_widgets.dart';
import '../profile/edit_profile_screen.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import '../cases/cases_screen.dart' show relativeDay;
import 'client_case_screen.dart';
import 'create_lead_screen.dart';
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

/// Demo threads until Module 10 chat is wired to the API.
const clientThreads = [
  ChatThread('Adv. Meera Kulkarni', 'Yes. It is listed as item 18 in Hall 12…', '9:04', unread: 1, subtitle: 'Your advocate'),
  ChatThread('Adv. Vikram Patil', 'Request received. I can see you on Friday.', 'Mon', subtitle: 'Consultation request'),
];

class ClientHome extends StatelessWidget {
  const ClientHome({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final c = Mock.cases.first;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            child: Row(children: [
              const Avatar('Kunal Bhosale', size: 46, hue: 3),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Welcome back', style: AppText.caption.copyWith(fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('Kunal Bhosale', style: AppText.title.copyWith(fontSize: 18)),
                ]),
              ),
              CircleIconButton(LucideIcons.messageCircle, size: 44, onTap: () => push(context, const MessagesScreen(threads: clientThreads))),
              const SizedBox(width: 8),
              // Bell badge: unread count (hidden at 0); the demo keeps its dot.
              ListenableBuilder(
                listenable: Session.instance,
                builder: (_, _) => CircleIconButton(
                  LucideIcons.bell,
                  size: 44,
                  badge: Session.instance.user == null || Session.instance.counts.notifications > 0,
                  onTap: () => push(context, const NotificationsScreen()),
                ),
              ),
            ]),
          ),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Pressable(
              onTap: () => push(context, ClientCaseScreen(c: c, clientView: true)),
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
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Your next hearing', style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.6), fontSize: 13)),
                      const SizedBox(height: 12),
                      Text('${relativeDay(c.nextHearing!)}, ${DateFormat('h:mm a').format(c.nextHearing!)}', style: AppText.h2.copyWith(color: Colors.white, fontSize: 27)),
                      const SizedBox(height: 4),
                      Text('${c.court} · ${c.courtroom}', style: AppText.bodySm.copyWith(color: Colors.white.withValues(alpha: 0.65))),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(LucideIcons.clock, size: 13, color: Color(0xFFE6CD98)),
                          const SizedBox(width: 6),
                          Text('Reach by 10:45 AM', style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SectionHeader('Your advocate'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Row(children: [
                const Avatar('Meera Kulkarni', size: 48, verified: true, hue: 5),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Mock.me.name, style: AppText.titleSm),
                    Text('Criminal & Civil · Pune District Court', style: AppText.caption),
                  ]),
                ),
                CircleIconButton(
                  LucideIcons.messageCircle,
                  onTap: () => push(context, const ChatScreen(thread: ChatThread('Adv. Meera Kulkarni', '', '', subtitle: 'Your advocate'))),
                ),
                const SizedBox(width: 8),
                const CircleIconButton(LucideIcons.phone),
              ]),
            ),
          ),
          SectionHeader('Shared with you', action: 'All', onAction: () => onNavigate(3)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (final (i, d) in c.docs.where((d) => d.access == DocAccess.client).indexed) ...[
                  if (i > 0) const Hairline(indent: 68),
                  ListRow(
                    leading: const IconTile(LucideIcons.fileText, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                    title: d.name,
                    subtitle: '${d.pages} pages · shared ${DateFormat('d MMM').format(d.date)}',
                    onTap: () => push(context, ClientCaseScreen(c: c, clientView: true, initialTab: 2)),
                  ),
                ],
              ]),
            ),
          ),
          const SectionHeader('Need urgent or legal help?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              color: AppColors.oxbloodSoft,
              borderColor: AppColors.oxblood.withValues(alpha: 0.25),
              onTap: () => onNavigate(2),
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
              onTap: () => push(context, const CreateLeadScreen(), fullscreen: true),
              child: Row(children: [
                const IconTile(LucideIcons.filePlus2, bg: AppColors.brassSoft, fg: AppColors.brass, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Post a legal request', style: AppText.titleSm),
                    Text('Describe your case so nearby advocates can accept & help', style: AppText.caption),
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
              onTap: () => onNavigate(1),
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
        ],
      ),
    );
  }
}

class _ClientCases extends StatelessWidget {
  const _ClientCases();
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: ClientLeadService.instance,
        builder: (context, _) {
          final posted = ClientLeadService.instance.mineAsClient;
          return ListView(
            padding: const EdgeInsets.only(bottom: Space.dock),
            children: [
              PageHeading(
                'My cases',
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
                trailing: CircleIconButton(
                  LucideIcons.plus,
                  onTap: () => push(context, const CreateLeadScreen(), fullscreen: true),
                ),
              ),
              const SizedBox(height: Space.lg),
              Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: ClientCaseCard(c: Mock.cases.first, clientView: true)),
              SectionHeader('Requests', action: 'Post request', onAction: () => push(context, const CreateLeadScreen(), fullscreen: true)),
              for (final req in posted)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: AppCard(
                    child: Row(children: [
                      const IconTile(LucideIcons.fileText, bg: AppColors.navySoft, fg: AppColors.navy),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(req.title, style: AppText.titleSm),
                          Text('${req.matterType} · ${req.area}', style: AppText.caption),
                        ]),
                      ),
                      Pill(
                        req.state == ClientLeadState.accepted ? 'Accepted' : 'Open nearby',
                        tone: req.state == ClientLeadState.accepted ? Tone.green : Tone.brass,
                      ),
                    ]),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  child: Row(children: [
                    Avatar(Mock.advocates[2].name, size: 40, verified: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Property consultation', style: AppText.titleSm),
                        Text('${Mock.advocates[2].name} · sent Monday', style: AppText.caption),
                      ]),
                    ),
                    const Pill('Accepted', tone: Tone.green),
                  ]),
                ),
              ),
              const SizedBox(height: Space.md),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                child: NoteBox('Shared by your advocate. Notes stay private.', icon: LucideIcons.lock),
              ),
            ],
          );
        },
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
