import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import 'add_case_screen.dart';
import 'case_detail_screen.dart';
import 'cnr_lookup_screen.dart';
import 'document_vault_screen.dart';
import 'limitation_screen.dart';

class CasesScreen extends StatefulWidget {
  const CasesScreen({super.key});
  @override
  State<CasesScreen> createState() => _CasesScreenState();
}

class _CasesScreenState extends State<CasesScreen> {
  int filter = 0;
  static const filters = ['Active', 'This week', 'Criminal', 'Civil', 'Disposed'];

  List<CaseRecord> get visible {
    final weekEnd = Mock.today.add(const Duration(days: 7));
    return Mock.cases.where((c) {
      return switch (filter) {
        0 => !c.disposed,
        1 => c.nextHearing != null && c.nextHearing!.isBefore(weekEnd),
        2 => c.type == CaseType.criminal,
        3 => c.type != CaseType.criminal && !c.disposed,
        _ => c.disposed,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final active = Mock.cases.where((c) => !c.disposed).length;
    final outstanding = Mock.cases.fold<int>(0, (a, c) => a + c.feeTotal - c.feeReceived);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          PageHeading(
            'Case diary',
            eyebrow: '$active active matters',
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            trailing: Row(children: [
              CircleIconButton(LucideIcons.folderLock, onTap: () => push(context, const DocumentVaultScreen())),
              const SizedBox(width: 8),
              Pressable(
                onTap: () => push(context, const AddCaseScreen(), fullscreen: true),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
                  child: const Icon(LucideIcons.plus, size: 19, color: Colors.white),
                ),
              ),
            ]),
          ),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Row(children: [
              const _Metric(value: '4', label: 'Hearings this week', icon: LucideIcons.gavel),
              const SizedBox(width: Space.sm),
              _Metric(value: inr(outstanding), label: 'Fees outstanding', icon: LucideIcons.indianRupee),
            ]),
          ),
          const SizedBox(height: Space.md),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: SearchField(hint: 'Search by party, case no. or CNR'),
          ),
          const SizedBox(height: Space.md),
          ChipRow(labels: filters, selected: filter, onSelect: (i) => setState(() => filter = i)),
          const SizedBox(height: Space.md),
          for (final c in visible)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: CaseCard(c: c),
            ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Space.xxl),
              child: Center(child: Text('No matters here', style: AppText.body)),
            ),
          const SectionHeader('Tools'),
          GroupedList(inset: 68, children: [
            ListRow(
              leading: const IconTile(LucideIcons.fileSearch),
              title: 'CNR lookup',
              subtitle: 'Case status via official eCourts links',
              onTap: () => push(context, const CnrLookupScreen()),
            ),
            ListRow(
              leading: const IconTile(LucideIcons.calculator),
              title: 'Limitation calculator',
              subtitle: 'Deadlines from order or judgment dates',
              onTap: () => push(context, const LimitationScreen()),
            ),
            ListRow(
              leading: const IconTile(LucideIcons.folderLock),
              title: 'Document & evidence vault',
              subtitle: '38 files · 214 MB',
              onTap: () => push(context, const DocumentVaultScreen()),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label, required this.icon});
  final String value;
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 16, color: AppColors.ink3),
            const SizedBox(height: 14),
            Text(value, style: AppText.numeral(26)),
            const SizedBox(height: 4),
            Text(label, style: AppText.caption),
          ]),
        ),
      );
}

class CaseCard extends StatelessWidget {
  const CaseCard({super.key, required this.c, this.clientView = false});
  final CaseRecord c;
  final bool clientView;

  @override
  Widget build(BuildContext context) {
    final next = c.nextHearing;
    return AppCard(
      onTap: () => push(context, CaseDetailScreen(c: c, clientView: clientView)),
      padding: EdgeInsets.zero,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Row(children: [
                  Pill(c.type.label, tone: c.type == CaseType.criminal ? Tone.red : Tone.navy),
                  const SizedBox(width: 6),
                  Flexible(child: Pill(c.stage)),
                ]),
              ),
              const SizedBox(width: 8),
              Text(c.caseNo, style: AppText.caption),
            ]),
            const SizedBox(height: 12),
            Text(c.title, style: AppText.h3.copyWith(fontSize: 19)),
            const SizedBox(height: 4),
            Text(c.court, style: AppText.bodySm),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFFBFAF7),
            border: Border(top: BorderSide(color: AppColors.line)),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.lg)),
          ),
          child: Row(children: [
            Icon(next == null ? LucideIcons.archive : LucideIcons.calendarClock, size: 15, color: AppColors.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                next == null ? 'Disposed' : 'Next: ${relativeDay(next)} · ${DateFormat('h:mm a').format(next)}',
                style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
              ),
            ),
            Text(c.cnr, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.ink3)),
          ]),
        ),
      ]),
    );
  }
}

String relativeDay(DateTime d) {
  final days = DateUtils.dateOnly(d).difference(Mock.today).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days > 1 && days < 7) return DateFormat('EEEE').format(d);
  return DateFormat('d MMM').format(d);
}
