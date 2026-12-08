import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Type scale.
///
/// Serif (Newsreader) carries editorial weight for page titles and large
/// numerals. Inter handles every piece of interface text. JetBrains Mono is
/// used only for identifiers such as CNR and enrolment numbers.
abstract final class AppText {
  static TextStyle _serif(double size, double height, {FontWeight w = FontWeight.w500, double ls = -0.3}) =>
      GoogleFonts.newsreader(fontSize: size, height: height, fontWeight: w, letterSpacing: ls, color: AppColors.ink);

  static TextStyle _sans(double size, double height, {FontWeight w = FontWeight.w400, double ls = -0.1, Color c = AppColors.ink}) =>
      GoogleFonts.inter(fontSize: size, height: height, fontWeight: w, letterSpacing: ls, color: c);

  // Brand serif — welcome, onboarding titles, ID card, big numerals only.
  static final display = _serif(36, 1.08, ls: -0.8);
  static final serifTitle = _serif(32, 1.1, ls: -0.7);

  // In-app headings — one sans family, weight does the work.
  static final h1 = _sans(26, 1.15, w: FontWeight.w600, ls: -0.8);
  static final h2 = _sans(21, 1.2, w: FontWeight.w600, ls: -0.5);
  static final h3 = _sans(17.5, 1.25, w: FontWeight.w600, ls: -0.3);

  // Interface — sans
  static final title = _sans(16.5, 1.3, w: FontWeight.w600, ls: -0.3);
  static final titleSm = _sans(15, 1.3, w: FontWeight.w600, ls: -0.2);
  static final body = _sans(14.5, 1.5, c: AppColors.ink2);
  static final bodyStrong = _sans(15, 1.5, w: FontWeight.w500);
  static final bodySm = _sans(13, 1.45, c: AppColors.ink2);
  static final label = _sans(13, 1.3, w: FontWeight.w600, ls: -0.05);
  static final caption = _sans(12, 1.35, w: FontWeight.w500, ls: 0, c: AppColors.ink3);
  static final overline = _sans(11, 1.2, w: FontWeight.w600, ls: 1.1, c: AppColors.ink3);
  static final button = _sans(15, 1.2, w: FontWeight.w600, ls: -0.1);
  static final tab = _sans(11, 1.2, w: FontWeight.w600, ls: 0.1);

  static final mono = GoogleFonts.jetBrainsMono(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w500, letterSpacing: 0.2, color: AppColors.ink2);

  /// Tabular figure numerals for counters and times.
  static TextStyle numeral(double size, {Color color = AppColors.ink, FontWeight w = FontWeight.w500}) => GoogleFonts.inter(
      fontSize: size * 0.9, height: 1, fontWeight: FontWeight.w600, letterSpacing: -0.04 * size, color: color, fontFeatures: const [FontFeature.tabularFigures()]);

  /// Serif figures for brand moments: keypad, OTP cells, SOS countdown.
  static TextStyle serifNumeral(double size, {Color color = AppColors.ink, FontWeight w = FontWeight.w500}) =>
      GoogleFonts.newsreader(fontSize: size, height: 1, fontWeight: w, letterSpacing: -1, color: color, fontFeatures: const [FontFeature.tabularFigures()]);
}
