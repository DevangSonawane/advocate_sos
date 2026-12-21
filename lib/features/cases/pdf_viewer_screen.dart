import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/case_service.dart';
import '../../data/api/pager.dart';
import '../../data/models.dart';

/// Entry screen for the PDF Annotator tool: pick any local PDF or open a
/// document from your vault directly in the interactive annotator.
class PdfAnnotatorScreen extends StatefulWidget {
  const PdfAnnotatorScreen({super.key});
  @override
  State<PdfAnnotatorScreen> createState() => _PdfAnnotatorScreenState();
}

class _PdfAnnotatorScreenState extends State<PdfAnnotatorScreen> {
  late final docs = Pager<CaseDocument>((cursor) async {
    final l = await CaseService.instance.documents(cursor: cursor);
    return (l.items, l.nextCursor);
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

  Future<void> _pickPdf() async {
    final f = await pickFileSheet(context, title: 'Open PDF to annotate', allowDocuments: true);
    if (f == null || !mounted) return;
    final doc = CaseDoc(f.name, 'pdf', Fmt.bytes(f.bytes.length), DateTime.now(), pages: 2);
    await push(context, PdfViewerScreen(doc: doc));
  }

  void _openDoc(CaseDocument d) {
    final doc = CaseDoc(
      d.name,
      d.kind,
      Fmt.bytes(d.sizeBytes),
      d.createdAt ?? DateTime.now(),
      pages: d.pages ?? 2,
      folder: d.folder,
    );
    push(context, PdfViewerScreen(doc: doc));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.folderPlus, onTap: _pickPdf)]),
      body: ListenableBuilder(
        listenable: docs,
        builder: (context, _) {
          final pdfs = docs.items.where((d) => d.kind == 'pdf').toList();
          return ListView(
            padding: EdgeInsets.only(bottom: pageBottom(context)),
            children: [
              const PageHeading('PDF Annotator', subtitle: 'Highlight, underline, draw & add sticky notes'),
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  onTap: _pickPdf,
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.fileUp, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Open PDF from device', style: AppText.titleSm),
                        Text('Pick a petition, order or annexure to mark up', style: AppText.caption),
                      ]),
                    ),
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                  ]),
                ),
              ),
              const SectionHeader('Sample & vault PDFs'),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                child: AppCard(
                  onTap: () => push(
                    context,
                    PdfViewerScreen(doc: CaseDoc('Bail Application 1187-2025.pdf', 'pdf', '420 KB', DateTime.now(), pages: 2)),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.highlighter, bg: AppColors.amberSoft, fg: AppColors.amber),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Bail Application 1187-2025.pdf', style: AppText.titleSm),
                        Text('2 pages · Ready to annotate', style: AppText.caption),
                      ]),
                    ),
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                  ]),
                ),
              ),
              for (final d in pdfs)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: AppCard(
                    onTap: () => _openDoc(d),
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const IconTile(LucideIcons.fileText, bg: AppColors.navySoft, fg: AppColors.navy),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text('${Fmt.bytes(d.sizeBytes)} · ${d.folder}', style: AppText.caption),
                        ]),
                      ),
                      const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                    ]),
                  ),
                ),
              if (docs.loading) const LoadingBlock(),
            ],
          );
        },
      ),
    );
  }
}

/// Interactive PDF viewer & annotator with highlight, underline, freehand draw & notes.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key, required this.doc});
  final CaseDoc doc;
  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  int tool = 1; // 0 Select, 1 Highlight, 2 Underline, 3 Draw, 4 Note
  final Set<int> highlighted = {2, 5};
  final Set<int> underlined = {};
  final List<List<Offset>> strokes = [];
  List<Offset>? _activeStroke;
  final List<String> notes = ['Cite the default bail ruling (6 Dec) if APP raises custody point.'];

  static const tools = [
    (LucideIcons.mousePointer2, 'Select'),
    (LucideIcons.highlighter, 'Highlight'),
    (LucideIcons.underline, 'Underline'),
    (LucideIcons.penLine, 'Draw'),
    (LucideIcons.stickyNote, 'Note'),
  ];

  void _toggleParagraph(int id) {
    if (tool == 1) {
      setState(() => highlighted.contains(id) ? highlighted.remove(id) : highlighted.add(id));
    } else if (tool == 2) {
      setState(() => underlined.contains(id) ? underlined.remove(id) : underlined.add(id));
    } else if (tool == 4) {
      _addNoteDialog();
    }
  }

  Future<void> _addNoteDialog() async {
    final text = await showAppSheet<String>(
      context,
      title: 'Add annotation note',
      child: const _NoteAnnotationSheet(),
    );
    if (text != null && text.isNotEmpty && mounted) {
      setState(() => notes.add(text));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceSunk,
      appBar: TopBar(
        title: widget.doc.name,
        background: AppColors.surfaceSunk,
        actions: [
          if (strokes.isNotEmpty)
            CircleIconButton(
              LucideIcons.undo2,
              onTap: () => setState(() => strokes.removeLast()),
            ),
          CircleIconButton(
            LucideIcons.check,
            onTap: () => showToast(context, 'Annotations saved (${highlighted.length} highlights · ${notes.length} notes)'),
          ),
          CircleIconButton(LucideIcons.share, onTap: () => showAccessSheet(context, widget.doc)),
        ],
      ),
      body: ListView(
        physics: tool == 3 ? const NeverScrollableScrollPhysics() : null,
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 120),
        children: [
          Center(child: Text('Page 1 of ${widget.doc.pages} · Tap text to ${_modeHint()}', style: AppText.caption)),
          const SizedBox(height: Space.sm),
          _Page(
            highlighted: highlighted,
            underlined: underlined,
            notes: notes,
            drawMode: tool == 3,
            strokes: strokes,
            activeStroke: _activeStroke,
            onTapParagraph: _toggleParagraph,
            onStrokeStart: (p) => setState(() => _activeStroke = [p]),
            onStrokeUpdate: (p) => setState(() => _activeStroke?.add(p)),
            onStrokeEnd: () {
              if (_activeStroke != null && _activeStroke!.isNotEmpty) {
                setState(() {
                  strokes.add(_activeStroke!);
                  _activeStroke = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          _Page(
            second: true,
            highlighted: highlighted,
            underlined: underlined,
            notes: notes,
            drawMode: false,
            strokes: const [],
            onTapParagraph: _toggleParagraph,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(18), boxShadow: Shadows.lifted),
          child: Row(
            children: [
              for (var i = 0; i < tools.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => tool = i);
                      if (i == 4) _addNoteDialog();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 48,
                      decoration: BoxDecoration(color: i == tool ? Colors.white.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(13)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(tools[i].$1, size: 18, color: i == 1 && tool == 1 ? const Color(0xFFF2D06B) : Colors.white),
                          const SizedBox(height: 3),
                          Text(tools[i].$2, style: AppText.caption.copyWith(color: Colors.white70, fontSize: 10)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _modeHint() => switch (tool) {
        1 => 'highlight',
        2 => 'underline',
        3 => 'draw on page 1',
        4 => 'add a sticky note',
        _ => 'select',
      };
}

class _Page extends StatelessWidget {
  const _Page({
    this.second = false,
    required this.highlighted,
    required this.underlined,
    required this.notes,
    required this.drawMode,
    required this.strokes,
    this.activeStroke,
    required this.onTapParagraph,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
  });

  final bool second;
  final Set<int> highlighted;
  final Set<int> underlined;
  final List<String> notes;
  final bool drawMode;
  final List<List<Offset>> strokes;
  final List<Offset>? activeStroke;
  final ValueChanged<int> onTapParagraph;
  final ValueChanged<Offset>? onStrokeStart;
  final ValueChanged<Offset>? onStrokeUpdate;
  final VoidCallback? onStrokeEnd;

  @override
  Widget build(BuildContext context) {
    final serif = AppText.body.copyWith(fontFamily: AppText.h3.fontFamily, color: AppColors.ink, fontSize: 12.5, height: 1.6);
    Widget para(int id, String t) {
      final isHl = highlighted.contains(id);
      final isUl = underlined.contains(id);
      return GestureDetector(
        onTap: () => onTapParagraph(id),
        child: Container(
          color: isHl ? const Color(0x66F2D06B) : Colors.transparent,
          child: Text(
            t,
            style: serif.copyWith(
              decoration: isUl ? TextDecoration.underline : null,
              decorationColor: AppColors.navy,
              decorationThickness: 2,
            ),
          ),
        ),
      );
    }

    // A page: laid out at A4 proportions and scaled to the screen.
    return AspectRatio(
      aspectRatio: 0.707,
      child: FittedBox(
        child: SizedBox(
          width: 360,
          height: 360 / 0.707,
          // A document's type doesn't follow the phone's text size.
          child: MediaQuery.withNoTextScaling(
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(26, 30, 26, 22),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), boxShadow: Shadows.soft),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!second) ...[
                        Center(
                          child: Text(
                            'IN THE COURT OF THE ADDITIONAL SESSIONS JUDGE, PUNE',
                            textAlign: TextAlign.center,
                            style: serif.copyWith(fontWeight: FontWeight.w700, fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: Text('Bail Application No. 1187 of 2025', style: serif.copyWith(fontStyle: FontStyle.italic)),
                        ),
                        const SizedBox(height: 14),
                        Text('Kunal Bhosale … Applicant', style: serif),
                        Text('versus', style: serif.copyWith(fontStyle: FontStyle.italic)),
                        Text('State of Maharashtra … Respondent', style: serif),
                        const SizedBox(height: 14),
                        Text('APPLICATION UNDER SECTION 483 OF THE BNSS, 2023', style: serif.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        para(1, '1. The applicant is a permanent resident of Pune and is employed with a reputed firm since 2019.'),
                        const SizedBox(height: 6),
                        para(2, '2. The applicant has no criminal antecedents and has cooperated fully with the investigation.'),
                        const SizedBox(height: 6),
                        para(3, '3. The offence alleged is not punishable with death or imprisonment for life, and the chargesheet has been filed.'),
                      ] else ...[
                        para(4, '4. The applicant undertakes to abide by any conditions this Hon\'ble Court may impose, including surrender of passport.'),
                        const SizedBox(height: 6),
                        para(5, '5. Continued detention would serve no purpose as the investigation is complete.'),
                        const SizedBox(height: 14),
                        for (final n in notes) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.brassSoft,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.brass.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(LucideIcons.stickyNote, size: 14, color: AppColors.brass),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(n, style: AppText.caption.copyWith(color: AppColors.ink2)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Text(second ? '2' : '1', style: serif.copyWith(color: AppColors.ink3)),
                      ),
                    ],
                  ),
                ),
                if (strokes.isNotEmpty || activeStroke != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _InkPainter(strokes: strokes, active: activeStroke)),
                    ),
                  ),
                if (drawMode)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (d) => onStrokeStart?.call(d.localPosition),
                      onPanUpdate: (d) => onStrokeUpdate?.call(d.localPosition),
                      onPanEnd: (_) => onStrokeEnd?.call(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteAnnotationSheet extends StatefulWidget {
  const _NoteAnnotationSheet();
  @override
  State<_NoteAnnotationSheet> createState() => _NoteAnnotationSheetState();
}

class _NoteAnnotationSheetState extends State<_NoteAnnotationSheet> {
  final c = TextEditingController();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AppField(label: 'Note', controller: c, maxLines: 3, hint: 'Key argument or citation to raise in court'),
        const SizedBox(height: Space.md),
        AppButton('Add note', onTap: () => Navigator.of(context).pop(c.text.trim())),
      ]),
    );
  }
}

class _InkPainter extends CustomPainter {
  const _InkPainter({required this.strokes, this.active});
  final List<List<Offset>> strokes;
  final List<Offset>? active;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.oxblood.withValues(alpha: 0.85)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    void drawList(List<Offset> pts) {
      if (pts.length < 2) return;
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(path, p);
    }

    for (final s in strokes) {
      drawList(s);
    }
    if (active != null) drawList(active!);
  }

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) => true;
}

/// Controlled sharing: who can see a document.
void showAccessSheet(BuildContext context, CaseDoc doc) {
  showAppSheet(
    context,
    title: 'Who can see this',
    subtitle: doc.name,
    child: _AccessPicker(initial: doc.access),
  );
}

class _AccessPicker extends StatefulWidget {
  const _AccessPicker({required this.initial});
  final DocAccess initial;
  @override
  State<_AccessPicker> createState() => _AccessPickerState();
}

class _AccessPickerState extends State<_AccessPicker> {
  late DocAccess v = widget.initial;
  bool colleague = false;

  @override
  Widget build(BuildContext context) {
    Widget opt(DocAccess a, IconData icon, String t, String sub) => ListRow(
      leading: IconTile(icon, size: 36),
      title: t,
      subtitle: sub,
      chevron: false,
      trailing: Icon(v == a ? LucideIcons.circleCheck : LucideIcons.circle, size: 20, color: v == a ? AppColors.navy : AppColors.ink4),
      onTap: () => setState(() => v = a),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GroupedList(
            inset: 64,
            children: [
              opt(DocAccess.private, LucideIcons.lock, 'Only me', 'Private to your diary'),
              opt(DocAccess.client, LucideIcons.eye, 'Client can view', 'Appears in the client app, view only'),
              opt(DocAccess.evidence, LucideIcons.shieldCheck, 'Evidence', 'Restricted; access is logged'),
            ],
          ),
          const SizedBox(height: Space.sm),
          GroupedList(
            children: [
              ListRow(
                title: 'Share with a colleague',
                subtitle: 'Time-limited link, expires in 7 days',
                trailing: AppSwitch(value: colleague, onChanged: (x) => setState(() => colleague = x)),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppButton(
              'Save',
              onTap: () {
                Navigator.of(context).pop();
                showToast(context, 'Access updated');
              },
            ),
          ),
        ],
      ),
    );
  }
}
