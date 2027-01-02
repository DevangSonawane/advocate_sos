import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_message.dart';
import '../../services/sos_runtime.dart';
import 'sos_active_screen.dart';
import 'sos_map.dart';
import 'sos_message_widgets.dart';
import 'sos_widgets.dart';

/// Countdown before the SOS goes out (guide §11.b "Client: raise" 2–3).
/// The timer is drawn from `countdownEndsAt`; when it runs out the server
/// sends the SOS by itself, so we only refetch and move to the live screen.
class SosCountdownScreen extends StatefulWidget {
  const SosCountdownScreen({super.key, required this.incident, this.raised});
  final SosIncident incident;

  /// The raise result (who's in range), when we just raised it.
  final SosRaised? raised;
  @override
  State<SosCountdownScreen> createState() => _SosCountdownScreenState();
}

class _SosCountdownScreenState extends State<SosCountdownScreen> with SingleTickerProviderStateMixin, SosOnScreen {
  @override
  String get sosId => widget.incident.id;
  late SosIncident inc = widget.incident;
  late final DateTime ends = inc.countdownEndsAt ?? DateTime.now().add(const Duration(seconds: 5));
  late final int total = math.max(1, ends.difference(inc.createdAt ?? DateTime.now()).inMilliseconds);
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: total));
  Timer? _tick;
  int left = 0;
  bool busy = false;
  bool moved = false;
  StreamSubscription<SocketEvent>? _events;
  SosLocationSharer? _sharer;

  @override
  void initState() {
    super.initState();
    final remaining = ends.difference(DateTime.now()).inMilliseconds;
    _c.value = (1 - remaining / total).clamp(0, 1);
    _c.forward();
    left = (remaining / 1000).ceil().clamp(0, 99);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    RealtimeService.instance.request('sos:join', {'incidentId': inc.id});
    _events = RealtimeService.instance.events.where((e) => e.data['incidentId'] == inc.id).listen(_onEvent);
    SosMessageOutbox.instance.addListener(_onMessageSent);
    // Start sharing location now, so responders get a fresh point at once.
    _sharer = SosLocationSharer(inc.id)..start();
  }

  void _onMessageSent() {
    final m = SosMessageOutbox.instance.sent(inc.id);
    if (!mounted || m == null || m.before(inc.message) || (m.updatedAt != null && m.updatedAt == inc.message?.updatedAt)) return;
    setState(() => inc = inc.copyWith(message: m));
  }

  /// The countdown goes on behind the sheet.
  Future<void> _editMessage() => editSosMessage(context, incidentId: inc.id, current: inc.message, media: true);

  void _onTick() {
    if (!mounted) return;
    final l = (ends.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 99);
    if (l != left) {
      HapticFeedback.heavyImpact();
      setState(() => left = l);
    }
    if (l <= 0) {
      _tick?.cancel();
      _poll();
    }
  }

  void _onEvent(SocketEvent e) {
    if (e.name == 'sos:status' && e.data['status'] != 'countdown') _poll();
    if (e.name == 'sos:ended') _poll();
  }

  /// Timer ended: the server sends it. Fetch until it's no longer a countdown.
  Future<void> _poll() async {
    for (var i = 0; i < 6 && mounted && !moved; i++) {
      try {
        final now = await SosService.instance.incident(inc.id);
        if (now.status != 'countdown') return _go(now);
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    // Still nothing: move on anyway, the live screen refetches.
    if (mounted && !moved) _go(inc.copyWith(status: 'active'));
  }

  void _go(SosIncident now) {
    if (moved || !mounted) return;
    moved = true;
    _sharer?.stop();
    _sharer = null;
    final nav = Navigator.of(context), route = ModalRoute.of(context)!;
    if (now.ended) {
      // Close the message sheet too, when it's open.
      nav.popUntil((r) => r == route);
      nav.pop();
      return;
    }
    final live = MaterialPageRoute<void>(builder: (_) => SosActiveScreen(incident: now));
    if (route.isCurrent) {
      nav.pushReplacement(live);
    } else {
      // Still writing the message: the sheet stays, the live screen opens under it.
      nav.replace(oldRoute: route, newRoute: live);
    }
  }

  Future<void> _sendNow() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      _go(await SosService.instance.sendNow(inc.id));
    } on ApiException catch (e) {
      if (e.code == 'SOS_STATE_CONFLICT') return _poll();
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cancel() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await SosService.instance.cancel(inc.id, reason: 'Pressed by mistake');
      _tick?.cancel();
      SosMessageOutbox.instance.drop(inc.id);
      moved = true;
      if (mounted) {
        showToast(context, 'SOS cancelled. No one was alerted.');
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      // Too late: it was sent. Only "I'm safe" ends it now.
      if (e.code == 'SOS_STATE_CONFLICT') {
        if (mounted) showToast(context, e.message.isEmpty ? 'Your SOS was already sent. Use "I\'m safe" to end it.' : e.message, icon: LucideIcons.circleAlert);
        return _poll();
      }
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _events?.cancel();
    SosMessageOutbox.instance.removeListener(_onMessageSent);
    _sharer?.stop();
    if (!moved) RealtimeService.instance.emit('sos:leave', {'incidentId': inc.id});
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    const anchor = Offset(0.5, 0.33);
    final r = widget.raised;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Stack(children: [
          // No pins for other advocates: we never show their positions.
          // Centred under the countdown, and still while it runs.
          Positioned.fill(
            child: IgnorePointer(
              child: SosMap(
                at: inc.lastLocation,
                padding: EdgeInsets.only(bottom: MediaQuery.sizeOf(context).height * (1 - 2 * anchor.dy)),
                drawn: const LiveMap(zoom: 140, anchor: anchor, rings: [1, 2, 3, 4, 5, 6, 7], activeRing: 0, sweep: true),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, anchor.dy * 2 - 1),
                    radius: 0.75,
                    colors: [AppColors.oxblood.withValues(alpha: 0.16 + 0.1 * _c.value), AppColors.oxblood.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: pad.top + 8,
            left: Space.gutter,
            right: Space.gutter,
            child: Row(children: [
              Flexible(child: _TopPill(icon: LucideIcons.siren, text: inc.category == 'A' ? 'Category A · Danger' : 'Category B · Legal help', red: true)),
              const Spacer(),
              const Call112Button(compact: true),
            ]),
          ),
          LayoutBuilder(builder: (context, box) {
            final c = Offset(box.maxWidth * anchor.dx, box.maxHeight * anchor.dy);
            return Stack(children: [
              Positioned(
                left: c.dx - 110,
                top: c.dy - 110,
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, _) => CustomPaint(
                      painter: _Ring(_c.value),
                      child: Center(
                        child: Container(
                          width: 168,
                          height: 168,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: Color(0x339B1C1C), blurRadius: 30, offset: Offset(0, 12))],
                          ),
                          padding: const EdgeInsets.all(14),
                          // Large text sizes still fit the circle.
                          child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 1.3, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                              child: Text('$left', key: ValueKey(left), style: AppText.serifNumeral(88, color: AppColors.oxblood, w: FontWeight.w400).copyWith(height: 1)),
                            ),
                            const SizedBox(height: 4),
                            Text(left > 0 ? 'SECONDS' : 'SENDING', style: AppText.overline.copyWith(fontSize: 10, letterSpacing: 1.6)),
                          ])),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          }),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, pad.bottom + Space.sm),
              decoration: const BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                boxShadow: [BoxShadow(color: Color(0x1A15181F), blurRadius: 24, offset: Offset(0, -6))],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sending your SOS', style: AppText.h1),
                const SizedBox(height: 6),
                Text('Verified advocates within 1 km are alerted first. We widen by 1 km every 15 seconds, up to 7 km.', style: AppText.body),
                const SizedBox(height: Space.lg),
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.radar, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          r == null ? 'Alerting nearby advocates' : '${r.advocatesInRange} advocate${r.advocatesInRange == 1 ? '' : 's'} in range · ${r.contacts} contact${r.contacts == 1 ? '' : 's'}',
                          style: AppText.titleSm,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(children: [
                          Expanded(child: Text(inc.code, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          TextLink(inc.message == null ? 'Add a message' : (inc.message!.hasWords ? 'Replace message' : 'Edit message'), onTap: busy ? null : _editMessage),
                        ]),
                      ]),
                    ),
                  ]),
                ),
                SosMessageProgress(incidentId: inc.id, padding: const EdgeInsets.only(top: Space.xs)),
                const SizedBox(height: Space.lg),
                Row(children: [
                  Expanded(flex: 3, child: AppButton('Cancel', tone: ButtonTone.dark, icon: LucideIcons.x, onTap: left > 0 && !busy ? _cancel : null)),
                  const SizedBox(width: Space.sm),
                  Expanded(flex: 2, child: AppButton('Send now', tone: ButtonTone.danger, onTap: left > 0 && !busy ? _sendNow : null)),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _TopPill extends StatelessWidget {
  const _TopPill({required this.icon, required this.text, this.red = false});
  final IconData icon;
  final String text;
  final bool red;
  @override
  Widget build(BuildContext context) => Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: red ? AppColors.oxblood : AppColors.surface, borderRadius: BorderRadius.circular(999), boxShadow: Shadows.soft),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: red ? Colors.white : AppColors.ink2),
          const SizedBox(width: 7),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: red ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600))),
        ]),
      );
}

class _Ring extends CustomPainter {
  _Ring(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    canvas.drawCircle(c, r + 4, Paint()..color = Colors.white.withValues(alpha: 0.7));
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = AppColors.oxblood.withValues(alpha: 0.12));
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * (1 - t), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.oxblood);
  }

  @override
  bool shouldRepaint(covariant _Ring old) => old.t != t;
}
