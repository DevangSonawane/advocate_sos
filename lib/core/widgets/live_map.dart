import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// What a marker on [LiveMap] represents.
enum LivePinKind { nearby, alerted, accepted, reached, person }

/// A marker placed in kilometres relative to the user (who sits at 0,0).
class LivePin {
  const LivePin(this.km, {this.label = '', this.kind = LivePinKind.alerted, this.tag, this.appear = 1});
  final Offset km;
  final String label;
  final LivePinKind kind;
  final String? tag;
  final double appear;
}

/// Camera-driven mock city map, measured in kilometres.
///
/// Unlike [MapView] it has a real scale: [zoom] is pixels per km, so
/// animating it from ~75 to ~30 "zooms out" from the 2 km band to the
/// 5 km band, with streets, rings and markers all staying in place.
class LiveMap extends StatefulWidget {
  const LiveMap({
    super.key,
    this.zoom = 70,
    this.focus = Offset.zero,
    this.anchor = const Offset(0.5, 0.5),
    this.rings = const [],
    this.activeRing = -1,
    this.sweep = false,
    this.pins = const [],
    this.routes = const [],
    this.selfPulse = true,
    this.showSelf = true,
    this.selfLabel,
  });

  final double zoom;
  final Offset focus;
  final Offset anchor;
  final List<double> rings;
  final int activeRing;
  final bool sweep;
  final List<LivePin> pins;
  final List<List<Offset>> routes;
  final bool selfPulse;
  final bool showSelf;
  final String? selfLabel;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final cam = _Camera(widget.zoom, widget.focus, widget.anchor, size);
      final self = cam.project(Offset.zero);
      return ClipRect(
        child: Stack(children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _CityPainter(cam)))),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(
                painter: _OverlayPainter(
                  cam: cam,
                  rings: widget.rings,
                  active: widget.activeRing,
                  sweep: widget.sweep,
                  t: _c.value,
                  routes: widget.routes,
                  pulse: widget.selfPulse && widget.showSelf,
                  showSelf: widget.showSelf,
                ),
              ),
            ),
          ),
          for (final p in widget.pins) _pinAt(cam.project(p.km), p),
          if (widget.showSelf && widget.selfLabel != null)
            Positioned(left: self.dx + 16, top: self.dy - 13, child: _Tag(widget.selfLabel!, strong: true)),
        ]),
      );
    });
  }

  Widget _pinAt(Offset at, LivePin p) {
    final small = p.kind == LivePinKind.nearby;
    final d = small ? 12.0 : 34.0;
    return Positioned(
      left: at.dx - d / 2,
      top: at.dy - d / 2,
      child: Transform.scale(
        scale: Curves.easeOutBack.transform(p.appear.clamp(0, 1)),
        child: Opacity(
          opacity: p.appear.clamp(0, 1),
          child: small
              ? Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [BoxShadow(color: Color(0x260B1F44), blurRadius: 6, offset: Offset(0, 2))],
                  ),
                )
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  _Marker(p),
                  if (p.tag != null) ...[const SizedBox(width: 4), _Tag(p.tag!)],
                ]),
        ),
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker(this.p);
  final LivePin p;
  @override
  Widget build(BuildContext context) {
    final color = switch (p.kind) {
      LivePinKind.accepted || LivePinKind.reached => AppColors.green,
      LivePinKind.person => AppColors.oxblood,
      _ => AppColors.navy,
    };
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: p.kind == LivePinKind.reached
          ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
          : Text(p.label, style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.strong = false});
  final String text;
  final bool strong;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: strong ? AppColors.navy : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x1A15181F), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Text(text, style: AppText.caption.copyWith(color: strong ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600, fontSize: 11)),
      );
}

class _Camera {
  _Camera(this.zoom, this.focus, this.anchor, this.size);
  final double zoom;
  final Offset focus;
  final Offset anchor;
  final Size size;

  Offset project(Offset km) => Offset(anchor.dx * size.width + (km.dx - focus.dx) * zoom, anchor.dy * size.height + (km.dy - focus.dy) * zoom);

  Rect get visibleKm {
    final left = focus.dx - anchor.dx * size.width / zoom;
    final top = focus.dy - anchor.dy * size.height / zoom;
    return Rect.fromLTWH(left, top, size.width / zoom, size.height / zoom);
  }

  bool same(_Camera o) => o.zoom == zoom && o.focus == focus && o.anchor == anchor && o.size == size;
}

/// Streets, blocks, parks, a river and a few district names.
class _CityPainter extends CustomPainter {
  _CityPainter(this.cam);
  final _Camera cam;

  static const _cell = 0.55; // km
  static const _districts = [
    (Offset(-1.3, -1.6), 'SHIVAJINAGAR'),
    (Offset(-3.2, 1.9), 'DECCAN'),
    (Offset(3.6, -3.4), 'YERAWADA'),
    (Offset(-6.5, 3.2), 'KOTHRUD'),
    (Offset(1.2, 3.8), 'CAMP'),
    (Offset(-4.2, -5.6), 'AUNDH'),
  ];

  double _hash(int i, int j, int salt) {
    final h = math.sin(i * 127.1 + j * 311.7 + salt * 74.7) * 43758.5453;
    return h - h.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const AdaptiveColor(0xFFF8F5F0, 0xFF1A1D23));
    final v = cam.visibleKm;
    final z = cam.zoom;
    final cellPx = _cell * z;
    final gap = (cellPx * 0.14).clamp(1.2, 7.0);

    final blockA = Paint()..color = const AdaptiveColor(0xFFEAE5DC, 0xFF22262D);
    final blockB = Paint()..color = const AdaptiveColor(0xFFE5DFD4, 0xFF262A31);
    final park = Paint()..color = const AdaptiveColor(0xFFDDE7D5, 0xFF1B2A22);

    final i0 = (v.left / _cell).floor() - 1, i1 = (v.right / _cell).ceil() + 1;
    final j0 = (v.top / _cell).floor() - 1, j1 = (v.bottom / _cell).ceil() + 1;
    final radius = Radius.circular((cellPx * 0.06).clamp(1, 4));
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final o = cam.project(Offset(i * _cell, j * _cell));
        final r = _hash(i, j, 1);
        final paint = r < 0.06 ? park : (r < 0.5 ? blockA : blockB);
        if (cellPx > 34 && paint != park) {
          // Subdivide large cells so the city stays fine-grained when zoomed in.
          final half = cellPx / 2;
          for (var a = 0; a < 2; a++) {
            for (var b = 0; b < 2; b++) {
              canvas.drawRRect(
                RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + a * half + gap / 2, o.dy + b * half + gap / 2, half - gap * 0.75, half - gap * 0.75), radius),
                _hash(i * 2 + a, j * 2 + b, 3) < 0.5 ? blockA : blockB,
              );
            }
          }
        } else {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + gap / 2, o.dy + gap / 2, cellPx - gap, cellPx - gap), radius), paint);
        }
      }
    }

    // River
    final river = Path();
    var first = true;
    for (var y = v.top - 1; y <= v.bottom + 1; y += 0.25) {
      final p = cam.project(Offset(2.4 + 1.3 * math.sin(y / 2.6) + 0.25 * y, y));
      if (first) {
        river.moveTo(p.dx, p.dy);
        first = false;
      } else {
        river.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(river, Paint()
      ..color = const AdaptiveColor(0xFFD1DFE8, 0xFF1B2A3A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (0.32 * z).clamp(6, 30)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);

    // Arterial roads
    final w = (0.09 * z).clamp(3.0, 8.0);
    final casing = Paint()
      ..color = const AdaptiveColor(0xFFE2DACB, 0xFF2A2E36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w + 2
      ..strokeCap = StrokeCap.round;
    final road = Paint()
      ..color = const AdaptiveColor(0xFFFFFFFF, 0xFF363B45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    final far = v.inflate(20);
    final arterials = [
      [Offset(far.left, -0.85 + 0.08 * far.left), Offset(far.right, -0.85 + 0.08 * far.right)],
      [Offset(1.05 + 0.05 * far.top, far.top), Offset(1.05 + 0.05 * far.bottom, far.bottom)],
      [Offset(far.left, -0.33 * far.left + 2.4), Offset(far.right, -0.33 * far.right + 2.4)],
      [Offset(-2.6 - 0.1 * far.top, far.top), Offset(-2.6 - 0.1 * far.bottom, far.bottom)],
    ];
    for (final a in arterials) {
      canvas.drawLine(cam.project(a[0]), cam.project(a[1]), casing);
    }
    for (final a in arterials) {
      canvas.drawLine(cam.project(a[0]), cam.project(a[1]), road);
    }

    // District names
    for (final (at, name) in _districts) {
      final p = cam.project(at);
      if (!(Offset.zero & s).inflate(60).contains(p)) continue;
      final tp = TextPainter(
        text: TextSpan(text: name, style: AppText.overline.copyWith(fontSize: 9.5, letterSpacing: 1.8, color: const Color(0xFFAAA396))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _CityPainter old) => !old.cam.same(cam);
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.cam,
    required this.rings,
    required this.active,
    required this.sweep,
    required this.t,
    required this.routes,
    required this.pulse,
    required this.showSelf,
  });
  final _Camera cam;
  final List<double> rings;
  final int active;
  final bool sweep;
  final double t;
  final List<List<Offset>> routes;
  final bool pulse;
  final bool showSelf;

  @override
  void paint(Canvas canvas, Size size) {
    final c = cam.project(Offset.zero);

    // Radius bands
    for (var i = rings.length - 1; i >= 0; i--) {
      final r = rings[i] * cam.zoom;
      final on = i <= active;
      if (on) canvas.drawCircle(c, r, Paint()..color = AppColors.oxblood.withValues(alpha: 0.05));
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 1.5 : 1.1
        ..color = AppColors.oxblood.withValues(alpha: on ? 0.55 : 0.28);
      if (on) {
        canvas.drawCircle(c, r, stroke);
      } else {
        _dashed(canvas, c, r, stroke);
      }
    }

    // Radar sweep inside the active band
    if (sweep && active >= 0 && active < rings.length) {
      final r = rings[active] * cam.zoom;
      final a = t * 2 * math.pi;
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawArc(
        rect,
        a - math.pi / 2.2,
        math.pi / 2.2,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: math.pi / 2.2,
            colors: [AppColors.oxblood.withValues(alpha: 0), AppColors.oxblood.withValues(alpha: 0.2)],
            transform: GradientRotation(a - math.pi / 2.2),
          ).createShader(rect),
      );
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r, Paint()
        ..color = AppColors.oxblood.withValues(alpha: 0.45)
        ..strokeWidth = 1.4);
    }

    // Ring labels
    for (var i = 0; i < rings.length; i++) {
      final r = rings[i] * cam.zoom;
      final top = c - Offset(0, r);
      if (top.dy < -10 || top.dy > size.height || r < 70) continue;
      final on = i <= active;
      final tp = TextPainter(
        text: TextSpan(
          text: '${rings[i] % 1 == 0 ? rings[i].toInt() : rings[i]} km',
          style: AppText.caption.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700, color: on ? Colors.white : AppColors.oxblood),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final box = RRect.fromRectAndRadius(Rect.fromCenter(center: top, width: tp.width + 14, height: tp.height + 6), const Radius.circular(99));
      canvas.drawRRect(box, Paint()..color = on ? AppColors.oxblood : Colors.white);
      if (!on) {
        canvas.drawRRect(box, Paint()
          ..style = PaintingStyle.stroke
          ..color = AppColors.oxblood.withValues(alpha: 0.3));
      }
      tp.paint(canvas, top - Offset(tp.width / 2, tp.height / 2));
    }

    // Routes
    for (final route in routes) {
      if (route.length < 2) continue;
      final path = Path()..moveTo(cam.project(route.first).dx, cam.project(route.first).dy);
      for (final p in route.skip(1)) {
        final q = cam.project(p);
        path.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white);
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.green);
    }

    if (!showSelf) return;
    // You
    if (pulse) {
      for (final k in [0.0, 0.5]) {
        final tt = (t + k) % 1;
        canvas.drawCircle(c, 12 + 34 * Curves.easeOut.transform(tt), Paint()..color = AppColors.oxblood.withValues(alpha: 0.22 * (1 - tt)));
      }
    }
    canvas.drawCircle(c + const Offset(0, 1.5), 13, Paint()
      ..color = const Color(0x2215181F)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawCircle(c, 12.5, Paint()..color = Colors.white);
    canvas.drawCircle(c, 8.5, Paint()..color = AppColors.oxblood);
  }

  void _dashed(Canvas canvas, Offset c, double r, Paint p) {
    final n = (2 * math.pi * r / 9).clamp(24, 220).round();
    for (var i = 0; i < n; i++) {
      final a0 = i / n * 2 * math.pi;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a0, (2 * math.pi / n) * 0.5, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _OverlayPainter old) => true;
}
