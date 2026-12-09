import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colour palette — "ink on paper" with a single oxblood accent reserved for
/// emergencies. Navy is the brand colour; brass marks verification/premium.
abstract final class AppColors {
  // Surfaces
  static const paper = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSunk = Color(0xFFF4F3F0);
  static const line = Color(0xFFECEAE6);
  /// Hairline that outlines white cards on the white page.
  static const cardEdge = Color(0xFFEFEDEA);
  static const lineStrong = Color(0xFFDCD9D4);

  // Ink
  static const ink = Color(0xFF15181F);
  static const ink2 = Color(0xFF474C58);
  static const ink3 = Color(0xFF878B95);
  static const ink4 = Color(0xFFB3B5BB);

  // Brand
  /// Advo360 navy, from the client's brand sheet.
  static const navy = Color(0xFF0B1F44);
  static const navySoft = Color(0xFFE4E8F1);
  static const navyDeep = Color(0xFF07152F);
  /// Advo360 royal gold: logo and brand moments, not body text on white.
  static const gold = Color(0xFFD4AF37);

  // Emergency
  static const oxblood = Color(0xFF9B1C1C);
  static const oxbloodDeep = Color(0xFF6E1212);
  static const oxbloodSoft = Color(0xFFF6E4E1);

  // Accents
  static const brass = Color(0xFFA67C37);
  static const brassSoft = Color(0xFFF3EBDD);
  static const green = Color(0xFF2E6A4F);
  static const greenSoft = Color(0xFFE2EEE7);
  static const amber = Color(0xFFB0701C);
  static const amberSoft = Color(0xFFF6EBDB);
}

/// 4-pt spacing scale.
abstract final class Space {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;

  /// Horizontal page gutter.
  static const gutter = 20.0;

  /// Bottom space a tab screen leaves so its last item clears the floating bar.
  static const dock = 132.0;
}

abstract final class Radii {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 20.0;
  static const xl = 26.0;
  static const pill = 999.0;

  static final rSm = BorderRadius.circular(sm);
  static final rMd = BorderRadius.circular(md);
  static final rLg = BorderRadius.circular(lg);
  static final rXl = BorderRadius.circular(xl);
}

abstract final class Shadows {
  static const soft = [
    BoxShadow(color: Color(0x0F0B1F44), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0815181F), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const lifted = [
    BoxShadow(color: Color(0x1415181F), blurRadius: 32, offset: Offset(0, 12)),
    BoxShadow(color: Color(0x0A15181F), blurRadius: 4, offset: Offset(0, 1)),
  ];
}

/// System bars: transparent, drawn over by the app, dark icons. Contrast
/// enforcement off so Android doesn't paint a grey scrim behind the
/// 3-button navigation bar.
const appOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Color(0x00000000),
  systemNavigationBarDividerColor: Color(0x00000000),
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
  systemStatusBarContrastEnforced: false,
);
