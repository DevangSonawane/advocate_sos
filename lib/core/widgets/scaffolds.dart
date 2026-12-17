import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'buttons.dart';

/// Detail-screen top bar: back button, centered compact title, actions.
class TopBar extends StatelessWidget implements PreferredSizeWidget {
  const TopBar({super.key, this.title, this.actions = const [], this.showBack = true, this.background = AppColors.paper, this.foreground = AppColors.ink});
  final String? title;
  final List<Widget> actions;
  final bool showBack;
  final Color background;
  final Color foreground;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      color: background,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              SizedBox(
                width: 88,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: showBack && canPop
                      ? CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop(), filled: background == AppColors.paper, color: foreground)
                      : null,
                ),
              ),
              Expanded(
                child: title == null
                    ? const SizedBox()
                    : Text(title!, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm.copyWith(color: foreground)),
              ),
              SizedBox(
                width: 88,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), actions[i]],
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Large editorial page heading used at the top of tab screens and detail pages.
class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key, this.eyebrow, this.subtitle, this.trailing, this.padding = const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0)});
  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Eyebrows and explanatory subtitles are intentionally not
                  // rendered: one confident title per screen.
                  Text(title, style: AppText.h1),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      );
}

/// Bottom action area pinned above the home indicator.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.child, this.background = AppColors.paper, this.border = false});
  final Widget child;
  final Color background;
  final bool border;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: background, border: border ? const Border(top: BorderSide(color: AppColors.line)) : null),
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + _bottomInset(context)),
        child: child,
      );
}

/// Pill segmented control.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.index, required this.onChanged, this.dark = false});
  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: 0.08) : AppColors.surfaceSunk, borderRadius: BorderRadius.circular(999)),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / items.length;
        return Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: w * index,
              top: 0,
              bottom: 0,
              width: w,
              child: Container(
                decoration: BoxDecoration(
                  color: dark ? Colors.white : AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0x1415181F), blurRadius: 6, offset: Offset(0, 1))],
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: Text(items[i],
                            style: AppText.label.copyWith(
                              color: i == index ? AppColors.ink : (dark ? Colors.white70 : AppColors.ink3),
                              fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                            )),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      }),
    );
  }
}

/// Detail-page tabs as a row of pills: the active one is a filled ink pill.
class UnderlineTabs extends StatelessWidget {
  const UnderlineTabs({super.key, required this.items, required this.index, required this.onChanged});
  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i == index ? AppColors.navy : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: i == index ? AppColors.navy : AppColors.line),
            ),
            child: Text(items[i], style: AppText.label.copyWith(color: i == index ? Colors.white : AppColors.ink2, fontWeight: i == index ? FontWeight.w600 : FontWeight.w500)),
          ),
        ),
      ),
    );
  }
}

/// Modal sheet with consistent chrome.
Future<T?> showAppSheet<T>(BuildContext context, {required String title, required Widget child, String? subtitle}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 14),
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Text(title, style: AppText.h2),
            ),
            if (subtitle != null)
              Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 6, Space.gutter, 0), child: Text(subtitle, style: AppText.bodySm)),
            const SizedBox(height: Space.md),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}

void showToast(BuildContext context, String message, {IconData icon = LucideIcons.circleCheck}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.navy,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
      content: Row(children: [
        Icon(icon, color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: AppText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w500))),
      ]),
    ));
}

/// Bottom inset for pinned action bars: the full system inset (3-button
/// navigation is ~48dp), with a small floor on devices without one.
double _bottomInset(BuildContext context) {
  final b = MediaQuery.paddingOf(context).bottom;
  return b < 8 ? 8 : b;
}

/// A toast with an action, e.g. "Lead deleted · Undo".
void showUndoToast(BuildContext context, String message, {required VoidCallback onUndo, String action = 'Undo'}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.navy,
      elevation: 0,
      duration: const Duration(seconds: 6),
      margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
      content: Text(message, style: AppText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w500)),
      action: SnackBarAction(label: action, textColor: const Color(0xFFE6CD98), onPressed: onUndo),
    ));
}
