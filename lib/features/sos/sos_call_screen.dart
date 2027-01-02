import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/call_media.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_runtime.dart';
import 'sos_widgets.dart';

/// Starts a call to [calleeId] (or, for a responder, the requester) and
/// opens the call screen. If a call between the two is already going on
/// (`SOS_CALL_IN_PROGRESS`) that one opens instead.
Future<void> startSosCall(BuildContext context, {required String incidentId, String? calleeId, String? name, String? photoUrl}) async {
  Future<void> open(String callId, [SosCall? call]) =>
      push(context, SosCallScreen(incidentId: incidentId, callId: callId, otherName: name, otherPhotoUrl: photoUrl, initial: call), fullscreen: true);
  try {
    final call = await SosService.instance.startCall(incidentId, calleeId: calleeId);
    if (context.mounted) await open(call.id, call);
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (e.code == 'SOS_CALL_IN_PROGRESS') {
      final inner = e.details?['call'] as Map?;
      final id = '${e.details?['callId'] ?? inner?['callId'] ?? inner?['id'] ?? ''}';
      if (id.isNotEmpty) return open(id);
    }
    final text = switch (e.code) {
      'NOT_FOUND' => 'Call not available.',
      'SOS_STATE_CONFLICT' => 'This SOS has ended.',
      'VALIDATION_FAILED' when e.fields.containsKey('calleeId') => 'Choose which advocate to call.',
      _ => null,
    };
    text == null ? showApiError(context, e) : showToast(context, text, icon: LucideIcons.circleAlert);
  }
}

String _clock(int sec) => '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';

/// What the end of a call looks like to me (guide 11v §1c "End reasons").
String callEndText(String? reason, {required bool incoming, int? durationSec}) {
  final text = switch (reason) {
    'cancelled' => incoming ? 'The caller hung up' : 'Call cancelled',
    'declined' => 'Call declined',
    'missed' => incoming ? 'Missed call' : 'No answer',
    'incident_ended' => 'The SOS has ended',
    'withdrawn' => 'The advocate left this SOS',
    'join_failed' => 'The call couldn\'t connect',
    _ => 'Call ended',
  };
  return durationSec == null || durationSec <= 0 ? text : '$text · ${_clock(durationSec)}';
}

/// An SOS video call (guide 11v). The API rings, answers and ends it; once
/// it is active both sides join LiveKit with their own `providerData`. When
/// video is unavailable the call still rings, and chat and Call 112 stay.
class SosCallScreen extends StatefulWidget {
  const SosCallScreen({super.key, required this.incidentId, required this.callId, this.incoming = false, this.otherName, this.otherPhotoUrl, this.ringsUntil, this.videoAvailable = true, this.initial});
  final String incidentId;
  final String callId;
  final bool incoming;
  final String? otherName;
  final String? otherPhotoUrl;
  final DateTime? ringsUntil;
  final bool videoAvailable;

  /// Null when opened from a push or a link: the state is fetched first.
  final SosCall? initial;
  @override
  State<SosCallScreen> createState() => _SosCallScreenState();
}

class _SosCallScreenState extends State<SosCallScreen> {
  final media = CallMedia.create();
  late String status = widget.initial?.status ?? 'ringing';
  late bool video = widget.initial?.videoAvailable ?? widget.videoAvailable;
  late String? name = widget.otherName;
  late String? photoUrl = widget.otherPhotoUrl;

  /// Opened without knowing the state: no answer buttons until it is known.
  late bool loading = widget.initial == null && widget.ringsUntil == null;

  /// Both were in the room: the timer runs from here.
  DateTime? connectedAt;
  bool peerLeft = false;
  bool audioOnly = false;
  bool failed = false;
  bool busy = false;
  String? endText;

  StreamSubscription<SocketEvent>? _events;
  late final AppLifecycleListener _life;
  Timer? _tick;
  Timer? _autoClose;
  int _seconds = 0;
  int _attempts = 0;
  bool _rejoining = false;
  bool _rang = false;

  bool get over => endText != null;

  @override
  void initState() {
    super.initState();
    SosRuntime.instance.showingCalls.add(widget.callId);
    media.addListener(_onMedia);
    _events = RealtimeService.instance.events.where((e) => e.name == 'connect' || e.data['callId'] == widget.callId).listen(_onEvent);
    _life = AppLifecycleListener(onResume: _catchUp);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    final c = widget.initial;
    if (c != null && (c.status != 'ringing' || c.access != null)) {
      // After this frame: an ended call closes the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) => _apply(c));
    }
    if (loading) {
      _refresh();
    } else {
      _ringing();
    }
    if (name == null) _whoIsIt();
  }

  // ---- State from the API and the socket ----

  void _ringing() {
    if (status != 'ringing' || over || _rang) return;
    _rang = true;
    if (widget.incoming) {
      media.startRinging();
    } else {
      SosRuntime.instance.rememberCall(widget.incidentId, widget.callId, name: name);
      // Ask while it rings, so joining is quick once they answer.
      if (video) media.prepare();
    }
  }

  /// `GET` one call: the state, and a fresh token for me while active.
  Future<bool> _refresh() async {
    try {
      final c = await SosService.instance.call(widget.incidentId, widget.callId);
      if (!mounted) return true;
      await _apply(c);
      return true;
    } on ApiException catch (e) {
      if (!mounted) return true;
      if (e.code == 'NOT_FOUND') {
        _ended('Call not available');
        return true;
      }
    } catch (_) {}
    if (mounted && loading) {
      setState(() => loading = false);
      _ringing();
    }
    return false;
  }

  Future<void> _apply(SosCall c) async {
    if (!mounted || over) return;
    if (!c.live) return _ended(callEndText(c.endReason ?? c.status, incoming: widget.incoming, durationSec: c.durationSec));
    // An older answer must not undo "answered".
    if (c.status == 'ringing' && status == 'active') return;
    setState(() {
      loading = false;
      status = c.status;
      video = c.videoAvailable;
      connectedAt ??= c.mediaStartedAt;
    });
    c.status == 'active' ? await _join(c.access) : _ringing();
  }

  Future<void> _join(CallAccess? access) async {
    unawaited(media.stopRinging());
    unawaited(SosRuntime.instance.rememberCall(widget.incidentId, widget.callId, name: name));
    if (access == null) {
      setState(() => video = false);
      return;
    }
    setState(() {
      video = true;
      failed = false;
    });
    if (audioOnly) await media.setCamera(false);
    await media.connect(access);
  }

  void _onEvent(SocketEvent e) {
    if (!mounted || over) return;
    final d = e.data;
    switch (e.name) {
      // Events sent while offline are not replayed.
      case 'connect':
        _catchUp();
      case 'sos:call:answered':
        final access = CallAccess.fromJson(d['providerData']);
        setState(() {
          loading = false;
          status = 'active';
          video = d['videoAvailable'] != false;
        });
        access == null && video ? _refresh() : _join(access);
      case 'sos:call:declined':
        _ended(callEndText('declined', incoming: widget.incoming));
      case 'sos:call:media':
        setState(() {
          peerLeft = d['state'] == 'peer_left';
          if (d['state'] == 'connected') connectedAt ??= DateTime.now();
        });
      case 'sos:call:ended':
        _ended(callEndText('${d['reason']}', incoming: widget.incoming, durationSec: (d['durationSec'] as num?)?.toInt()));
    }
  }

  /// Back in the foreground, or the socket is back.
  void _catchUp() {
    if (over) return;
    _attempts = 0;
    _refresh();
  }

  void _onTick() {
    if (!mounted || over) return;
    _seconds++;
    if (status == 'ringing' && !loading) {
      if (widget.incoming && _seconds.isOdd) HapticFeedback.vibrate();
      // The server ends it at 45 s; ask if that event never came.
      final until = widget.ringsUntil ?? widget.initial?.startedAt?.add(const Duration(seconds: 45));
      final late = until == null ? 0 : DateTime.now().difference(until).inSeconds;
      if (late >= 15) return _ended(callEndText('missed', incoming: widget.incoming));
      if (late >= 2 && late % 4 == 2) _refresh();
    }
    setState(() {});
  }

  // ---- Media ----

  void _onMedia() {
    if (!mounted || over) return;
    switch (media.phase) {
      case MediaPhase.connected:
        _attempts = 0;
        if (media.peerHere) {
          connectedAt ??= DateTime.now();
          peerLeft = false;
        } else if (connectedAt != null) {
          peerLeft = true;
        }
      case MediaPhase.lost:
        _rejoin();
      case MediaPhase.replaced:
        return _ended('Call continued on another device');
      default:
    }
    setState(() {});
  }

  /// The room dropped or refused the token: check the call is still on and
  /// join again with a fresh one.
  Future<void> _rejoin() async {
    if (_rejoining || over) return;
    _rejoining = true;
    try {
      while (mounted && !over && media.phase == MediaPhase.lost) {
        if (_attempts >= 4) {
          setState(() => failed = true);
          return;
        }
        if (_attempts > 0) await Future<void>.delayed(Duration(seconds: 1 << (_attempts - 1)));
        _attempts++;
        if (!mounted || over) return;
        await _refresh();
        if (!video) return;
      }
    } finally {
      _rejoining = false;
    }
  }

  void _tryAgain() {
    setState(() => failed = false);
    _attempts = 0;
    media.phase == MediaPhase.lost ? _rejoin() : _refresh();
  }

  // ---- Actions ----

  Future<void> _act(Future<SosCall> Function() f) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final c = await f();
      if (!mounted) return;
      setState(() => busy = false);
      await _apply(c);
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        // It moved on without us: show what it is now.
        case 'SOS_CALL_STATE_CONFLICT':
          await _refresh();
        case 'SOS_STATE_CONFLICT':
          _ended(callEndText('incident_ended', incoming: widget.incoming));
        case 'NOT_FOUND':
          _ended('Call not available');
        default:
          showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _answer() {
    media.stopRinging();
    _act(() => SosService.instance.answerCall(widget.incidentId, widget.callId));
  }

  void _decline() {
    media.stopRinging();
    _act(() => SosService.instance.declineCall(widget.incidentId, widget.callId));
  }

  /// Hanging up always works, also offline: camera and microphone go off at
  /// once and the server is told as soon as it can be reached.
  Future<void> _end() async {
    if (busy || over) return;
    setState(() => busy = true);
    unawaited(media.close());
    for (var i = 0; i < 4; i++) {
      try {
        final c = await SosService.instance.endCall(widget.incidentId, widget.callId);
        return _ended(callEndText(c.endReason, incoming: widget.incoming, durationSec: c.durationSec));
      } on ApiException catch (e) {
        _ended('Call ended');
        if (!e.isNetwork) return;
      } catch (_) {
        return _ended('Call ended');
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }

  Future<void> _confirmEnd() async {
    final yes = await confirm(context, title: 'End this call?', message: 'You can call again from the SOS.', action: 'End call');
    if (yes && mounted) _end();
  }

  void _ended(String text) {
    if (!mounted || over) return;
    setState(() {
      endText = text;
      status = 'ended';
    });
    media.close();
    SosRuntime.instance.forgetCall();
    _autoClose = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) closeScreen(context);
    });
  }

  /// Name and photo when a push or a link opened the call.
  Future<void> _whoIsIt() async {
    try {
      final (inc, c) = await (SosService.instance.incident(widget.incidentId), SosService.instance.call(widget.incidentId, widget.callId)).wait;
      final r = inc.responders.where((r) => r.id == c.callerId || r.id == c.calleeId).firstOrNull;
      if (mounted && r != null && inc.isRequester) {
        setState(() {
          name = r.name;
          photoUrl = r.photoUrl;
        });
      }
    } catch (_) {}
  }

  Future<void> _chat() async {
    try {
      final inc = await SosService.instance.incident(widget.incidentId);
      if (mounted) openSosChat(context, code: inc.code, threadId: inc.chatThreadId, incidentId: inc.id);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _life.dispose();
    _tick?.cancel();
    _autoClose?.cancel();
    media.removeListener(_onMedia);
    media.close();
    SosRuntime.instance.showingCalls.remove(widget.callId);
    super.dispose();
  }

  // ---- View ----

  bool get _incomingRing => widget.incoming && status == 'ringing' && !loading;

  String get line {
    if (endText != null) return endText!;
    if (loading) return 'Connecting…';
    if (status == 'ringing') return widget.incoming ? (video ? 'Incoming SOS video call' : 'Incoming SOS call') : 'Ringing…';
    if (!video) return 'Video unavailable';
    if (failed) return 'Not connected';
    if (connectedAt != null && (peerLeft || media.phase != MediaPhase.connected)) return 'Reconnecting…';
    if (connectedAt == null) return 'Connecting…';
    return _clock(DateTime.now().difference(connectedAt!).inSeconds.clamp(0, 359999));
  }

  Widget? get _notice {
    if (over || loading) return null;
    if (!video) return const _Notice(LucideIcons.videoOff, 'Video unavailable', 'Use the SOS chat, or call 112 in an emergency.');
    if (_incomingRing) return null;
    if (failed) return _Notice(LucideIcons.wifiOff, 'Couldn\'t connect', 'Use the SOS chat or call 112, or try again.', action: 'Try again', onTap: _tryAgain);
    if (media.micDenied) return const _Notice(LucideIcons.micOff, 'They can\'t hear you', 'Allow the microphone in Settings, or use the SOS chat or call 112.');
    if (media.weakNetwork && media.cameraOn) return _Notice(LucideIcons.triangleAlert, 'Weak network', 'Turning video off keeps the sound clear.', action: 'Audio only', onTap: () => media.setCamera(false));
    if (media.cameraDenied) return const _Notice(LucideIcons.videoOff, 'Camera is off', 'Allow the camera in Settings to be seen. The call goes on with audio.');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final who = name ?? (widget.incoming ? 'SOS caller' : 'Calling');
    final live = !over && video;
    final remote = live && status == 'active' ? media.remoteVideo : null;
    final mine = live && !_incomingRing ? media.localVideo : null;
    final notice = _notice;
    final small = MediaQuery.sizeOf(context).height < 700;
    return PopScope(
      canPop: over || _incomingRing || loading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.navyDeep,
          body: Stack(children: [
            if (remote != null) ...[
              Positioned.fill(child: remote),
              // Keeps the text and buttons readable over any picture.
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x9907152F), Color(0x0007152F), Color(0x0007152F), Color(0xE607152F)], stops: [0, 0.22, 0.55, 1]),
                    ),
                  ),
                ),
              ),
            ],
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.sm, Space.gutter, pad.bottom + Space.lg),
                child: Column(children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: remote == null ? const SizedBox() : _Who(who, line)),
                    const SizedBox(width: Space.sm),
                    const Call112Button(compact: true, light: true),
                  ]),
                  const SizedBox(height: Space.sm),
                  if (mine != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        width: small ? 72 : 104,
                        height: small ? 100 : 146,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: Colors.white12, borderRadius: Radii.rLg, border: Border.all(color: Colors.white24)),
                        child: mine,
                      ),
                    ),
                  Expanded(
                    child: remote != null
                        ? const SizedBox()
                        : Center(
                            child: SingleChildScrollView(
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Avatar(who, size: 96, photoUrl: photoUrl),
                                const SizedBox(height: Space.lg),
                                _Who(who, line, centered: true),
                              ]),
                            ),
                          ),
                  ),
                  if (notice != null) ...[notice, const SizedBox(height: Space.md)],
                  if (!over) ..._controls(),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _controls() {
    if (_incomingRing) {
      return [
        if (video) ...[
          Pressable(
            onTap: () => setState(() => audioOnly = !audioOnly),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: audioOnly ? Colors.white : Colors.white12, borderRadius: BorderRadius.circular(Radii.pill)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(audioOnly ? LucideIcons.check : LucideIcons.videoOff, size: 15, color: audioOnly ? AppColors.navyDeep : Colors.white),
                const SizedBox(width: 8),
                Text('Audio only', style: AppText.label.copyWith(color: audioOnly ? AppColors.navyDeep : Colors.white)),
              ]),
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _RoundAction(icon: LucideIcons.phoneOff, label: 'Decline', color: AppColors.oxblood, onTap: busy ? null : _decline),
          _RoundAction(icon: LucideIcons.phone, label: 'Answer', color: AppColors.green, onTap: busy ? null : _answer),
        ]),
      ];
    }
    return [
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        if (video) ...[
          _RoundAction.small(icon: media.micOn ? LucideIcons.mic : LucideIcons.micOff, label: media.micOn ? 'Mute' : 'Unmute', on: !media.micOn, onTap: () => media.setMic(!media.micOn)),
          _RoundAction.small(icon: media.cameraOn ? LucideIcons.video : LucideIcons.videoOff, label: 'Camera', on: !media.cameraOn, onTap: () => media.setCamera(!media.cameraOn)),
          _RoundAction.small(icon: LucideIcons.switchCamera, label: 'Flip', onTap: media.cameraOn ? media.flipCamera : null),
          _RoundAction.small(icon: media.speakerOn ? LucideIcons.volume2 : LucideIcons.ear, label: media.speakerOn ? 'Speaker' : 'Earpiece', onTap: () => media.setSpeaker(!media.speakerOn)),
        ],
        _RoundAction.small(icon: LucideIcons.messageCircle, label: 'Chat', onTap: _chat),
      ]),
      const SizedBox(height: Space.lg),
      _RoundAction(icon: LucideIcons.phoneOff, label: status == 'ringing' ? 'Cancel' : 'End', color: AppColors.oxblood, onTap: busy ? null : _end),
    ];
  }
}

class _Who extends StatelessWidget {
  const _Who(this.name, this.line, {this.centered = false});
  final String name;
  final String line;
  final bool centered;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        Text(name, textAlign: centered ? TextAlign.center : null, maxLines: 2, overflow: TextOverflow.ellipsis, style: (centered ? AppText.h1 : AppText.h3).copyWith(color: Colors.white)),
        SizedBox(height: centered ? 8 : 2),
        Text(line, textAlign: centered ? TextAlign.center : null, style: AppText.body.copyWith(color: Colors.white70, fontFeatures: const [FontFeature.tabularFigures()])),
      ]);
}

/// Something the caller should know, with at most one thing to do about it.
class _Notice extends StatelessWidget {
  const _Notice(this.icon, this.title, this.text, {this.action, this.onTap});
  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xF21B2A47), borderRadius: Radii.rLg),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.gold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.label.copyWith(color: Colors.white)),
              const SizedBox(height: 2),
              Text(text, style: AppText.caption.copyWith(color: Colors.white70)),
            ]),
          ),
          if (action != null) ...[
            const SizedBox(width: 10),
            Pressable(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Text(action!, style: AppText.label.copyWith(color: AppColors.navyDeep)),
              ),
            ),
          ],
        ]),
      );
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.color, this.onTap}) : size = 72, on = false;

  /// In-call control: see-through, white while [on].
  const _RoundAction.small({required this.icon, required this.label, this.on = false, this.onTap}) : size = 50, color = Colors.white24;
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final bool on;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            button: true,
            label: label,
            child: Pressable(
              onTap: onTap,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(color: on ? Colors.white : color, shape: BoxShape.circle),
                child: Icon(icon, color: on ? AppColors.navyDeep : Colors.white, size: size * 0.4),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(child: Text(label, style: (size > 60 ? AppText.label : AppText.caption).copyWith(color: Colors.white))),
        ]),
      );
}
