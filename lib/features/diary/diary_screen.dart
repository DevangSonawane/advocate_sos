import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../advocate/home_screen.dart' show AgendaRow, QuickTool, ToolGrid;
import '../cases/case_detail_screen.dart';
import '../cases/limitation_screen.dart';
import 'display_board_screen.dart';
import 'leads_screen.dart';
import 'library_screen.dart';
import 'notes_screen.dart';

class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});
  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  late DateTime selected = Mock.today;
  late DateTime month = DateTime(Mock.today.year, Mock.today.month);

  @override
  Widget build(BuildContext context) {
    final events = Mock.eventsOn(selected);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.dock),
        children: [
          PageHeading(
            'Diary',
            eyebrow: DateFormat('MMMM y').format(month),
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            trailing: Row(children: [
              CircleIconButton(LucideIcons.chevronLeft, onTap: () => setState(() => month = DateTime(month.year, month.month - 1))),
              const SizedBox(width: 8),
              CircleIconButton(LucideIcons.chevronRight, onTap: () => setState(() => month = DateTime(month.year, month.month + 1))),
            ]),
          ),
          const SectionHeader('Quick actions', padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, Space.sm)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
              child: ToolGrid(tools: [
                QuickTool(LucideIcons.calendarPlus, 'Add entry', () => _add(context)),
                QuickTool(LucideIcons.userPlus, 'Leads', () => _open(const LeadsScreen()),
                    badge: mockLeads.where((l) => l.stage == LeadStage.fresh).length),
                QuickTool(LucideIcons.notebookPen, 'My notes', () => _open(const NotesScreen())),
                QuickTool(LucideIcons.calculator, 'Limitation', () => push(context, const LimitationScreen())),
                QuickTool(LucideIcons.monitor, 'Board', () => push(context, const DisplayBoardScreen())),
                QuickTool(LucideIcons.landmark, 'Courts', () => push(context, const LibraryScreen(initial: 3))),
                QuickTool(LucideIcons.contact, 'Bar directory', () => push(context, const LibraryScreen(initial: 2))),
                QuickTool(LucideIcons.bookOpen, 'Acts & forms', () => push(context, const LibraryScreen())),
              ]),
            ),
          ),
          SectionHeader(DateFormat('MMMM y').format(month)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
              child: _MonthGrid(month: month, selected: selected, onSelect: (d) => setState(() => selected = d)),
            ),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Wrap(spacing: 14, runSpacing: 6, children: [
              for (final k in EventKind.values)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: AgendaRow.colorFor(k), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(AgendaRow.labelFor(k), style: AppText.caption),
                ]),
            ]),
          ),
          SectionHeader(
            DateUtils.isSameDay(selected, Mock.today) ? 'Today' : DateFormat('EEEE, d MMMM').format(selected),
            action: 'Add',
            onAction: () => _add(context),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: events.isEmpty
                ? AppCard(
                    padding: const EdgeInsets.symmetric(vertical: Space.xl),
                    child: Center(
                      child: Column(children: [
                        const Icon(LucideIcons.coffee, size: 22, color: AppColors.ink4),
                        const SizedBox(height: 8),
                        Text('Nothing scheduled', style: AppText.bodySm),
                      ]),
                    ),
                  )
                : AppCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < events.length; i++) ...[
                        if (i > 0) const Hairline(indent: 84),
                        AgendaRow(
                          e: events[i],
                          onTap: events[i].caseId == null ? null : () => push(context, CaseDetailScreen(c: Mock.caseById(events[i].caseId!))),
                        ),
                      ],
                    ]),
                  ),
          ),
        ],
      ),
    );
  }

  /// Opens a page and refreshes on return (lead counts may change).
  Future<void> _open(Widget page) async {
    await push(context, page);
    if (mounted) setState(() {});
  }

  void _add(BuildContext context) => showAppSheet(
        context,
        title: 'Add to diary',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const _KindPicker(),
            const SizedBox(height: Space.md),
            const AppField(label: 'Title', hint: 'e.g. Arguments in RCS 412/2024'),
            const SizedBox(height: Space.md),
            const Row(children: [
              Expanded(child: SelectField(label: 'Date', value: 'Tomorrow', icon: LucideIcons.calendar)),
              SizedBox(width: Space.sm),
              Expanded(child: SelectField(label: 'Time', value: '11:00 AM', icon: LucideIcons.clock)),
            ]),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Remind me', value: '1 hour before and the evening before', icon: LucideIcons.bell),
            const SizedBox(height: Space.lg),
            AppButton('Save', onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      );
}

class _KindPicker extends StatefulWidget {
  const _KindPicker();
  @override
  State<_KindPicker> createState() => _KindPickerState();
}

class _KindPickerState extends State<_KindPicker> {
  int i = 0;
  @override
  Widget build(BuildContext context) => Segmented(items: const ['Hearing', 'Meeting', 'Reminder'], index: i, onChanged: (v) => setState(() => i = v));
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.selected, required this.onSelect});
  final DateTime month;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final lead = (first.weekday + 6) % 7; // Monday-first
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final cells = <DateTime?>[...List.filled(lead, null), for (var d = 1; d <= days; d++) DateTime(month.year, month.month, d)];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    return Column(children: [
      Row(children: [
        for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          Expanded(child: Center(child: Text(d, style: AppText.overline.copyWith(fontSize: 10.5)))),
      ]),
      const SizedBox(height: 10),
      for (var r = 0; r < cells.length / 7; r++)
        Row(children: [
          for (var c = 0; c < 7; c++) Expanded(child: _DayCell(day: cells[r * 7 + c], selected: selected, onTap: onSelect)),
        ]),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.selected, required this.onTap});
  final DateTime? day;
  final DateTime selected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    if (day == null) return const SizedBox(height: 46);
    final d = day!;
    final isSel = DateUtils.isSameDay(d, selected);
    final isToday = DateUtils.isSameDay(d, Mock.today);
    final events = Mock.eventsOn(d);
    final holiday = events.any((e) => e.kind == EventKind.holiday) || d.weekday == DateTime.sunday;
    final kinds = events.map((e) => e.kind).toSet().take(3).toList();

    return GestureDetector(
      onTap: () => onTap(d),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 46,
        child: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSel ? AppColors.navy : Colors.transparent,
              shape: BoxShape.circle,
              border: isToday && !isSel ? Border.all(color: AppColors.navy, width: 1.2) : null,
            ),
            child: Text(
              '${d.day}',
              style: AppText.label.copyWith(
                color: isSel ? Colors.white : (holiday ? AppColors.oxblood.withValues(alpha: 0.7) : AppColors.ink),
                fontWeight: isSel || isToday ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final k in kinds)
              Container(
                width: 4.5,
                height: 4.5,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(color: AgendaRow.colorFor(k), shape: BoxShape.circle),
              ),
          ]),
        ]),
      ),
    );
  }
}
