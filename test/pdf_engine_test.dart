import 'dart:io';

import 'package:advocate_sos/core/pdf/pdf_engine.dart';
import 'package:advocate_sos/data/api/demo_pdf.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real PDF engine on real PDF bytes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Pixels that look like [test] inside [r] (fractions of the page).
  int count(PdfBitmap b, Rect r, bool Function(int r, int g, int b) test) {
    var n = 0;
    for (var y = (r.top * b.height).floor(); y < (r.bottom * b.height).ceil(); y++) {
      for (var x = (r.left * b.width).floor(); x < (r.right * b.width).ceil(); x++) {
        final i = (y * b.width + x) * 4;
        if (test(b.bgra[i + 2], b.bgra[i + 1], b.bgra[i])) n++;
      }
    }
    return n;
  }

  bool yellow(int r, int g, int b) => r > 200 && g > 170 && b < 160;
  bool red(int r, int g, int b) => r > 90 && g < 90 && b < 100 && r > g + 50;
  bool blue(int r, int g, int b) => b > r + 15 && r < 190;

  test('opens, reads and draws every page', () async {
    final f = await PdfFile.open(demoBailApplication);
    expect(f.pages, const [Size(595, 842), Size(595, 842)]);
    final b = await f.render(0, 400);
    expect((b.width, b.height), (400, 566));
    expect(count(b, const Rect.fromLTRB(0, 0, 1, 1), (r, g, b) => r < 100), greaterThan(500));
    final t = await f.text(0);
    final all = String.fromCharCodes([for (final c in t.chars) c.code]);
    expect(all, contains('Bail Application No. 1187 of 2025'));
    // Near the top left, where the page shows it.
    final first = t.chars.first.box;
    expect(first.left, closeTo(64 / 595, .02));
    expect(first.center.dy, closeTo((842 - 764) / 842, .02));
    await f.close();
  });

  for (final rotate in [0, 90, 180, 270]) {
    test('saved marks land where they were drawn, page turned $rotate°', () async {
      final f = await PdfFile.open(demoPdf(const [['Alpha beta gamma'], ['Second page']], rotate: rotate));
      const hl = Rect.fromLTRB(.2, .3, .6, .34), ul = Rect.fromLTRB(.2, .5, .6, .53);
      final out = await f.save(const [
        TextMark(0, [hl]),
        TextMark(0, [ul], underline: true),
        InkMark(0, [Offset(.2, .7), Offset(.5, .8), Offset(.8, .7)]),
        NoteMark(0, Offset(.8, .2), 'Cite § 480 — ₹50,000'),
      ]);
      await f.close();

      if (Platform.environment['PDF_OUT'] case final d?) File('$d/r$rotate.pdf').writeAsBytesSync(out);
      final g = await PdfFile.open(out);
      final b = await g.render(0, 600);
      expect(count(b, hl.deflate(.005), yellow), greaterThan(b.width * b.height * hl.width * hl.height * .7));
      expect(count(b, const Rect.fromLTRB(.2, .36, .6, .48), yellow), 0);
      // Along the bottom of the box, not its side.
      expect(count(b, Rect.fromLTRB(.2, ul.bottom - .008, .6, ul.bottom + .008), rotate == 0 ? blue : red), greaterThan(150));
      expect(count(b, const Rect.fromLTRB(.45, .77, .55, .82), red), greaterThan(20));
      final t = await g.text(0);
      expect(t.notes.single.text, 'Cite § 480 — ₹50,000');
      expect(t.notes.single.at.dx, closeTo(.8, .01));
      expect(t.notes.single.at.dy, closeTo(.2, .01));
      expect(String.fromCharCodes([for (final c in t.chars) c.code]), contains('Alpha beta gamma'));
      expect(count(await g.render(1, 600), const Rect.fromLTRB(0, 0, 1, 1), yellow), 0);
      await g.close();
    });
  }

  test('a file that is not a PDF is refused in plain words', () async {
    await expectLater(PdfFile.open(Uint8List.fromList('hello'.codeUnits)), throwsA(isA<PdfProblem>().having((e) => e.needsPassword, 'needsPassword', false)));
  });
}
