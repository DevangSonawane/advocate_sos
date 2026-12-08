import '../../core/ui.dart';
import '../../state/session.dart';
import 'trusted_contacts_screen.dart';

class SosSettingsScreen extends StatefulWidget {
  const SosSettingsScreen({super.key});
  @override
  State<SosSettingsScreen> createState() => _SosSettingsScreenState();
}

class _SosSettingsScreenState extends State<SosSettingsScreen> {
  final s = Session.instance;
  int countdown = 5;
  bool sms = true;
  bool respond = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('SOS settings'),
          const SectionHeader('Raising an alert'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cancel countdown', style: AppText.titleSm),
                const SizedBox(height: 2),
                Text('Time you have to cancel before the alert is sent', style: AppText.caption),
                const SizedBox(height: Space.md),
                Segmented(items: const ['3 s', '5 s', '10 s'], index: [3, 5, 10].indexOf(countdown), onChanged: (i) => setState(() => countdown = [3, 5, 10][i])),
              ]),
            ),
          ),
          const SizedBox(height: Space.sm),
          GroupedList(children: [
            ListRow(
              title: 'Trusted contacts',
              subtitle: '5 contacts and groups',
              onTap: () => push(context, const TrustedContactsScreen()),
            ),
            ListRow(
              title: 'SMS fallback',
              subtitle: 'Offer an SMS when mobile data is unavailable',
              trailing: AppSwitch(value: sms, onChanged: (v) => setState(() => sms = v)),
            ),
            ListRow(
              title: 'Share live location during SOS',
              subtitle: 'Visible to responders only while active',
              trailing: AppSwitch(value: s.shareLocation, onChanged: (v) => setState(() => s.shareLocation = v)),
            ),
          ]),
          const SectionHeader('Shortcut'),
          GroupedList(children: const [
            ListRow(title: 'Action button', subtitle: 'Press and hold to open SOS countdown', trailing: Pill('On', tone: Tone.green)),
            ListRow(title: 'Back Tap', subtitle: 'Triple-tap the back of your iPhone', trailing: Pill('Off')),
            ListRow(title: 'Lock Screen widget', subtitle: 'Add from the iOS widget gallery', chevron: false),
          ]),
          const SectionHeader('Receiving alerts'),
          GroupedList(children: [
            ListRow(
              title: 'Respond to nearby SOS',
              subtitle: 'Receive alerts from advocates within 10 km',
              trailing: AppSwitch(value: respond, onChanged: (v) => setState(() => respond = v)),
            ),
            ListRow(
              title: 'Critical Alerts',
              subtitle: 'Sound even in Do Not Disturb. Requires iOS permission.',
              trailing: AppSwitch(value: s.criticalAlerts, onChanged: (v) => setState(() => s.criticalAlerts = v)),
            ),
          ]),
        ],
      ),
    );
  }
}
