import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/ui.dart';
import '../../state/session.dart';
import 'auth_screen.dart';

/// First screen. The Advo360 monogram floats over navy cloth; a curved paper
/// panel holds the promise and a single way in.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  /// Launch sequence. Frame one is pixel-identical to the native splash
  /// (flat navy, monogram centred at 150dp wide); a gold light runs across
  /// the monogram, then the cloth fades in, the monogram glides up into
  /// place and grows, and the paper panel rises.
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))..repeat();
  final _slot = GlobalKey();
  Rect? _target;

  static const splashNavy = AppColors.navy;
  static const _splashW = 150.0; // matches the native splash art
  static const _aspect = monogramAspect;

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
      Future.delayed(const Duration(milliseconds: 120), () {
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
            final glint = t < 0.36 ? t / 0.36 : null;
            final bgT = _seg(t, 0.26, 0.66, Curves.easeOut);
            final moveT = _seg(t, 0.3, 0.76, Curves.easeInOutCubic);
            final panelT = _seg(t, 0.52, 1.0);
            final markT = _seg(t, 0.68, 0.96);
            final settled = _seg(t, 0.76, 1.0);

            // Monogram: splash rect → its resting slot above the panel.
            final splashRect = Rect.fromCenter(center: size.center(Offset.zero), width: _splashW, height: _splashW / _aspect);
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
                          final w = math.min(math.min(box.maxWidth * 0.66, 290.0), box.maxHeight * 0.74 * _aspect);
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
                  child: Transform.scale(
                    scale: 1 + 0.015 * sw,
                    child: Hero(
                      tag: 'monogram',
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
                                  gradient: RadialGradient(colors: [
                                    AppColors.gold.withValues(alpha: 0.14),
                                    Colors.white.withValues(alpha: 0.08),
                                    Colors.white.withValues(alpha: 0),
                                  ], stops: const [0.0, 0.45, 1.0]),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(child: Monogram(glint: glint)),
                        ],
                      ),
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
  Widget build(BuildContext context) => const Advo360Wordmark(size: 24, onDark: true);
}

class _Panel extends StatefulWidget {
  const _Panel({required this.bottom, required this.onAdvocate, required this.onClient});
  final double bottom;
  final VoidCallback onAdvocate;
  final VoidCallback onClient;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  Role? role;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _ArcClipper(),
      child: Container(
        color: AppColors.paper,
        padding: EdgeInsets.fromLTRB(24, 48, 24, math.max(widget.bottom, 16) + 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'When you call, ', style: AppText.display.copyWith(fontSize: 26, fontWeight: FontWeight.w400, color: AppColors.ink2)),
                      TextSpan(text: 'the Bar answers.', style: AppText.display.copyWith(fontSize: 26, fontWeight: FontWeight.w600, fontStyle: FontStyle.italic)),
                    ]),
                    maxLines: 1,
                  ),
                ),
                const SizedBox(height: 22),
                Text('Choose a role', textAlign: TextAlign.center, style: AppText.titleSm.copyWith(color: AppColors.ink)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: _RoleCard(
                      art: 'assets/images/role_user.svg',
                      title: 'User',
                      caption: 'I need legal help',
                      selected: role == Role.client,
                      onTap: () => setState(() => role = Role.client),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RoleCard(
                      art: 'assets/images/role_advocate.svg',
                      title: 'Advocate',
                      caption: 'Enrolled with the Bar',
                      selected: role == Role.advocate,
                      onTap: () => setState(() => role = Role.advocate),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                AppButton(
                  'Continue',
                  trailingIcon: LucideIcons.arrowRight,
                  tone: ButtonTone.dark,
                  onTap: role == null ? null : (role == Role.advocate ? widget.onAdvocate : widget.onClient),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.art, required this.title, required this.caption, required this.selected, required this.onTap});
  /// Illustration (SVG asset), drawn over a soft circle.
  final String art;
  final String title;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
          decoration: BoxDecoration(
            color: selected ? AppColors.navySoft : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? AppColors.navy : AppColors.line, width: selected ? 1.6 : 1),
            boxShadow: selected ? null : Shadows.soft,
          ),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
              AnimatedScale(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                scale: selected ? 1.06 : 1,
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: Stack(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      // Lighter than the card in dark mode so the black coat and hair read.
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? const AdaptiveColor(0xFFFFFFFF, 0xFF3D4864) : const AdaptiveColor(0xFFF4F3F0, 0xFF353C4B),
                      ),
                    ),
                    Positioned.fill(child: SvgPicture.asset(art)),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Text(title, style: AppText.titleSm),
              const SizedBox(height: 2),
              Text(caption, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
              const SizedBox(width: double.infinity),
            ]),
            Positioned(
              right: -2,
              top: -8,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: selected ? 1 : 0,
                child: const Icon(LucideIcons.circleCheck, size: 18, color: AppColors.navy),
              ),
            ),
          ]),
        ),
      );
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
      const Monogram(height: 26),
      const SizedBox(width: 8),
      Advo360Wordmark(size: 21, onDark: dark),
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
    const text = 'ADVO360  ·  VERIFIED BY THE BAR  ·  EMERGENCY RESPONSE  ·  ';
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
