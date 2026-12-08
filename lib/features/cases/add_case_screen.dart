import '../../core/ui.dart';

class AddCaseScreen extends StatefulWidget {
  const AddCaseScreen({super.key});
  @override
  State<AddCaseScreen> createState() => _AddCaseScreenState();
}

class _AddCaseScreenState extends State<AddCaseScreen> {
  int type = 0;
  bool share = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        title: 'New matter',
        showBack: false,
        actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          AppCard(
            onTap: () {},
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const IconTile(LucideIcons.fileSearch, bg: AppColors.navySoft, fg: AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Start from a CNR number', style: AppText.titleSm),
                  Text('We\'ll fill court and party details', style: AppText.caption),
                ]),
              ),
              const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
            ]),
          ),
          const SizedBox(height: Space.xl),
          Text('Type', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, t) in ['Criminal', 'Civil', 'Property', 'Family', 'Consumer', 'Labour'].indexed)
              ChoiceChipX(t, selected: i == type, onTap: () => setState(() => type = i)),
          ]),
          const SizedBox(height: Space.lg),
          const AppField(label: 'Case title', hint: 'e.g. Sharma v. State of Maharashtra'),
          const SizedBox(height: Space.md),
          const Row(children: [
            Expanded(child: AppField(label: 'Case no.', hint: 'RCS 101/2026')),
            SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'CNR', hint: '16 characters', mono: true)),
          ]),
          const SizedBox(height: Space.md),
          const SelectField(label: 'Court', value: 'Select court', leading: LucideIcons.landmark),
          const SizedBox(height: Space.md),
          const Row(children: [
            Expanded(child: SelectField(label: 'Next hearing', value: 'Pick date', icon: LucideIcons.calendar)),
            SizedBox(width: Space.sm),
            Expanded(child: SelectField(label: 'Time', value: '11:00 AM', icon: LucideIcons.clock)),
          ]),
          const SizedBox(height: Space.xl),
          Text('Client', style: AppText.title),
          const SizedBox(height: Space.md),
          const AppField(label: 'Client name', hint: 'Full name'),
          const SizedBox(height: Space.md),
          const AppField(label: 'Mobile', hint: '+91', keyboard: TextInputType.phone),
          const SizedBox(height: Space.md),
          AppCard(
            padding: const EdgeInsets.fromLTRB(Space.md, 6, 6, 6),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Invite client to AdvocateSOS', style: AppText.titleSm),
                  Text('They\'ll see hearings and shared documents only', style: AppText.caption),
                ]),
              ),
              AppSwitch(value: share, onChanged: (v) => setState(() => share = v)),
            ]),
          ),
          const SizedBox(height: Space.md),
          const AppField(label: 'Professional fee', hint: '0', prefix: Text('₹')),
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton('Save matter', onTap: () => Navigator.of(context).pop())),
    );
  }
}
