import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';

/// Limitation Period Calculator.
class LimitationScreen extends StatefulWidget {
  const LimitationScreen({super.key});
  @override
  State<LimitationScreen> createState() => _LimitationScreenState();
}

class _LimitationScreenState extends State<LimitationScreen> {
  int rule = 0;
  bool excludeCopy = true;
  bool reviewed = false;

  static const rules = [
    ('Appeal to High Court from decree', 'Limitation Act, Art. 116(a)', 90),
    ('Appeal to District Court from decree', 'Limitation Act, Art. 116(b)', 30),
    ('Revision under BNSS', 'BNSS s.438 (90 days)', 90),
    ('Review of judgment', 'Limitation Act, Art. 124', 30),
  ];

  @override
  Widget build(BuildContext context) {
    final order = Mock.d(-41);
    final days = rules[rule].$3;
    const copyDays = 12;
    final raw = order.add(Duration(days: days + (excludeCopy ? copyDays : 0)));
    // s.4: if the court is closed on the last day, file on reopening.
    var deadline = raw;
    while (deadline.weekday == DateTime.sunday || (deadline.weekday == DateTime.saturday && ((deadline.day - 1) ~/ 7).isOdd)) {
      deadline = deadline.add(const Duration(days: 1));
    }
    final shifted = deadline != raw;
    final left = deadline.difference(Mock.today).inDays;

    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Limitation', eyebrow: 'Calculator', subtitle: 'Work out the last date to file from the date of the order or judgment.'),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(children: [
              SelectField(label: 'Date of judgment / order', value: DateFormat('d MMMM y').format(order), icon: LucideIcons.calendar),
              const SizedBox(height: Space.md),
              SelectField(label: 'Proceeding', value: rules[rule].$1, onTap: () => _pickRule(context)),
            ]),
          ),
          const SizedBox(height: Space.md),
          GroupedList(children: [
            ListRow(
              title: 'Exclude time for certified copy',
              subtitle: 'Applied ${DateFormat('d MMM').format(order.add(const Duration(days: 2)))} · received ${DateFormat('d MMM').format(order.add(const Duration(days: 14)))} ($copyDays days)',
              trailing: AppSwitch(value: excludeCopy, onChanged: (v) => setState(() => excludeCopy = v)),
            ),
            const ListRow(title: 'Court holidays', subtitle: 'If the last day falls on a holiday, the next working day applies', chevron: false, trailing: Pill('Applied', tone: Tone.green)),
          ]),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(color: AppColors.navy, borderRadius: Radii.rXl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LAST DATE TO FILE', style: AppText.overline.copyWith(color: Colors.white54)),
                const SizedBox(height: 10),
                Text(DateFormat('EEEE, d MMMM y').format(deadline), style: AppText.h2.copyWith(color: Colors.white)),
                const SizedBox(height: Space.md),
                Row(children: [
                  Text('$left', style: AppText.numeral(44, color: Colors.white)),
                  const SizedBox(width: 10),
                  Text('days\nremaining', style: AppText.caption.copyWith(color: Colors.white70, height: 1.3)),
                  const Spacer(),
                  Pill(left < 30 ? 'Act soon' : 'On track', tone: left < 30 ? Tone.amber : Tone.green),
                ]),
              ]),
            ),
          ),
          const SectionHeader('How this was calculated'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              child: Column(children: [
                KeyValue('Rule', rules[rule].$2),
                KeyValue('Period', '$days days'),
                KeyValue('Day of order', 'Excluded (s.12(1))'),
                KeyValue('Copy time', excludeCopy ? '+ $copyDays days (s.12(2))' : 'Not excluded'),
                KeyValue('Court closed', shifted ? '${DateFormat('EEE d MMM').format(raw)} → next working day (s.4)' : 'Last day is a working day'),
              ]),
            ),
          ),
          const SizedBox(height: Space.md),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox(
              'Indicative only. Check exceptions before filing.',
              icon: LucideIcons.triangleAlert,
              tone: AppColors.amber,
              bg: AppColors.amberSoft,
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Pressable(
            onTap: () => setState(() => reviewed = !reviewed),
            scale: 0.99,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: reviewed ? AppColors.navy : AppColors.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: reviewed ? AppColors.navy : AppColors.lineStrong, width: 1.4),
                  ),
                  child: reviewed ? const Icon(LucideIcons.check, size: 13, color: Colors.white) : null,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text('I have reviewed this result and any exceptions', style: AppText.bodySm.copyWith(color: AppColors.ink))),
              ]),
            ),
          ),
          AppButton(
            'Set filing reminders',
            icon: LucideIcons.bellPlus,
            onTap: reviewed ? () => showToast(context, 'Reminders set for 15, 7 and 2 days before') : null,
          ),
        ]),
      ),
    );
  }

  void _pickRule(BuildContext context) => showAppSheet(
        context,
        title: 'Proceeding',
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(children: [
            for (var i = 0; i < rules.length; i++)
              ListRow(
                title: rules[i].$1,
                subtitle: '${rules[i].$2} · ${rules[i].$3} days',
                trailing: i == rule ? const Icon(LucideIcons.check, size: 18, color: AppColors.navy) : null,
                chevron: false,
                onTap: () {
                  setState(() => rule = i);
                  Navigator.of(context).pop();
                },
              ),
          ]),
        ),
      );
}
