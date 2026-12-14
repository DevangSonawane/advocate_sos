import 'account_security.dart';
import 'appearance_setting.dart';
import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../state/session.dart';
import '../client/client_shell.dart';
import '../network/careers_screen.dart' show ResumeScreen;
import '../onboarding/auth_flow.dart';
import '../premium/premium_screen.dart';
import '../sos/sos_history_screen.dart';
import '../sos/sos_settings_screen.dart';
import '../sos/trusted_contacts_screen.dart';
import 'account_widgets.dart';
import 'digital_id_screen.dart';
import 'edit_profile_screen.dart';
import '../../data/api/me_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    MeService.instance.refreshQuietly();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Session.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final me = Mock.me;
    final user = Session.instance.user;
    final name = user?.fullName ?? me.name;
    final status = user?.advocateStatus;
    final advocate = user == null || user.isAdvocate;
    final languages = user == null ? me.languages : user.languages;
    final city = user == null ? me.city : user.city;
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.pencil, onTap: () => push(context, const EditProfileScreen()))]),
      body: RefreshIndicator(
        onRefresh: () => user == null ? Future<void>.value() : MeService.instance.fetch().then((_) {}, onError: (e) {
          if (context.mounted) showToast(context, 'Couldn\'t refresh. Check your connection.', icon: LucideIcons.circleAlert);
        }),
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(children: [
              Pressable(onTap: () => push(context, const EditProfileScreen()), child: const MyAvatar(size: 88, hue: 5)),
              const SizedBox(height: Space.md),
              Text(name, style: AppText.h2),
              const SizedBox(height: 4),
              Text('${me.practice} · ${me.years} yrs', style: AppText.bodySm),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                switch (status) {
                  null || 'verified' => const Pill('Verified', tone: Tone.brass, icon: LucideIcons.badgeCheck),
                  'pending' => const Pill('Verification pending', tone: Tone.amber, icon: LucideIcons.clock),
                  'rejected' => const Pill('Not verified', tone: Tone.red, icon: LucideIcons.circleAlert),
                  'suspended' => const Pill('Suspended', tone: Tone.red, icon: LucideIcons.ban),
                  _ => const Pill('Enrolment not started', tone: Tone.amber, icon: LucideIcons.fileClock),
                },
                const SizedBox(width: 6),
                Pill(me.barAssociation),
              ]),
            ]),
          ),
          const SizedBox(height: Space.lg),
          const EnrolmentBanner(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Row(children: [
                _Stat('${me.cases}', 'Matters'),
                Container(width: 1, height: 30, color: AppColors.line),
                _Stat('${me.responded}', 'SOS responded'),
                Container(width: 1, height: 30, color: AppColors.line),
                const _Stat('218', 'Connections'),
              ]),
            ),
          ),
          if (advocate) const SizedBox(height: Space.sm),
          if (advocate) Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              color: AppColors.navyDeep,
              borderColor: null,
              onTap: () => push(context, const DigitalIdScreen()),
              child: Row(children: [
                const Icon(LucideIcons.idCard, color: AppColors.brass, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Digital Advocate ID', style: AppText.titleSm.copyWith(color: Colors.white)),
                    Text(
                      user == null ? me.enrolment : (user.isVerifiedAdvocate ? 'Tap to show your card and QR code' : 'Issued once you\'re verified'),
                      style: (user == null ? AppText.mono : AppText.caption).copyWith(color: Colors.white60, fontSize: 12),
                    ),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, color: Colors.white54, size: 18),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              color: AppColors.brassSoft,
              borderColor: AppColors.brass.withValues(alpha: 0.25),
              onTap: () => push(context, const PremiumScreen(), fullscreen: true),
              child: Row(children: [
                const Icon(LucideIcons.crown, color: AppColors.brass, size: 20),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Session.instance.premium ? 'Premium active' : 'Upgrade to Premium', style: AppText.titleSm),
                    Text('Video posts, WhatsApp broadcasts, more storage', style: AppText.caption),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, color: AppColors.ink3, size: 18),
              ]),
            ),
          ),
          const SectionHeader('About'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.bio, style: AppText.body.copyWith(color: AppColors.ink)),
                const SizedBox(height: Space.md),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final a in me.areas) Pill(a)]),
                const SizedBox(height: Space.sm),
                const Divider(),
                KeyValue('Court', me.court),
                KeyValue('City', city ?? 'Add your city'),
                KeyValue('Languages', languages.isEmpty ? 'Add languages' : languages.join(', ')),
              ]),
            ),
          ),
          const SectionHeader('Safety'),
          GroupedList(inset: 52, children: [
            ListRow(leading: const Icon(LucideIcons.heartHandshake, size: 20, color: AppColors.ink2), title: 'Trusted contacts', onTap: () => push(context, const TrustedContactsScreen())),
            ListRow(leading: const Icon(LucideIcons.siren, size: 20, color: AppColors.ink2), title: 'SOS settings', onTap: () => push(context, const SosSettingsScreen())),
            ListRow(leading: const Icon(LucideIcons.history, size: 20, color: AppColors.ink2), title: 'SOS history', onTap: () => push(context, const SosHistoryScreen())),
          ]),
          const SectionHeader('Appearance'),
          const AppearanceSetting(),
          const SectionHeader('Account'),
          GroupedList(inset: 52, children: [
            ListRow(leading: const Icon(LucideIcons.fileUser, size: 20, color: AppColors.ink2), title: 'Résumé & visibility', onTap: () => push(context, const ResumeScreen())),
            const ListRow(leading: Icon(LucideIcons.bell, size: 20, color: AppColors.ink2), title: 'Notifications', subtitle: 'Critical Alerts on'),
            const ListRow(leading: Icon(LucideIcons.lock, size: 20, color: AppColors.ink2), title: 'Privacy & blocked members'),
            ListRow(leading: const Icon(LucideIcons.monitorSmartphone, size: 20, color: AppColors.ink2), title: 'Logged-in devices', onTap: () => push(context, const DevicesScreen())),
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
          ]),
        ],
      ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.v, this.l);
  final String v;
  final String l;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(v, style: AppText.numeral(24)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ]),
      );
}
