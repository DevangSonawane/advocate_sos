import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Advo360 brand marks: the Lady Justice emblem and the wordmark.

/// Width / height of assets/images/monogram.png.
const monogramAspect = 900 / 914;

/// The Advocate 360 Lady Justice & compass emblem (assets/images/monogram.png).
class Monogram extends StatelessWidget {
  const Monogram({super.key, this.width, this.height, this.glint});

  /// Give one of [width] or [height]; the other follows [monogramAspect].
  final double? width;
  final double? height;

  /// Position of a passing highlight, 0..1 across the mark. Null for none.
  final double? glint;

  @override
  Widget build(BuildContext context) {
    final w = width ?? (height != null ? height! * monogramAspect : null);
    final h = height ?? (width != null ? width! / monogramAspect : null);
    Widget img = Image.asset('assets/images/monogram.png', width: w, height: h, fit: BoxFit.contain, filterQuality: FilterQuality.high);
    final g = glint;
    if (g != null && g > 0 && g < 1) {
      img = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) {
          final x = -0.4 + 1.8 * g;
          return LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: const [Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)],
            stops: [(x - 0.16).clamp(0.0, 1.0), x.clamp(0.0, 1.0), (x + 0.16).clamp(0.0, 1.0)],
          ).createShader(r);
        },
        child: img,
      );
    }
    return img;
  }
}

/// "Advo" in navy (or white on dark) with "360" in gold.
class Advo360Wordmark extends StatelessWidget {
  const Advo360Wordmark({super.key, this.size = 22, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'Advo',
          style: TextStyle(color: onDark ? Colors.white : AppColors.navy),
        ),
        const TextSpan(
          text: '360',
          style: TextStyle(color: AppColors.gold),
        ),
      ],
    ),
    style: AppText.display.copyWith(fontSize: size, fontWeight: FontWeight.w600, letterSpacing: -0.2, height: 1),
  );
}
