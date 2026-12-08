import '../../core/ui.dart';
import '../../data/mock.dart';

class TrustedContactsScreen extends StatelessWidget {
  const TrustedContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<int>>{};
    for (var i = 0; i < Mock.trustedContacts.length; i++) {
      groups.putIfAbsent(Mock.trustedContacts[i].group, () => []).add(i);
    }
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.plus, onTap: () => _add(context))]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Trusted contacts', subtitle: 'Notified the moment you raise an SOS, before nearby advocates accept.'),
          for (final g in groups.entries) ...[
            SectionHeader(g.key),
            GroupedList(inset: 68, children: [
              for (final i in g.value)
                ListRow(
                  leading: Mock.trustedContacts[i].phone == 'Group alert'
                      ? const IconTile(LucideIcons.users, size: 44, radius: 22)
                      : Avatar(Mock.trustedContacts[i].name, size: 44),
                  title: Mock.trustedContacts[i].name,
                  subtitle: '${Mock.trustedContacts[i].relation} · ${Mock.trustedContacts[i].phone}',
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (Mock.trustedContacts[i].sms) const Pill('SMS'),
                    const SizedBox(width: 6),
                    const Pill('Push', tone: Tone.navy),
                  ]),
                ),
            ]),
          ],
          const SizedBox(height: Space.lg),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Bar office-bearers are alerted after 10 min.', icon: LucideIcons.landmark),
          ),
        ],
      ),
    );
  }

  void _add(BuildContext context) => showAppSheet(
        context,
        title: 'Add trusted contact',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AppField(label: 'Name', hint: 'Full name'),
            const SizedBox(height: Space.md),
            const AppField(label: 'Mobile', hint: '+91', keyboard: TextInputType.phone),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Relationship', value: 'Family'),
            const SizedBox(height: Space.lg),
            AppButton('Add contact', onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      );
}
