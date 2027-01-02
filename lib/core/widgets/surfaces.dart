import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'buttons.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.md),
    this.onTap,
    this.color = AppColors.surface,
    this.borderColor,
    this.radius = Radii.lg,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? (color == AppColors.surface ? AppColors.cardEdge : Colors.transparent)),
        boxShadow: shadow && color == AppColors.surface ? Shadows.soft : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, scale: 0.985, child: box);
  }
}

/// Section title row: small overline-free title with optional action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.sm)});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: Text(title, style: AppText.title)),
          if (action != null) TextLink(action!, onTap: onAction ?? () {}),
        ],
      ),
    );
  }
}

/// Uppercase overline label.
class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: AppText.overline.copyWith(color: color));
}

/// Square tile holding a tinted icon.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 40, this.bg = AppColors.surfaceSunk, this.fg = AppColors.ink, this.radius = 11});
  final IconData icon;
  final double size;
  final Color bg;
  final Color fg;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, size: size * 0.46, color: fg),
      );
}

/// Standard list row: leading tile, title/subtitle, trailing widget or chevron.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
    this.chevron = true,
    this.titleStyle,
  });
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final bool chevron;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: Space.sm)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: titleStyle ?? AppText.titleSm),
                if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: AppText.caption)],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: Space.xs), trailing!],
          if (trailing == null && chevron && onTap != null) const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
        ],
      ),
    );
    if (onTap == null) return row;
    return Pressable(onTap: onTap, scale: 0.99, child: row);
  }
}

/// A grouped container of rows separated by hairlines (iOS inset-grouped).
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.children, this.margin = const EdgeInsets.symmetric(horizontal: Space.gutter), this.inset = 16});
  final List<Widget> children;
  final EdgeInsets margin;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // Rows bring their own side padding; a plain label and value don't.
      final c = children[i];
      items.add(c is KeyValue ? Padding(padding: EdgeInsets.symmetric(horizontal: inset), child: c) : c);
      if (i < children.length - 1) items.add(Padding(padding: EdgeInsets.only(left: inset), child: const Divider()));
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.cardEdge), boxShadow: Shadows.soft),
      clipBehavior: Clip.antiAlias,
      // Hug the rows: in a bottom sheet a max-size column fills the screen.
      child: Column(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Label/value pair used in detail sheets.
class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.mono = false, this.valueColor});
  final String k;
  final String v;
  final bool mono;
  final Color? valueColor;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, child: Text(k, style: AppText.bodySm.copyWith(color: AppColors.ink3))),
            Expanded(
              child: Text(v,
                  textAlign: TextAlign.right,
                  style: (mono ? AppText.mono : AppText.bodySm.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)).copyWith(color: valueColor)),
            ),
          ],
        ),
      );
}

/// Hairline divider with page gutter.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});
  final double indent;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(left: indent), child: const Divider());
}

/// Thin gray line between two sections of a page.
class SectionDivider extends StatelessWidget {
  const SectionDivider({super.key, this.padding = const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0)});
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: const Divider(color: AppColors.line));
}

/// Thin note box for compliance / assumption copy.
class NoteBox extends StatelessWidget {
  const NoteBox(this.text, {super.key, this.icon = LucideIcons.info, this.tone = AppColors.ink2, this.bg = AppColors.surfaceSunk});
  final String text;
  final IconData icon;
  final Color tone;
  final Color bg;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Space.sm + 2),
        decoration: BoxDecoration(color: bg, borderRadius: Radii.rMd),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 15, color: tone)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppText.bodySm.copyWith(color: tone, fontSize: 13))),
          ],
        ),
      );
}
