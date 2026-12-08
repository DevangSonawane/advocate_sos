import '../../core/ui.dart';

/// What a responder sees when a nearby advocate raises an SOS: a full-bleed
/// map with the route to them, the request, and a slide-to-respond control
/// so an alert can't be accepted by accident.
class IncomingSosScreen extends StatefulWidget {
  const IncomingSosScreen({super.key, this.initialStage = 0});
  final int initialStage;
  @override
  State<IncomingSosScreen> createState() => _IncomingSosScreenState();
}

class _IncomingSosScreenState extends State<IncomingSosScreen> {
  late int stage = widget.initialStage; // 0 incoming, 1 accepted, 2 on the way, 3 reached

  // The advocate in trouble sits at the map origin; you are south-west.
  static const _you = Offset(-0.8, 0.85);
  static const _route = [_you, Offset(-0.8, 0.28), Offset(-0.1, 0.18), Offset.zero];

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final soft = Colors.white.withValues(alpha: 0.72);
    final youAt = stage >= 2 ? const Offset(-0.45, 0.24) : _you;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(children: [
        Positioned.fill(
          child: LiveMap(
            zoom: 150,
            focus: const Offset(-0.4, 0.42),
            anchor: const Offset(0.5, 0.36),
            selfLabel: 'Harshad',
            routes: stage >= 3 ? const [] : [stage >= 2 ? [youAt, const Offset(-0.1, 0.18), Offset.zero] : _route],
            pins: [LivePin(youAt, label: 'You', kind: stage > 0 ? LivePinKind.accepted : LivePinKind.alerted, tag: stage == 3 ? null : (stage >= 2 ? '2 min' : '6 min'))],
          ),
        ),
        // Alert card
        Positioned(
          top: pad.top + 6,
          left: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
            decoration: BoxDecoration(
              color: AppColors.oxblood,
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x449B1C1C), blurRadius: 24, offset: Offset(0, 10))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                  child: Text('SOS · CATEGORY A', style: AppText.overline.copyWith(color: Colors.white, fontSize: 10, letterSpacing: 1.2)),
                ),
                const SizedBox(width: 8),
                Text('2 min ago', style: AppText.caption.copyWith(color: soft)),
                const Spacer(),
                CircleIconButton(LucideIcons.x, size: 36, onTap: () => Navigator.of(context).pop(), filled: false, color: Colors.white),
              ]),
              const SizedBox(height: 6),
              Text(stage == 0 ? 'Adv. Harshad Jadhav needs help' : 'You\'re responding to Harshad', style: AppText.h2.copyWith(color: Colors.white)),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(LucideIcons.mapPin, size: 14, color: Colors.white),
                const SizedBox(width: 6),
                Text('Yerawada Police Station', style: AppText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w500)),
              ]),
            ]),
          ),
        ),
        // Sheet
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, pad.bottom + Space.sm),
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [BoxShadow(color: Color(0x1A15181F), blurRadius: 24, offset: Offset(0, -6))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Avatar('Adv. Harshad Jadhav', size: 46, verified: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Adv. Harshad Jadhav', style: AppText.titleSm),
                    const SizedBox(height: 2),
                    Text('Labour & Service · 12 yrs · MAH/2990/2013', style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
              const SizedBox(height: Space.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), boxShadow: Shadows.soft),
                child: Text(
                  '"Client\'s family being intimidated outside the station. Need a colleague urgently."',
                  style: AppText.body.copyWith(color: AppColors.ink, fontStyle: FontStyle.italic),
                ),
              ),
              const SizedBox(height: Space.md),
              Row(children: [
                _Stat(stage >= 2 ? '0.4 km' : '1.2 km', 'Distance'),
                _Stat(stage >= 2 ? '2 min' : '6 min', 'By road'),
                const _Stat('2', 'Also responding'),
              ]),
              const SizedBox(height: Space.lg),
              if (stage == 0)
                Row(children: [
                  Pressable(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, boxShadow: Shadows.soft),
                      child: const Icon(LucideIcons.x, color: AppColors.ink2),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(child: SlideAction(label: 'Slide to respond', onComplete: () => setState(() => stage = 1))),
                ])
              else ...[
                _ResponderStepper(stage: stage),
                const SizedBox(height: Space.md),
                Row(children: [
                  CircleIconButton(LucideIcons.phone, size: 56, onTap: () {}),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppButton(
                      switch (stage) { 1 => 'I\'m on my way', 2 => 'I\'ve reached', _ => 'Done' },
                      tone: ButtonTone.dark,
                      onTap: () => stage >= 3 ? Navigator.of(context).pop() : setState(() => stage++),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: AppText.h3),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption),
        ]),
      );
}

class _ResponderStepper extends StatelessWidget {
  const _ResponderStepper({required this.stage});
  final int stage;
  @override
  Widget build(BuildContext context) {
    const labels = ['Accepted', 'On the way', 'Reached'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 4,
              decoration: BoxDecoration(color: i < stage ? AppColors.green : AppColors.line, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 8),
            Text(labels[i], style: AppText.label.copyWith(color: i < stage ? AppColors.ink : AppColors.ink3)),
          ]),
        ),
      ],
    ]);
  }
}
