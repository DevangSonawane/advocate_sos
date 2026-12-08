import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../advocate/advocate_shell.dart';
import '../profile/digital_id_card.dart';
import 'onboarding_widgets.dart';
import 'permissions_screen.dart';

/// Progress through the verification checklist, shared by the hub and the
/// four focused step screens.
class VerificationProgress extends ChangeNotifier {
  VerificationProgress._();
  static final instance = VerificationProgress._();

  final done = <VStep>{};
  void complete(VStep s) {
    done.add(s);
    notifyListeners();
  }

  bool get allDone => done.length == VStep.values.length;
}

enum VStep { photo, details, certificate, idCard }

// ─────────────────────────────────────────────────────────────────────────
// Hub: "Verify your enrolment" checklist
// ─────────────────────────────────────────────────────────────────────────

class EnrolmentScreen extends StatelessWidget {
  const EnrolmentScreen({super.key, this.preset = const {}});

  /// Steps shown as already complete (for demos and screenshots).
  final Set<VStep> preset;

  @override
  Widget build(BuildContext context) {
    final p = VerificationProgress.instance;
    p.done.addAll(preset);
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final count = p.done.length;
        return OnboardingFrame(
          step: 3,
          total: 4,
          title: 'Verify your\nenrolment',
          subtitle: 'Four quick steps · reviewed within 24 hours',
          bottom: BottomActionBar(
            child: AppButton(
              p.allDone ? 'Submit for review' : '$count of 4 complete',
              onTap: p.allDone ? () => push(context, const VerificationStatusScreen()) : null,
            ),
          ),
          child: Column(children: [
            for (final (i, s) in VStep.values.indexed)
              Reveal(
                delay: Duration(milliseconds: 160 + i * 60),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _StepCard(
                    index: i + 1,
                    step: s,
                    done: p.done.contains(s),
                    onTap: () => push(context, switch (s) {
                      VStep.photo => const PhotoStepScreen(),
                      VStep.details => const DetailsStepScreen(),
                      VStep.certificate => const DocumentStepScreen(step: VStep.certificate),
                      VStep.idCard => const DocumentStepScreen(step: VStep.idCard),
                    }),
                  ),
                ),
              ),
            const SizedBox(height: Space.sm),
            Reveal(
              delay: const Duration(milliseconds: 420),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(LucideIcons.lock, size: 13, color: AppColors.ink3),
                const SizedBox(width: 6),
                Text('Seen only by verification admins', style: AppText.caption),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

const _stepMeta = {
  VStep.photo: (LucideIcons.scanFace, 'Profile photo', 'A clear photo for your ID'),
  VStep.details: (LucideIcons.landmark, 'Bar Council details', 'Name, roll number, court'),
  VStep.certificate: (LucideIcons.scrollText, 'Enrolment certificate', 'Scan or upload a PDF'),
  VStep.idCard: (LucideIcons.idCard, 'Bar Council ID card', 'Front and back'),
};

class _StepCard extends StatelessWidget {
  const _StepCard({required this.index, required this.step, required this.done, required this.onTap});
  final int index;
  final VStep step;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, title, sub) = _stepMeta[step]!;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: done ? AppColors.greenSoft : AppColors.surfaceSunk, shape: BoxShape.circle),
          child: Icon(done ? LucideIcons.check : icon, size: 20, color: done ? AppColors.green : AppColors.ink),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppText.titleSm),
            const SizedBox(height: 3),
            Text(done ? 'Done' : sub, style: AppText.caption.copyWith(color: done ? AppColors.green : AppColors.ink3)),
          ]),
        ),
        Text('0$index', style: AppText.caption.copyWith(color: AppColors.ink4, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(width: 8),
        const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
      ]),
    );
  }
}

/// Plain frame for a focused step: back, title, a visual, actions at the bottom.
class _StepFrame extends StatelessWidget {
  const _StepFrame({required this.title, required this.subtitle, required this.child, required this.actions});
  final String title;
  final String subtitle;
  final Widget child;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Column(children: [
        SizedBox(height: top),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
            const Spacer(),
          ]),
        ),
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Column(children: [
            Reveal(child: Text(title, textAlign: TextAlign.center, style: AppText.h1)),
            const SizedBox(height: 6),
            Reveal(delay: const Duration(milliseconds: 60), child: Text(subtitle, textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink3))),
          ]),
        ),
        Expanded(child: child),
        BottomActionBar(child: actions),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Step 1 — photo
// ─────────────────────────────────────────────────────────────────────────

class PhotoStepScreen extends StatefulWidget {
  const PhotoStepScreen({super.key, this.captured = false});
  final bool captured;
  @override
  State<PhotoStepScreen> createState() => _PhotoStepScreenState();
}

class _PhotoStepScreenState extends State<PhotoStepScreen> with SingleTickerProviderStateMixin {
  late bool captured = widget.captured;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StepFrame(
      title: 'Profile photo',
      subtitle: 'Face the camera in good light',
      actions: captured
          ? Row(children: [
              Expanded(child: AppButton('Retake', tone: ButtonTone.secondary, onTap: () => setState(() => captured = false))),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton('Use photo', onTap: () {
                  VerificationProgress.instance.complete(VStep.photo);
                  Navigator.of(context).pop();
                }),
              ),
            ])
          : AppButton('Take photo', icon: LucideIcons.camera, onTap: () {
              HapticFeedback.mediumImpact();
              setState(() => captured = true);
            }),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 250,
            height: 250,
            child: Stack(alignment: Alignment.center, children: [
              AnimatedBuilder(
                animation: _spin,
                builder: (_, _) => Transform.rotate(
                  angle: _spin.value * 2 * math.pi,
                  child: CustomPaint(size: const Size.square(250), painter: _DashedRing(color: captured ? AppColors.green : AppColors.ink4)),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                child: captured
                    ? const Avatar('Meera Kulkarni', key: ValueKey('a'), size: 214, hue: 1)
                    : Container(
                        key: const ValueKey('b'),
                        width: 214,
                        height: 214,
                        decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, boxShadow: Shadows.soft),
                        child: const Icon(LucideIcons.scanFace, size: 72, color: AppColors.ink4),
                      ),
              ),
              if (captured)
                Positioned(
                  bottom: 14,
                  right: 22,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle, border: Border.all(color: AppColors.paper, width: 3)),
                    child: const Icon(LucideIcons.check, size: 20, color: Colors.white),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: Space.xl),
          const Wrap(spacing: 8, children: [
            Pill('Good light', icon: LucideIcons.sun),
            Pill('Face centred', icon: LucideIcons.scan),
            Pill('No glasses', icon: LucideIcons.glasses),
          ]),
        ]),
      ),
    );
  }
}

class _DashedRing extends CustomPainter {
  _DashedRing({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - 1;
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const n = 48;
    for (var i = 0; i < n; i++) {
      final a = i / n * 2 * math.pi;
      canvas.drawArc(Rect.fromCircle(center: size.center(Offset.zero), radius: r), a, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRing old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────
// Step 2 — Bar Council details
// ─────────────────────────────────────────────────────────────────────────

class DetailsStepScreen extends StatelessWidget {
  const DetailsStepScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'Bar Council details'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xl),
        children: [
          const AppField(label: 'Full name as on the roll', initial: 'Meera Prakash Kulkarni'),
          const SizedBox(height: Space.md),
          const SelectField(label: 'State Bar Council', value: 'Maharashtra & Goa', leading: LucideIcons.landmark),
          const SizedBox(height: Space.md),
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: AppField(label: 'Enrolment number', initial: 'MAH/2318/2014', mono: true)),
            SizedBox(width: Space.sm),
            Expanded(flex: 2, child: SelectField(label: 'Year', value: '2014')),
          ]),
          const SizedBox(height: 10),
          const Align(alignment: Alignment.centerLeft, child: Pill('Valid roll number', tone: Tone.green, icon: LucideIcons.circleCheck)),
          const SizedBox(height: Space.xl),
          const SelectField(label: 'Primary court', value: 'District & Sessions Court, Pune'),
          const SizedBox(height: Space.md),
          const SelectField(label: 'Bar Association', value: 'Pune Bar Association'),
          const SizedBox(height: Space.xl),
          Text('Practice areas', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          const _AreaPicker(),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton('Save details', onTap: () {
          VerificationProgress.instance.complete(VStep.details);
          Navigator.of(context).pop();
        }),
      ),
    );
  }
}

class _AreaPicker extends StatefulWidget {
  const _AreaPicker();
  @override
  State<_AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<_AreaPicker> {
  final all = ['Criminal', 'Civil', 'Property', 'Family', 'Consumer', 'Labour', 'Tax', 'Writs'];
  final on = {'Criminal', 'Civil', 'Property'};
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in all)
          ChoiceChipX(a, selected: on.contains(a), onTap: () => setState(() => on.contains(a) ? on.remove(a) : on.add(a))),
      ]);
}

// ─────────────────────────────────────────────────────────────────────────
// Steps 3 & 4 — document scan
// ─────────────────────────────────────────────────────────────────────────

/// Kept for older call sites: opens the certificate step.
class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});
  @override
  Widget build(BuildContext context) => const DocumentStepScreen(step: VStep.certificate);
}

class DocumentStepScreen extends StatefulWidget {
  const DocumentStepScreen({super.key, required this.step, this.captured = false});
  final VStep step;
  final bool captured;
  @override
  State<DocumentStepScreen> createState() => _DocumentStepScreenState();
}

class _DocumentStepScreenState extends State<DocumentStepScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late bool captured = widget.captured;
  bool scanning = false;

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() => scanning = true);
    await _scan.forward(from: 0);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      scanning = false;
      captured = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cert = widget.step == VStep.certificate;
    return _StepFrame(
      title: cert ? 'Enrolment certificate' : 'Bar Council ID',
      subtitle: cert ? 'Fit the whole page inside the frame' : 'Front side first, then the back',
      actions: captured
          ? Row(children: [
              Expanded(child: AppButton('Rescan', tone: ButtonTone.secondary, onTap: () => setState(() => captured = false))),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton('Use scan', onTap: () {
                  VerificationProgress.instance.complete(widget.step);
                  Navigator.of(context).pop();
                }),
              ),
            ])
          : Column(mainAxisSize: MainAxisSize.min, children: [
              AppButton(scanning ? 'Scanning…' : 'Scan document', icon: LucideIcons.scanLine, onTap: scanning ? null : _run),
              const SizedBox(height: 6),
              AppButton('Upload a PDF instead', tone: ButtonTone.ghost, onTap: scanning ? null : _run),
            ]),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Center(
          child: AspectRatio(
            aspectRatio: cert ? 0.74 : 1.55,
            child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
              CustomPaint(painter: _Brackets(color: captured ? AppColors.green : AppColors.ink)),
              Padding(
                padding: const EdgeInsets.all(14),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
                  child: captured || scanning
                      ? _DocPreview(key: const ValueKey('doc'), cert: cert)
                      : Container(
                          key: const ValueKey('empty'),
                          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(14)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(cert ? LucideIcons.scrollText : LucideIcons.idCard, size: 36, color: AppColors.ink4),
                            const SizedBox(height: 10),
                            Text(cert ? 'Certificate' : 'ID card', style: AppText.caption),
                          ]),
                        ),
                ),
              ),
              if (scanning)
                AnimatedBuilder(
                  animation: _scan,
                  builder: (_, _) => Align(
                    alignment: Alignment(0, -1 + 2 * Curves.easeInOut.transform(_scan.value)),
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.45), blurRadius: 14)],
                      ),
                    ),
                  ),
                ),
              if (captured)
                const Positioned(
                  bottom: -40,
                  left: 0,
                  right: 0,
                  child: Center(child: Pill('Clear and readable', tone: Tone.green, icon: LucideIcons.circleCheck)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _DocPreview extends StatelessWidget {
  const _DocPreview({super.key, required this.cert});
  final bool cert;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(cert ? 22 : 16),
      decoration: BoxDecoration(color: cert ? const Color(0xFFFBF8F1) : AppColors.navy, borderRadius: BorderRadius.circular(12), boxShadow: Shadows.soft),
      child: cert
          ? Column(children: [
              Opacity(opacity: 0.55, child: Image.asset('assets/images/scales.png', width: 38, color: AppColors.brass, colorBlendMode: BlendMode.srcIn)),
              const SizedBox(height: 10),
              Text('BAR COUNCIL OF MAHARASHTRA & GOA', textAlign: TextAlign.center, style: AppText.overline.copyWith(fontSize: 8.5, color: AppColors.ink2)),
              const SizedBox(height: 6),
              Text('Certificate of Enrolment', style: AppText.serifTitle.copyWith(fontSize: 16)),
              const SizedBox(height: 14),
              for (final w in [1.0, 0.86, 0.94, 0.7, 0.9, 0.6])
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: FractionallySizedBox(widthFactor: w, child: Container(height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)))),
                ),
              const Spacer(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('MAH/2318/2014', style: AppText.mono.copyWith(fontSize: 9)),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.oxblood.withValues(alpha: 0.5), width: 1.5)),
                ),
              ]),
            ])
          : Row(children: [
              const Avatar('Meera Kulkarni', size: 54, hue: 1),
              const SizedBox(width: 12),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('BAR COUNCIL · ID', style: AppText.overline.copyWith(fontSize: 8.5, color: Colors.white54)),
                  const SizedBox(height: 4),
                  Text('Meera P. Kulkarni', style: AppText.titleSm.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('MAH/2318/2014', style: AppText.mono.copyWith(fontSize: 10, color: Colors.white70)),
                ]),
              ),
            ]),
    );
  }
}

/// Four corner brackets, like a camera document guide.
class _Brackets extends CustomPainter {
  _Brackets({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const l = 28.0;
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0.0, -1.0, 1.0), (0.0, h, 1.0, -1.0), (w, h, -1.0, -1.0)]) {
      final path = Path()
        ..moveTo(x, y + dy * l)
        ..lineTo(x, y + dy * 8)
        ..quadraticBezierTo(x, y, x + dx * 8, y)
        ..lineTo(x + dx * l, y);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _Brackets old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────
// Under review
// ─────────────────────────────────────────────────────────────────────────

class VerificationStatusScreen extends StatelessWidget {
  const VerificationStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + 56, Space.gutter, Space.xl),
        children: [
          const Center(child: Reveal(offset: 0, duration: Duration(milliseconds: 900), child: _ReviewBadge())),
          const SizedBox(height: Space.xl),
          Reveal(delay: const Duration(milliseconds: 200), child: Text('Under review', textAlign: TextAlign.center, style: AppText.serifTitle)),
          const SizedBox(height: 8),
          Reveal(
            delay: const Duration(milliseconds: 260),
            child: Text('Usually within 24 hours.\nWe\'ll notify you by SMS.', textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: 36),
          Reveal(
            delay: const Duration(milliseconds: 340),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
              child: const Column(children: [
                _Step('Mobile verified', state: 2),
                _Step('Documents submitted', state: 2),
                _Step('Checked against the roll', state: 1),
                _Step('Digital ID issued', state: 0, last: true),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton('Simulate approval', onTap: () => push(context, const VerifiedScreen())),
          const SizedBox(height: 6),
          AppButton(
            'Explore while you wait',
            tone: ButtonTone.ghost,
            onTap: () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const AdvocateShell()), (_) => false),
          ),
        ]),
      ),
    );
  }
}

/// Scales on navy cloth inside a slowly orbiting arc.
class _ReviewBadge extends StatefulWidget {
  const _ReviewBadge();
  @override
  State<_ReviewBadge> createState() => _ReviewBadgeState();
}

class _ReviewBadgeState extends State<_ReviewBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        height: 150,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: 124,
            height: 124,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.3), blurRadius: 30, offset: const Offset(0, 14))],
            ),
            child: Stack(fit: StackFit.expand, children: [
              Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover),
              Padding(padding: const EdgeInsets.all(26), child: Image.asset('assets/images/scales.png')),
            ]),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(size: const Size.square(150), painter: _Arc(_c.value)),
          ),
        ]),
      );
}

class _Arc extends CustomPainter {
  _Arc(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 2);
    canvas.drawCircle(
      r.center,
      r.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.line,
    );
    canvas.drawArc(
      r,
      t * 2 * math.pi - math.pi / 2,
      math.pi / 2.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = AppColors.brass,
    );
  }

  @override
  bool shouldRepaint(covariant _Arc old) => old.t != t;
}

class _Step extends StatelessWidget {
  const _Step(this.title, {required this.state, this.last = false});
  final String title;
  final int state; // 0 pending, 1 current, 2 done
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) { 2 => AppColors.green, 1 => AppColors.brass, _ => AppColors.ink4 };
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: state == 2 ? color : AppColors.surface, shape: BoxShape.circle, border: Border.all(color: color, width: 1.6)),
            child: state == 2 ? const Icon(LucideIcons.check, size: 13, color: Colors.white) : (state == 1 ? const Center(child: _PulseDot()) : null),
          ),
          if (!last)
            Expanded(child: Container(width: 1.5, color: state == 2 ? AppColors.green.withValues(alpha: 0.35) : AppColors.line, margin: const EdgeInsets.symmetric(vertical: 4))),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 14 : 20, top: 1),
            child: Row(children: [
              Expanded(
                child: Text(title, style: AppText.titleSm.copyWith(color: state == 0 ? AppColors.ink3 : AppColors.ink, fontWeight: state == 0 ? FontWeight.w500 : FontWeight.w600)),
              ),
              if (state == 1) Text('In progress', style: AppText.caption.copyWith(color: AppColors.brass, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.brass, shape: BoxShape.circle)),
      );
}

// ─────────────────────────────────────────────────────────────────────────
// Approved — ID reveal
// ─────────────────────────────────────────────────────────────────────────

class VerifiedScreen extends StatefulWidget {
  const VerifiedScreen({super.key});
  @override
  State<VerifiedScreen> createState() => _VerifiedScreenState();
}

class _VerifiedScreenState extends State<VerifiedScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..forward();

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final card = CurvedAnimation(parent: _c, curve: const Interval(0.1, 1, curve: Curves.easeOutCubic));
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.xl, Space.gutter, 0),
        child: Column(children: [
          const Reveal(child: Pill('Verified', tone: Tone.green, icon: LucideIcons.badgeCheck)),
          const SizedBox(height: 14),
          Reveal(delay: const Duration(milliseconds: 80), child: Text('Welcome to the Bar', textAlign: TextAlign.center, style: AppText.serifTitle)),
          const SizedBox(height: 6),
          Reveal(
            delay: const Duration(milliseconds: 140),
            child: Text('Your Digital Advocate ID is ready', textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.lg),
          Expanded(
            child: AnimatedBuilder(
              animation: card,
              builder: (_, child) => Opacity(
                opacity: card.value.clamp(0, 1),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..translateByDouble(0, 60 * (1 - card.value), 0, 1)
                    ..rotateX(0.5 * (1 - card.value)),
                  child: child,
                ),
              ),
              child: const Center(child: Padding(padding: EdgeInsets.symmetric(horizontal: 26), child: DigitalIdCard())),
            ),
          ),
          const SizedBox(height: Space.md),
        ]),
      ),
      bottomNavigationBar: BottomActionBar(
        child: Reveal(
          delay: const Duration(milliseconds: 800),
          child: AppButton('Continue', trailingIcon: LucideIcons.arrowRight, onTap: () => push(context, const PermissionsScreen())),
        ),
      ),
    );
  }
}
