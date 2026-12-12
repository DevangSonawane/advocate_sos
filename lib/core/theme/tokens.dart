import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// True while the app shows its dark palette. Set through
/// `Session.setDark`, which also repaints every open screen.
bool appDark = false;

/// A colour with a light and a dark value. It reads [appDark] each time it
/// is painted, so every `AppColors.x` (const included) follows the theme
/// without the screens knowing about it.
class AdaptiveColor extends Color {
  const AdaptiveColor(super.light, this.dark);
  final int dark;

  Color get _d => Color(dark);
  @override
  double get a => appDark ? _d.a : super.a;
  @override
  double get r => appDark ? _d.r : super.r;
  @override
  double get g => appDark ? _d.g : super.g;
  @override
  double get b => appDark ? _d.b : super.b;
}

/// Colour palette — "ink on paper" with a single oxblood accent reserved for
/// emergencies. Navy is the brand colour; brass marks verification/premium.
/// Every swatch has a dark-mode twin (second value).
abstract final class AppColors {
  // Surfaces
  static const paper = AdaptiveColor(0xFFFFFFFF, 0xFF0D0F14);
  static const surface = AdaptiveColor(0xFFFFFFFF, 0xFF171A21);
  static const surfaceSunk = AdaptiveColor(0xFFF4F3F0, 0xFF21252D);
  static const line = AdaptiveColor(0xFFECEAE6, 0xFF2A2E37);
  /// Hairline that outlines white cards on the white page.
  static const cardEdge = AdaptiveColor(0xFFEFEDEA, 0xFF242831);
  static const lineStrong = AdaptiveColor(0xFFDCD9D4, 0xFF3A3F4A);

  // Ink
  static const ink = AdaptiveColor(0xFF15181F, 0xFFECEDF0);
  static const ink2 = AdaptiveColor(0xFF474C58, 0xFFBCC0C8);
  static const ink3 = AdaptiveColor(0xFF878B95, 0xFF8C919B);
  static const ink4 = AdaptiveColor(0xFFB3B5BB, 0xFF5C616C);

  // Brand
  /// Advo360 navy, from the client's brand sheet. Lifted in dark mode so it
  /// still reads as a button and as link text on a near-black page.
  static const navy = AdaptiveColor(0xFF0B1F44, 0xFF4F72CC);
  static const navySoft = AdaptiveColor(0xFFE4E8F1, 0xFF1C2742);
  /// Deep brand navy for brand surfaces (ID card, premium). Same in both themes.
  static const navyDeep = Color(0xFF07152F);
  /// Advo360 royal gold: logo and brand moments, not body text on white.
  static const gold = Color(0xFFD4AF37);

  // Emergency
  static const oxblood = AdaptiveColor(0xFF9B1C1C, 0xFFD2463E);
  static const oxbloodDeep = AdaptiveColor(0xFF6E1212, 0xFF9E2620);
  static const oxbloodSoft = AdaptiveColor(0xFFF6E4E1, 0xFF3A1B1A);

  // Accents
  static const brass = AdaptiveColor(0xFFA67C37, 0xFFCDA25C);
  static const brassSoft = AdaptiveColor(0xFFF3EBDD, 0xFF2F2819);
  static const green = AdaptiveColor(0xFF2E6A4F, 0xFF5DB088);
  static const greenSoft = AdaptiveColor(0xFFE2EEE7, 0xFF16302A);
  static const amber = AdaptiveColor(0xFFB0701C, 0xFFDDA04A);
  static const amberSoft = AdaptiveColor(0xFFF6EBDB, 0xFF33281A);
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

/// System bars: transparent, drawn over by the app; icons follow the theme.
/// Contrast enforcement off so Android doesn't paint a grey scrim behind the
/// 3-button navigation bar.
SystemUiOverlayStyle get appOverlayStyle => SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: appDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: appDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarIconBrightness: appDark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    );
