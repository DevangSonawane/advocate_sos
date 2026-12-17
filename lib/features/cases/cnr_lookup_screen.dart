import '../../core/ui.dart';

class CnrLookupScreen extends StatefulWidget {
  const CnrLookupScreen({super.key});
  @override
  State<CnrLookupScreen> createState() => _CnrLookupScreenState();
}

class _CnrLookupScreenState extends State<CnrLookupScreen> {
  bool searched = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('CNR lookup', subtitle: 'Enter the 16-character Case Number Record printed on any order or cause list.'),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppField(
              label: 'CNR number',
              initial: 'MHPU010011872025',
              mono: true,
              suffix: const Icon(LucideIcons.scanLine, size: 18, color: AppColors.ink3),
              helper: 'Format: state · district · establishment · number · year',
            ),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppButton('Look up', icon: LucideIcons.search, onTap: () => setState(() => searched = true)),
          ),
          if (searched) ...[
            const SectionHeader('Result'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Pill('Pending', tone: Tone.amber, dot: true),
                    const Spacer(),
                    Text('Fetched 2 min ago', style: AppText.caption),
                  ]),
                  const SizedBox(height: 12),
                  Text('State of Maharashtra v. Kunal Bhosale', style: AppText.h3),
                  const SizedBox(height: Space.sm),
                  const KeyValue('Case type', 'Bail Application'),
                  const KeyValue('Filing no.', '1187/2025'),
                  const KeyValue('Court', 'Addl. Sessions Judge, Pune'),
                  const KeyValue('Next date', 'Today · Arguments'),
                  const KeyValue('Last order', 'Notice issued to APP'),
                ]),
              ),
            ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(child: AppButton('Save to diary', icon: LucideIcons.bookmarkPlus, onTap: () => showToast(context, 'Saved to case diary'))),
                const SizedBox(width: Space.sm),
                Expanded(child: AppButton('eCourts', icon: LucideIcons.externalLink, tone: ButtonTone.secondary, onTap: () => showToast(context, 'Opening official eCourts page'))),
              ]),
            ),
            const SizedBox(height: Space.md),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Space.gutter),
              child: NoteBox('Sourced from eCourts. Confirm on the official page.'),
            ),
          ],
          const SectionHeader('Saved CNRs'),
          const GroupedList(children: [
            ListRow(title: 'MHPU020004122024', subtitle: 'Patwardhan v. Patwardhan', titleStyle: null, trailing: Pill('Updated', tone: Tone.green)),
            ListRow(title: 'MHPU030022912025', subtitle: 'Joshi Traders v. Sahil Enterprises', trailing: Pill('No change')),
          ]),
        ],
      ),
    );
  }
}
