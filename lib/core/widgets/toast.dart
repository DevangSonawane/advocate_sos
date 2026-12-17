import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../state/nav.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

OverlayEntry? _current;

/// A short notice: a compact pill that drops in under the status bar. It
/// lives in the app's overlay, so it sits in the same place on every screen,
/// clear of the tab bar and pinned buttons, and shows above open sheets.
void showToast(BuildContext context, String message, {IconData icon = LucideIcons.circleCheck}) => _show(context, message, icon: icon);

/// A toast with an action, e.g. "Lead deleted · Undo".
void showUndoToast(BuildContext context, String message, {required VoidCallback onUndo, String action = 'Undo'}) =>
    _show(context, message, icon: LucideIcons.trash2, action: action, onAction: onUndo);

/// A tappable notice for a push that arrives while the app is open.
void showBannerToast(BuildContext context, {required String title, String? body, required VoidCallback onTap}) =>
    _show(context, title, icon: LucideIcons.bell, body: body, onTap: onTap);

void _show(BuildContext context, String message, {required IconData icon, String? body, String? action, VoidCallback? onAction, VoidCallback? onTap}) {
  final overlay = navigatorKey.currentState?.overlay ?? Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final old = _current;
  _current = null;
  if (old != null && old.mounted) old.remove();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      body: body,
      onTap: onTap,
      icon: icon,
      action: action,
      onAction: onAction,
      onGone: () {
        if (_current == entry) _current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.icon, required this.onGone, this.body, this.action, this.onAction, this.onTap});
  final String message;
  final IconData icon;
  final String? action;
  final String? body;
  final VoidCallback? onAction;
  final VoidCallback? onTap;
  final VoidCallback onGone;
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 220));
  late final _drop = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
  late final _fade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.6));
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    // Longer messages stay a little longer; an action needs time to reach.
    final ms = widget.action != null ? 6000 : widget.onTap != null ? 5000 : (1800 + widget.message.length * 25).clamp(2200, 4500);
    _timer = Timer(Duration(milliseconds: ms), _leave);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _drop.dispose();
    _fade.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _timer?.cancel();
    await _c.reverse().orCancel.catchError((_) {});
    if (mounted) widget.onGone();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.viewPaddingOf(context).top + Space.xs,
      left: Space.gutter,
      right: Space.gutter,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -1.4), end: Offset.zero).animate(_drop),
          child: FadeTransition(
            opacity: _fade,
            child: GestureDetector(
              onTap: widget.action != null
                  ? null
                  : () {
                      if (_leaving) return;
                      widget.onTap?.call();
                      _leave();
                    },
              onVerticalDragUpdate: (d) {
                if ((d.primaryDelta ?? 0) < -3) _leave();
              },
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Material(type: MaterialType.transparency, child: _pill()),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill() => Container(
        constraints: const BoxConstraints(maxWidth: 420, minHeight: 48),
        padding: EdgeInsets.fromLTRB(8, 8, widget.action == null ? 18 : 8, 8),
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          boxShadow: const [
            BoxShadow(color: Color(0x330B1F44), blurRadius: 28, offset: Offset(0, 12)),
            BoxShadow(color: Color(0x1A0B1F44), blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(widget.icon, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.message, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: Colors.white, fontWeight: widget.body == null ? FontWeight.w500 : FontWeight.w600)),
              if (widget.body != null) Text(widget.body!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: Colors.white70)),
            ]),
          ),
          if (widget.action != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_leaving) return;
                widget.onAction?.call();
                _leave();
              },
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                child: Text(widget.action!, style: AppText.label.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ]),
      );
}
