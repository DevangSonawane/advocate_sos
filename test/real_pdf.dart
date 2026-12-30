import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:advocate_sos/core/pdf/pdf_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real engine for widget tests: its work runs outside the test's fake
/// clock, which would otherwise hold it up.
class RealPdf implements PdfFile {
  RealPdf._(this._f);
  final PdfFile _f;
  static Future<PdfFile> open(Uint8List bytes, {String? password}) => _real(() async => RealPdf._(await PdfFile.open(bytes, password: password)));

  @override
  List<Size> get pages => _f.pages;
  @override
  Future<PdfBitmap> render(int page, int width) => _real(() => _f.render(page, width));
  @override
  Future<PdfPageText> text(int page) => _real(() => _f.text(page));
  @override
  Future<Uint8List> save(List<PdfMark> marks) => _real(() => _f.save(marks));
  @override
  Future<void> close() => _real(_f.close);
}

/// Errors don't pass from one zone to another, so they are carried over.
Future<T> _real<T>(Future<T> Function() work) async {
  final (v, e) = await Zone.root.run(() => work().then<(T?, Object?)>((v) => (v, null), onError: (Object e) => (null, e)));
  if (e != null) throw e;
  return v as T;
}

/// Lets real work finish between frames.
Future<void> settleReal(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}
