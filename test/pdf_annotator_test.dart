import 'package:advocate_sos/core/pdf/pdf_engine.dart';
import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/case_service.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/demo_pdf.dart';
import 'package:advocate_sos/data/api/file_service.dart';
import 'package:advocate_sos/features/cases/pdf_viewer_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'real_pdf.dart';

/// The annotator with the real PDF engine, against the demo backend.
void main() {
  setUp(() {
    DemoBackend.instance.reset();
    PdfViewerScreen.opener = RealPdf.open;
  });

  const settle = settleReal;

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await settle(t);
  }

  Offset at(WidgetTester t, double x, double y) {
    final r = t.getRect(find.byKey(const ValueKey(0)));
    return r.topLeft + Offset(x * r.width, y * r.width * 842 / 595);
  }

  Future<void> tool(WidgetTester t, String name) async {
    await t.tap(find.text(name));
    await t.pump();
  }

  testWidgets('marks up a document of mine and saves a copy with the marks in it', (t) async {
    final doc = (await t.runAsync(() => CaseService.instance.documents()))!.items.firstWhere((d) => d.kind == 'pdf');
    await open(t, PdfViewerScreen.document(doc));
    expect(find.textContaining('Page 1 of 2'), findsOneWidget);
    expect(find.byIcon(LucideIcons.undo2), findsNothing);

    // Along the case number, which is a real line of text.
    await tool(t, 'Highlight');
    await t.dragFrom(at(t, .12, .121), const Offset(180, 0));
    await tool(t, 'Draw');
    await t.dragFrom(at(t, .2, .6), const Offset(120, 40));
    await tool(t, 'Note');
    await t.tapAt(at(t, .8, .3));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Ask for the FIR');
    await t.tap(find.text('Add note'));
    await settle(t);
    expect(find.bySemanticsLabel('Note: Ask for the FIR'), findsOneWidget);
    expect(find.byIcon(LucideIcons.undo2), findsOneWidget);

    await t.tap(find.byIcon(LucideIcons.save));
    await settle(t);
    await t.tap(find.text('Save to my documents'));
    await settle(t, 10);
    await t.tap(find.text('Upload'));
    await settle(t, 10);

    await t.runAsync(() async {
      final copy = (await CaseService.instance.documents()).items.firstWhere((d) => d.name.endsWith('(annotated)'));
      expect(copy.caseId, doc.caseId);
      final bytes = await FileService.instance.api.getBytes(await CaseService.instance.documentUrl(copy.fileId));
      final f = await PdfFile.open(bytes);
      expect(f.pages, hasLength(2));
      expect((await f.text(0)).notes.single.text, 'Ask for the FIR');
      final raw = String.fromCharCodes(bytes);
      expect(raw, contains('/Highlight'));
      expect(raw, contains('/Ink'));
      await f.close();
    });
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('erase and undo take marks away; leaving with marks asks first', (t) async {
    await open(t, Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => push(c, PdfViewerScreen(name: 'a.pdf', load: () async => demoBailApplication)), child: const Text('go')))));
    await t.tap(find.text('go'));
    await settle(t);
    await tool(t, 'Draw');
    await t.dragFrom(at(t, .2, .5), const Offset(150, 0));
    await t.pump();
    await tool(t, 'Erase');
    await t.tapAt(at(t, .2, .5) + const Offset(75, 0));
    await t.pump();
    // Only the ends were recorded in a two-step drag, so tap an end too.
    if (find.byIcon(LucideIcons.undo2).evaluate().isNotEmpty) await t.tapAt(at(t, .2, .5));
    await t.pump();
    expect(find.byIcon(LucideIcons.undo2), findsNothing);

    await tool(t, 'Draw');
    await t.dragFrom(at(t, .2, .5), const Offset(150, 0));
    await t.pump();
    await t.tap(find.byIcon(LucideIcons.chevronLeft));
    await settle(t);
    expect(find.text('Discard your marks?'), findsOneWidget);
    await t.tap(find.text('Discard'));
    await settle(t);
    expect(find.byType(PdfViewerScreen), findsNothing);
  });

  testWidgets('two fingers zoom without drawing', (t) async {
    await open(t, PdfViewerScreen(name: 'a.pdf', load: () async => demoBailApplication));
    await tool(t, 'Draw');
    final before = t.getSize(find.byKey(const ValueKey(0))).width;
    final a = await t.startGesture(const Offset(150, 400), pointer: 7), b = await t.startGesture(const Offset(250, 400), pointer: 8);
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-10, 0));
      await b.moveBy(const Offset(10, 0));
      await t.pump();
    }
    await a.up();
    await b.up();
    await settle(t);
    expect(t.getSize(find.byKey(const ValueKey(0))).width, closeTo(before * 2, 2));
    expect(find.byIcon(LucideIcons.undo2), findsNothing);
  });

  testWidgets('a broken file says so', (t) async {
    await open(t, PdfViewerScreen(name: 'a.pdf', load: () async => Uint8List.fromList([1, 2, 3])));
    expect(find.text('Can\'t open this PDF'), findsOneWidget);
    expect(find.byIcon(LucideIcons.save), findsNothing);
  });

  group('selectText', () {
    const size = Size(400, 560);
    // Two lines of five letters.
    final page = PdfPageText([
      for (var l = 0; l < 2; l++)
        for (var i = 0; i < 5; i++) (code: 65 + i, box: Rect.fromLTWH(.2 + i * .05, .2 + l * .05, .05, .03)),
    ], const []);

    test('follows the text over lines', () {
      final r = selectText(page, const Offset(.32, .215), const Offset(.28, .265), size, underline: false);
      expect(r, hasLength(2));
      expect([r[0].left, r[0].right], [closeTo(.3, .001), closeTo(.45, .001)]);
      expect([r[1].left, r[1].right], [closeTo(.2, .001), closeTo(.3, .001)]);
    });
    test('a scanned page takes the dragged box', () {
      expect(selectText(const PdfPageText([], []), const Offset(.1, .1), const Offset(.5, .15), size, underline: false), [const Rect.fromLTRB(.1, .1, .5, .15)]);
      expect(selectText(null, const Offset(.1, .1), const Offset(.5, .1), size, underline: true).single.bottom, .1);
    });
  });
}
