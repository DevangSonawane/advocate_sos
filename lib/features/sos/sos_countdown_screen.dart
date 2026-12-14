import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import 'sos_active_screen.dart';

/// Full-screen countdown before an SOS is dispatched. Cancellable.
class SosCountdownScreen extends StatefulWidget {
  const SosCountdownScreen({super.key, this.categoryA = true, this.seconds = 5, this.autoStart = true});
  final bool categoryA;
  final int seconds;
  final bool autoStart;
  @override
  State<SosCountdownScreen> createState() => _SosCountdownScreenState();
}

class _SosCountdownScreenState extends State<SosCountdownScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.seconds),
  );
  Timer? _tick;
  late int left = widget.seconds;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      _c.forward();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() => left--);
        if (left <= 0) _send();
      });
    }
  }

  void _send() {
    _tick?.cancel();
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => SosActiveScreen(categoryA: widget.categoryA)));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    const anchor = Offset(0.5, 0.33);
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(children: [
        // Preview of exactly who is about to be alerted.
        Positioned.fill(
          child: LiveMap(
            zoom: 78,
            anchor: anchor,
            rings: const [2],
            showSelf: false,
            pins: [for (final p in _nearby) LivePin(p, kind: LivePinKind.nearby)],
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, anchor.dy * 2 - 1),
                  radius: 0.75,
                  colors: [AppColors.oxblood.withValues(alpha: 0.16 + 0.1 * _c.value), AppColors.oxblood.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: pad.top + 8,
          left: Space.gutter,
          right: Space.gutter,
          child: Row(children: [
            Flexible(child: _TopPill(icon: LucideIcons.siren, text: widget.categoryA ? 'Category A · Immediate' : 'Category B · Can wait', red: true)),
            const Spacer(),
            const Flexible(child: _TopPill(icon: LucideIcons.navigation, text: 'Shivajinagar')),
          ]),
        ),
        // Countdown sits exactly on your position.
        LayoutBuilder(builder: (context, box) {
          final c = Offset(box.maxWidth * anchor.dx, box.maxHeight * anchor.dy);
          return Stack(children: [
            Positioned(
              left: c.dx - 110,
              top: c.dy - 110,
              child: SizedBox(
                width: 220,
                height: 220,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(
                    painter: _Ring(_c.value),
                    child: Center(
                      child: Container(
                        width: 168,
                        height: 168,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Color(0x339B1C1C), blurRadius: 30, offset: Offset(0, 12))],
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 1.3, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                            child: Text('${left.clamp(0, 99)}', key: ValueKey(left), style: AppText.serifNumeral(88, color: AppColors.oxblood, w: FontWeight.w400).copyWith(height: 1)),
                          ),
                          const SizedBox(height: 4),
                          Text('SECONDS', style: AppText.overline.copyWith(fontSize: 10, letterSpacing: 1.6)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
        // Sheet
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, pad.bottom + Space.sm),
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [BoxShadow(color: Color(0x1A15181F), blurRadius: 24, offset: Offset(0, -6))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sending your SOS', style: AppText.h1),
              const SizedBox(height: 6),
              Text('Advocates within 2 km are alerted first. We widen the search until someone accepts.', style: AppText.body),
              const SizedBox(height: Space.lg),
              AppCard(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const _Stack(['Rohan Deshpande', 'Sana Shaikh', 'Vikram Patil']),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('38 advocates · 5 contacts', style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('Bar office-bearers after 10 min', style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: Space.lg),
              Row(children: [
                Expanded(flex: 3, child: AppButton('Cancel', tone: ButtonTone.dark, icon: LucideIcons.x, onTap: () => Navigator.of(context).pop())),
                const SizedBox(width: Space.sm),
                Expanded(flex: 2, child: AppButton('Send now', tone: ButtonTone.danger, onTap: _send)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  static const _nearby = [
    Offset(-0.7, -0.4), Offset(0.5, -0.9), Offset(1.3, 0.3), Offset(-1.4, 0.8), Offset(0.3, 1.2),
    Offset(-0.2, -1.6), Offset(1.7, -1.2), Offset(-1.9, -0.9), Offset(0.9, 1.9), Offset(-0.9, 1.7),
    Offset(2.1, 0.9), Offset(-2.3, 0.2), Offset(1.0, -0.2),
  ];
}

class _TopPill extends StatelessWidget {
  const _TopPill({required this.icon, required this.text, this.red = false});
  final IconData icon;
  final String text;
  final bool red;
  @override
  Widget build(BuildContext context) => Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: red ? AppColors.oxblood : AppColors.surface, borderRadius: BorderRadius.circular(999), boxShadow: Shadows.soft),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: red ? Colors.white : AppColors.ink2),
          const SizedBox(width: 7),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: red ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600))),
        ]),
      );
}

class _Stack extends StatelessWidget {
  const _Stack(this.names);
  final List<String> names;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 36 + 26.0 * (names.length - 1),
        height: 40,
        child: Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < names.length; i++)
            Positioned(
              left: 26.0 * i,
              top: 2,
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                padding: const EdgeInsets.all(2.5),
                child: Avatar(names[i], size: 32),
              ),
            ),
        ]),
      );
}

class _Ring extends CustomPainter {
  _Ring(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    canvas.drawCircle(c, r + 4, Paint()..color = Colors.white.withValues(alpha: 0.7));
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = AppColors.oxblood.withValues(alpha: 0.12));
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * (1 - t), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.oxblood);
  }

  @override
  bool shouldRepaint(covariant _Ring old) => old.t != t;
}
