import '../../core/ui.dart';
import '../../data/api/sos_service.dart';
import '../../state/session.dart';
import '../nearby/availability_card.dart';
import 'contact_invites_screen.dart';
import 'sos_history_screen.dart';
import 'sos_widgets.dart';
import 'trusted_contacts_screen.dart';

/// SOS settings (guide §11.d settings). Clients: countdown, default
/// category, live location, contacts. Advocates: the one Available switch
/// (there is no separate SOS switch). Both: emergency numbers, invites,
/// history. `smsFallback`, `criticalAlerts`, `notifyBarAssociation` are
/// saved but do nothing yet, so they're marked "Coming soon".
class SosSettingsScreen extends StatefulWidget {
  const SosSettingsScreen({super.key});
  @override
  State<SosSettingsScreen> createState() => _SosSettingsScreenState();
}

class _SosSettingsScreenState extends State<SosSettingsScreen> {
  SosSettings? s;
  Object? error;
  int? contacts;
  bool saving = false;

  bool get client => Session.instance.role == Role.client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    SosService.instance.emergencyNumbers();
    if (!client) return;
    try {
      final r = await SosService.instance.settings();
      if (mounted) setState(() => s = r);
      final c = await SosService.instance.contacts();
      if (mounted) setState(() => contacts = c.length);
    } catch (e) {
      if (mounted && s == null) setState(() => error = e);
    }
  }

  Future<void> _save(Map<String, Object?> fields) async {
    setState(() => saving = true);
    try {
      final r = await SosService.instance.saveSettings(fields);
      if (mounted) setState(() => s = r);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(actions: [Padding(padding: EdgeInsets.only(right: Space.gutter), child: Call112Button(compact: true))]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            const PageHeading('SOS settings'),
            if (client) ..._clientSections(context) else ..._advocateSections(context),
            const SectionHeader('Everyone'),
            GroupedList(children: [
              ListRow(title: 'Emergency numbers', subtitle: 'Police, women\'s helpline, ambulance', leading: const Icon(LucideIcons.shieldAlert, size: 18, color: AppColors.oxblood), onTap: () => showEmergencyNumbers(context)),
              ListRow(title: 'Contact requests', subtitle: 'People who asked you to be their trusted contact', leading: const Icon(LucideIcons.heartHandshake, size: 18, color: AppColors.ink2), onTap: () => push(context, const ContactInvitesScreen())),
              ListRow(title: 'SOS history', leading: const Icon(LucideIcons.history, size: 18, color: AppColors.ink2), onTap: () => push(context, const SosHistoryScreen())),
            ]),
          ],
        ),
      ),
    );
  }

  List<Widget> _advocateSections(BuildContext context) => [
        const SectionHeader('Receiving alerts'),
        const AvailabilityCard(),
        const SizedBox(height: Space.sm),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox('One switch controls both Nearby and SOS alerts. Alerts reach verified, available advocates with a live location from the last 30 minutes, widening from 2 to 5 to 10 km.'),
        ),
        if (Session.instance.user?.advocateStatus != 'verified') ...[
          const SizedBox(height: Space.sm),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: WarningBox('Only verified advocates can respond to SOS alerts. You\'ll get the Available switch once your enrolment is verified.'),
          ),
        ],
        const SizedBox(height: Space.sm),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox('Advocates respond to SOS alerts. Only clients can raise one.', icon: LucideIcons.info),
        ),
      ];

  List<Widget> _clientSections(BuildContext context) {
    final x = s;
    if (x == null) {
      return [error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()];
    }
    const steps = [3, 5, 8, 10, 15];
    return [
      if (x.suspended || x.coolingDown) ...[
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox(
            x.suspended ? 'SOS is suspended for this account after confirmed false alerts. In an emergency, call 112.' : 'SOS is paused until ${Fmt.time(x.cooldownUntil!)} after a confirmed false alert.',
            icon: LucideIcons.circleAlert,
            tone: AppColors.oxblood,
            bg: AppColors.oxbloodSoft,
          ),
        ),
      ],
      const SectionHeader('Raising an alert'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cancel countdown', style: AppText.titleSm),
            const SizedBox(height: 2),
            Text('Time you have to cancel before the alert goes out', style: AppText.caption),
            const SizedBox(height: Space.md),
            Segmented(
              items: [for (final v in steps) '$v s'],
              index: steps.contains(x.countdownSec) ? steps.indexOf(x.countdownSec) : 1,
              onChanged: saving ? (_) {} : (i) => _save({'countdownSec': steps[i]}),
            ),
            const SizedBox(height: Space.lg),
            Text('Default category', style: AppText.titleSm),
            const SizedBox(height: 2),
            Text('You can change it on the SOS screen before you press', style: AppText.caption),
            const SizedBox(height: Space.md),
            Segmented(
              items: const ['A · Danger', 'B · Legal help'],
              index: x.defaultCategory == 'B' ? 1 : 0,
              onChanged: saving ? (_) {} : (i) => _save({'defaultCategory': i == 0 ? 'A' : 'B'}),
            ),
          ]),
        ),
      ),
      const SizedBox(height: Space.sm),
      GroupedList(children: [
        ListRow(
          title: 'Trusted contacts',
          subtitle: contacts == null ? 'Up to 10 people' : '$contacts of 10 added',
          onTap: () async {
            await push(context, const TrustedContactsScreen());
            _load();
          },
        ),
        ListRow(
          title: 'Share live location during SOS',
          subtitle: 'With accepted advocates and confirmed contacts, only while it\'s open',
          trailing: AppSwitch(value: x.shareLiveLocation, onChanged: saving ? (_) {} : (v) => _save({'shareLiveLocation': v})),
        ),
      ]),
      const SectionHeader('Coming soon'),
      GroupedList(children: [
        ListRow(title: 'SMS fallback', subtitle: 'SMS to contacts when there is no data', trailing: AppSwitch(value: x.smsFallback, onChanged: saving ? (_) {} : (v) => _save({'smsFallback': v}))),
        ListRow(title: 'Critical alerts', subtitle: 'Sound even in Do Not Disturb (iOS, waiting for Apple)', trailing: AppSwitch(value: x.criticalAlerts, onChanged: saving ? (_) {} : (v) => _save({'criticalAlerts': v}))),
        ListRow(title: 'Notify the bar association', subtitle: 'Office-bearers after 10 minutes', trailing: AppSwitch(value: x.notifyBarAssociation, onChanged: saving ? (_) {} : (v) => _save({'notifyBarAssociation': v}))),
      ]),
    ];
  }
}
