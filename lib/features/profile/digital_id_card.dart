import 'dart:math' as math;

import '../../core/ui.dart';
import '../../data/mock.dart';

/// The Digital Advocate ID, issued after Bar Council verification.
class DigitalIdCard extends StatelessWidget {
  const DigitalIdCard({super.key});

  @override
  Widget build(BuildContext context) {
    final me = Mock.me;
    return AspectRatio(
      aspectRatio: 0.66,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.navyDeep,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x33111C33), blurRadius: 40, offset: Offset(0, 20))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _Guilloche())),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(LucideIcons.scale, size: 16, color: AppColors.brass),
                    const SizedBox(width: 8),
                    Text('DIGITAL ADVOCATE ID', style: AppText.overline.copyWith(color: AppColors.brass, letterSpacing: 1.6)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.green.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Row(children: [
                        Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF7FD1A6), shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Text('Active', style: AppText.caption.copyWith(color: const Color(0xFFB9E7CD), fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text('Bar Council of Maharashtra & Goa', style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.5))),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.brass.withValues(alpha: 0.6))),
                    child: const Avatar('Meera Kulkarni', size: 76, hue: 5),
                  ),
                  const SizedBox(height: 16),
                  Text(me.name, style: AppText.serifTitle.copyWith(color: Colors.white, fontSize: 26)),
                  const SizedBox(height: 4),
                  Text(me.practice, style: AppText.bodySm.copyWith(color: Colors.white.withValues(alpha: 0.6))),
                  const Spacer(),
                  Container(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                  const SizedBox(height: 14),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _Field('Enrolment no.', me.enrolment, mono: true),
                        const SizedBox(height: 10),
                        _Field('Bar Association', me.barAssociation),
                        const SizedBox(height: 10),
                        const _Field('Verified on', '08 Dec 2026'),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(10)),
                      child: const CustomPaint(size: Size.square(72), painter: QrPainter(seed: 2318)),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.k, this.v, {this.mono = false});
  final String k;
  final String v;
  final bool mono;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k.toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5, color: Colors.white.withValues(alpha: 0.42))),
        const SizedBox(height: 3),
        Text(v, style: mono ? AppText.mono.copyWith(color: Colors.white, fontSize: 13) : AppText.label.copyWith(color: Colors.white)),
      ]);
}

/// Fine engraved line pattern, as on banknotes and certificates.
class _Guilloche extends CustomPainter {
  const _Guilloche();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = AppColors.brass.withValues(alpha: 0.10);
    final c = Offset(s.width * 0.95, s.height * 0.18);
    for (var k = 0; k < 18; k++) {
      final path = Path();
      final base = 60.0 + k * 9;
      for (var i = 0; i <= 360; i++) {
        final a = i * math.pi / 180;
        final r = base + 6 * math.sin(a * 12 + k * 0.4);
        final pt = c + Offset(math.cos(a), math.sin(a)) * r;
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Deterministic QR-like pattern for mock IDs (not a scannable code).
class QrPainter extends CustomPainter {
  const QrPainter({this.seed = 1, this.color = AppColors.ink});
  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 25;
    final cell = size.width / n;
    final paint = Paint()..color = color;
    final rnd = math.Random(seed);
    bool inFinder(int x, int y) => (x < 8 && y < 8) || (x > n - 9 && y < 8) || (x < 8 && y > n - 9);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (inFinder(x, y)) continue;
        if (rnd.nextDouble() > 0.52) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.2, cell + 0.2), paint);
      }
    }
    void finder(double ox, double oy) {
      canvas.drawRect(Rect.fromLTWH(ox, oy, cell * 7, cell * 7), paint);
      canvas.drawRect(Rect.fromLTWH(ox + cell, oy + cell, cell * 5, cell * 5), Paint()..color = AppColors.paper);
      canvas.drawRect(Rect.fromLTWH(ox + cell * 2, oy + cell * 2, cell * 3, cell * 3), paint);
    }

    finder(0, 0);
    finder(size.width - cell * 7, 0);
    finder(0, size.height - cell * 7);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
