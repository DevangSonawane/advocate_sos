import 'dart:convert';
import 'dart:typed_data';

/// A small real PDF for the demo (signed out) and tests: one page per list of
/// lines. [rotate] turns every page (90, 180, 270).
Uint8List demoPdf(List<List<String>> pages, {int rotate = 0}) {
  String esc(String s) => s.replaceAllMapped(RegExp(r'[\\()]'), (m) => '\\${m[0]}');
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [${[for (var i = 0; i < pages.length; i++) '${4 + i * 2} 0 R'].join(' ')}] /Count ${pages.length} >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Times-Roman >>',
    for (final (i, lines) in pages.indexed) ...[
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Rotate $rotate /Resources << /Font << /F1 3 0 R >> >> /Contents ${5 + i * 2} 0 R >>',
      () {
        final body = 'BT /F1 14 Tf 22 TL 64 760 Td ${[for (final l in lines) '(${esc(l)}) Tj T*'].join(' ')} ET';
        return '<< /Length ${body.length} >>\nstream\n$body\nendstream';
      }(),
    ],
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final at = <int>[];
  for (final (i, o) in objects.indexed) {
    at.add(out.length);
    out.write('${i + 1} 0 obj\n$o\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n${[for (final a in at) '${'$a'.padLeft(10, '0')} 00000 n \n'].join()}');
  out.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return latin1.encode(out.toString());
}

final demoBailApplication = demoPdf(const [
  [
    'IN THE COURT OF THE ADDITIONAL SESSIONS JUDGE, PUNE',
    'Bail Application No. 1187 of 2025',
    '',
    'Kunal Bhosale ... Applicant',
    'versus',
    'State of Maharashtra ... Respondent',
    '',
    'APPLICATION UNDER SECTION 483 OF THE BNSS, 2023',
    '',
    '1. The applicant is a permanent resident of Pune and has been',
    'employed with a reputed firm since 2019.',
    '',
    '2. The applicant has no criminal antecedents and has cooperated',
    'fully with the investigation.',
    '',
    '3. The chargesheet has been filed.',
  ],
  [
    '4. The applicant undertakes to abide by any conditions this Court',
    'may impose, including surrender of passport.',
    '',
    '5. Continued detention would serve no purpose as the investigation',
    'is complete.',
  ],
]);
