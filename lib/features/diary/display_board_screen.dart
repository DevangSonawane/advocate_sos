import '../../core/ui.dart';

/// Live Courtroom Display Board Tracker.
class DisplayBoardScreen extends StatelessWidget {
  const DisplayBoardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const boards = [
      ('Court Hall 12', 'Addl. Sessions Judge A. R. Joshi', 14, 18, 'Bail Appln. 1187/2025'),
      ('Court Room 4', 'Civil Judge Sr. Div. S. M. Kale', 6, 22, 'RCS 412/2024'),
      ('Court No. 7', 'JMFC P. V. Gokhale', 31, 40, 'SCC 2291/2025'),
    ];
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('Display boards', eyebrow: 'District Court, Pune', subtitle: 'Items now being heard in the courts where you have matters today.'),
          const SizedBox(height: Space.lg),
          for (final b in boards)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: _BoardCard(court: b.$1, judge: b.$2, now: b.$3, mine: b.$4, matter: b.$5),
            ),
          const SizedBox(height: Space.xs),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Live from public court display boards.'),
          ),
          const SectionHeader('Official boards'),
          const GroupedList(children: [
            ListRow(title: 'Bombay High Court', subtitle: 'Principal seat · display board', trailing: Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink3)),
            ListRow(title: 'Supreme Court of India', subtitle: 'Court-wise display board', trailing: Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink3)),
          ]),
        ],
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.court, required this.judge, required this.now, required this.mine, required this.matter});
  final String court;
  final String judge;
  final int now;
  final int mine;
  final String matter;

  @override
  Widget build(BuildContext context) {
    final ahead = mine - now;
    final soon = ahead <= 5;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(court, style: AppText.titleSm),
              Text(judge, style: AppText.caption),
            ]),
          ),
          const Pill('Live', tone: Tone.red, dot: true),
        ]),
        const SizedBox(height: Space.md),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _Num(label: 'Now', value: now),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(LucideIcons.arrowRight, size: 16, color: AppColors.ink4.withValues(alpha: 0.8)),
          ),
          _Num(label: 'Your item', value: mine, highlight: true),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$ahead', style: AppText.numeral(28, color: soon ? AppColors.oxblood : AppColors.ink)),
            Text('items ahead', style: AppText.caption),
          ]),
        ]),
        const SizedBox(height: Space.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: now / mine, minHeight: 4, color: soon ? AppColors.oxblood : AppColors.navy, backgroundColor: AppColors.surfaceSunk),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Text(matter, style: AppText.caption.copyWith(color: AppColors.ink2)),
          const Spacer(),
          Text(soon ? 'Head to court' : 'Alert at 5 items', style: AppText.caption.copyWith(color: soon ? AppColors.oxblood : AppColors.ink3, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, this.highlight = false});
  final String label;
  final int value;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5)),
        const SizedBox(height: 4),
        Text('$value', style: AppText.numeral(34, color: highlight ? AppColors.navy : AppColors.ink)),
      ]);
}
