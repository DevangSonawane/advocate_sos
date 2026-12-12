import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart' show Mock;

class Note {
  Note({required this.title, required this.body, required this.edited, this.matter, this.tag = 'General', this.pinned = false, this.checklist = const []});
  String title;
  String body;
  DateTime edited;
  String? matter;
  String tag;
  bool pinned;
  List<(String, bool)> checklist;
}

final List<Note> mockNotes = () {
  final t = Mock.today;
  return [
    Note(
      title: 'Points for arguments · RCS 412',
      body: 'Rely on the 2019 registered gift deed. Plaintiff admits possession since 2011 in para 7 of the plaint. Ask for issue on limitation.',
      matter: 'Patwardhan v. Patwardhan',
      tag: 'Arguments',
      pinned: true,
      edited: t.subtract(const Duration(hours: 3)),
    ),
    Note(
      title: 'Documents to collect',
      body: '',
      matter: 'Shinde · 13B petition',
      tag: 'To-do',
      pinned: true,
      edited: t.subtract(const Duration(hours: 20)),
      checklist: [('Marriage certificate', true), ('Address proof of both parties', false), ('Two photographs each', false), ('Settlement terms draft', false)],
    ),
    Note(
      title: 'Judge prefers short written notes',
      body: 'Court 4: file a 2-page synopsis before oral arguments. Keep citations to 3 max.',
      tag: 'Court',
      edited: t.subtract(const Duration(days: 1)),
    ),
    Note(
      title: 'Call with Rahul Gaikwad',
      body: 'Summons for 18th. Father died intestate in 2022. Uncle claims oral family arrangement. Ask for mutation entries and society share certificate.',
      matter: 'Lead · Property dispute',
      tag: 'Client call',
      edited: t.subtract(const Duration(days: 2)),
    ),
    Note(
      title: 'BNSS 480 vs CrPC 437',
      body: 'Check the transitional provision under BNSS 531 for FIRs registered before 1 July 2024.',
      tag: 'Research',
      edited: t.subtract(const Duration(days: 5)),
    ),
  ];
}();

/// The advocate's private notebook: quick notes, checklists and points for
/// arguments, optionally tied to a matter. Never shared with clients.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  int filter = 0;
  static const _tags = ['All', 'Arguments', 'To-do', 'Client call', 'Court', 'Research'];

  @override
  Widget build(BuildContext context) {
    final visible = mockNotes.where((n) => filter == 0 || n.tag == _tags[filter]).toList();
    final pinned = visible.where((n) => n.pinned).toList();
    final rest = visible.where((n) => !n.pinned).toList();

    return Scaffold(
      appBar: const TopBar(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context, null),
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: const StadiumBorder(),
        icon: const Icon(LucideIcons.notebookPen, size: 18),
        label: Text('New note', style: AppText.label.copyWith(color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          const PageHeading('My notes'),
          const SizedBox(height: Space.md),
          const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Search notes')),
          const SizedBox(height: Space.md),
          ChipRow(labels: _tags, selected: filter, onSelect: (i) => setState(() => filter = i)),
          if (pinned.isNotEmpty) ...[
            const SectionHeader('Pinned'),
            for (final n in pinned) _tile(n),
          ],
          if (rest.isNotEmpty) ...[
            SectionHeader(pinned.isEmpty ? 'Notes' : 'Others'),
            for (final n in rest) _tile(n),
          ],
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Space.gutter),
              child: AppCard(padding: const EdgeInsets.symmetric(vertical: Space.xl), child: Center(child: Text('No notes with this tag', style: AppText.bodySm))),
            ),
          const SizedBox(height: Space.sm),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Notes are private to you and are never shown in the client app.', icon: LucideIcons.lock),
          ),
        ],
      ),
    );
  }

  Widget _tile(Note n) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
        child: AppCard(
          onTap: () => _open(context, n),
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm)),
              if (n.pinned) const Icon(LucideIcons.pin, size: 14, color: AppColors.brass),
            ]),
            const SizedBox(height: 6),
            if (n.checklist.isNotEmpty)
              for (final c in n.checklist.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(children: [
                    Icon(c.$2 ? LucideIcons.squareCheck : LucideIcons.square, size: 14, color: c.$2 ? AppColors.green : AppColors.ink3),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(c.$1,
                          style: AppText.bodySm.copyWith(color: c.$2 ? AppColors.ink3 : AppColors.ink, decoration: c.$2 ? TextDecoration.lineThrough : null)),
                    ),
                  ]),
                )
            else
              Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm),
            const SizedBox(height: 10),
            Row(children: [
              Pill(n.tag, tone: _tone(n.tag)),
              if (n.matter != null) ...[
                const SizedBox(width: 8),
                const Icon(LucideIcons.briefcase, size: 12, color: AppColors.ink3),
                const SizedBox(width: 4),
                Expanded(child: Text(n.matter!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption)),
              ] else
                const Spacer(),
              Text(_when(n.edited), style: AppText.caption),
            ]),
          ]),
        ),
      );

  Future<void> _open(BuildContext context, Note? n) async {
    await push(context, NoteEditorScreen(note: n), fullscreen: n == null);
    if (mounted) setState(() {});
  }
}

Tone _tone(String tag) => switch (tag) {
      'Arguments' => Tone.navy,
      'To-do' => Tone.amber,
      'Client call' => Tone.brass,
      'Court' => Tone.green,
      _ => Tone.neutral,
    };

String _when(DateTime d) {
  final diff = Mock.today.difference(d);
  if (diff.inHours < 24) return DateFormat('h:mm a').format(d);
  if (diff.inDays == 1) return 'Yesterday';
  return DateFormat('d MMM').format(d);
}

/// Write or edit a note.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note});
  final Note? note;
  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final title = TextEditingController(text: widget.note?.title ?? '');
  late final body = TextEditingController(text: widget.note?.body ?? '');
  late bool pinned = widget.note?.pinned ?? false;
  late String tag = widget.note?.tag ?? 'General';
  late String? matter = widget.note?.matter;
  late List<(String, bool)> checklist = [...?widget.note?.checklist];

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  void _save() {
    final n = widget.note;
    if (n != null) {
      n
        ..title = title.text.trim().isEmpty ? 'Untitled' : title.text.trim()
        ..body = body.text
        ..pinned = pinned
        ..tag = tag
        ..matter = matter
        ..checklist = checklist
        ..edited = DateTime.now();
    } else if (title.text.trim().isNotEmpty || body.text.trim().isNotEmpty) {
      mockNotes.insert(
        0,
        Note(title: title.text.trim().isEmpty ? 'Untitled' : title.text.trim(), body: body.text, pinned: pinned, tag: tag, matter: matter, checklist: checklist, edited: DateTime.now()),
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        showBack: false,
        title: widget.note == null ? 'New note' : null,
        actions: [
          CircleIconButton(LucideIcons.pin, color: pinned ? AppColors.brass : AppColors.ink3, onTap: () => setState(() => pinned = !pinned)),
          CircleIconButton(LucideIcons.check, onTap: _save),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          TextField(
            controller: title,
            style: AppText.h2,
            decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Title', hintStyle: AppText.h2.copyWith(color: AppColors.ink4)),
          ),
          const SizedBox(height: Space.sm),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pressable(
              onTap: () => _pickTag(context),
              child: Pill(tag, tone: _tone(tag), icon: LucideIcons.tag),
            ),
            Pressable(
              onTap: () => _pickMatter(context),
              child: Pill(matter ?? 'Link a matter', tone: matter == null ? Tone.neutral : Tone.navy, icon: LucideIcons.briefcase),
            ),
          ]),
          const SizedBox(height: Space.md),
          TextField(
            controller: body,
            maxLines: null,
            minLines: checklist.isEmpty ? 6 : 1,
            style: AppText.body.copyWith(color: AppColors.ink, height: 1.55),
            decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Write a note…', hintStyle: AppText.body.copyWith(color: AppColors.ink4)),
          ),
          if (checklist.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            for (final (i, c) in checklist.indexed)
              Pressable(
                onTap: () => setState(() => checklist[i] = (c.$1, !c.$2)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Icon(c.$2 ? LucideIcons.squareCheck : LucideIcons.square, size: 18, color: c.$2 ? AppColors.green : AppColors.ink3),
                    const SizedBox(width: 10),
                    Expanded(child: Text(c.$1, style: AppText.body.copyWith(color: c.$2 ? AppColors.ink3 : AppColors.ink, decoration: c.$2 ? TextDecoration.lineThrough : null))),
                  ]),
                ),
              ),
          ],
          const SizedBox(height: Space.lg),
          Row(children: [
            _ToolChip(LucideIcons.listChecks, 'Checklist', () => setState(() => checklist.add(('New item', false)))),
            const SizedBox(width: 8),
            _ToolChip(LucideIcons.mic, 'Voice note', () => showToast(context, 'Recording… tap again to stop', icon: LucideIcons.mic)),
            const SizedBox(width: 8),
            _ToolChip(LucideIcons.bellPlus, 'Remind', () => showToast(context, 'Reminder added to diary', icon: LucideIcons.bell)),
          ]),
        ],
      ),
    );
  }

  void _pickTag(BuildContext context) => showAppSheet(
        context,
        title: 'Tag',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in ['General', 'Arguments', 'To-do', 'Client call', 'Court', 'Research'])
              ChoiceChipX(t, selected: t == tag, onTap: () {
                setState(() => tag = t);
                Navigator.of(context).pop();
              }),
          ]),
        ),
      );

  void _pickMatter(BuildContext context) => showAppSheet(
        context,
        title: 'Link a matter',
        child: Flexible(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Space.md), children: [
            ListRow(
              leading: const IconTile(LucideIcons.unlink, size: 36),
              title: 'No matter',
              chevron: false,
              onTap: () {
                setState(() => matter = null);
                Navigator.of(context).pop();
              },
            ),
            for (final c in Mock.cases)
              ListRow(
                leading: const IconTile(LucideIcons.briefcase, size: 36),
                title: c.title,
                subtitle: c.caseNo,
                chevron: false,
                onTap: () {
                  setState(() => matter = c.title);
                  Navigator.of(context).pop();
                },
              ),
          ]),
        ),
      );
}

class _ToolChip extends StatelessWidget {
  const _ToolChip(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: AppColors.ink2),
            const SizedBox(width: 6),
            Text(label, style: AppText.label.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}
