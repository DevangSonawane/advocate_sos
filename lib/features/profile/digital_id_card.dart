import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/ui.dart';
import 'digital_id_screen.dart' show DigitalIdData;

/// The Digital Advocate ID, issued after Bar Council verification. The QR
/// encodes `qrUrl` exactly as the server gave it.
class DigitalIdCard extends StatelessWidget {
  const DigitalIdCard({super.key, required this.data});
  final DigitalIdData data;

  @override
  Widget build(BuildContext context) {
    final d = data;
    // Laid out at one design size and scaled to fit, like a printed card:
    // small screens shrink it instead of cramping its contents.
    return AspectRatio(
      aspectRatio: _w / _h,
      child: FittedBox(
        child: SizedBox(
          width: _w,
          height: _h,
          // Printed-card type: fixed, so the layout never overflows.
          child: MediaQuery.withNoTextScaling(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.navyDeep,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [BoxShadow(color: Color(0x3307152F), blurRadius: 40, offset: Offset(0, 20))],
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
                        Row(
                          children: [
                            const Icon(LucideIcons.scale, size: 16, color: AppColors.brass),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text('DIGITAL ADVOCATE ID', style: AppText.overline.copyWith(color: AppColors.brass, letterSpacing: 1.6)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: AppColors.green.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(Radii.pill)),
                              child: Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(color: Color(0xFF7FD1A6), shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Active',
                                    style: AppText.caption.copyWith(color: const Color(0xFFB9E7CD), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (d.council != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            d.council!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption.copyWith(color: Colors.white.withValues(alpha: 0.5)),
                          ),
                        ],
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.brass.withValues(alpha: 0.6)),
                          ),
                          child: Avatar(d.name, size: 76, hue: 5, photoUrl: d.photoUrl, photoCacheKey: d.photoCacheKey),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          d.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.serifTitle.copyWith(color: Colors.white, fontSize: 24),
                        ),
                        if (d.practice != null) ...[const SizedBox(height: 4), Text(d.practice!, style: AppText.bodySm.copyWith(color: Colors.white.withValues(alpha: 0.6)))],
                        const Spacer(),
                        Container(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (d.enrolmentNo != null) ...[_Field('Enrolment no.', d.enrolmentNo!, mono: true), const SizedBox(height: 10)],
                                  _Field('ID number', d.idNumber, mono: true),
                                  if (d.issuedAt != null) ...[const SizedBox(height: 10), _Field('Verified on', DateFormat('d MMM y').format(d.issuedAt!))],
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                              child: QrImageView(data: d.qrUrl, size: 84, padding: EdgeInsets.zero, backgroundColor: Colors.white),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _w = 320.0;
  static const _h = _w / 0.62;
}

class _Field extends StatelessWidget {
  const _Field(this.k, this.v, {this.mono = false});
  final String k;
  final String v;
  final bool mono;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(k.toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5, color: Colors.white.withValues(alpha: 0.42))),
      const SizedBox(height: 3),
      Text(
        v,
        style: mono ? AppText.mono.copyWith(color: Colors.white, fontSize: 13) : AppText.label.copyWith(color: Colors.white),
      ),
    ],
  );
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
