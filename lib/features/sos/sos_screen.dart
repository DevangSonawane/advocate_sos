import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../state/session.dart';
import 'incoming_sos_screen.dart';
import 'sms_fallback_screen.dart';
import 'sos_countdown_screen.dart';
import 'sos_history_screen.dart';
import 'sos_settings_screen.dart';
import 'trusted_contacts_screen.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  bool get catA => Session.instance.sosCategoryA;

  /// Advocates currently online near you, in km from your position.
  static const nearby = [
    Offset(-0.7, -0.4), Offset(0.5, -0.9), Offset(1.3, 0.3), Offset(-1.4, 0.8), Offset(0.3, 1.2),
    Offset(-0.2, -1.6), Offset(1.7, -1.2), Offset(-1.9, -0.9), Offset(0.9, 1.9), Offset(-0.9, 1.7),
    Offset(2.1, 0.9), Offset(-2.3, 0.2), Offset(0.1, 0.55), Offset(1.0, -0.2),
  ];

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(builder: (context, box) {
      final mapH = box.maxHeight * 0.45;
      return Stack(children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: mapH + 40,
          child: LiveMap(
            zoom: 58,
            anchor: Offset(0.5, (pad.top + 34 + (mapH - pad.top - 34) * 0.5) / (mapH + 40)),
            rings: const [2],
            pins: [for (final p in nearby) LivePin(p, kind: LivePinKind.nearby)],
          ),
        ),
        // Soft fade so the top controls read over the map.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: pad.top + 70,
          child: const DecoratedBox(
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE6FFFFFF), Color(0x00FFFFFF)])),
          ),
        ),
        Positioned(
          top: pad.top + 6,
          left: Space.gutter,
          right: Space.gutter,
          child: Row(children: [
            const Flexible(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: _LiveCount()))),
            const SizedBox(width: 8),
            CircleIconButton(LucideIcons.history, size: 42, onTap: () => push(context, const SosHistoryScreen())),
            const SizedBox(width: 8),
            CircleIconButton(LucideIcons.settings2, size: 42, onTap: () => push(context, const SosSettingsScreen())),
          ]),
        ),
        // Incoming alert floats on the map, above the sheet.
        Positioned(
          top: mapH - 52 - 14,
          left: Space.gutter,
          right: Space.gutter,
          child: _IncomingCapsule(onTap: () => push(context, const IncomingSosScreen(), fullscreen: true)),
        ),
        Positioned.fill(
          top: mapH,
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [BoxShadow(color: Color(0x1415181F), blurRadius: 24, offset: Offset(0, -6))],
            ),
            child: ListView(
              padding: const EdgeInsets.only(top: Space.lg, bottom: Space.dock),
              children: [
                Center(child: _HoldSosButton(onFire: () => push(context, SosCountdownScreen(categoryA: catA), fullscreen: true))),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: Segmented(
                    items: const ['Immediate', 'Can wait'],
                    index: catA ? 0 : 1,
                    onChanged: (i) => setState(() => Session.instance.sosCategoryA = i == 0),
                  ),
                ),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    catA ? 'Category A · help within 30 minutes' : 'Category B · help within the hour',
                    key: ValueKey(catA),
                    textAlign: TextAlign.center,
                    style: AppText.caption,
                  ),
                ),
                SectionHeader('Who gets alerted', action: 'Edit', onAction: () => push(context, const TrustedContactsScreen())),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
                    child: const Row(children: [
                      _Reach(icon: LucideIcons.radar, value: '2 → 10 km', label: 'Advocates,\nwidening', hot: true),
                      _Reach(icon: LucideIcons.heartHandshake, value: '5', label: 'Trusted\ncontacts'),
                      _Reach(icon: LucideIcons.landmark, value: 'Bar', label: 'Office-\nbearers'),
                      _Reach(icon: LucideIcons.shieldAlert, value: '112', label: 'Police\nreferral'),
                    ]),
                  ),
                ),
                const SizedBox(height: Space.sm),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    onTap: () => push(context, const SmsFallbackScreen()),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      const Icon(LucideIcons.messageSquareText, size: 18, color: AppColors.ink2),
                      const SizedBox(width: 12),
                      Expanded(child: Text('No data? Send by SMS', style: AppText.titleSm)),
                      const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                    ]),
                  ),
                ),
                SectionHeader('Recent', action: 'History', onAction: () => push(context, const SosHistoryScreen())),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (var i = 0; i < 2; i++) ...[
                        if (i > 0) const Hairline(indent: Space.md),
                        ListRow(
                          title: Mock.incidents[i].place,
                          subtitle: '${DateFormat('d MMM, h:mm a').format(Mock.incidents[i].date)} · ${Mock.incidents[i].responders} responded',
                          trailing: Pill('Cat. ${Mock.incidents[i].category}', tone: Mock.incidents[i].category == 'A' ? Tone.red : Tone.amber),
                          onTap: () => push(context, const SosHistoryScreen()),
                        ),
                      ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ]);
    });
  }
}

class _LiveCount extends StatelessWidget {
  const _LiveCount();
  @override
  Widget build(BuildContext context) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), boxShadow: Shadows.soft),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const PulseDot(),
          const SizedBox(width: 10),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '38', style: AppText.titleSm),
              TextSpan(text: '  advocates within 5 km', style: AppText.caption.copyWith(color: AppColors.ink2)),
            ]),
          ),
        ]),
      );
}

/// Green "live" dot with a soft ripple.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.color = AppColors.green});
  final Color color;
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 10,
        height: 10,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Container(
              width: 8 + 12 * _c.value,
              height: 8 + 12 * _c.value,
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: 0.35 * (1 - _c.value))),
            ),
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color)),
          ]),
        ),
      );
}

class _IncomingCapsule extends StatelessWidget {
  const _IncomingCapsule({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        scale: 0.985,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(7, 7, 14, 7),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), boxShadow: Shadows.lifted),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: AppColors.oxblood, shape: BoxShape.circle),
              child: const Icon(LucideIcons.siren, color: Colors.white, size: 17),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('Adv. Harshad Jadhav', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: AppColors.ink)),
                Text('Needs help · 1.2 km · 2 min ago', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(fontSize: 11)),
              ]),
            ),
            Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: BorderRadius.circular(999)),
              child: Text('Respond', style: AppText.label.copyWith(color: AppColors.oxblood, fontSize: 12)),
            ),
          ]),
        ),
      );
}

class _Reach extends StatelessWidget {
  const _Reach({required this.icon, required this.value, required this.label, this.hot = false});
  final IconData icon;
  final String value;
  final String label;
  final bool hot;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: hot ? AppColors.oxbloodSoft : AppColors.surfaceSunk, shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: hot ? AppColors.oxblood : AppColors.ink2),
          ),
          const SizedBox(height: 8),
          Text(value, style: AppText.titleSm),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: AppText.caption.copyWith(fontSize: 11, height: 1.25)),
        ]),
      );
}

/// Press-and-hold SOS: a ring fills over [hold]; letting go early cancels.
/// Holding is the confirmation, so a stray tap in a pocket never fires it.
class _HoldSosButton extends StatefulWidget {
  const _HoldSosButton({required this.onFire});
  final VoidCallback onFire;
  @override
  State<_HoldSosButton> createState() => _HoldSosButtonState();
}

class _HoldSosButtonState extends State<_HoldSosButton> with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  late final AnimationController _hold = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        widget.onFire();
        _hold.value = 0;
      }
    });

  @override
  void dispose() {
    _idle.dispose();
    _hold.dispose();
    super.dispose();
  }

  void _down() {
    HapticFeedback.lightImpact();
    _hold.forward();
  }

  void _up() {
    if (_hold.isAnimating) _hold.animateBack(0, duration: const Duration(milliseconds: 220));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _down(),
      onTapUp: (_) => _up(),
      onTapCancel: _up,
      child: AnimatedBuilder(
        animation: Listenable.merge([_idle, _hold]),
        builder: (_, _) {
          final t = Curves.easeOut.transform(_idle.value);
          final h = _hold.value;
          return SizedBox(
            width: 210,
            height: 210,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                width: 160 + 50 * t,
                height: 160 + 50 * t,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.oxblood.withValues(alpha: 0.13 * (1 - t))),
              ),
              Container(width: 182, height: 182, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.surface, boxShadow: Shadows.soft)),
              SizedBox(width: 182, height: 182, child: CustomPaint(painter: _HoldRing(h))),
              Transform.scale(
                scale: 1 - 0.04 * h,
                child: Container(
                  width: 158,
                  height: 158,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Color(0xFFB92B2B), AppColors.oxblood], radius: 0.9, center: Alignment(-0.25, -0.35)),
                    boxShadow: [BoxShadow(color: Color(0x559B1C1C), blurRadius: 28, offset: Offset(0, 12))],
                  ),
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('SOS', style: AppText.display.copyWith(color: Colors.white, fontSize: 46, letterSpacing: 2, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(h > 0 ? 'KEEP HOLDING' : 'HOLD 2 SEC', style: AppText.overline.copyWith(color: Colors.white.withValues(alpha: 0.75), letterSpacing: 1.5, fontSize: 10)),
                  ]),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _HoldRing extends CustomPainter {
  _HoldRing(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 5;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = AppColors.oxblood.withValues(alpha: 0.12));
    if (t <= 0) return;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * t, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = AppColors.oxblood);
  }

  @override
  bool shouldRepaint(covariant _HoldRing old) => old.t != t;
}
