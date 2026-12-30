import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:ffi/ffi.dart';
import 'package:pdfium_flutter/pdfium_flutter.dart';

/// Why a PDF couldn't be opened or saved, in words to show.
class PdfProblem implements Exception {
  const PdfProblem(this.message, {this.needsPassword = false});
  final String message;
  final bool needsPassword;
  @override
  String toString() => message;
}

/// Something added to a page. Points and boxes are fractions (0…1) of the
/// page as shown, from the top left, so they fit any zoom.
sealed class PdfMark {
  const PdfMark(this.page);
  final int page;
}

/// Highlight or underline: one box per line of text.
class TextMark extends PdfMark {
  const TextMark(super.page, this.rects, {this.underline = false});
  final List<Rect> rects;
  final bool underline;
}

class InkMark extends PdfMark {
  const InkMark(super.page, this.points);
  final List<Offset> points;
}

class NoteMark extends PdfMark {
  const NoteMark(super.page, this.at, this.text);
  final Offset at;
  final String text;
}

/// A page's letters in reading order, and the notes already in the file.
class PdfPageText {
  const PdfPageText(this.chars, this.notes);
  final List<({int code, Rect box})> chars;
  final List<NoteMark> notes;
}

typedef PdfBitmap = ({Uint8List bgra, int width, int height});

/// The PDF kept open by the annotator. An interface so tests can stand in.
abstract class PdfFile {
  /// Page sizes in points, as shown (rotation applied).
  List<Size> get pages;
  Future<PdfBitmap> render(int page, int width);
  Future<PdfPageText> text(int page);

  /// The whole file with [marks] added as standard PDF annotations, which
  /// other PDF apps can show, edit and remove.
  Future<Uint8List> save(List<PdfMark> marks);
  Future<void> close();

  static Future<PdfFile> open(Uint8List bytes, {String? password}) => _PdfiumFile.open(bytes, password);
}

const _yellow = (242, 208, 107);
const _navy = (31, 58, 95);
const _red = (122, 31, 43);

/// How wide a drawn line is, as a fraction of the page width.
const pdfInkWidth = 0.0045;

/// PDFium (Chrome's PDF engine). It isn't thread-safe, so calls run one at a
/// time, each in its own isolate so a heavy page never freezes the screen.
class _PdfiumFile implements PdfFile {
  _PdfiumFile(this._file, this._password, this.pages);
  final File _file;
  final String? _password;
  @override
  final List<Size> pages;

  static Future<void> _last = Future.value();

  static Future<T> _queue<T>(FutureOr<T> Function() job) {
    final r = _last.then((_) => Isolate.run(job));
    _last = r.then<void>((_) {}, onError: (_) {});
    return r;
  }

  static Future<PdfFile> open(Uint8List bytes, String? password) async {
    final dir = await Directory.systemTemp.createTemp('pdf');
    final file = File('${dir.path}/a.pdf');
    try {
      await file.writeAsBytes(bytes, flush: true);
      final path = file.path;
      final sizes = await _queue(() => _with(path, password, _sizes));
      return _PdfiumFile(file, password, [for (final (w, h) in sizes) Size(w, h)]);
    } catch (_) {
      await _drop(file);
      rethrow;
    }
  }

  static Future<void> _drop(File f) async {
    try {
      await f.parent.delete(recursive: true);
    } catch (_) {}
  }

  @override
  Future<PdfBitmap> render(int page, int width) {
    final path = _file.path, pw = _password;
    return _queue(() => _with(path, pw, (p, doc) => _render(p, doc, page, width)));
  }

  @override
  Future<PdfPageText> text(int page) {
    final path = _file.path, pw = _password;
    return _queue(() => _with(path, pw, (p, doc) => _text(p, doc, page)));
  }

  @override
  Future<Uint8List> save(List<PdfMark> marks) {
    final path = _file.path, pw = _password;
    return _queue(() => _with(path, pw, (p, doc) => _save(p, doc, marks)));
  }

  /// After the calls still running, which read the file.
  @override
  Future<void> close() => _last.then((_) => _drop(_file));
}

// ───────────────────── inside the isolate ─────────────────────

T _with<T>(String path, String? password, T Function(PDFium p, FPDF_DOCUMENT doc) work) => using((a) {
      final p = pdfiumBindings;
      // Does nothing after the first time in this process.
      p.FPDF_InitLibraryWithConfig(a<FPDF_LIBRARY_CONFIG>()..ref.version = 2);
      final doc = p.FPDF_LoadDocument(path.toNativeUtf8(allocator: a).cast(), password == null ? nullptr : password.toNativeUtf8(allocator: a).cast());
      if (doc == nullptr) {
        throw p.FPDF_GetLastError() == FPDF_ERR_PASSWORD
            ? PdfProblem(password == null ? 'This PDF is locked with a password.' : 'That password didn\'t open the PDF.', needsPassword: true)
            : const PdfProblem('This file couldn\'t be opened as a PDF. It may be damaged.');
      }
      try {
        return work(p, doc);
      } finally {
        p.FPDF_CloseDocument(doc);
      }
    });

T _onPage<T>(PDFium p, FPDF_DOCUMENT doc, int i, T Function(FPDF_PAGE page) work) {
  final page = p.FPDF_LoadPage(doc, i);
  if (page == nullptr) throw PdfProblem('Page ${i + 1} couldn\'t be read.');
  try {
    return work(page);
  } finally {
    p.FPDF_ClosePage(page);
  }
}

List<(double, double)> _sizes(PDFium p, FPDF_DOCUMENT doc) => using((a) {
      final n = p.FPDF_GetPageCount(doc);
      if (n < 1) throw const PdfProblem('This PDF has no pages.');
      final s = a<FS_SIZEF>();
      return [
        for (var i = 0; i < n; i++)
          if (p.FPDF_GetPageSizeByIndexF(doc, i, s) != 0 && s.ref.width > 0 && s.ref.height > 0) (s.ref.width, s.ref.height) else (595.0, 842.0),
      ];
    });

PdfBitmap _render(PDFium p, FPDF_DOCUMENT doc, int i, int width) => _onPage(p, doc, i, (page) {
      final height = (width * p.FPDF_GetPageHeightF(page) / p.FPDF_GetPageWidthF(page)).round().clamp(1, 12000);
      final bmp = p.FPDFBitmap_CreateEx(width, height, FPDFBitmap_BGRA, nullptr, width * 4);
      if (bmp == nullptr) throw const PdfProblem('This page is too large to show.');
      try {
        p.FPDFBitmap_FillRect(bmp, 0, 0, width, height, 0xFFFFFFFF);
        p.FPDF_RenderPageBitmap(bmp, page, 0, 0, width, height, 0, FPDF_ANNOT);
        return (bgra: Uint8List.fromList(p.FPDFBitmap_GetBuffer(bmp).cast<Uint8>().asTypedList(width * height * 4)), width: width, height: height);
      } finally {
        p.FPDFBitmap_Destroy(bmp);
      }
    });

/// Turns page coordinates (from the bottom left, before rotation) into
/// fractions of the page as shown, and back. PDFium does the sums, so crop
/// boxes and rotated pages come out right.
class _Space {
  _Space(this.p, this.page, Allocator a) : _ix = a<Int>(), _iy = a<Int>(), _dx = a<Double>(), _dy = a<Double>();
  static const _n = 1000000;
  final PDFium p;
  final FPDF_PAGE page;
  final Pointer<Int> _ix, _iy;
  final Pointer<Double> _dx, _dy;

  Offset shown(double x, double y) {
    p.FPDF_PageToDevice(page, 0, 0, _n, _n, 0, x, y, _ix, _iy);
    return Offset(_ix.value / _n, _iy.value / _n);
  }

  Rect shownRect(double l, double t, double r, double b) => Rect.fromPoints(shown(l, t), shown(r, b));

  Offset inPage(Offset o) {
    p.FPDF_DeviceToPage(page, 0, 0, _n, _n, 0, (o.dx * _n).round(), (o.dy * _n).round(), _dx, _dy);
    return Offset(_dx.value, _dy.value);
  }

  Rect inPageRect(Rect r) => Rect.fromPoints(inPage(r.topLeft), inPage(r.bottomRight));
}

PdfPageText _text(PDFium p, FPDF_DOCUMENT doc, int i) => _onPage(p, doc, i, (page) => using((a) {
      final space = _Space(p, page, a);
      final r = a<FS_RECTF>();
      final chars = <({int code, Rect box})>[];
      final t = p.FPDFText_LoadPage(page);
      if (t != nullptr) {
        try {
          final n = p.FPDFText_CountChars(t);
          for (var c = 0; c < n; c++) {
            if (p.FPDFText_GetLooseCharBox(t, c, r) == 0) continue;
            final box = space.shownRect(r.ref.left, r.ref.top, r.ref.right, r.ref.bottom);
            if (box.width > 0 && box.height > 0) chars.add((code: p.FPDFText_GetUnicode(t, c), box: box));
          }
        } finally {
          p.FPDFText_ClosePage(t);
        }
      }
      final notes = <NoteMark>[];
      final key = 'Contents'.toNativeUtf8(allocator: a);
      for (var k = 0; k < p.FPDFPage_GetAnnotCount(page); k++) {
        final an = p.FPDFPage_GetAnnot(page, k);
        if (an == nullptr) continue;
        if (p.FPDFAnnot_GetSubtype(an) == FPDF_ANNOT_TEXT && p.FPDFAnnot_GetRect(an, r) != 0) {
          final len = p.FPDFAnnot_GetStringValue(an, key.cast(), nullptr, 0);
          final buf = a<Uint16>(len ~/ 2 + 1);
          p.FPDFAnnot_GetStringValue(an, key.cast(), buf.cast(), len);
          final s = String.fromCharCodes(buf.asTypedList(len ~/ 2)).replaceAll('\u0000', '');
          if (s.trim().isNotEmpty) notes.add(NoteMark(i, space.shownRect(r.ref.left, r.ref.top, r.ref.right, r.ref.bottom).center, s));
        }
        p.FPDFPage_CloseAnnot(an);
      }
      return PdfPageText(chars, notes);
    }));

Uint8List _save(PDFium p, FPDF_DOCUMENT doc, List<PdfMark> marks) {
  final byPage = <int, List<PdfMark>>{};
  for (final m in marks) {
    (byPage[m.page] ??= []).add(m);
  }
  for (final e in byPage.entries) {
    _onPage(p, doc, e.key, (page) {
      using((a) {
        final space = _Space(p, page, a);
        for (final m in e.value) {
          _add(p, page, space, m, a);
        }
      });
    });
    // Drawing the page once writes each mark's looks into the file, for apps
    // that don't draw annotations themselves.
    _render(p, doc, e.key, 64);
  }
  return _bytes(p, doc);
}

void _add(PDFium p, FPDF_PAGE page, _Space space, PdfMark m, Allocator a) {
  // PDFium underlines along the page's own bottom edge, which is the side of
  // a rotated page: draw a line there instead.
  if (m is TextMark && m.underline && p.FPDFPage_GetRotation(page) != 0) {
    for (final r in m.rects) {
      _add(p, page, space, InkMark(m.page, [r.bottomLeft, r.bottomRight]), a);
    }
    return;
  }
  final annot = p.FPDFPage_CreateAnnot(page, switch (m) { TextMark(underline: true) => FPDF_ANNOT_UNDERLINE, TextMark() => FPDF_ANNOT_HIGHLIGHT, InkMark() => FPDF_ANNOT_INK, NoteMark() => FPDF_ANNOT_TEXT });
  if (annot == nullptr) throw const PdfProblem('This PDF doesn\'t allow annotations.');
  try {
    void rect(Rect r) => p.FPDFAnnot_SetRect(
        annot,
        a<FS_RECTF>()
          ..ref.left = r.left
          ..ref.bottom = r.top
          ..ref.right = r.right
          ..ref.top = r.bottom);
    void colour((int, int, int) c) => p.FPDFAnnot_SetColor(annot, FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color, c.$1, c.$2, c.$3, 255);
    // Shown on paper too.
    p.FPDFAnnot_SetFlags(annot, FPDF_ANNOT_FLAG_PRINT);
    switch (m) {
      case TextMark():
        colour(m.underline ? _navy : _yellow);
        Rect? all;
        for (final r in m.rects) {
          final tl = space.inPage(r.topLeft), tr = space.inPage(r.topRight), bl = space.inPage(r.bottomLeft), br = space.inPage(r.bottomRight);
          p.FPDFAnnot_AppendAttachmentPoints(
              annot,
              a<FS_QUADPOINTSF>()
                ..ref.x1 = tl.dx
                ..ref.y1 = tl.dy
                ..ref.x2 = tr.dx
                ..ref.y2 = tr.dy
                ..ref.x3 = bl.dx
                ..ref.y3 = bl.dy
                ..ref.x4 = br.dx
                ..ref.y4 = br.dy);
          final x = space.inPageRect(r);
          all = all?.expandToInclude(x) ?? x;
        }
        if (all != null) rect(all);
      case InkMark():
        colour(_red);
        final pts = [for (final o in m.points) space.inPage(o)];
        final w = p.FPDF_GetPageWidthF(page) * pdfInkWidth;
        final n = a<FS_POINTF>(pts.length);
        var box = Rect.fromPoints(pts.first, pts.first);
        for (final (i, o) in pts.indexed) {
          n[i]
            ..x = o.dx
            ..y = o.dy;
          box = box.expandToInclude(Rect.fromPoints(o, o));
        }
        p.FPDFAnnot_AddInkStroke(annot, n, pts.length);
        p.FPDFAnnot_SetBorder(annot, 0, 0, w);
        rect(box.inflate(w));
      case NoteMark():
        colour(_yellow);
        rect(Rect.fromCenter(center: space.inPage(m.at), width: 20, height: 20));
        p.FPDFAnnot_SetStringValue(annot, 'Contents'.toNativeUtf8(allocator: a).cast(), m.text.toNativeUtf16(allocator: a).cast());
    }
  } finally {
    p.FPDFPage_CloseAnnot(annot);
  }
}

Uint8List _bytes(PDFium p, FPDF_DOCUMENT doc) {
  final out = BytesBuilder();
  final write = NativeCallable<Int Function(Pointer<FPDF_FILEWRITE_>, Pointer<Void>, UnsignedLong)>.isolateLocal((Pointer<FPDF_FILEWRITE_> _, Pointer<Void> data, int size) {
    out.add(data.cast<Uint8>().asTypedList(size));
    return 1;
  }, exceptionalReturn: 0);
  try {
    final ok = using((a) => p.FPDF_SaveAsCopy(doc, a<FPDF_FILEWRITE>()
      ..ref.version = 1
      ..ref.WriteBlock = write.nativeFunction, 0));
    if (ok == 0) throw const PdfProblem('The PDF couldn\'t be saved.');
    return out.takeBytes();
  } finally {
    write.close();
  }
}
