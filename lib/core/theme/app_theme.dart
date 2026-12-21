import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';
import 'typography.dart';

abstract final class AppTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  /// Theme for whichever palette is active ([appDark]).
  static ThemeData get current => appDark ? dark : light;

  static ThemeData _build(Brightness brightness) {
    final base = ThemeData(useMaterial3: true, brightness: brightness);
    final scheme = brightness == Brightness.dark ? const ColorScheme.dark() : const ColorScheme.light();
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: scheme.copyWith(
        primary: AppColors.navy,
        onPrimary: Colors.white,
        secondary: AppColors.brass,
        error: AppColors.oxblood,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        outline: AppColors.line,
      ),
      canvasColor: AppColors.paper,
      cardColor: AppColors.surface,
      textTheme: base.textTheme.apply(fontFamily: GoogleFonts.inter().fontFamily, bodyColor: AppColors.ink, displayColor: AppColors.ink),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: appOverlayStyle,
        titleTextStyle: AppText.title,
        iconTheme: const IconThemeData(color: AppColors.ink, size: 22),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      }),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: AppColors.navy),
    );
  }
}

/// Repaints every mounted screen after [appDark] changes, keeping navigation
/// and scroll state. Colours are [AdaptiveColor]s that read the flag when
/// painted, so the tree only has to be rebuilt, relaid out and repainted;
/// cached text paragraphs and box paints are dropped so they pick up the new
/// values too.
void repaintForTheme() {
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  final binding = WidgetsBinding.instance;
  final root = binding.rootElement;
  if (root == null) return;

  // Box decorations cache their Paint; swap each one out and back in.
  void resetPaints(RenderObject r) {
    if (r is RenderDecoratedBox) {
      final d = r.decoration;
      r.decoration = const BoxDecoration();
      r.decoration = d;
    }
    r.visitChildren(resetPaints);
  }

  for (final view in binding.renderViews) {
    resetPaints(view);
  }
  // Paragraphs bake their colours in; a font-change message rebuilds them.
  PaintingBinding.instance.handleSystemMessage(const {'type': 'fontsChange'});
  // Mark mounted elements dirty instead of calling buildOwner.reassemble(),
  // which asserts `_dependents.isEmpty` during active InheritedWidget updates.
  void rebuildAll(Element e) {
    if (e.mounted) {
      e.markNeedsBuild();
      e.visitChildren(rebuildAll);
    }
  }

  rebuildAll(root);
  binding.scheduleFrame();
}

/// iOS-style push used throughout the app.
Future<T?> push<T>(BuildContext context, Widget page, {bool fullscreen = false}) =>
    Navigator.of(context).push<T>(CupertinoPageRoute(builder: (_) => page, fullscreenDialog: fullscreen));
