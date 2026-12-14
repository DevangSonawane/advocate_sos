import 'package:flutter/services.dart';

import '../../core/ui.dart';

/// Shared frame for the sign-up steps: back button, segmented progress,
/// eyebrow + serif title, body, and a bottom area.
class OnboardingFrame extends StatelessWidget {
  const OnboardingFrame({
    super.key,
    required this.step,
    required this.total,
    required this.title,
    this.subtitle,
    this.subtitleSpan,
    required this.child,
    this.bottom,
    this.scroll = true,
    this.stepLabel,
  });

  final int step;
  final int total;
  final String title;
  final String? subtitle;
  final InlineSpan? subtitleSpan;
  final Widget child;
  final Widget? bottom;
  final bool scroll;
  final String? stepLabel;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Reveal(delay: const Duration(milliseconds: 60), child: Text(title, style: AppText.serifTitle)),
        if (subtitle != null || subtitleSpan != null) ...[
          const SizedBox(height: 10),
          Reveal(
            delay: const Duration(milliseconds: 120),
            child: subtitleSpan != null
                ? RichText(text: TextSpan(style: AppText.body.copyWith(color: AppColors.ink3), children: [subtitleSpan!]))
                : Text(subtitle!, style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
        ],
      ],
    );

    return Scaffold(
      body: Column(
        children: [
          SizedBox(height: top),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, Space.gutter, 0),
            child: Row(children: [
              CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 16),
              Expanded(child: StepProgress(step: step, total: total)),
            ]),
          ),
          const SizedBox(height: Space.lg),
          Expanded(
            child: scroll
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
                    children: [header, const SizedBox(height: Space.xl), child],
                  )
                // Fills the space on normal phones; scrolls instead of
                // overflowing on short ones (e.g. 320×640 with the keypad).
                : CustomScrollView(slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [header, const SizedBox(height: Space.xl), Expanded(child: child)]),
                      ),
                    ),
                  ]),
          ),
          ?bottom,
        ],
      ),
    );
  }
}

/// Segmented progress bar; the current segment fills on entry.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, required this.total});
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 3,
                  child: Stack(children: [
                    Container(color: AppColors.line),
                    if (i < step) Container(color: AppColors.navy),
                    if (i == step)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => FractionallySizedBox(widthFactor: v, child: Container(color: AppColors.navy)),
                      ),
                  ]),
                ),
              ),
            ),
          ],
        ],
      );
}

/// In-app numeric keypad: large serif digits, no system keyboard jump.
class NumberPad extends StatelessWidget {
  const NumberPad({super.key, required this.onDigit, required this.onDelete});
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    Widget key(String d, {String? sub}) => _Key(
          onTap: () {
            HapticFeedback.selectionClick();
            onDigit(d);
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(d, style: AppText.serifNumeral(28, w: FontWeight.w400)),
            if (sub != null) ...[const SizedBox(height: 3), Text(sub, style: AppText.caption.copyWith(fontSize: 9.5, letterSpacing: 1.6, color: AppColors.ink3))],
          ]),
        );

    const letters = ['', 'ABC', 'DEF', 'GHI', 'JKL', 'MNO', 'PQRS', 'TUV', 'WXYZ'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(children: [
        for (var r = 0; r < 3; r++)
          Row(children: [for (var c = 1; c <= 3; c++) Expanded(child: key('${r * 3 + c}', sub: letters[r * 3 + c - 1].isEmpty ? ' ' : letters[r * 3 + c - 1]))]),
        Row(children: [
          const Expanded(child: SizedBox(height: 62)),
          Expanded(child: key('0', sub: ' ')),
          Expanded(
            child: _Key(
              onTap: () {
                HapticFeedback.selectionClick();
                onDelete();
              },
              child: const Icon(LucideIcons.delete, size: 22, color: AppColors.ink2),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: 62,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: _down ? AppColors.surfaceSunk : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          child: widget.child,
        ),
      );
}

/// Blinking text caret.
class Caret extends StatefulWidget {
  const Caret({super.key, this.height = 30, this.color = AppColors.navy});
  final double height;
  final Color color;
  @override
  State<Caret> createState() => _CaretState();
}

class _CaretState extends State<Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Opacity(
          opacity: _c.value < 0.5 ? 1 : 0,
          child: Container(width: 2, height: widget.height, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(1))),
        ),
      );
}
