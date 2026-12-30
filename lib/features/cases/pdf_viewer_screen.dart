import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../core/media/pick_file.dart';
import '../../core/pdf/pdf_engine.dart';
import '../../core/ui.dart';
import '../../data/api/case_service.dart';
import '../../data/api/file_service.dart';
import '../../data/api/pager.dart';
import 'document_vault_screen.dart' show uploadDocumentFile;

/// Entry screen for the PDF Annotator tool: a PDF from this phone, or one
/// from my documents.
class PdfAnnotatorScreen extends StatefulWidget {
  const PdfAnnotatorScreen({super.key});
  @override
  State<PdfAnnotatorScreen> createState() => _PdfAnnotatorScreenState();
}

class _PdfAnnotatorScreenState extends State<PdfAnnotatorScreen> {
  /// PDFs only. The list has every kind, so it reads on until a few turn up.
  late final docs = Pager<CaseDocument>((cursor) async {
    final pdfs = <CaseDocument>[];
    var c = cursor;
    do {
      final l = await CaseService.instance.documents(cursor: c, limit: 50);
      pdfs.addAll(l.items.where((d) => d.kind == 'pdf'));
      c = l.nextCursor;
    } while (c != null && pdfs.length < 10);
    return (pdfs, c);
  });

  @override
  void initState() {
    super.initState();
    docs.load(reset: true);
  }

  @override
  void dispose() {
    docs.dispose();
    super.dispose();
  }

  Future<void> _show(Widget screen) async {
    if (await push<bool>(context, screen) == true && mounted) docs.load(reset: true);
  }

  Future<void> _pickPdf() async {
    final f = await pickLocalFile(context, PickSource.pdf);
    if (f != null && mounted) await _show(PdfViewerScreen(name: f.name, load: () async => f.bytes));
  }

  Widget _tile(Widget icon, String title, String sub, VoidCallback onTap) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(sub, style: AppText.caption),
            ]),
          ),
          const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [CircleIconButton(LucideIcons.folderPlus, onTap: _pickPdf)]),
        body: PagedList<CaseDocument>(
          pager: docs,
          empty: 'No PDFs in your documents',
          emptyIcon: LucideIcons.fileText,
          emptyDetail: 'Open one from this device, or upload it to your documents.',
          header: [
            const PageHeading('PDF Annotator', subtitle: 'Highlight, underline, draw & add notes'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: _tile(const IconTile(LucideIcons.fileUp, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood), 'Open PDF from device', 'Pick a petition, order or annexure to mark up', _pickPdf),
            ),
            const SectionHeader('My documents'),
          ],
          builder: (context, d) =>
              _tile(const IconTile(LucideIcons.fileText, bg: AppColors.navySoft, fg: AppColors.navy), d.name, '${Fmt.bytes(d.sizeBytes)} · ${d.folder}', () => _show(PdfViewerScreen.document(d))),
        ),
      );
}

enum _Tool {
  view(LucideIcons.hand, 'View', 'Pinch to zoom · tap a note to read it'),
  highlight(LucideIcons.highlighter, 'Highlight', 'Drag over the text to highlight'),
  underline(LucideIcons.underline, 'Underline', 'Drag over the text to underline'),
  draw(LucideIcons.penLine, 'Draw', 'Draw with one finger, scroll with two'),
  note(LucideIcons.stickyNote, 'Note', 'Tap where the note goes'),
  erase(LucideIcons.eraser, 'Erase', 'Tap a mark you added to remove it');

  const _Tool(this.icon, this.label, this.hint);
  final IconData icon;
  final String label;
  final String hint;

  bool get drags => this == highlight || this == underline || this == draw;
}

/// Shows a PDF and marks it up. The marks are saved into the PDF itself.
/// Pops true when a copy was added to my documents.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key, required this.name, required this.load, this.document});

  /// One of my documents, with a fresh link each time.
  PdfViewerScreen.document(CaseDocument this.document, {super.key})
      : name = document.name,
        load = (() async => FileService.instance.api.getBytes(await CaseService.instance.documentUrl(document.fileId)));

  final String name;
  final Future<Uint8List> Function() load;
  final CaseDocument? document;

  /// Tests only.
  @visibleForTesting
  static Future<PdfFile> Function(Uint8List bytes, {String? password}) opener = PdfFile.open;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  PdfFile? file;
  Object? error;
  _Tool tool = _Tool.view;
  final marks = <PdfMark>[];

  /// [marks] as last saved; anything else is unsaved.
  List<PdfMark> _saved = const [];
  bool saving = false;
  bool _uploaded = false;
  final _text = <int, Future<PdfPageText>>{};

  final _v = ScrollController(), _h = ScrollController();
  double zoom = 1;
  final _fingers = <int, Offset>{};
  bool get _pinching => _fingers.length > 1;
  int page = 0;

  static const _maxZoom = 4.0, _gap = 12.0, _side = 12.0;

  @override
  void initState() {
    super.initState();
    _v.addListener(_onScroll);
    _open();
  }

  @override
  void dispose() {
    file?.close();
    _v.dispose();
    _h.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() => error = null);
    try {
      final bytes = await widget.load();
      String? password;
      while (mounted) {
        try {
          final f = await PdfViewerScreen.opener(bytes, password: password);
          if (!mounted) return unawaited(f.close());
          return setState(() => file = f);
        } on PdfProblem catch (e) {
          if (!e.needsPassword || !mounted) rethrow;
          password = await showAppSheet<String>(context, title: 'Password needed', subtitle: e.message, child: const _TextSheet(label: 'Password', action: 'Open', secret: true));
          if (password == null) rethrow;
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<PdfPageText> _textOf(int i) => _text[i] ??= file!.text(i);

  bool get _dirty => !listEquals(marks, _saved);

  // ---- layout ----

  double get _view => MediaQuery.sizeOf(context).width;
  double get _pageWidth => (_view - _side * 2) * zoom;
  double _heightOf(int i) => _pageWidth * file!.pages[i].height / file!.pages[i].width;

  void _onScroll() {
    final f = file;
    if (f == null) return;
    var y = _v.offset + _v.position.viewportDimension / 3, i = 0;
    while (i < f.pages.length - 1 && y > _heightOf(i) + _gap) {
      y -= _heightOf(i++) + _gap;
    }
    if (i != page) setState(() => page = i);
  }

  /// Two fingers zoom and scroll with any tool, keeping the point between
  /// them still.
  void _onMove(PointerMoveEvent e) {
    final before = _fingers[e.pointer];
    if (before == null) return;
    if (_fingers.length != 2) {
      _fingers[e.pointer] = e.localPosition;
      return;
    }
    final other = _fingers.entries.firstWhere((x) => x.key != e.pointer).value;
    final mid = (before + other) / 2, now = (e.localPosition + other) / 2;
    final d = (before - other).distance;
    _fingers[e.pointer] = e.localPosition;
    _zoomTo(d < 1 ? zoom : zoom * (e.localPosition - other).distance / d, mid, now);
  }

  void _zoomTo(double z, Offset from, Offset to) {
    z = z.clamp(1.0, _maxZoom);
    final k = z / zoom;
    final x = (_h.offset + from.dx) * k - to.dx, y = (_v.offset + from.dy) * k - to.dy;
    if (k != 1) setState(() => zoom = z);
    // After the pages have their new size, or the scroll stops short.
    void move() {
      if (!mounted || !_h.hasClients || !_v.hasClients) return;
      _h.jumpTo(x.clamp(0, _h.position.maxScrollExtent));
      _v.jumpTo(y.clamp(0, _v.position.maxScrollExtent));
    }

    k == 1 ? move() : WidgetsBinding.instance.addPostFrameCallback((_) => move());
  }

  // ---- marks ----

  void _addMark(PdfMark m) => setState(() => marks.add(m));

  Future<void> _addNote(int page, Offset at) async {
    final t = await showAppSheet<String>(context, title: 'Add a note', child: const _TextSheet(label: 'Note', action: 'Add note', hint: 'Key argument or citation to raise in court'));
    if (t != null && t.isNotEmpty && mounted) _addMark(NoteMark(page, at, t));
  }

  Future<void> _readNote(NoteMark n) async {
    final mine = marks.contains(n);
    final remove = await showAppSheet<bool>(
      context,
      title: 'Note',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .4), child: SingleChildScrollView(child: Text(n.text, style: AppText.body.copyWith(color: AppColors.ink)))),
            if (mine) ...[const SizedBox(height: Space.md), AppButton('Remove note', tone: ButtonTone.secondary, icon: LucideIcons.trash2, onTap: () => Navigator.of(ctx).pop(true))],
          ]),
        ),
      ),
    );
    if (remove == true && mounted) setState(() => marks.remove(n));
  }

  // ---- saving ----

  String get _copyName => '${widget.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')} (annotated).pdf';

  Future<void> _save() async {
    if (saving) return;
    final where = await showAppSheet<String>(
      context,
      title: 'Save annotated PDF',
      subtitle: 'Saved as a new copy. The original stays as it is.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppButton('Save to my documents', icon: LucideIcons.folderPlus, onTap: () => Navigator.of(ctx).pop('vault')),
            const SizedBox(height: 8),
            AppButton('Save on this device', icon: LucideIcons.download, tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop('device')),
          ]),
        ),
      ),
    );
    if (where == null || !mounted) return;
    setState(() => saving = true);
    try {
      final done = [...marks];
      final f = LocalFile(bytes: await file!.save(done), name: _copyName, mime: 'application/pdf');
      if (!mounted) return;
      final bool ok;
      if (where == 'vault') {
        ok = await uploadDocumentFile(context, f, caseId: widget.document?.caseId, title: 'Save to my documents', folder: widget.document?.folder ?? 'Pleadings') != null;
        _uploaded |= ok;
      } else {
        ok = await FilePicker.saveFile(fileName: f.name, bytes: f.bytes, mimeType: f.mime) != null;
        if (ok && mounted) showToast(context, 'Saved');
      }
      if (ok && mounted) setState(() => _saved = done);
    } on PlatformException {
      if (mounted) showToast(context, 'Couldn\'t save the file here. Try another folder.', icon: LucideIcons.circleAlert);
    } on PdfProblem catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _leave() async {
    if (_dirty && !await confirm(context, title: 'Discard your marks?', message: 'They haven\'t been saved into a PDF yet.', action: 'Discard')) return;
    if (mounted) Navigator.of(context).pop(_uploaded);
  }

  // ---- screen ----

  @override
  Widget build(BuildContext context) {
    final f = file;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.surfaceSunk,
        appBar: TopBar(
          title: widget.name,
          background: AppColors.surfaceSunk,
          actions: [
            if (marks.isNotEmpty) CircleIconButton(LucideIcons.undo2, onTap: () => setState(marks.removeLast)),
            if (saving)
              const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2)))
            else if (f != null)
              CircleIconButton(LucideIcons.save, badge: _dirty, onTap: _save),
          ],
        ),
        body: error != null
            ? Center(child: error is PdfProblem ? EmptyBlock('Can\'t open this PDF', icon: LucideIcons.fileX, detail: '$error') : ErrorBlock(error: error!, onRetry: _open))
            : f == null
                ? const Center(child: LoadingBlock())
                : Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xs),
                      child: Text('Page ${page + 1} of ${f.pages.length} · ${tool.hint}', style: AppText.caption, textAlign: TextAlign.center),
                    ),
                    Expanded(child: _pages(f)),
                  ]),
        bottomNavigationBar: f == null ? null : _toolbar(),
      ),
    );
  }

  Widget _pages(PdfFile f) => Listener(
        onPointerDown: (e) => setState(() => _fingers[e.pointer] = e.localPosition),
        onPointerMove: _onMove,
        onPointerUp: (e) => setState(() => _fingers.remove(e.pointer)),
        onPointerCancel: (e) => setState(() => _fingers.remove(e.pointer)),
        child: SingleChildScrollView(
          controller: _h,
          scrollDirection: Axis.horizontal,
          physics: tool.drags || _pinching ? const NeverScrollableScrollPhysics() : const ClampingScrollPhysics(),
          child: SizedBox(
            width: _pageWidth + _side * 2,
            child: ListView.builder(
              controller: _v,
              physics: tool.drags || _pinching ? const NeverScrollableScrollPhysics() : null,
              padding: const EdgeInsets.fromLTRB(_side, 0, _side, _gap),
              itemCount: f.pages.length,
              itemExtentBuilder: (i, _) => i < f.pages.length ? _heightOf(i) + _gap : null,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: _PdfPage(
                  key: ValueKey(i),
                  file: f,
                  index: i,
                  text: _textOf,
                  tool: tool,
                  busy: _pinching,
                  marks: [for (final m in marks) if (m.page == i) m],
                  onAdd: _addMark,
                  onErase: (m) => setState(() => marks.remove(m)),
                  onNoteAt: (o) => _addNote(i, o),
                  onReadNote: _readNote,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _toolbar() => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.sm),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(18), boxShadow: Shadows.lifted),
          child: Row(children: [
            for (final t in _Tool.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: t == tool,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => tool = t),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 48,
                      decoration: BoxDecoration(color: t == tool ? Colors.white.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(13)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(t.icon, size: 18, color: t == tool ? _highlightColour : Colors.white),
                        const SizedBox(height: 3),
                        FittedBox(child: Text(t.label, style: AppText.caption.copyWith(color: Colors.white70, fontSize: 10))),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}

const _highlightColour = Color(0xFFF2D06B);

/// The text from [a] to [b] (fractions of the page) as one box per line. A
/// scanned page has no letters: the dragged box itself.
@visibleForTesting
List<Rect> selectText(PdfPageText? text, Offset a, Offset b, Size size, {required bool underline}) {
  final chars = text?.chars ?? const [];
  int? nearest(Offset o) {
    int? best;
    var least = double.infinity;
    for (final (i, c) in chars.indexed) {
      final dx = math.max(0.0, math.max(c.box.left - o.dx, o.dx - c.box.right)) * size.width;
      final dy = math.max(0.0, math.max(c.box.top - o.dy, o.dy - c.box.bottom)) * size.height;
      // A line further up or down is a worse guess than the end of this one.
      final d = dx + dy * 4;
      if (d < least) {
        least = d;
        best = i;
      }
    }
    return least > size.width * .35 ? null : best;
  }

  final from = nearest(a), to = nearest(b);
  if (from == null || to == null) {
    if ((b.dx - a.dx).abs() < .01) return const [];
    // An underline needs only a line: it is drawn along the box's bottom.
    return [underline ? Rect.fromLTRB(math.min(a.dx, b.dx), a.dy - .015, math.max(a.dx, b.dx), a.dy) : Rect.fromPoints(a, b)];
  }
  final lines = <Rect>[];
  for (var i = math.min(from, to); i <= math.max(from, to); i++) {
    final c = chars[i];
    // Line ends and spaces only widen a line they sit inside.
    if (c.code <= 32) continue;
    final last = lines.lastOrNull;
    if (last != null && c.box.center.dy > last.top && c.box.center.dy < last.bottom && c.box.right > last.left) {
      lines.last = last.expandToInclude(c.box);
    } else {
      lines.add(c.box);
    }
  }
  return lines;
}

class _PdfPage extends StatefulWidget {
  const _PdfPage({
    super.key,
    required this.file,
    required this.index,
    required this.text,
    required this.tool,
    required this.busy,
    required this.marks,
    required this.onAdd,
    required this.onErase,
    required this.onNoteAt,
    required this.onReadNote,
  });
  final PdfFile file;
  final int index;
  final Future<PdfPageText> Function(int page) text;
  final _Tool tool;

  /// Two fingers are zooming: nothing is drawn.
  final bool busy;
  final List<PdfMark> marks;
  final ValueChanged<PdfMark> onAdd;
  final ValueChanged<PdfMark> onErase;
  final ValueChanged<Offset> onNoteAt;
  final ValueChanged<NoteMark> onReadNote;
  @override
  State<_PdfPage> createState() => _PdfPageState();
}

class _PdfPageState extends State<_PdfPage> {
  ui.Image? image;
  Object? error;
  PdfPageText? text;

  /// The width last asked for, in real pixels.
  int _asked = 0;
  Timer? _sharper;
  Offset? _start;
  PdfMark? _drawing;

  @override
  void initState() {
    super.initState();
    widget.text(widget.index).then((t) {
      if (mounted) setState(() => text = t);
    }, onError: (_) {});
  }

  @override
  void didUpdateWidget(_PdfPage old) {
    super.didUpdateWidget(old);
    if (widget.busy) _start = _drawing = null;
  }

  @override
  void dispose() {
    _sharper?.cancel();
    image?.dispose();
    super.dispose();
  }

  /// Draws at the size shown; after a zoom, once it has settled.
  void _want(double width) {
    final px = math.min(width * MediaQuery.devicePixelRatioOf(context), 3000).round();
    if (px == _asked || error != null) return;
    final first = _asked == 0;
    _asked = px;
    _sharper?.cancel();
    _sharper = Timer(first ? Duration.zero : const Duration(milliseconds: 250), () => _render(px));
  }

  Future<void> _render(int px) async {
    try {
      final b = await widget.file.render(widget.index, px);
      if (!mounted || px != _asked) return;
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(b.bgra, b.width, b.height, ui.PixelFormat.bgra8888, done.complete);
      final i = await done.future;
      if (!mounted || px != _asked) return i.dispose();
      setState(() {
        image?.dispose();
        image = i;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _drag(Offset at) {
    final s = _start;
    if (s == null || widget.busy) return;
    at = Offset(at.dx.clamp(0, 1), at.dy.clamp(0, 1));
    setState(() {
      switch (widget.tool) {
        case _Tool.highlight || _Tool.underline:
          final ul = widget.tool == _Tool.underline;
          final r = selectText(text, s, at, context.size!, underline: ul);
          _drawing = r.isEmpty ? null : TextMark(widget.index, r, underline: ul);
        case _Tool.draw:
          _drawing = InkMark(widget.index, [...?(_drawing as InkMark?)?.points, if (_drawing == null) s, at]);
        default:
      }
    });
  }

  void _dragEnd() {
    final d = _drawing;
    setState(() => _start = _drawing = null);
    if (d != null) widget.onAdd(d);
  }

  void _tap(Offset at) {
    final size = context.size!;
    double away(Offset o) => Offset((o.dx - at.dx) * size.width, (o.dy - at.dy) * size.height).distance;
    switch (widget.tool) {
      case _Tool.note:
        widget.onNoteAt(at);
      case _Tool.view:
        final n = [...?text?.notes, ...widget.marks.whereType<NoteMark>()].where((n) => away(n.at) < 24).toList();
        if (n.isNotEmpty) widget.onReadNote(n.last);
      case _Tool.erase:
        final hit = widget.marks.where((m) => switch (m) {
              NoteMark() => away(m.at) < 24,
              TextMark() => m.rects.any((r) => r.inflate(.01).contains(at)),
              InkMark() => m.points.any((p) => away(p) < 18),
            });
        if (hit.isNotEmpty) widget.onErase(hit.last);
      default:
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _want(box.maxWidth);
        Offset part(Offset o) => Offset(o.dx / box.maxWidth, o.dy / box.maxHeight);
        final drags = widget.tool.drags && !widget.busy;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // The mark starts where the finger touched down.
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: drags ? (d) => _start = part(d.localPosition) : null,
          onPanUpdate: drags ? (d) => _drag(part(d.localPosition)) : null,
          onPanEnd: drags ? (_) => _dragEnd() : null,
          onPanCancel: drags ? () => setState(() => _start = _drawing = null) : null,
          onTapUp: drags ? null : (d) => _tap(part(d.localPosition)),
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.white, boxShadow: Shadows.soft),
            child: error != null
                ? Center(child: Text('This page couldn\'t be shown', style: AppText.caption))
                : image == null
                    ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                    : CustomPaint(
                        size: Size.infinite,
                        painter: _PagePainter(image!, [...widget.marks, ?_drawing]),
                        child: Stack(clipBehavior: Clip.none, children: [
                          for (final n in widget.marks.whereType<NoteMark>())
                            Positioned(
                              left: n.at.dx * box.maxWidth - 12,
                              top: n.at.dy * box.maxHeight - 12,
                              child: Semantics(
                                label: 'Note: ${n.text}',
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(color: _highlightColour, borderRadius: BorderRadius.circular(6), boxShadow: Shadows.soft),
                                  child: const Icon(LucideIcons.stickyNote, size: 14, color: Color(0xFF1F3A5F)),
                                ),
                              ),
                            ),
                        ]),
                      ),
          ),
        );
      });
}

/// The page and its marks, looking as they will in the saved file.
class _PagePainter extends CustomPainter {
  const _PagePainter(this.image, this.marks);
  final ui.Image image;
  final List<PdfMark> marks;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    Offset at(Offset o) => Offset(o.dx * size.width, o.dy * size.height);
    for (final m in marks) {
      switch (m) {
        case TextMark():
          for (final r in m.rects) {
            final box = Rect.fromPoints(at(r.topLeft), at(r.bottomRight));
            m.underline
                ? canvas.drawLine(
                    box.bottomLeft,
                    box.bottomRight,
                    Paint()
                      ..color = const Color(0xFF1F3A5F)
                      ..strokeWidth = math.max(1, size.width / 595))
                : canvas.drawRect(
                    box,
                    Paint()
                      ..color = _highlightColour
                      ..blendMode = BlendMode.multiply);
          }
        case InkMark():
          final path = Path()..addPolygon([for (final p in m.points) at(p)], false);
          canvas.drawPath(
              path,
              Paint()
                ..color = const Color(0xFF7A1F2B)
                ..strokeWidth = size.width * pdfInkWidth
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round
                ..style = PaintingStyle.stroke);
        case NoteMark():
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.image != image || !listEquals(old.marks, marks);
}

/// One text field and a button; pops what was typed.
class _TextSheet extends StatefulWidget {
  const _TextSheet({required this.label, required this.action, this.hint, this.secret = false});
  final String label;
  final String action;
  final String? hint;
  final bool secret;
  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  final c = TextEditingController();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: widget.label, controller: c, maxLines: widget.secret ? 1 : 3, hint: widget.hint, obscure: widget.secret),
          const SizedBox(height: Space.md),
          AppButton(widget.action, onTap: () => Navigator.of(context).pop(widget.secret ? c.text : c.text.trim())),
        ]),
      );
}
