import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/note_service.dart';
import '../../data/api/pager.dart';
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
  int tag = 0;
  String? query;
  String? forbidden;
  final q = TextEditingController();
  Timer? _debounce;
  int _version = NoteService.instance.version;

  late final pager = Pager<Note>((c) {
    final t = _tags[tag];
    return NoteService.instance.list(q: query, tag: t == 'all' || t == 'pinned' ? null : t, pinned: t == 'pinned' ? true : null, caseId: widget.caseId, cursor: c);
  });

  @override
  void initState() {
    super.initState();
    pager.addListener(_onPager);
    pager.load(reset: true);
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
        const SizedBox(width: 8),
        CircleIconButton(LucideIcons.plus, onTap: () => _open()),
        const SizedBox(width: Space.gutter),
      ]),
      body: ListenableBuilder(
        listenable: pager,
        builder: (context, _) => RefreshIndicator(
          onRefresh: () => pager.load(reset: true),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 400) pager.more();
              return false;
            },
            child: ListView(padding: const EdgeInsets.only(bottom: Space.xxl), children: [
              PageHeading('My notes', subtitle: widget.caseTitle == null ? 'Private to you' : 'Linked to ${widget.caseTitle}'),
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
                EmptyBlock(query != null ? 'No notes match' : 'No notes yet', icon: LucideIcons.stickyNote, detail: query != null ? null : 'Text, checklists and voice notes. Tap + to start.')
              else
                for (final n in pager.items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: NoteCard(note: n, onTap: () => _open(n))),
              if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
            ]),
          ),
        ),
      ),
    );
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
              child: ListView(padding: const EdgeInsets.only(bottom: Space.xxl), children: [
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
