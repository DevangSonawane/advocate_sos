import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/diary_service.dart';
import '../advocate/home_screen.dart' show QuickTool, ToolBarGrid;
import '../cases/case_form_screen.dart';
import '../cases/cases_screen.dart';
import '../cases/document_vault_screen.dart';
import '../cases/limitation_screen.dart';
import '../cases/pdf_viewer_screen.dart';
import '../courts/courts_screen.dart';
import '../network/proxy_screen.dart';
import 'bar_association_screen.dart';
import 'bare_acts_screen.dart';
import 'diary_widgets.dart';
import 'display_board_screen.dart';
import 'forms_screen.dart';
import 'leads_screen.dart';
import 'notes_screen.dart';
import 'police_admin_screen.dart';
import '../../state/session.dart';

/// Diary (`GET /v1/diary?from&to`): month, week and day views. Only the
/// visible range is fetched (a month grid is at most 42 days; never over 92).
/// Items sit on their `date` (the India day), never on `startsAt`.
class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key, this.standalone = false, this.initialDate, this.highlightId});

  /// Pushed on its own (from a notification) rather than as a shell tab.
  final bool standalone;

  /// `YYYY-MM-DD` to open on, in day view.
  final String? initialDate;

  /// Diary item to highlight (a reminder's event id).
  final String? highlightId;
  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  late int view = widget.initialDate != null ? 2 : 0; // 0 month, 1 week, 2 day
  late DateTime selected = widget.initialDate != null ? Fmt.day(widget.initialDate!) : Fmt.todayIst();
  late DateTime month = DateTime(selected.year, selected.month);

  List<DiaryItem> items = const [];
  String? loadedRange;
  bool loading = false;
  Object? error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_onSession);
    _load();
  }

  /// The Leads badge follows `counts.newLeads`.
  void _onSession() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSession);
    super.dispose();
  }

  /// First and last visible day for the current view.
  (DateTime, DateTime) get _visible {
    switch (view) {
      case 0:
        final first = DateTime(month.year, month.month);
        final start = first.subtract(Duration(days: (first.weekday + 6) % 7));
        final last = DateTime(month.year, month.month + 1, 0);
        final end = last.add(Duration(days: (7 - last.weekday) % 7));
        return (start, end);
      case 1:
        final start = selected.subtract(Duration(days: (selected.weekday + 6) % 7));
        return (start, start.add(const Duration(days: 6)));
      default:
        return (selected, selected);
    }
  }

  Future<void> _load({bool force = false}) async {
    final (s, e) = _visible;
    final from = Fmt.ymd(s), to = Fmt.ymd(e);
    final key = '$from|$to';
    if (!force && key == loadedRange) return;
    final seq = ++_seq;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final got = await DiaryService.instance.range(from: from, to: to);
      if (!mounted || seq != _seq) return;
      setState(() {
        items = got;
        loadedRange = key;
      });
    } catch (err) {
      if (mounted && seq == _seq) setState(() => error = err);
    } finally {
      if (mounted && seq == _seq) setState(() => loading = false);
    }
  }

  /// All-day items first, then by time.
  List<DiaryItem> _on(DateTime d) {
    final ymd = Fmt.ymd(d);
    return items.where((i) => i.on(ymd)).toList()
      ..sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        return a.startsAt.compareTo(b.startsAt);
      });
  }

  void _step(int dir) {
    setState(() {
      switch (view) {
        case 0:
          month = DateTime(month.year, month.month + dir);
          selected = DateTime(month.year, month.month);
        case 1:
          selected = selected.add(Duration(days: 7 * dir));
          month = DateTime(selected.year, selected.month);
        default:
          selected = selected.add(Duration(days: dir));
          month = DateTime(selected.year, selected.month);
      }
    });
    _load();
  }

  void _select(DateTime d) {
    setState(() {
      selected = d;
      if (view == 0 && d.month != month.month) month = DateTime(d.year, d.month);
    });
    _load();
  }

  Future<void> _open(DiaryItem i) async {
    await openDiaryItem(context, i);
    if (mounted) _load(force: true);
  }

  Future<void> _addCase() async {
    await push(context, const CaseFormScreen(), fullscreen: true);
    if (mounted) _load(force: true);
  }

  Future<void> _addReminderFor(DateTime d) async {
    if (await showDiaryEntryForm(context, kind: 'reminder', day: d) != null && mounted) _load(force: true);
  }

  Future<void> _push(Widget page) async {
    await push(context, page);
    if (mounted) _load(force: true);
  }

  String get _heading => switch (view) {
        0 => DateFormat('MMMM y').format(month),
        1 => () {
            final (s, e) = _visible;
            return Fmt.range(Fmt.ymd(s), Fmt.ymd(e));
          }(),
        _ => DateFormat('EEE, d MMM y').format(selected),
      };

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    return widget.standalone ? Scaffold(appBar: const TopBar(), body: body) : body;
  }

  Widget _body(BuildContext context) {
    final today = Fmt.todayIst();
    return SafeArea(
      top: !widget.standalone,
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: widget.standalone ? Space.xxl : Space.dock),
          children: [
            PageHeading(
              'Diary',
              eyebrow: _heading,
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
              trailing: Row(children: [
                CircleIconButton(LucideIcons.chevronLeft, onTap: () => _step(-1)),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.chevronRight, onTap: () => _step(1)),
              ]),
            ),
            const SectionHeader('Quick actions', padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, Space.sm)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: ToolBarGrid(tools: [
                QuickTool(Glyph.addEntry, 'Add case', _addCase, bg: AppColors.navySoft, fg: AppColors.navy),
                QuickTool(Glyph.cases, 'Case Management', () => _push(const CasesScreen()), bg: AppColors.brassSoft, fg: AppColors.brass),
                QuickTool(Glyph.leads, 'Leads', () => _push(const LeadsScreen()), badge: Session.instance.counts.newLeads, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                QuickTool(Glyph.acts, 'Bare Acts', () => push(context, const BareActsScreen()), bg: AppColors.greenSoft, fg: AppColors.green),
                QuickTool(Glyph.notes, 'My Notes', () => _push(const NotesScreen()), bg: AppColors.amberSoft, fg: AppColors.amber),
                QuickTool(Glyph.updates, 'Forms', () => push(context, const FormsScreen()), bg: AppColors.navySoft, fg: AppColors.navy),
                QuickTool(Glyph.pdf, 'PDF Annotator', () => push(context, const PdfAnnotatorScreen()), bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                QuickTool(Glyph.documents, 'My Documents', () => push(context, const DocumentVaultScreen(title: 'My documents')), bg: AppColors.greenSoft, fg: AppColors.green),
                QuickTool(Glyph.limitation, 'Limitation', () => _push(const LimitationScreen()), bg: AppColors.brassSoft, fg: AppColors.brass),
                QuickTool(Glyph.board, 'Roaster', () => push(context, const DisplayBoardScreen()), bg: AppColors.amberSoft, fg: AppColors.amber),
                QuickTool(Glyph.proxy, 'Proxy', () => _push(const ProxyScreen()), bg: AppColors.navySoft, fg: AppColors.navy),
                QuickTool(Glyph.barDirectory, 'Bar Assoc.', () => push(context, const BarAssociationScreen()), bg: AppColors.greenSoft, fg: AppColors.green),
                QuickTool(Glyph.police, 'Police Admin', () => push(context, const PoliceAdminScreen()), bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                QuickTool(Glyph.courts, 'Courts', () => push(context, const CourtsScreen()), bg: AppColors.brassSoft, fg: AppColors.brass),
              ]),
            ),
            const SizedBox(height: Space.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(
                  child: Segmented(
                    items: const ['Month', 'Week', 'Day'],
                    index: view,
                    onChanged: (v) {
                      setState(() {
                        view = v;
                        month = DateTime(selected.year, selected.month);
                      });
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: Space.sm),
                AppButton('Today', compact: true, expand: false, tone: ButtonTone.secondary, onTap: () {
                  setState(() {
                    selected = today;
                    month = DateTime(today.year, today.month);
                  });
                  _load();
                }),
              ]),
            ),
            // The arrows need a visible period (PageHeading hides its eyebrow).
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm),
              child: Text(_heading, style: AppText.title),
            ),
            if (view == 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
                  child: _MonthGrid(month: month, selected: selected, today: today, itemsOn: _on, onSelect: _select),
                ),
              ),
            if (view == 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                  child: Row(children: [
                    for (var k = 0; k < 7; k++)
                      Expanded(
                        child: () {
                          final d = _visible.$1.add(Duration(days: k));
                          return Column(children: [
                            Text(DateFormat('E').format(d).substring(0, 1), style: AppText.overline.copyWith(fontSize: 10.5)),
                            const SizedBox(height: 6),
                            _DayCell(day: d, selected: selected, today: today, items: _on(d), onTap: _select),
                          ]);
                        }(),
                      ),
                  ]),
                ),
              ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Wrap(spacing: 14, runSpacing: 6, children: [
                for (final k in const ['hearing', 'appointment', 'reminder', 'holiday'])
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: diaryColor(k), shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(DiaryItem.kindLabel(k), style: AppText.caption),
                  ]),
              ]),
            ),
            if (error != null) ErrorBlock(error: error!, onRetry: () => _load(force: true)),
            if (loading && loadedRange == null) const LoadingBlock(),
            if (loadedRange != null) ...[
              if (view == 1)
                for (var k = 0; k < 7; k++) _dayList(_visible.$1.add(Duration(days: k)), today, showEmpty: false)
              else
                _dayList(selected, today),
            ],
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Text('Times are India time. Reminders arrive as notifications at the times you set.', style: AppText.caption),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayList(DateTime d, DateTime today, {bool showEmpty = true}) {
    final list = _on(d);
    if (list.isEmpty && !showEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        DateUtils.isSameDay(d, today) ? 'Today' : DateFormat('EEEE, d MMMM').format(d),
        action: 'Add',
        onAction: () {
          setState(() => selected = d);
          _addReminderFor(d);
        },
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: list.isEmpty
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
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Hairline(indent: 84),
                    if (widget.highlightId != null && list[i].id == widget.highlightId)
                      ColoredBox(color: AppColors.navySoft, child: DiaryItemRow(item: list[i], onTap: () => _open(list[i])))
                    else
                      DiaryItemRow(item: list[i], onTap: () => _open(list[i])),
                  ],
                ]),
              ),
      ),
    ]);
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.selected, required this.today, required this.itemsOn, required this.onSelect});
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final List<DiaryItem> Function(DateTime) itemsOn;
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
        for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(d, style: AppText.overline.copyWith(fontSize: 10.5)))),
      ]),
      const SizedBox(height: 10),
      for (var r = 0; r < cells.length / 7; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(
              child: cells[r * 7 + c] == null
                  ? const SizedBox(height: 46)
                  : _DayCell(day: cells[r * 7 + c]!, selected: selected, today: today, items: itemsOn(cells[r * 7 + c]!), onTap: onSelect),
            ),
        ]),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.selected, required this.today, required this.items, required this.onTap});
  final DateTime day;
  final DateTime selected;
  final DateTime today;
  final List<DiaryItem> items;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final d = day;
    final isSel = DateUtils.isSameDay(d, selected);
    final isToday = DateUtils.isSameDay(d, today);
    final holiday = items.any((e) => e.kind == 'holiday') || d.weekday == DateTime.sunday;
    final kinds = items.map((e) => e.kind).toSet().take(3).toList();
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
              Container(width: 4.5, height: 4.5, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: diaryColor(k), shape: BoxShape.circle)),
          ]),
        ]),
      ),
    );
  }
}
