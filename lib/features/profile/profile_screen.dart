import 'account_security.dart';
import '../notifications/notification_settings_screen.dart';
import 'appearance_setting.dart';
import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../state/session.dart';
import '../cases/credits_screen.dart';
import '../client/client_shell.dart';
import '../consultations/consultations_screen.dart';
import '../network/careers_screen.dart' show ResumeScreen;
import '../onboarding/auth_flow.dart';
import '../premium/premium_screen.dart';
import '../nearby/availability_card.dart';
import '../nearby/blocked_users_screen.dart';
import '../sos/contact_invites_screen.dart';
import '../sos/sos_history_screen.dart';
import '../sos/sos_settings_screen.dart';
import '../sos/trusted_contacts_screen.dart';
import 'account_widgets.dart';
import 'digital_id_screen.dart';
import 'edit_profile_screen.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/me_service.dart';
import '../../data/api/network_service.dart';
import '../network/network_lists.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with LiveRefresh {
  bool cardFailed = false;

  @override
  void initState() {
    super.initState();
    MeService.instance.refreshQuietly();
    _loadCard();
    NetworkService.instance.sync();
    // The connection count changed.
    listenLive(const {'connection:updated'}, (_) => _loadCard());
  }

  /// The advocate card (`GET /v1/advocates/me`). Clients have none.
  Future<void> _loadCard({bool loud = false}) async {
    final user = Session.instance.user;
    if (user == null || !user.isAdvocate) return;
    try {
      await AdvocateService.instance.profile();
      if (mounted) setState(() => cardFailed = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => cardFailed = true);
      if (loud) showToast(context, e.isNetwork ? 'Couldn\'t refresh. Check your connection.' : e.message, icon: LucideIcons.circleAlert);
    }
  }

  Future<void> _refresh() async {
    if (Session.instance.user == null) return;
    await Future.wait([MeService.instance.fetch().then((_) {}, onError: (_) {}), _loadCard(loud: true)]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([Session.instance, AdvocateService.instance.profileVersion, NetworkAccess.instance, NetworkService.instance]), builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final me = Mock.me;
    final user = Session.instance.user;
    final demo = user == null;
    final name = user?.fullName ?? me.name;
    final status = user?.advocateStatus;
    final advocate = demo || user.isAdvocate;
    final card = demo ? null : AdvocateService.instance.cachedProfile;
    final languages = demo ? me.languages : user.languages;
    final city = demo ? me.city : user.city;
    void edit() => push(context, const EditProfileScreen());

    final String subtitle;
    if (demo) {
      subtitle = '${me.practice} · ${me.years} yrs';
    } else if (!advocate) {
      subtitle = city ?? 'Client';
    } else {
      final labels = card?.practiceLabels ?? const <String>[];
      final years = card?.yearsAtBar;
      final parts = [if (labels.isNotEmpty) labels.take(2).join(' & '), if (years != null) years == 1 ? '1 yr at the Bar' : '$years yrs at the Bar'];
      subtitle = parts.isEmpty ? 'Advocate' : parts.join(' · ');
    }
    final barAssociation = demo ? me.barAssociation : card?.barAssociation;
    final bio = demo ? me.bio : card?.bio;
    final areas = demo ? me.areas : card?.practiceLabels ?? const <String>[];
    final (cases, responded, connections) = demo ? (me.cases, me.responded, 218) : (card?.stats.cases ?? 0, card?.stats.sosResponded ?? 0, card?.stats.connections ?? 0);
    final loadingCard = !demo && advocate && card == null && !cardFailed;

    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.pencil, onTap: edit)]),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(
                children: [
                  Pressable(onTap: () => push(context, const EditProfileScreen()), child: const MyAvatar(size: 88, hue: 5)),
                  const SizedBox(height: Space.md),
                  Text(name, style: AppText.h2),
                  const SizedBox(height: 4),
                  Text(subtitle, textAlign: TextAlign.center, style: AppText.bodySm),
                  const SizedBox(height: 10),
                  if (advocate)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        switch (status) {
                          null || 'verified' => const Pill('Verified', tone: Tone.brass, icon: LucideIcons.badgeCheck),
                          'pending' => const Pill('Verification pending', tone: Tone.amber, icon: LucideIcons.clock),
                          'rejected' => const Pill('Not verified', tone: Tone.red, icon: LucideIcons.circleAlert),
                          'suspended' => const Pill('Suspended', tone: Tone.red, icon: LucideIcons.ban),
                          _ => const Pill('Enrolment not started', tone: Tone.amber, icon: LucideIcons.fileClock),
                        },
                        if (barAssociation != null) Pill(barAssociation),
                        if (card?.openToWork ?? false) const Pill('Open to work', tone: Tone.green, dot: true),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            const EnrolmentBanner(),
            if (advocate)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  child: Row(
                    children: [
                      _Stat('$cases', 'Matters'),
                      Container(width: 1, height: 30, color: AppColors.line),
                      _Stat('$responded', 'SOS responded'),
                      Container(width: 1, height: 30, color: AppColors.line),
                      _Stat('$connections', 'Connections', onTap: NetworkAccess.instance.on ? () => push(context, const ConnectionsScreen(initialTab: 1)).then((_) => _loadCard()) : null),
                    ],
                  ),
                ),
              ),
            if (advocate) const SizedBox(height: Space.sm),
            if (advocate)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  color: AppColors.navyDeep,
                  borderColor: null,
                  onTap: () => push(context, const DigitalIdScreen()),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.idCard, color: AppColors.brass, size: 22),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Digital Advocate ID', style: AppText.titleSm.copyWith(color: Colors.white)),
                            Text(
                              user == null ? me.enrolment : (user.isVerifiedAdvocate ? 'Tap to show your card and QR code' : 'Issued once you\'re verified'),
                              style: (user == null ? AppText.mono : AppText.caption).copyWith(color: Colors.white60, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Icon(LucideIcons.chevronRight, color: Colors.white54, size: 18),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                color: AppColors.brassSoft,
                borderColor: AppColors.brass.withValues(alpha: 0.25),
                onTap: () => push(context, const PremiumScreen(), fullscreen: true),
                child: Row(
                  children: [
                    const Icon(LucideIcons.crown, color: AppColors.brass, size: 20),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Session.instance.premium ? 'Premium active' : 'Upgrade to Premium', style: AppText.titleSm),
                          Text('Video posts, WhatsApp broadcasts, more storage', style: AppText.caption),
                        ],
                      ),
                    ),
                    const Icon(LucideIcons.chevronRight, color: AppColors.ink3, size: 18),
                  ],
                ),
              ),
            ),
            const SectionHeader('About'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (loadingCard)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: Space.md),
                        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                      )
                    else if (advocate) ...[
                      if (cardFailed && card == null)
                        Text('Couldn\'t load your profile. Pull down to try again.', style: AppText.bodySm)
                      else if (bio != null)
                        // Plain text; line breaks kept.
                        Text(bio, style: AppText.body.copyWith(color: AppColors.ink))
                      else
                        Pressable(
                          onTap: edit,
                          child: Row(
                            children: [
                              const Icon(LucideIcons.plus, size: 16, color: AppColors.navy),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Add a short About so clients know your practice',
                                  style: AppText.bodySm.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (areas.isNotEmpty) ...[
                        const SizedBox(height: Space.md),
                        Wrap(spacing: 6, runSpacing: 6, children: [for (final a in areas) Pill(a)]),
                      ],
                      const SizedBox(height: Space.sm),
                      const Divider(),
                      KeyValue('Court', demo ? me.court : card?.primaryCourt?.name ?? 'Not set'),
                      KeyValue('Chamber', demo ? 'Chamber 214, Bar Room, District Court' : card?.chamberAddress ?? 'Not set'),
                    ],
                    KeyValue('City', city ?? 'Add your city'),
                    KeyValue('Languages', languages.isEmpty ? 'Add languages' : languages.join(', ')),
                  ],
                ),
              ),
            ),
            if (advocate && NetworkAccess.instance.on) ...[
              const SectionHeader('Network'),
              GroupedList(
                inset: 52,
                children: [
                  ListRow(
                    leading: const Icon(LucideIcons.messageSquareText, size: 20, color: AppColors.ink2),
                    title: 'My posts',
                    onTap: () => push(context, UserPostsScreen.mine()),
                  ),
                  VerifiedGate(
                    child: ListRow(
                      leading: const Icon(LucideIcons.bookmark, size: 20, color: AppColors.ink2),
                      title: 'Saved posts',
                      onTap: () => push(context, const SavedPostsScreen()),
                    ),
                  ),
                  VerifiedGate(
                    child: ListRow(
                      leading: const Icon(LucideIcons.users, size: 20, color: AppColors.ink2),
                      title: 'Connections',
                      subtitle: switch (NetworkService.instance.incoming) { 0 => null, 1 => '1 request waiting', final n => '$n requests waiting' },
                      onTap: () => push(context, const ConnectionsScreen()).then((_) => _loadCard()),
                    ),
                  ),
                  ListRow(
                    leading: const Icon(LucideIcons.userCheck, size: 20, color: AppColors.ink2),
                    title: 'Followers',
                    onTap: () => push(context, PeopleScreen.followers(userId: NetworkService.myId)),
                  ),
                  ListRow(
                    leading: const Icon(LucideIcons.userPlus, size: 20, color: AppColors.ink2),
                    title: 'Following',
                    onTap: () => push(context, PeopleScreen.following(userId: NetworkService.myId)),
                  ),
                ],
              ),
            ],
            const SectionHeader('Safety'),
            GroupedList(
              inset: 52,
              children: [
                ListRow(
                  leading: const Icon(LucideIcons.heartHandshake, size: 20, color: AppColors.ink2),
                  title: 'Trusted contacts',
                  onTap: () => push(context, const TrustedContactsScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.siren, size: 20, color: AppColors.ink2),
                  title: 'SOS settings',
                  onTap: () => push(context, const SosSettingsScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.history, size: 20, color: AppColors.ink2),
                  title: 'SOS history',
                  onTap: () => push(context, const SosHistoryScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.userCheck, size: 20, color: AppColors.ink2),
                  title: 'Contact requests',
                  onTap: () => push(context, const ContactInvitesScreen()),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            const AvailabilityCard(),
            const SectionHeader('Appearance'),
            const AppearanceSetting(),
            const SectionHeader('Account'),
            GroupedList(
              inset: 52,
              children: [
                ListRow(
                  leading: const Icon(LucideIcons.calendarCheck, size: 20, color: AppColors.ink2),
                  title: 'Consultations',
                  onTap: () => push(context, const ConsultationsScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.coins, size: 20, color: AppColors.ink2),
                  title: 'Credits',
                  onTap: () => push(context, const CreditsScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.fileUser, size: 20, color: AppColors.ink2),
                  title: 'Résumé & visibility',
                  onTap: () => push(context, const ResumeScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.bell, size: 20, color: AppColors.ink2),
                  title: 'Notifications',
                  subtitle: 'Reminders, account alerts, lock screen',
                  onTap: () => push(context, const NotificationSettingsScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.lock, size: 20, color: AppColors.ink2),
                  title: 'Privacy & blocked members',
                  onTap: () => push(context, const BlockedUsersScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.monitorSmartphone, size: 20, color: AppColors.ink2),
                  title: 'Logged-in devices',
                  onTap: () => push(context, const DevicesScreen()),
                ),
                ListRow(
                  leading: const Icon(LucideIcons.repeat, size: 20, color: AppColors.ink2),
                  title: 'Preview client experience',
                  onTap: () {
                    Session.instance.setRole(Role.client);
                    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ClientShell()), (_) => false);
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
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.v, this.l, {this.onTap});
  final String v;
  final String l;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Pressable(
      onTap: onTap,
      child: Column(
        children: [
          Text(v, style: AppText.numeral(24)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ],
      ),
    ),
  );
}
