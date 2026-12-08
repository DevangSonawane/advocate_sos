import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../state/session.dart';
import 'auth_screen.dart';

/// First screen. The engraved scales float over navy cloth; a curved paper
/// panel holds the promise and a single way in.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  /// Launch sequence. Frame one is pixel-identical to the native splash
  /// (flat navy, scales centred at 140dp); then the cloth fades in, the
  /// scales glide up into place and grow, and the paper panel rises.
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))..repeat();
  final _slot = GlobalKey();
  Rect? _target;

  static const splashNavy = Color(0xFF061C35);
  static const _splashH = 140.0; // matches the native splash art
  static const _aspect = 520 / 592;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryStart());
  }

  /// On Android the first frames can lay out before the window has its
  /// real size; wait for a real slot before starting the sequence.
  void _tryStart() {
    if (!mounted) return;
    if (_measure()) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted) _intro.forward();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryStart());
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  /// Measures the resting slot for the scales. Returns false until it is real.
  bool _measure() {
    if (!mounted) return false;
    final box = _slot.currentContext?.findRenderObject() as RenderBox?;
    final stack = context.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.hasSize || box.size.isEmpty || stack.size.isEmpty) return false;
    final r = box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
    if (r != _target) setState(() => _target = r);
    return true;
  }

  @override
  void dispose() {
    _intro.dispose();
    _sway.dispose();
    super.dispose();
  }

  void _start(Role role) => openAuth(context, role);

  double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appOverlayStyle.copyWith(statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark),
      child: Scaffold(
        backgroundColor: splashNavy,
        body: AnimatedBuilder(
          animation: Listenable.merge([_intro, _sway]),
          builder: (context, _) {
            if (_intro.isCompleted) WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
            final t = _intro.value;
            final bgT = _seg(t, 0.0, 0.5, Curves.easeOut);
            final moveT = _seg(t, 0.08, 0.68, Curves.easeInOutCubic);
            final panelT = _seg(t, 0.42, 1.0);
            final markT = _seg(t, 0.6, 0.95);
            final settled = _seg(t, 0.7, 1.0);

            // Scales: splash rect → its resting slot above the panel.
            final splashRect = Rect.fromCenter(center: size.center(Offset.zero), width: _splashH * _aspect, height: _splashH);
            final target = _target ?? splashRect;
            final rect = Rect.lerp(splashRect, target, moveT)!;
            final sw = math.sin(_sway.value * 2 * math.pi) * settled;

            return Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: bgT,
                  child: Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover),
                ),
                Column(
                  children: [
                    SizedBox(height: pad.top + 18),
                    Opacity(
                      opacity: markT,
                      child: Transform.translate(offset: Offset(0, 8 * (1 - markT)), child: const _Mark()),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          // Same proportion of the screen on every device: bounded
                          // by width and by the space left above the panel.
                          final w = math.min(math.min(box.maxWidth * 0.56, 250.0), box.maxHeight * 0.78 * 520 / 592);
                          return Center(
                            child: SizedBox(key: _slot, width: w, height: w / _aspect),
                          );
                        },
                      ),
                    ),
                    FractionalTranslation(
                      translation: Offset(0, 1 - panelT),
                      child: _Panel(bottom: pad.bottom, onAdvocate: () => _start(Role.advocate), onClient: () => _start(Role.client)),
                    ),
                  ],
                ),
                Positioned.fromRect(
                  rect: rect.translate(0, 5 * sw),
                  child: Transform.rotate(
                    angle: 0.012 * sw,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: -rect.width * 0.25,
                          right: -rect.width * 0.25,
                          top: rect.height / 2 - rect.width * 0.75,
                          height: rect.width * 1.5,
                          child: Opacity(
                            opacity: settled,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(colors: [Colors.white.withValues(alpha: 0.07), Colors.white.withValues(alpha: 0)]),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Image.asset('assets/images/scales.png', fit: BoxFit.contain, filterQuality: FilterQuality.high),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'ADVOCATE',
          style: AppText.overline.copyWith(color: Colors.white.withValues(alpha: 0.82), letterSpacing: 4, fontSize: 11.5),
        ),
        TextSpan(
          text: '  SOS',
          style: AppText.overline.copyWith(color: const Color(0xFFD2B47A), letterSpacing: 4, fontSize: 11.5),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.bottom, required this.onAdvocate, required this.onClient});
  final double bottom;
  final VoidCallback onAdvocate;
  final VoidCallback onClient;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _ArcClipper(),
      child: Container(
        color: AppColors.paper,
        padding: EdgeInsets.fromLTRB(28, 52, 28, math.max(bottom, 16) + 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'When you call,',
                    maxLines: 1,
                    style: AppText.display.copyWith(fontSize: 30, fontWeight: FontWeight.w400, color: AppColors.ink2, height: 1.15),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'the Bar answers.',
                    maxLines: 1,
                    style: AppText.display.copyWith(fontSize: 30, fontWeight: FontWeight.w600, fontStyle: FontStyle.italic, height: 1.15),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Verified advocates nearby,\none tap away when it matters.',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: AppColors.ink3, fontSize: 14.5, height: 1.45),
                ),
                const SizedBox(height: 28),
                Pressable(
                  onTap: onAdvocate,
                  child: Container(
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.navyDeep,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.28), blurRadius: 22, offset: const Offset(0, 10))],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text("I'm an advocate", style: AppText.button.copyWith(color: Colors.white, fontSize: 16)),
                        const SizedBox(width: 10),
                        const Icon(LucideIcons.arrowRight, color: Colors.white, size: 18),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Pressable(
                  onTap: onClient,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Need legal help?  '),
                          TextSpan(
                            text: 'Find an advocate',
                            style: AppText.label.copyWith(color: AppColors.navy, fontSize: 14, decoration: TextDecoration.underline, decorationColor: AppColors.navy.withValues(alpha: 0.4)),
                          ),
                        ],
                      ),
                      style: AppText.bodySm.copyWith(color: AppColors.ink3, fontSize: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gentle convex arc along the top edge.
class _ArcClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 30)
    ..quadraticBezierTo(size.width / 2, -6, size.width, 30)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.dark = true});
  final bool dark;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.brass, width: 1.2),
          borderRadius: BorderRadius.circular(9),
        ),
        child: const Icon(LucideIcons.scale, color: AppColors.brass, size: 16),
      ),
      const SizedBox(width: 10),
      RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: 'Advocate',
              style: AppText.serifTitle.copyWith(color: dark ? Colors.white : AppColors.ink, fontSize: 20),
            ),
            TextSpan(
              text: 'SOS',
              style: AppText.serifTitle.copyWith(color: AppColors.brass, fontSize: 20, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Engraved circular seal with text set around the rim. Turns very slowly.
class Seal extends StatefulWidget {
  const Seal({super.key, this.size = 240, this.color = AppColors.brass, this.spin = true});
  final double size;
  final Color color;
  final bool spin;
  @override
  State<Seal> createState() => _SealState();
}

class _SealState extends State<Seal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 90));

  @override
  void initState() {
    super.initState();
    if (widget.spin) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.size,
    height: widget.size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Transform.rotate(
            angle: _c.value * 2 * math.pi,
            child: CustomPaint(size: Size.square(widget.size), painter: _SealPainter(widget.color)),
          ),
        ),
        Icon(LucideIcons.scale, size: widget.size * 0.2, color: widget.color.withValues(alpha: 0.55)),
      ],
    ),
  );
}

class _SealPainter extends CustomPainter {
  _SealPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    canvas.drawCircle(c, r - 2, line);
    canvas.drawCircle(c, r - 8, line..color = color.withValues(alpha: 0.2));
    canvas.drawCircle(c, r * 0.62, line..color = color.withValues(alpha: 0.3));
    canvas.drawCircle(c, r * 0.58, line..color = color.withValues(alpha: 0.15));

    // Rosette of fine strokes between the rings
    final fine = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..strokeWidth = 0.8;
    for (var i = 0; i < 120; i++) {
      final a = i / 120 * 2 * math.pi;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r * 0.62), c + Offset(math.cos(a), math.sin(a)) * (r * 0.66), fine);
    }

    // Rim text
    const text = 'ADVOCATE SOS  ·  VERIFIED BY THE BAR  ·  EMERGENCY RESPONSE  ·  ';
    final style = AppText.overline.copyWith(color: color.withValues(alpha: 0.55), fontSize: 10.5, letterSpacing: 0);
    final textR = r - 22;
    final step = 2 * math.pi / text.length;
    for (var i = 0; i < text.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: text[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final a = -math.pi / 2 + i * step;
      canvas.save();
      canvas.translate(c.dx + textR * math.cos(a), c.dy + textR * math.sin(a));
      canvas.rotate(a + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SealPainter old) => old.color != color;
}
