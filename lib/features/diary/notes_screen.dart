import 'dart:async';

import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/diary_service.dart';
import '../../data/api/note_service.dart';
import '../../data/api/pager.dart';
import 'diary_widgets.dart';
import 'note_editor_screen.dart';

export 'note_editor_screen.dart' show NoteEditorScreen;

/// My notes (guide §13.b): pinned first, then newest edit. Tag chips,
/// pinned filter, optional case filter, search (400 ms; English, Marathi,
/// Hindi), "+" → editor, ⋮ → Recently deleted.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, this.caseId, this.caseTitle});

  /// Only notes linked to this case (Case detail → Notes).
  final String? caseId;
  final String? caseTitle;
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  static final _tags = ['all', 'pinned', ...noteTags.keys];
  int section = 0; // 0 Notes, 1 Calendar & Reminders
  int tag = 0;
  String? query;
  String? forbidden;
  final q = TextEditingController();
  Timer? _debounce;
  int _version = NoteService.instance.version;

  // Calendar & Reminders state
  DateTime selectedDay = Fmt.todayIst();
  DateTime month = DateTime(Fmt.todayIst().year, Fmt.todayIst().month);
  List<DiaryItem> diaryItems = const [];
  bool loadingReminders = false;
  Object? remindersError;

  late final pager = Pager<Note>((c) {
    final t = _tags[tag];
    return NoteService.instance.list(q: query, tag: t == 'all' || t == 'pinned' ? null : t, pinned: t == 'pinned' ? true : null, caseId: widget.caseId, cursor: c);
  });

  @override
  void initState() {
    super.initState();
    pager.addListener(_onPager);
    pager.load(reset: true);
    _loadReminders();
  }

  void _onPager() {
    final e = pager.error;
    if (e is ApiException && e.code == 'FORBIDDEN' && forbidden == null) setState(() => forbidden = 'My notes are for advocates.');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  Future<void> _loadReminders() async {
    setState(() {
      loadingReminders = true;
      remindersError = null;
    });
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    try {
      final got = await DiaryService.instance.range(from: Fmt.ymd(first), to: Fmt.ymd(last));
      if (!mounted) return;
      setState(() => diaryItems = got);
    } catch (e) {
      if (mounted) setState(() => remindersError = e);
    } finally {
      if (mounted) setState(() => loadingReminders = false);
    }
  }

  List<DiaryItem> _remindersOn(DateTime d) {
    final ymd = Fmt.ymd(d);
    return diaryItems.where((i) => i.on(ymd) && (i.kind == 'reminder' || i.noteId != null)).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<void> _addReminder() async {
    final saved = await showDiaryEntryForm(context, kind: 'reminder', day: selectedDay);
    if (saved != null && mounted) _loadReminders();
  }

  void _stepMonth(int dir) {
    setState(() {
      month = DateTime(month.year, month.month + dir);
      selectedDay = DateTime(month.year, month.month);
    });
    _loadReminders();
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final t = v.trim();
      final next = t.isEmpty ? null : t;
      if (next == query) return;
      query = next;
      pager.load(reset: true);
    });
  }

  Future<void> _open([Note? n]) async {
    await push(context, NoteEditorScreen(noteId: n?.id, initial: n, caseId: n == null ? widget.caseId : null, caseTitle: n == null ? widget.caseTitle : null));
    if (NoteService.instance.version != _version) {
      _version = NoteService.instance.version;
      pager.load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (forbidden != null) return Scaffold(appBar: const TopBar(title: 'My notes'), body: EmptyBlock(forbidden!, icon: LucideIcons.lock));
    return Scaffold(
      appBar: TopBar(actions: [
        CircleIconButton(LucideIcons.ellipsis, onTap: () async {
          await push(context, const DeletedNotesScreen());
          pager.load(reset: true);
        }),
        CircleIconButton(LucideIcons.plus, onTap: () => section == 0 ? _open() : _addReminder()),
      ]),
      body: section == 0
          ? ListenableBuilder(
              listenable: pager,
              builder: (context, _) => RefreshIndicator(
                onRefresh: () => pager.load(reset: true),
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 400) pager.more();
                    return false;
                  },
                  child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                    PageHeading('My notes', subtitle: widget.caseTitle == null ? 'Private notes, calendar & reminders' : 'Linked to ${widget.caseTitle}'),
                    const SizedBox(height: Space.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: Segmented(
                        items: const ['Notes', 'Calendar & Reminders'],
                        index: section,
                        onChanged: (i) => setState(() => section = i),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: Row(children: [
                        Expanded(
                          child: AppButton('Add note', icon: LucideIcons.plus, compact: true, onTap: () => _open()),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: AppButton('Add reminder', icon: LucideIcons.bellPlus, compact: true, tone: ButtonTone.secondary, onTap: _addReminder),
                        ),
                      ]),
                    ),
                    const SizedBox(height: Space.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: SearchField(hint: 'Search notes · शोधा', controller: q, onChanged: _query),
                    ),
                    const SizedBox(height: Space.md),
                    ChipRow(
                      labels: [for (final t in _tags) t == 'all' ? 'All' : (t == 'pinned' ? 'Pinned' : noteTagLabel(t))],
                      selected: tag,
                      onSelect: (i) {
                        setState(() => tag = i);
                        pager.load(reset: true);
                      },
                    ),
                    const SizedBox(height: Space.md),
                    if (pager.items.isEmpty && pager.error != null)
                      ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                    else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                      const LoadingBlock()
                    else if (pager.items.isEmpty)
                      EmptyBlock(query != null ? 'No notes match' : 'No notes yet', icon: LucideIcons.stickyNote, detail: query != null ? null : 'Text, checklists and voice notes. Tap Add note to start.')
                    else
                      for (final n in pager.items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: NoteCard(note: n, onTap: () => _open(n))),
                    if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
                  ]),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadReminders,
              child: ListView(
                padding: EdgeInsets.only(bottom: pageBottom(context)),
                children: [
                  PageHeading('My notes', subtitle: widget.caseTitle == null ? 'Private notes, calendar & reminders' : 'Linked to ${widget.caseTitle}'),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Segmented(
                      items: const ['Notes', 'Calendar & Reminders'],
                      index: section,
                      onChanged: (i) => setState(() => section = i),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Row(children: [
                      Expanded(child: AppButton('Add reminder', icon: LucideIcons.bellPlus, compact: true, onTap: _addReminder)),
                      const SizedBox(width: Space.sm),
                      Expanded(child: AppButton('Add note', icon: LucideIcons.plus, compact: true, tone: ButtonTone.secondary, onTap: () => _open())),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm),
                    child: Row(children: [
                      Expanded(child: Text(DateFormat('MMMM y').format(month), style: AppText.title)),
                      CircleIconButton(LucideIcons.chevronLeft, size: 36, onTap: () => _stepMonth(-1)),
                      const SizedBox(width: 8),
                      CircleIconButton(LucideIcons.chevronRight, size: 36, onTap: () => _stepMonth(1)),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
                      child: _RemindersMonthGrid(
                        month: month,
                        selected: selectedDay,
                        itemsOn: _remindersOn,
                        onSelect: (d) => setState(() => selectedDay = d),
                      ),
                    ),
                  ),
                  SectionHeader(
                    DateUtils.isSameDay(selectedDay, Fmt.todayIst()) ? 'Today\'s reminders' : DateFormat('EEEE, d MMMM').format(selectedDay),
                    action: 'Add reminder',
                    onAction: _addReminder,
                  ),
                  if (remindersError != null)
                    ErrorBlock(error: remindersError!, onRetry: _loadReminders)
                  else if (loadingReminders && diaryItems.isEmpty)
                    const LoadingBlock()
                  else ...[
                    Builder(builder: (context) {
                      final dayItems = _remindersOn(selectedDay);
                      if (dayItems.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                          child: EmptyBlock('No reminders on this date', icon: LucideIcons.bell, detail: 'Tap Add reminder to schedule one.'),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(children: [
                            for (var i = 0; i < dayItems.length; i++) ...[
                              if (i > 0) const Hairline(indent: 84),
                              DiaryItemRow(
                                item: dayItems[i],
                                onTap: () async {
                                  await openDiaryItem(context, dayItems[i]);
                                  if (mounted) _loadReminders();
                                },
                              ),
                            ],
                          ]),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
    );
  }
}

class _RemindersMonthGrid extends StatelessWidget {
  const _RemindersMonthGrid({required this.month, required this.selected, required this.itemsOn, required this.onSelect});
  final DateTime month;
  final DateTime selected;
  final List<DiaryItem> Function(DateTime) itemsOn;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = Fmt.todayIst();
    final first = DateTime(month.year, month.month);
    final lead = (first.weekday + 6) % 7;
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
                  ? const SizedBox(height: 44)
                  : () {
                      final d = cells[r * 7 + c]!;
                      final isSel = DateUtils.isSameDay(d, selected);
                      final isToday = DateUtils.isSameDay(d, today);
                      final hasRem = itemsOn(d).isNotEmpty;
                      return GestureDetector(
                        onTap: () => onSelect(d),
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          height: 44,
                          child: Column(children: [
                            Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSel ? AppColors.navy : Colors.transparent,
                                shape: BoxShape.circle,
                                border: isToday && !isSel ? Border.all(color: AppColors.navy, width: 1.2) : null,
                              ),
                              child: Text(
                                '${d.day}',
                                style: AppText.label.copyWith(
                                  color: isSel ? Colors.white : AppColors.ink,
                                  fontWeight: isSel || isToday ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (hasRem) Container(width: 5, height: 5, decoration: const BoxDecoration(color: AppColors.oxblood, shape: BoxShape.circle)),
                          ]),
                        ),
                      );
                    }(),
            ),
        ]),
    ]);
  }
}

/// One note in a list.
class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, this.onTap, this.footer});
  final Note note;
  final VoidCallback? onTap;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final n = note;
    final done = n.checklist.where((c) => c.done).length;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (n.pinned) ...[const Icon(LucideIcons.pin, size: 14, color: AppColors.brass), const SizedBox(width: 6)],
          Expanded(child: Text(n.displayTitle, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Pill(noteTagLabel(n.tag)),
        ]),
        if (n.body.trim().isNotEmpty && n.title.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(n.body.trim(), style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(Fmt.relative(Fmt.ymd(Fmt.toIst(n.editedAt))), style: AppText.caption),
          if (n.checklist.isNotEmpty) _Meta(LucideIcons.squareCheck, '$done/${n.checklist.length}'),
          if (n.voice != null) _Meta(LucideIcons.mic, n.voice!.length),
          if (n.reminderAt != null) _Meta(LucideIcons.bell, Fmt.time(n.reminderAt!)),
          if (n.caseRef != null) _Meta(LucideIcons.briefcase, n.caseRef!.caseNo ?? n.caseRef!.title),
        ]),
        ?footer,
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: AppColors.ink3),
        const SizedBox(width: 4),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Text(text, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
}

/// `GET /v1/notes?deleted=true`: "Deletes forever on …" (IST), Restore.
class DeletedNotesScreen extends StatefulWidget {
  const DeletedNotesScreen({super.key});
  @override
  State<DeletedNotesScreen> createState() => _DeletedNotesScreenState();
}

class _DeletedNotesScreenState extends State<DeletedNotesScreen> {
  final pager = Pager<Note>((c) => NoteService.instance.list(deleted: true, cursor: c));
  final busy = <String>{};

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _restore(Note n) async {
    setState(() => busy.add(n.id));
    try {
      await NoteService.instance.restore(n.id);
      pager.replaceWhere((x) => x.id == n.id, (_) => null);
      if (mounted) showToast(context, 'Note restored.');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        showToast(context, 'This note can no longer be restored.', icon: LucideIcons.circleAlert);
        pager.load(reset: true);
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy.remove(n.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => RefreshIndicator(
            onRefresh: () => pager.load(reset: true),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 300) pager.more();
                return false;
              },
              child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                const PageHeading('Recently deleted', subtitle: 'Deleted notes stay here for 30 days, then they\'re gone for good.'),
                const SizedBox(height: Space.md),
                if (pager.items.isEmpty && pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                  const LoadingBlock()
                else if (pager.items.isEmpty)
                  const EmptyBlock('Nothing deleted', icon: LucideIcons.trash2)
                else
                  for (final n in pager.items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: NoteCard(
                        note: n,
                        footer: Padding(
                          padding: const EdgeInsets.only(top: Space.sm),
                          child: Row(children: [
                            if (n.purgeAt != null) Expanded(child: Text('Deletes forever on ${Fmt.date(Fmt.ymd(Fmt.toIst(n.purgeAt!)))}', style: AppText.caption.copyWith(color: AppColors.oxblood))) else const Spacer(),
                            AppButton('Restore', tone: ButtonTone.secondary, icon: LucideIcons.undo2, compact: true, expand: false, onTap: busy.contains(n.id) ? null : () => _restore(n)),
                          ]),
                        ),
                      ),
                    ),
                if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
              ]),
            ),
          ),
        ),
      );
}
