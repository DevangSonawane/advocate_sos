import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

enum ButtonTone { primary, secondary, ghost, danger, dark }

/// Pressable that scales down slightly — the only press feedback in the app.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.97, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.onTap,
    this.icon,
    this.tone = ButtonTone.primary,
    this.expand = true,
    this.compact = false,
    this.trailingIcon,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final ButtonTone tone;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      ButtonTone.primary => (AppColors.navy, Colors.white, AppColors.navy),
      ButtonTone.dark => (AppColors.navy, Colors.white, AppColors.navy),
      ButtonTone.danger => (AppColors.oxblood, Colors.white, AppColors.oxblood),
      ButtonTone.secondary => (AppColors.surface, AppColors.ink, AppColors.line),
      ButtonTone.ghost => (Colors.transparent, AppColors.navy, Colors.transparent),
    };
    final disabled = onTap == null;
    final h = compact ? 42.0 : 56.0;

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: compact ? 16 : 18, color: fg), const SizedBox(width: 8)],
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: (compact ? AppText.label : AppText.button).copyWith(color: fg))),
        if (trailingIcon != null) ...[const SizedBox(width: 8), Icon(trailingIcon, size: compact ? 16 : 18, color: fg)],
      ],
    );

    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: h,
          padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 22),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
            boxShadow: !disabled && (tone == ButtonTone.primary || tone == ButtonTone.danger || tone == ButtonTone.dark) && !compact
                ? [BoxShadow(color: bg.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 8))]
                : null,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Round 40pt icon button used in headers.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton(this.icon, {super.key, this.onTap, this.size = 40, this.filled = true, this.badge = false, this.color});
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool filled;
  final bool badge;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      scale: 0.92,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: filled ? AppColors.surface : Colors.transparent,
                shape: BoxShape.circle,
                border: filled ? Border.all(color: AppColors.cardEdge) : null,
                boxShadow: filled ? Shadows.soft : null,
              ),
              child: Icon(icon, size: size * 0.45, color: color ?? AppColors.ink),
            ),
            if (badge)
              Positioned(
                right: size * 0.24,
                top: size * 0.22,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.oxblood,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Text link with optional arrow.
class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, this.onTap, this.color = AppColors.navy, this.icon});
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppText.label.copyWith(color: color)),
          if (icon != null) ...[const SizedBox(width: 4), Icon(icon, size: 14, color: color)],
        ],
      ),
    );
  }
}
