import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show CaseInfo;
import '../../data/api/file_service.dart';
import '../../data/api/note_service.dart';
import '../cases/case_detail_screen.dart';
import '../cases/case_picker.dart';
import 'notes_screen.dart';

/// Note editor (guide §13.b "Note editor", §13.h). Text, checklist and one
/// voice note. Saves on back / pause and 2 s after typing stops (never per
/// key), always with `ifEditedAt`; a 409 asks **Keep theirs / Keep mine**.
/// Pin and reminder aren't content edits. A new note is created with one
/// stable Idempotency-Key, and an empty one is discarded silently.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.noteId, this.initial, this.caseId, this.caseTitle});

  /// null = a new note.
  final String? noteId;
  final Note? initial;

  /// Link a new note to this case.
  final String? caseId;
  final String? caseTitle;
  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _Item {
  _Item(this.id, String text, this.done) : c = TextEditingController(text: text);
  final String id;
  final TextEditingController c;
  bool done;
}

class _NoteEditorScreenState extends State<NoteEditorScreen> with WidgetsBindingObserver {
  late String? id = widget.noteId;
  Note? note;
  bool loading = false;
  bool gone = false;
  Object? error;

  final title = TextEditingController();
  final body = TextEditingController();
  String tag = 'general';
  NoteCaseRef? caseRef;
  final items = <_Item>[];

  bool dirty = false;
  bool saving = false;
  Future<void>? _inFlight;
  Timer? _autosave;
  final _createKey = const Uuid().v4();

  // Voice
  final _player = AudioPlayer();
  bool playing = false;
  bool voiceBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _player.playerStateStream.listen((s) {
      final p = s.playing && s.processingState != ProcessingState.completed;
      if (mounted && p != playing) setState(() => playing = p);
    });
    if (widget.initial != null) _apply(widget.initial!);
    if (id != null) {
      _load();
    } else if (widget.caseId != null) {
      caseRef = NoteCaseRef(id: widget.caseId!, title: widget.caseTitle ?? 'Case');
    }
    title.addListener(_changed);
    body.addListener(_changed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    _player.dispose();
    title.dispose();
    body.dispose();
    for (final i in items) {
      i.c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) _save();
  }

  void _apply(Note n) {
    note = n;
    id = n.id;
    _setText(title, n.title);
    _setText(body, n.body);
    tag = n.tag;
    caseRef = n.caseRef;
    for (final i in items) {
      i.c.dispose();
    }
    items
      ..clear()
      ..addAll([for (final c in n.checklist) _Item(c.id, c.text, c.done)..c.addListener(_changed)]);
    dirty = false;
  }

  void _setText(TextEditingController c, String v) {
    if (c.text != v) c.text = v;
  }

  Future<void> _load() async {
    setState(() {
      loading = note == null;
      error = null;
    });
    try {
      final n = await NoteService.instance.note(id!);
      if (mounted) setState(() => _apply(n));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        setState(() => gone = true);
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _changed() {
    final n = note;
    // Ignore listener calls from _apply (text already equals the server's).
    if (n != null && title.text == n.title && body.text == n.body && !_listChanged(n) && tag == n.tag && caseRef?.id == n.caseRef?.id) return;
    dirty = true;
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 2), _save);
  }

  List<ChecklistItem> get _checklist => [
        for (final i in items)
          if (i.c.text.trim().isNotEmpty) ChecklistItem(id: i.id, text: i.c.text.trim().length > 500 ? i.c.text.trim().substring(0, 500) : i.c.text.trim(), done: i.done),
      ];

  bool _listChanged(Note n) {
    final a = _checklist, b = n.checklist;
    if (a.length != b.length) return true;
    for (var k = 0; k < a.length; k++) {
      if (a[k].id != b[k].id || a[k].text != b[k].text || a[k].done != b[k].done) return true;
    }
    return false;
  }

  bool get _empty => title.text.trim().isEmpty && body.text.trim().isEmpty && _checklist.isEmpty;

  /// Saves pending content. Serialised: one request at a time.
  Future<void> _save() {
    _autosave?.cancel();
    final prev = _inFlight ?? Future<void>.value();
    final next = prev.then((_) => _doSave());
    _inFlight = next;
    return next;
  }

  Future<void> _doSave({Note? base}) async {
    if (!dirty || gone) return;
    if (id == null && _empty) return; // discard an empty new note silently
    if (mounted) setState(() => saving = true);
    try {
      if (id == null) {
        final n = await NoteService.instance.create(
          title: title.text.trim(),
          body: body.text,
          tag: tag,
          caseId: caseRef?.id,
          checklist: _checklist,
          key: _createKey,
        );
        note = n;
        id = n.id;
        dirty = false;
      } else {
        final n = base ?? note!;
        final list = _checklist;
        final r = await NoteService.instance.save(
          id!,
          ifEditedAt: n.editedAtWire,
          title: title.text.trim() != n.title ? title.text.trim() : null,
          body: body.text != n.body ? body.text : null,
          tag: tag != n.tag ? tag : null,
          caseId: caseRef?.id != n.caseRef?.id ? caseRef?.id : NoteService.keepCase,
          checklist: _listChanged(n) ? list : null,
        );
        note = r;
        dirty = false;
      }
    } on NoteConflict catch (c) {
      if (mounted) await _conflict(c);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        setState(() => gone = true);
      } else if (!(e.code == 'VALIDATION_FAILED' && e.fields.containsKey('body'))) {
        showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  /// 409: never overwrite silently.
  Future<void> _conflict(NoteConflict c) async {
    final mine = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('This note was changed on another device'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Their version:', style: AppText.label),
          const SizedBox(height: 4),
          Text(_summary(c.latest), style: AppText.bodySm, maxLines: 6, overflow: TextOverflow.ellipsis),
          const SizedBox(height: Space.sm),
          Text('Your version:', style: AppText.label),
          const SizedBox(height: 4),
          Text(_summary(null), style: AppText.bodySm, maxLines: 6, overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep theirs')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Keep mine')),
        ],
      ),
    );
    if (!mounted) return;
    if (mine == true) {
      // Send mine again on top of their editedAt.
      final latest = c.latest;
      await _doSave(base: latest);
    } else {
      setState(() => _apply(c.latest));
    }
  }

  String _summary(Note? n) {
    final t = n?.title ?? title.text;
    final b = n?.body ?? body.text;
    final l = n?.checklist ?? _checklist;
    return [if (t.trim().isNotEmpty) t.trim(), if (b.trim().isNotEmpty) b.trim(), for (final c in l.take(4)) '${c.done ? '☑' : '☐'} ${c.text}'].join('\n');
  }

  /// Needs a saved note (pin, reminder, voice).
  Future<bool> _ensureSaved({String fallbackTitle = ''}) async {
    if (id == null && _empty && fallbackTitle.isNotEmpty) {
      title.text = fallbackTitle;
    }
    if (id == null && _empty) {
      showToast(context, 'Write a title, some text or a checklist item first.', icon: LucideIcons.info);
      return false;
    }
    dirty = dirty || id == null;
    await _save();
    return id != null && !gone;
  }

  Future<void> _pin() async {
    if (!await _ensureSaved()) return;
    try {
      final r = await NoteService.instance.pin(id!, !(note?.pinned ?? false));
      if (mounted) setState(() => note = _merge(r));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Keep local, unsaved edits when the server returns a non-content change.
  Note _merge(Note r) {
    final d = dirty;
    final keep = (title.text, body.text, tag, caseRef, [for (final i in items) (i.id, i.c.text, i.done)]);
    note = r;
    if (d) {
      _setText(title, keep.$1);
      _setText(body, keep.$2);
      tag = keep.$3;
      caseRef = keep.$4;
    }
    return r;
  }

  Future<void> _reminder() async {
    final n = note;
    String? choice = 'set';
    if (n?.reminderAt != null) {
      choice = await showAppSheet<String>(
        context,
        title: 'Reminder',
        subtitle: '${Fmt.time(n!.reminderAt!)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(n.reminderAt!)))}',
        child: Builder(
          builder: (ctx) => Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            child: GroupedList(margin: EdgeInsets.zero, children: [
              ListRow(title: 'Change the time', leading: const Icon(LucideIcons.bellPlus, size: 18, color: AppColors.navy), onTap: () => Navigator.of(ctx).pop('set')),
              ListRow(title: 'Remove the reminder', leading: const Icon(LucideIcons.bellOff, size: 18, color: AppColors.oxblood), onTap: () => Navigator.of(ctx).pop('clear')),
            ]),
          ),
        ),
      );
    }
    if (choice == null || !mounted) return;
    if (!await _ensureSaved()) return;
    String? at;
    if (choice == 'set') {
      if (!mounted) return;
      final start = note?.reminderAt == null ? null : Fmt.toIst(note!.reminderAt!);
      final d = await pickDay(context, initial: start ?? Fmt.todayIst(), first: Fmt.todayIst(), last: Fmt.todayIst().add(const Duration(days: 365)));
      if (d == null || !mounted) return;
      final t = await pickTime(context, initial: start == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: start.hour, minute: start.minute));
      if (t == null) return;
      at = Fmt.istIso(DateTime(d.year, d.month, d.day, t.hour, t.minute));
    }
    try {
      final r = await NoteService.instance.setReminder(id!, at);
      if (!mounted) return;
      setState(() => note = _merge(r));
      showToast(context, at == null ? 'Reminder removed.' : 'Reminder set. It\'s in your diary.', icon: LucideIcons.bell);
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.fields['at'] ?? apiErrorText(e), icon: LucideIcons.circleAlert);
    }
  }

  Future<void> _pickCase() async {
    final c = await push<CaseInfo>(context, CasePickerScreen(allowNone: true, selectedId: caseRef?.id, title: 'Link to a case'));
    if (c == null || !mounted) return;
    setState(() => caseRef = c.id.isEmpty ? null : NoteCaseRef(id: c.id, title: c.title, caseNo: c.caseNo));
    _changed();
  }

  // ---- voice ----

  Future<void> _record() async {
    if (!await _ensureSaved(fallbackTitle: 'Voice note')) return;
    if (!mounted) return;
    final rec = await showAppSheet<(String, int)>(context, title: 'Record a voice note', subtitle: 'Up to 10 minutes.', child: const _Recorder());
    if (rec == null || !mounted) return;
    final (path, sec) = rec;
    setState(() => voiceBusy = true);
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.length > noteVoiceMaxBytes) throw ApiException('VALIDATION_FAILED', 'Recordings can be up to 15 MB.');
      final f = await FileService.instance.upload(LocalFile(bytes: bytes, name: 'voice.m4a', mime: 'audio/m4a'), 'note_voice', durationSec: sec.clamp(1, noteVoiceMaxSec));
      await _attach(f.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.code == 'STORAGE_QUOTA_EXCEEDED' ? 'Storage is full.' : apiErrorText(e), icon: LucideIcons.circleAlert);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      File(path).delete().ignore();
      if (mounted) setState(() => voiceBusy = false);
    }
  }

  Future<void> _attach(String? fileId) async {
    await _save();
    try {
      final r = await NoteService.instance.setVoice(id!, fileId: fileId, ifEditedAt: note!.editedAtWire);
      if (mounted) setState(() => note = _merge(r));
    } on NoteConflict catch (c) {
      if (!mounted) return;
      // Voice is a content edit too: pick, then try again on their editedAt.
      await _conflict(c);
      if (!mounted || gone) return;
      final r = await NoteService.instance.setVoice(id!, fileId: fileId, ifEditedAt: (note ?? c.latest).editedAtWire);
      if (mounted) setState(() => note = _merge(r));
    }
  }

  Future<void> _removeVoice() async {
    final ok = await confirm(context, title: 'Remove the voice note?', message: 'The recording is deleted and its storage is freed.', action: 'Remove');
    if (!ok) return;
    await _player.stop();
    setState(() => voiceBusy = true);
    try {
      await _attach(null);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => voiceBusy = false);
    }
  }

  Future<void> _play() async {
    final v = note?.voice;
    if (v == null) return;
    if (playing) return _player.pause();
    try {
      // Signed links last ~5 min: get a new one each time.
      final url = await FileService.instance.url(v.fileId);
      await _player.setUrl(url);
      _player.play();
    } catch (e) {
      if (mounted) showToast(context, 'Couldn\'t play the recording.', icon: LucideIcons.circleAlert);
    }
  }

  // ---- delete / leave ----

  Future<void> _delete() async {
    if (id == null) {
      dirty = false;
      Navigator.of(context).pop();
      return;
    }
    final ok = await confirm(context, title: 'Delete this note?', message: 'It stays in Recently deleted for 30 days. Its reminder stops.');
    if (!ok || !mounted) return;
    _autosave?.cancel();
    try {
      final nid = id!;
      await NoteService.instance.delete(nid);
      if (!mounted) return;
      dirty = false;
      gone = true;
      showUndoToast(context, 'Note deleted', onUndo: () => NoteService.instance.restore(nid).ignore());
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _leave() async {
    await _save();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (gone) {
      return Scaffold(
        appBar: const TopBar(),
        body: Column(children: [
          const EmptyBlock('This note was deleted', icon: LucideIcons.trash2, detail: 'You can restore it from Recently deleted for 30 days.'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 60),
            child: AppButton('Recently deleted', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const DeletedNotesScreen()))),
          ),
        ]),
      );
    }
    if (note == null && id != null) {
      return Scaffold(appBar: const TopBar(), body: error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock());
    }
    final n = note;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: TopBar(actions: [
          if (saving) Padding(padding: const EdgeInsets.only(right: 8), child: Text('Saving…', style: AppText.caption)),
          CircleIconButton(n?.pinned == true ? LucideIcons.pinOff : LucideIcons.pin, color: n?.pinned == true ? AppColors.brass : null, onTap: _pin),
          const SizedBox(width: 8),
          CircleIconButton(LucideIcons.trash2, onTap: _delete),
          const SizedBox(width: Space.gutter),
        ]),
        body: ListView(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xxl), children: [
          TextField(
            controller: title,
            style: AppText.h2,
            maxLength: 200,
            decoration: const InputDecoration(hintText: 'Title', border: InputBorder.none, counterText: ''),
            textInputAction: TextInputAction.next,
          ),
          if (n != null) Text('Edited ${Fmt.time(n.editedAt)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(n.editedAt)))}', style: AppText.caption),
          const SizedBox(height: Space.sm),
          SizedBox(
            height: 34,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final t in noteTags.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChipX(t.value, selected: tag == t.key, onTap: () {
                    setState(() => tag = t.key);
                    _changed();
                  }),
                ),
            ]),
          ),
          const SizedBox(height: Space.sm),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Chip(icon: LucideIcons.briefcase, label: caseRef == null ? 'No case' : (caseRef!.caseNo ?? caseRef!.title), onTap: _pickCase, onLongPress: caseRef == null ? null : () => push(context, CaseDetailScreen(caseId: caseRef!.id))),
            _Chip(icon: LucideIcons.bell, label: n?.reminderAt == null ? 'Remind me' : '${Fmt.time(n!.reminderAt!)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(n.reminderAt!)))}', onTap: _reminder),
            if (n?.voice == null) _Chip(icon: LucideIcons.mic, label: voiceBusy ? 'Uploading…' : 'Voice note', onTap: voiceBusy ? null : _record),
          ]),
          if (n?.voice != null) ...[
            const SizedBox(height: Space.md),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                CircleIconButton(playing ? LucideIcons.pause : LucideIcons.play, onTap: voiceBusy ? null : _play),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Voice note', style: AppText.titleSm),
                    Text('${n!.voice!.length} · ${Fmt.bytes(n.voice!.sizeBytes)}', style: AppText.caption),
                  ]),
                ),
                IconButton(icon: const Icon(LucideIcons.refreshCw, size: 18, color: AppColors.ink2), tooltip: 'Record again', onPressed: voiceBusy ? null : _record),
                IconButton(icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), tooltip: 'Remove', onPressed: voiceBusy ? null : _removeVoice),
              ]),
            ),
          ],
          const SizedBox(height: Space.md),
          TextField(
            controller: body,
            style: AppText.body.copyWith(color: AppColors.ink),
            maxLines: null,
            minLines: 4,
            maxLength: 20000,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(hintText: 'Write your note…', border: InputBorder.none, counterText: ''),
          ),
          const SizedBox(height: Space.sm),
          for (final i in items)
            Row(children: [
              Checkbox(
                value: i.done,
                onChanged: (v) {
                  setState(() => i.done = v ?? false);
                  _changed();
                },
              ),
              Expanded(
                child: TextField(
                  controller: i.c,
                  maxLength: 500,
                  style: AppText.body.copyWith(color: AppColors.ink, decoration: i.done ? TextDecoration.lineThrough : null),
                  decoration: const InputDecoration(hintText: 'Item', border: InputBorder.none, counterText: '', isDense: true),
                  onSubmitted: (_) => _addItem(),
                ),
              ),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 16, color: AppColors.ink3),
                onPressed: () {
                  setState(() => items.remove(i));
                  i.c.dispose();
                  _changed();
                },
              ),
            ]),
          if (items.length < 200)
            Align(
              alignment: Alignment.centerLeft,
              child: TextLink('Add checklist item', icon: LucideIcons.plus, onTap: _addItem),
            ),
        ]),
      ),
    );
  }

  void _addItem() {
    setState(() => items.add(_Item(newChecklistId(), '', false)..c.addListener(_changed)));
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, this.onTap, this.onLongPress});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(Radii.pill)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: AppColors.ink2),
            const SizedBox(width: 6),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: Text(label, style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}

/// Records AAC into an .m4a file; stops by itself at 10 minutes. Pops
/// (path, seconds).
class _Recorder extends StatefulWidget {
  const _Recorder();
  @override
  State<_Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<_Recorder> {
  final rec = AudioRecorder();
  Timer? _t;
  int sec = 0;
  bool started = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await rec.hasPermission()) {
        setState(() => problem = 'Allow the microphone in Settings to record.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/note_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: path);
      if (!mounted) return;
      setState(() => started = true);
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => sec++);
        if (sec >= noteVoiceMaxSec) _stop();
      });
    } catch (e) {
      if (mounted) setState(() => problem = 'Couldn\'t start recording.');
    }
  }

  Future<void> _stop() async {
    _t?.cancel();
    final path = await rec.stop();
    if (!mounted) return;
    Navigator.of(context).pop(path == null || sec < 1 ? null : (path, sec));
  }

  @override
  void dispose() {
    _t?.cancel();
    rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (problem != null) ...[
            NoteBox(problem!, icon: LucideIcons.micOff),
            const SizedBox(height: Space.md),
            AppButton('Close', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop()),
          ] else ...[
            Text('${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}', style: AppText.serifNumeral(48)),
            const SizedBox(height: 4),
            Text(started ? 'Recording · stops at 10:00' : 'Starting…', style: AppText.caption),
            const SizedBox(height: Space.lg),
            Row(children: [
              Expanded(child: AppButton('Cancel', tone: ButtonTone.secondary, onTap: () async {
                _t?.cancel();
                await rec.cancel();
                if (context.mounted) Navigator.of(context).pop();
              })),
              const SizedBox(width: Space.sm),
              Expanded(child: AppButton('Stop & save', tone: ButtonTone.danger, icon: LucideIcons.square, onTap: started ? _stop : null)),
            ]),
          ],
        ]),
      );
}
