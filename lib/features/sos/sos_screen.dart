import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../diary/police_admin_screen.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/location_service.dart';
import '../../services/sos_message.dart';
import 'incident_report_screen.dart';
import 'sms_fallback_screen.dart';
import 'sos_countdown_screen.dart';
import 'sos_history_screen.dart';
import 'sos_incident_screen.dart';
import 'sos_map.dart';
import 'sos_message_widgets.dart';
import 'sos_settings_screen.dart';
import 'sos_widgets.dart';
import 'trusted_contacts_screen.dart';

/// Raising an SOS, for clients and advocates (guide M11 §11.b, 11a §a). Hold the button → a
/// GPS point (last known is fine) → `POST /v1/sos` with a new
/// `Idempotency-Key` and `X-Refresh-Token` → the countdown.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key, this.header, this.standalone = false});

  /// Under the top buttons (the advocate's Get help / Respond switch).
  final Widget? header;

  /// Opened as its own page, with a back button.
  final bool standalone;
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  SosSettings? settings;
  String? category;
  List<TrustedContact>? contacts;
  List<SosHistoryItem> recent = const [];
  bool raising = false;
  final message = SosMessageDraft();
  String? problemTag;
  static const _problems = ['Police / Arrest', 'Harassment', 'Accident', 'Property dispute', 'Urgent bail'];

  String get cat => category ?? settings?.defaultCategory ?? 'A';

  @override
  void initState() {
    super.initState();
    _load();
    // Warm up the GPS so the press doesn't wait.
    LocationService.instance.lastKnown();
  }

  @override
  void dispose() {
    if (raising) message.letGo();
    message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = SosService.instance;
    try {
      final r = await Future.wait([s.settings(), s.contacts(), s.history(limit: 3)]);
      if (!mounted) return;
      setState(() {
        settings = r[0] as SosSettings;
        contacts = r[1] as List<TrustedContact>;
        recent = (r[2] as (List<SosHistoryItem>, String?, SosHistoryStats)).$1;
      });
    } catch (_) {
      // The SOS button must work even if these fail.
    }
  }

  Future<void> _raise() async {
    if (raising) return;
    setState(() => raising = true);
    final key = const Uuid().v4();
    try {
      // Last known GPS is fine; don't wait for a perfect fix.
      var p = await LocationService.instance.lastKnown();
      p ??= await LocationService.instance.here(timeout: const Duration(seconds: 6));
      if (p == null) {
        if (mounted) await _noLocation();
        return;
      }
      // The SOS never waits for the voice note: one still recording or
      // uploading is added afterwards.
      final text = message.text.text;
      final recording = message.stop();
      final fileId = message.busy ? null : message.note?.fileId;
      final raised = await SosService.instance.raise(
        location: p,
        category: cat,
        note: problemTag == null ? null : 'Issue: $problemTag',
        countdownSec: settings?.countdownSec,
        key: key,
        messageText: text,
        audioFileId: fileId,
      );
      HapticFeedback.heavyImpact();
      final voice = await recording;
      // Everything is with the SOS already, or goes there now.
      if (raised.messageSent && (voice == null || fileId != null)) {
        voice?.done();
      } else {
        SosMessageOutbox.instance.send(raised.incident.id, text: text, note: voice);
      }
      // Photos and video always follow: the alert is out first.
      SosMessageOutbox.instance.addMedia(raised.incident.id, message.takeMedia());
      if (!mounted) return;
      message.handOver();
      await push(context, SosCountdownScreen(incident: raised.incident, raised: raised), fullscreen: true);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'SOS_ALREADY_ACTIVE':
          final id = '${(e.details?['incident'] as Map?)?['id'] ?? ''}';
          if (id.isNotEmpty) await push(context, SosIncidentScreen(incidentId: id), fullscreen: true);
        case 'SOS_LIMIT_REACHED' || 'SOS_COOLDOWN' || 'SOS_SUSPENDED':
          await showSosBlocked(context, e);
        default:
          // Never leave the user stuck: offer 112 and SMS right away.
          await _failed(e);
      }
    } finally {
      if (mounted) setState(() => raising = false);
    }
  }

  Future<void> _noLocation() => showAppSheet(
        context,
        title: 'We can\'t find your location',
        subtitle: 'Turn on location so advocates near you can be alerted. In danger now? Call 112.',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Call112Button(),
            const SizedBox(height: Space.xs),
            Builder(builder: (ctx) => AppButton('Open location settings', tone: ButtonTone.secondary, icon: LucideIcons.mapPin, onTap: () {
                  Navigator.of(ctx).pop();
                  LocationService.instance.openSettings();
                })),
          ]),
        ),
      );

  Future<void> _failed(ApiException e) => showAppSheet(
        context,
        title: 'Your SOS didn\'t go out',
        subtitle: e.isNetwork ? 'No connection. Call 112, or send an SMS to your contacts.' : apiErrorText(e),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Call112Button(),
            const SizedBox(height: Space.xs),
            Builder(builder: (ctx) => AppButton('Send by SMS', tone: ButtonTone.secondary, icon: LucideIcons.messageSquareText, onTap: () {
                  Navigator.of(ctx).pop();
                  push(context, const SmsFallbackScreen());
                })),
            const SizedBox(height: Space.xs),
            Builder(builder: (ctx) => AppButton('Try again', tone: ButtonTone.ghost, onTap: () {
                  Navigator.of(ctx).pop();
                  _raise();
                })),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final confirmed = contacts?.where((c) => c.confirmed).length;
    final blocked = settings != null && (settings!.suspended || settings!.coolingDown);
    final top = pad.top + (widget.header == null ? 34 : 104);
    final page = LayoutBuilder(builder: (context, box) {
      final mapH = box.maxHeight * 0.4;
      return Stack(children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: mapH + 40,
          child: SosMap(
            padding: EdgeInsets.only(top: top, bottom: 40),
            drawn: LiveMap(
              zoom: widget.header == null ? 74 : 56,
              anchor: Offset(0.5, (top + (mapH - top) * 0.5) / (mapH + 40)),
              rings: const [1, 2, 3, 4, 5, 6, 7],
              activeRing: 0,
              sweep: true,
            ),
          ),
        ),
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
            if (widget.standalone) ...[CircleIconButton(LucideIcons.chevronLeft, size: 42, onTap: () => Navigator.of(context).maybePop()), const SizedBox(width: 8)],
            const Call112Button(compact: true),
            const Spacer(),
            CircleIconButton(LucideIcons.history, size: 42, onTap: () => push(context, const SosHistoryScreen(initialTab: 0))),
            const SizedBox(width: 8),
            CircleIconButton(LucideIcons.settings2, size: 42, onTap: () async {
              await push(context, const SosSettingsScreen());
              _load();
            }),
          ]),
        ),
        if (widget.header != null) Positioned(top: pad.top + 58, left: Space.gutter, right: Space.gutter, child: widget.header!),
        Positioned.fill(
          top: mapH,
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [BoxShadow(color: Color(0x1415181F), blurRadius: 24, offset: Offset(0, -6))],
            ),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(top: Space.lg, bottom: Space.dock),
                children: [
                  if (blocked)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                      child: NoteBox(
                        settings!.suspended
                            ? 'SOS is suspended for this account after confirmed false alerts. In an emergency, call 112.'
                            : 'SOS is paused until ${Fmt.time(settings!.cooldownUntil!)} after a confirmed false alert. In an emergency, call 112.',
                        icon: LucideIcons.circleAlert,
                        tone: AppColors.oxblood,
                        bg: AppColors.oxbloodSoft,
                      ),
                    ),
                  Center(child: _HoldSosButton(busy: raising, onFire: _raise)),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Segmented(items: const ['Danger to me', 'Legal help'], index: cat == 'A' ? 0 : 1, onChanged: (i) => setState(() => category = i == 0 ? 'A' : 'B')),
                  ),
                  const SizedBox(height: 10),
                  Text(sosCategoryLabel(cat), textAlign: TextAlign.center, style: AppText.caption),
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in _problems)
                          ChoiceChipX(
                            p,
                            selected: problemTag == p,
                            onTap: () => setState(() => problemTag = problemTag == p ? null : p),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: SosMessageComposer(draft: message, media: true),
                  ),
                  SectionHeader('Who gets alerted', action: 'Contacts', onAction: () async {
                    await push(context, const TrustedContactsScreen());
                    _load();
                  }),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
                      child: Row(children: [
                        const _Reach(icon: LucideIcons.radar, value: '1 → 7 km', label: 'Verified advocates,\nwidening', hot: true),
                        _Reach(icon: LucideIcons.heartHandshake, value: confirmed == null ? '–' : '$confirmed', label: 'Confirmed\ncontacts'),
                        _Reach(icon: LucideIcons.shield, value: 'Police', label: 'Stations\nnear you', onTap: () => push(context, const PoliceAdminScreen())),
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
                  if (recent.isNotEmpty) ...[
                    SectionHeader('Recent', action: 'History', onAction: () => push(context, const SosHistoryScreen(initialTab: 0))),
                    GroupedList(children: [
                      for (final h in recent.take(2))
                        ListRow(
                          title: h.code,
                          subtitle: '${Fmt.time(h.createdAt)}, ${Fmt.relative(Fmt.ymd(Fmt.toIst(h.createdAt)))} · ${h.status == 'resolved' ? sosResolutionLabel(h.resolution) : sosStatusLabel(h.status)}',
                          trailing: CategoryPill(h.category),
                          onTap: () => push(context, IncidentReportScreen(incidentId: h.id)),
                        ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ]);
    });
    return widget.standalone ? Scaffold(body: page) : page;
  }
}

class _Reach extends StatelessWidget {
  const _Reach({required this.icon, required this.value, required this.label, this.hot = false, this.onTap});
  final IconData icon;
  final String value;
  final String label;
  final bool hot;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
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
        ),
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

/// Press-and-hold SOS: a ring fills over [hold]; letting go early cancels.
/// Holding is the confirmation, so a stray tap in a pocket never fires it.
class _HoldSosButton extends StatefulWidget {
  const _HoldSosButton({required this.onFire, this.busy = false});
  final VoidCallback onFire;
  final bool busy;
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
    if (widget.busy) return;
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
                    Text(widget.busy ? 'SENDING…' : (h > 0 ? 'KEEP HOLDING' : 'HOLD 2 SEC'), style: AppText.overline.copyWith(color: Colors.white.withValues(alpha: 0.75), letterSpacing: 1.5, fontSize: 10)),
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
