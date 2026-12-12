import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// A pin on the mock map, placed by fractional position (0..1).
class MapPin {
  const MapPin({required this.at, required this.label, this.color = AppColors.navy, this.icon});
  final Offset at;
  final String label;
  final Color color;
  final IconData? icon;
}

/// Stylised, offline map used in place of Google Maps for the mock build.
/// Draws a muted street grid, a river and a park; optional radius bands
/// (2 / 5 / 10 km) centred on [center].
class MapView extends StatefulWidget {
  const MapView({super.key, this.pins = const [], this.center = const Offset(0.5, 0.5), this.rings = false, this.pulse = false, this.activeRing = 0, this.selfLabel});
  final List<MapPin> pins;
  final Offset center;
  final bool rings;
  final bool pulse;
  final int activeRing;
  final String? selfLabel;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    if (widget.pulse) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      final center = Offset(widget.center.dx * size.width, widget.center.dy * size.height);
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(child: CustomPaint(painter: _StreetsPainter())),
          if (widget.rings)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) => CustomPaint(painter: _RingsPainter(center: center, active: widget.activeRing, t: widget.pulse ? _c.value : 0)),
              ),
            ),
          for (final p in widget.pins)
            Positioned(
              left: p.at.dx * size.width - 16,
              top: p.at.dy * size.height - 40,
              child: _Pin(pin: p),
            ),
          Positioned(
            left: center.dx - 11,
            top: center.dy - 11,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: AppColors.oxblood,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3.5),
                boxShadow: const [BoxShadow(color: Color(0x409B1C1C), blurRadius: 12, spreadRadius: 2)],
              ),
            ),
          ),
          if (widget.selfLabel != null)
            Positioned(
              left: center.dx + 16,
              top: center.dy - 12,
              child: _Label(widget.selfLabel!),
            ),
        ],
      );
    });
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(6), boxShadow: Shadows.soft),
        child: Text(text, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600)),
      );
}

class _Pin extends StatelessWidget {
  const _Pin({required this.pin});
  final MapPin pin;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 42,
      child: Column(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: pin.color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5), boxShadow: Shadows.soft),
            child: pin.icon != null
                ? Icon(pin.icon, size: 14, color: Colors.white)
                : Text(pin.label, style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
          ),
          CustomPaint(size: const Size(8, 6), painter: _TipPainter(pin.color)),
        ],
      ),
    );
  }
}

class _TipPainter extends CustomPainter {
  _TipPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StreetsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const AdaptiveColor(0xFFEDE9E1, 0xFF1A1D23));

    final rnd = math.Random(7);
    // City blocks
    final block = Paint()..color = const AdaptiveColor(0xFFE4DFD5, 0xFF22262D);
    for (double y = 0; y < s.height; y += 46) {
      for (double x = 0; x < s.width; x += 58) {
        final w = 40 + rnd.nextDouble() * 10;
        final h = 30 + rnd.nextDouble() * 8;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 6, y + 6, w, h), const Radius.circular(3)), block);
      }
    }

    // Park
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.08, s.height * 0.62, s.width * 0.26, s.height * 0.2), const Radius.circular(10)),
      Paint()..color = const AdaptiveColor(0xFFDCE5D6, 0xFF1B2A22),
    );

    // River
    final river = Path()
      ..moveTo(s.width * 0.72, -10)
      ..cubicTo(s.width * 0.62, s.height * 0.3, s.width * 0.92, s.height * 0.55, s.width * 0.78, s.height + 10);
    canvas.drawPath(river, Paint()
      ..color = const AdaptiveColor(0xFFD3DEE6, 0xFF1B2A3A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..strokeCap = StrokeCap.round);

    // Roads
    final road = Paint()
      ..color = const AdaptiveColor(0xFFFFFFFF, 0xFF363B45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    final minor = Paint()
      ..color = const AdaptiveColor(0xFFF8F6F2, 0xFF2A2E36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (double y = 0; y < s.height; y += 46) {
      canvas.drawLine(Offset(0, y + 2), Offset(s.width, y + 2), minor);
    }
    for (double x = 0; x < s.width; x += 58) {
      canvas.drawLine(Offset(x + 2, 0), Offset(x + 2, s.height), minor);
    }
    canvas.drawLine(Offset(0, s.height * 0.38), Offset(s.width, s.height * 0.46), road);
    canvas.drawLine(Offset(s.width * 0.32, 0), Offset(s.width * 0.42, s.height), road);
    final arterial = Path()
      ..moveTo(0, s.height * 0.86)
      ..quadraticBezierTo(s.width * 0.5, s.height * 0.7, s.width, s.height * 0.2);
    canvas.drawPath(arterial, road..strokeWidth = 9);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.center, required this.active, required this.t});
  final Offset center;
  final int active;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.shortestSide;
    final radii = [base * 0.18, base * 0.34, base * 0.52];
    for (var i = radii.length - 1; i >= 0; i--) {
      final on = i <= active;
      canvas.drawCircle(center, radii[i], Paint()..color = AppColors.oxblood.withValues(alpha: on ? 0.06 : 0.0));
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.oxblood.withValues(alpha: on ? 0.45 : 0.18);
      _dashedCircle(canvas, center, radii[i], stroke);
    }
    if (t > 0) {
      final r = radii[active.clamp(0, 2)] * t;
      canvas.drawCircle(center, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.oxblood.withValues(alpha: (1 - t) * 0.5));
    }
    // labels
    const labels = ['2 km', '5 km', '10 km'];
    for (var i = 0; i < radii.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: AppText.caption.copyWith(fontSize: 10, color: AppColors.oxblood.withValues(alpha: i <= active ? 0.9 : 0.45), fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center + Offset(-tp.width / 2, -radii[i] - tp.height - 2));
    }
  }

  void _dashedCircle(Canvas canvas, Offset c, double r, Paint p) {
    const dashes = 64;
    for (var i = 0; i < dashes; i += 1) {
      final a0 = (i / dashes) * 2 * math.pi;
      final a1 = a0 + (2 * math.pi / dashes) * 0.55;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a0, a1 - a0, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _RingsPainter old) => old.t != t || old.active != active;
}

/// Small "live location on" capsule shown over maps.
class LiveLocationBadge extends StatelessWidget {
  const LiveLocationBadge({super.key, this.text = 'Sharing live location'});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(Radii.pill), boxShadow: Shadows.soft),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.navigation, size: 13, color: AppColors.oxblood),
          const SizedBox(width: 6),
          Text(text, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600)),
        ]),
      );
}
