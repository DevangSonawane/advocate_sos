import '../../core/ui.dart';
import '../../data/mock.dart';
import '../courts/courts_screen.dart';
import '../courts/holidays_screen.dart';

/// Bare Acts, new criminal laws, forms, court links and Bar directory.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.initial = 0});
  final int initial;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late int tab = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('Library'),
          const SizedBox(height: Space.md),
          UnderlineTabs(items: const ['Bare Acts', 'Forms', 'Bar directory', 'Courts'], index: tab, onChanged: (i) => setState(() => tab = i)),
          const SizedBox(height: Space.md),
          ...switch (tab) {
            0 => _acts(),
            1 => _forms(),
            2 => _directory(),
            _ => _courts(),
          },
        ],
      ),
    );
  }

  List<Widget> _acts() {
    final newLaws = Mock.bareActs.where((a) => a.isNew).toList();
    final others = Mock.bareActs.where((a) => !a.isNew).toList();
    return [
      const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Search Acts or sections')),
      const SectionHeader('New criminal laws · in force from 1 July 2024'),
      SizedBox(
        height: 160,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          itemCount: newLaws.length,
          separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
          itemBuilder: (_, i) {
            final a = newLaws[i];
            return Container(
              width: 200,
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(color: AppColors.navy, borderRadius: Radii.rLg),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.short, style: AppText.numeral(28, color: AppColors.brassSoft)),
                const Spacer(),
                Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm.copyWith(color: Colors.white)),
                const SizedBox(height: 4),
                Text('Replaces ${a.replaces} · ${a.sections} s.', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: Colors.white60)),
              ]),
            );
          },
        ),
      ),
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          onTap: () {},
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const IconTile(LucideIcons.arrowLeftRight, bg: AppColors.brassSoft, fg: AppColors.brass),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('IPC → BNS section finder', style: AppText.titleSm),
                Text('e.g. IPC 420 → BNS 318(4)', style: AppText.caption),
              ]),
            ),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
          ]),
        ),
      ),
      const SectionHeader('All Acts'),
      GroupedList(children: [
        for (final a in others) ListRow(title: '${a.name}, ${a.year}', subtitle: '${a.short} · ${a.sections} sections', onTap: () {}),
      ]),
    ];
  }

  List<Widget> _forms() => [
        GroupedList(inset: 68, children: [
          for (final f in Mock.forms)
            ListRow(
              leading: const IconTile(LucideIcons.fileText),
              title: f.$1,
              subtitle: '${f.$2} · ${f.$3}',
              trailing: const Icon(LucideIcons.download, size: 17, color: AppColors.ink3),
            ),
        ]),
      ];

  List<Widget> _directory() => [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: AppCard(
            child: Row(children: [
              const IconTile(LucideIcons.landmark, size: 46, bg: AppColors.navySoft, fg: AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pune Bar Association', style: AppText.titleSm),
                  Text('3,412 members · 1,206 on Advo360', style: AppText.caption),
                ]),
              ),
            ]),
          ),
        ),
        const SectionHeader('Office-bearers'),
        GroupedList(inset: 72, children: [
          for (final p in const [('Adv. Satish Mulik', 'President'), ('Adv. Leena Ghorpade', 'Vice President'), ('Adv. Nitin Bhalerao', 'Secretary'), ('Adv. Farhan Khan', 'Treasurer')])
            ListRow(
              leading: Avatar(p.$1, size: 44, verified: true),
              title: p.$1,
              subtitle: p.$2,
              trailing: const CircleIconButton(LucideIcons.phone, size: 36),
            ),
        ]),
        const SizedBox(height: Space.md),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox('Member details are published only with each member\'s permission.', icon: LucideIcons.lock),
        ),
      ];

  List<Widget> _courts() => [
        GroupedList(inset: 68, children: [
          ListRow(
            leading: const IconTile(LucideIcons.landmark),
            title: 'All courts',
            subtitle: 'Search, official links and each court\'s holidays',
            onTap: () => push(context, const CourtsScreen()),
          ),
          ListRow(
            leading: const IconTile(LucideIcons.calendarX2),
            title: 'Court holidays',
            subtitle: 'National, state and court holidays and vacations',
            onTap: () => push(context, const HolidaysScreen()),
          ),
        ]),
        const SizedBox(height: Space.md),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox('Court lists, links and holidays are being reviewed; some courts may show few links or no holidays yet.'),
        ),
      ];
}
