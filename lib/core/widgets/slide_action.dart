import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Slide-to-confirm control for actions that must not fire by accident
/// (responding to an SOS, ending one). Releases past 85% complete it.
class SlideAction extends StatefulWidget {
  const SlideAction({super.key, required this.label, required this.onComplete, this.color = AppColors.oxblood, this.icon = LucideIcons.chevronsRight});
  final String label;
  final VoidCallback onComplete;
  final Color color;
  final IconData icon;

  @override
  State<SlideAction> createState() => _SlideActionState();
}

class _SlideActionState extends State<SlideAction> with SingleTickerProviderStateMixin {
  static const _h = 62.0;
  static const _knob = 52.0;
  double _x = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() => setState(() => _x = _from * (1 - Curves.easeOut.transform(_back.value))));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final max = c.maxWidth - _knob - (_h - _knob);
      final p = max <= 0 ? 0.0 : (_x / max).clamp(0.0, 1.0);
      return Container(
        height: _h,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Stack(alignment: Alignment.centerLeft, children: [
          // Progress fill behind the knob
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _x + _h,
            child: Container(decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999))),
          ),
          Center(
            child: Opacity(
              opacity: (1 - p * 1.6).clamp(0.0, 1.0),
              child: Padding(
                padding: const EdgeInsets.only(left: _h * 0.7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(widget.label, style: AppText.button.copyWith(color: Colors.white)),
                  const SizedBox(width: 8),
                  Icon(LucideIcons.chevronsRight, size: 16, color: Colors.white.withValues(alpha: 0.55)),
                ]),
              ),
            ),
          ),
          Positioned(
            left: (_h - _knob) / 2 + _x,
            child: GestureDetector(
              onHorizontalDragUpdate: (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, max)),
              onHorizontalDragEnd: (_) {
                if (p > 0.85) {
                  HapticFeedback.mediumImpact();
                  setState(() => _x = max);
                  widget.onComplete();
                } else {
                  _from = _x;
                  _back.forward(from: 0);
                }
              },
              child: Container(
                width: _knob,
                height: _knob,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(widget.icon, color: widget.color, size: 22),
              ),
            ),
          ),
        ]),
      );
    });
  }
}
