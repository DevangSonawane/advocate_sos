import 'dart:async';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../chat/chat_screen.dart';
import 'incident_report_screen.dart';
import 'sos_screen.dart' show PulseDot;

/// One advocate in the live search, placed in km from the person in trouble.
class _Wave {
  const _Wave(this.km, this.initials, this.appear, {this.accept, this.reached, this.eta});
  final Offset km;
  final String initials;
  final double appear;
  final double? accept;
  final double? reached;
  final String? eta;
}

/// Live incident. The map tells the story: a radar sweep inside 2 km,
/// advocates popping in as they are alerted, then the camera pulls back to
/// 5 km as the search widens, and accepted responders turn green with a
/// route and ETA. A draggable sheet holds status, the nearest responder,
/// actions and the full responder list.
class SosActiveScreen extends StatefulWidget {
  const SosActiveScreen({super.key, this.categoryA = true, this.startAt = 0, this.autoplay = true});
  final bool categoryA;

  /// Where the search story starts (0..1). Used for previews.
  final double startAt;
  final bool autoplay;
  @override
  State<SosActiveScreen> createState() => _SosActiveScreenState();
}

class _SosActiveScreenState extends State<SosActiveScreen> with SingleTickerProviderStateMixin {
  int elapsed = 252;
  Timer? _t;
  late final AnimationController _story = AnimationController(vsync: this, duration: const Duration(seconds: 16), value: widget.startAt);

  static const _waves = [
    _Wave(Offset(-0.45, -0.62), 'RD', 0.04, accept: 0.16, reached: 0.8, eta: '3 min'),
    _Wave(Offset(1.5, -0.3), 'NK', 0.06),
    _Wave(Offset(1.1, 1.05), 'SS', 0.08, accept: 0.27, eta: '6 min'),
    _Wave(Offset(0.25, 0.95), 'AD', 0.09),
    _Wave(Offset(-1.25, 0.55), 'AK', 0.11),
    _Wave(Offset(-0.35, 1.65), 'SJ', 0.12),
    _Wave(Offset(0.6, -1.55), 'MP', 0.14),
    _Wave(Offset(-1.6, -1.0), 'PG', 0.16),
    // Second wave, after the camera pulls back to 5 km
    _Wave(Offset(-2.1, 2.7), 'VP', 0.44, accept: 0.62, eta: '11 min'),
    _Wave(Offset(3.1, -2.6), 'HJ', 0.47),
    _Wave(Offset(3.5, 1.9), 'RK', 0.5),
    _Wave(Offset(-3.5, -1.8), 'MS', 0.53),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.autoplay) {
      _story.forward();
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => elapsed++);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _story.dispose();
    super.dispose();
  }

  String get clock => '${(elapsed ~/ 60).toString().padLeft(2, '0')}:${(elapsed % 60).toString().padLeft(2, '0')}';

  void _end() {
    showAppSheet(
      context,
      title: 'End this SOS?',
      subtitle: 'Responders will be told you are safe and live location sharing stops.',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton('I\'m safe — end SOS', tone: ButtonTone.dark, onTap: () {
            Navigator.of(context)
              ..pop()
              ..pop();
            push(context, IncidentReportScreen(incident: Mock.incidents.first));
          }),
          const SizedBox(height: 8),
          AppButton('It was a false alert', tone: ButtonTone.secondary, onTap: () {
            Navigator.of(context)
              ..pop()
              ..pop();
          }),
          const SizedBox(height: 4),
          AppButton('Keep SOS active', tone: ButtonTone.ghost, onTap: () => Navigator.of(context).pop()),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: _story, builder: (context, _) => _frame(context, _story.value));
  }

  Widget _frame(BuildContext context, double t) {
    final pad = MediaQuery.paddingOf(context);

    final zoomT = Curves.easeInOutCubic.transform(((t - 0.32) / 0.2).clamp(0.0, 1.0));
    final zoom = 74 + (30 - 74) * zoomT;
    final ring = t < 0.38 ? 0 : 1;
    final searching = t < 0.7;

    final pins = <LivePin>[];
    final routes = <List<Offset>>[];
    var alerted = 0, accepted = 0;
    _Wave? nearest;
    for (final w in _waves) {
      if (t < w.appear) continue;
      alerted++;
      final isReached = w.reached != null && t >= w.reached!;
      final isAccepted = w.accept != null && t >= w.accept!;
      if (isAccepted) {
        accepted++;
        nearest ??= w;
      }
      if (isAccepted && !isReached) routes.add([w.km, Offset(w.km.dx * 0.15, w.km.dy), Offset.zero]);
      pins.add(LivePin(
        w.km,
        label: w.initials,
        appear: ((t - w.appear) / 0.035).clamp(0.0, 1.0),
        // Zoomed out, alerted-but-waiting advocates collapse to dots so the
        // responders who accepted stay readable.
        kind: isReached ? LivePinKind.reached : (isAccepted ? LivePinKind.accepted : (zoom < 50 ? LivePinKind.nearby : LivePinKind.alerted)),
        tag: isReached ? 'With you' : (isAccepted ? w.eta : null),
      ));
    }
    final reached = t >= 0.8;

    final (title, sub) = switch (t) {
      < 0.34 => ('Searching within 2 km', '$alerted advocates alerted · $accepted accepted'),
      < 0.6 => ('Widening to 5 km', 'Reaching more advocates for backup'),
      _ when reached => ('Adv. Rohan Deshpande is with you', '$accepted responders · 2 more on the way'),
      _ => ('Help is on the way', '$accepted accepted · nearest is 3 min away'),
    };

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          Positioned.fill(
            child: LiveMap(
              zoom: zoom,
              anchor: const Offset(0.5, 0.34),
              rings: const [2, 5, 10],
              activeRing: ring,
              sweep: searching,
              pins: pins,
              routes: routes,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: pad.top + 80,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCCFFFFFF), Color(0x00FFFFFF)])),
            ),
          ),
          Positioned(
            top: pad.top + 6,
            left: Space.gutter,
            right: Space.gutter,
            child: Row(children: [
              CircleIconButton(LucideIcons.chevronDown, size: 42, onTap: () => Navigator.of(context).maybePop()),
              const Spacer(),
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.oxblood,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  boxShadow: const [BoxShadow(color: Color(0x409B1C1C), blurRadius: 14, offset: Offset(0, 6))],
                ),
                child: Row(children: [
                  const PulseDot(color: Colors.white),
                  const SizedBox(width: 10),
                  Text('SOS ACTIVE', style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  const SizedBox(width: 10),
                  Text(clock, style: AppText.label.copyWith(color: Colors.white, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ),
              const Spacer(),
              CircleIconButton(LucideIcons.locateFixed, size: 42, onTap: () => showToast(context, 'Centred on you', icon: LucideIcons.locateFixed)),
            ]),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.47,
            minChildSize: 0.3,
            maxChildSize: 0.92,
            snap: true,
            builder: (context, scroll) => Container(
              decoration: const BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                boxShadow: [BoxShadow(color: Color(0x1A15181F), blurRadius: 24, offset: Offset(0, -6))],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(0, 10, 0, pad.bottom + 96),
                children: [
                  Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(title, key: ValueKey(title), style: AppText.h2),
                      ),
                      const SizedBox(height: 4),
                      Text(sub, style: AppText.bodySm),
                      const SizedBox(height: Space.md),
                      _BandProgress(t: t),
                    ]),
                  ),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: _NearestCard(found: nearest != null, reached: reached),
                  ),
                  const SizedBox(height: Space.lg),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Row(children: [
                      _Action(
                        icon: LucideIcons.messagesSquare,
                        label: 'Group chat',
                        onTap: () => push(context, const ChatScreen(thread: ChatThread('SOS-2611 · Responders', '', '', group: true, sos: true, subtitle: '5 participants'))),
                      ),
                      _Action(icon: LucideIcons.mic, label: 'Voice note', onTap: () => showToast(context, 'Recording… tap again to stop', icon: LucideIcons.mic)),
                      _Action(icon: LucideIcons.camera, label: 'Evidence', onTap: () => showToast(context, 'Camera opened', icon: LucideIcons.camera)),
                      _Action(icon: LucideIcons.shieldAlert, label: 'Police', onTap: () => _police(context)),
                    ]),
                  ),
                  const SectionHeader('Responders'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        for (var i = 0; i < Mock.responders.length; i++) ...[
                          if (i > 0) const Hairline(indent: 68),
                          ResponderRow(r: Mock.responders[i]),
                        ],
                      ]),
                    ),
                  ),
                  const SectionHeader('Incident details'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Detained at Shivajinagar PS while accompanying a client for questioning. Need a colleague present.', style: AppText.body.copyWith(color: AppColors.ink)),
                        const SizedBox(height: Space.md),
                        const Wrap(spacing: 8, runSpacing: 8, children: [
                          _Attachment(icon: LucideIcons.audioLines, label: 'Voice · 0:24'),
                          _Attachment(icon: LucideIcons.image, label: 'Photo'),
                          _Attachment(icon: LucideIcons.video, label: 'Video · 0:41'),
                        ]),
                        const SizedBox(height: Space.md),
                        Row(children: [
                          const Icon(LucideIcons.lock, size: 13, color: AppColors.ink3),
                          const SizedBox(width: 6),
                          Expanded(child: Text('Visible only to responders and admins.', style: AppText.caption)),
                        ]),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BottomActionBar(child: AppButton('I\'m safe — end SOS', tone: ButtonTone.dark, icon: LucideIcons.shieldCheck, onTap: _end)),
          ),
        ],
      ),
    );
  }

  void _police(BuildContext context) {
    showAppSheet(
      context,
      title: 'Police assistance',
      subtitle: 'AdvocateSOS does not dispatch police. Use these to reach them directly.',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, Space.md),
        child: GroupedList(inset: 68, children: [
          ListRow(
            leading: const IconTile(LucideIcons.phoneCall, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
            title: 'Emergency — 112',
            subtitle: 'National emergency number',
            trailing: const AppButton('Call', compact: true, expand: false, tone: ButtonTone.danger),
          ),
          const ListRow(
            leading: IconTile(LucideIcons.building2),
            title: 'Shivajinagar Police Station',
            subtitle: '020 2553 6263 · 0.4 km',
            trailing: AppButton('Call', compact: true, expand: false, tone: ButtonTone.secondary),
          ),
          const ListRow(
            leading: IconTile(LucideIcons.userRound),
            title: 'DCP Zone I (referral)',
            subtitle: 'Via Pune Bar Association secretary',
            trailing: AppButton('Request', compact: true, expand: false, tone: ButtonTone.secondary),
          ),
        ]),
      ),
    );
  }
}

class _BandProgress extends StatelessWidget {
  const _BandProgress({required this.t});
  final double t;
  @override
  Widget build(BuildContext context) {
    // 0 = 2 km searching, 1 = 5 km, each band fills while it is searched.
    final fills = [
      (t / 0.34).clamp(0.0, 1.0),
      ((t - 0.38) / 0.3).clamp(0.0, 1.0),
      0.0,
    ];
    final notes = [
      '8 alerted',
      t < 0.38 ? 'Next' : '4 alerted',
      'If needed',
    ];
    const bands = ['2 km', '5 km', '10 km'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: Stack(children: [
                  const Positioned.fill(child: ColoredBox(color: AppColors.line)),
                  FractionallySizedBox(widthFactor: fills[i], heightFactor: 1, child: const ColoredBox(color: AppColors.oxblood)),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Text(bands[i], style: AppText.label.copyWith(color: fills[i] > 0 ? AppColors.ink : AppColors.ink3)),
            Text(notes[i], style: AppText.caption),
          ]),
        ),
      ],
    ]);
  }
}

/// Ride-hail style card for the closest accepted responder.
class _NearestCard extends StatelessWidget {
  const _NearestCard({required this.found, required this.reached});
  final bool found;
  final bool reached;
  @override
  Widget build(BuildContext context) {
    if (!found) {
      return AppCard(
        padding: const EdgeInsets.all(Space.md),
        child: Row(children: [
          const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.oxblood))),
          const SizedBox(width: 12),
          Expanded(child: Text('Waiting for the first advocate to accept…', style: AppText.titleSm)),
        ]),
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(Space.md),
      child: Row(children: [
        const Avatar('Adv. Rohan Deshpande', size: 48, verified: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Adv. Rohan Deshpande', style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Row(children: [
              Pill(reached ? 'Reached you' : '3 min away', tone: Tone.green),
              const SizedBox(width: 6),
              Flexible(child: Text('0.8 km', style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ]),
        ),
        CircleIconButton(LucideIcons.phone, size: 40, onTap: () => showToast(context, 'Calling Adv. Rohan Deshpande…', icon: LucideIcons.phone)),
      ]),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Column(children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.line)),
              child: Icon(icon, size: 21, color: AppColors.ink),
            ),
            const SizedBox(height: 8),
            Text(label, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}

class _Attachment extends StatelessWidget {
  const _Attachment({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceSunk,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          Icon(icon, size: 15, color: AppColors.ink2),
          const SizedBox(width: 6),
          Text(label, style: AppText.caption.copyWith(color: AppColors.ink2)),
        ]),
      );
}

/// Responder with three-step status: Accepted → On the way → Reached.
class ResponderRow extends StatelessWidget {
  const ResponderRow({super.key, required this.r});
  final Responder r;

  @override
  Widget build(BuildContext context) {
    final step = switch (r.status) {
      ResponderStatus.notified => 0,
      ResponderStatus.accepted => 1,
      ResponderStatus.onTheWay => 2,
      ResponderStatus.reached => 3,
    };
    final (label, tone) = switch (r.status) {
      ResponderStatus.notified => ('Notified', Tone.neutral),
      ResponderStatus.accepted => ('Accepted', Tone.navy),
      ResponderStatus.onTheWay => ('On the way · ${r.eta}', Tone.amber),
      ResponderStatus.reached => ('Reached', Tone.green),
    };
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(children: [
        Avatar(r.name, size: 40, verified: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.name, style: AppText.titleSm, overflow: TextOverflow.ellipsis)),
              Pill(label, tone: tone),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 1; i <= 3; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(color: i <= step ? toneColors(tone).$2 : AppColors.line, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Text('${r.distanceKm} km', style: AppText.caption),
            ]),
          ]),
        ),
        if (r.status != ResponderStatus.notified) ...[
          const SizedBox(width: 12),
          CircleIconButton(LucideIcons.phone, size: 38, onTap: () => showToast(context, 'Calling ${r.name}…', icon: LucideIcons.phone)),
        ],
      ]),
    );
  }
}
