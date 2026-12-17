import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_runtime.dart';
import 'sos_widgets.dart';

/// Starts a call request to [calleeId] (or, for a responder, the requester)
/// and opens the call screen. If a call between the two is already going on
/// (`SOS_CALL_IN_PROGRESS`) that one opens instead.
Future<void> startSosCall(BuildContext context, {required String incidentId, String? calleeId, String? name}) async {
  try {
    final call = await SosService.instance.startCall(incidentId, calleeId: calleeId);
    if (!context.mounted) return;
    await push(context, SosCallScreen(incidentId: incidentId, callId: call.id, incoming: false, otherName: name, initial: call), fullscreen: true);
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (e.code == 'SOS_CALL_IN_PROGRESS') {
      final id = '${(e.details?['call'] as Map?)?['callId'] ?? (e.details?['call'] as Map?)?['id'] ?? e.details?['callId'] ?? ''}';
      if (id.isNotEmpty) {
        await push(context, SosCallScreen(incidentId: incidentId, callId: id, incoming: false, otherName: name), fullscreen: true);
        return;
      }
    }
    showApiError(context, e);
  }
}

/// An SOS call (guide §11.d calls, §11.h). Video and audio are not available
/// yet (`provider: "none"`), so this is a **call request**: ring, answer,
/// decline, end. We never show a video button. While it's active the two
/// sides talk by chat or phone.
class SosCallScreen extends StatefulWidget {
  const SosCallScreen({super.key, required this.incidentId, required this.callId, this.incoming = false, this.otherName, this.ringsUntil, this.initial});
  final String incidentId;
  final String callId;
  final bool incoming;
  final String? otherName;
  final DateTime? ringsUntil;
  final SosCall? initial;
  @override
  State<SosCallScreen> createState() => _SosCallScreenState();
}

class _SosCallScreenState extends State<SosCallScreen> {
  late String status = widget.initial?.status ?? 'ringing';
  DateTime? answeredAt;
  String? endText;
  bool busy = false;
  StreamSubscription<SocketEvent>? _events;
  Timer? _tick;
  Timer? _autoClose;

  @override
  void initState() {
    super.initState();
    SosRuntime.instance.showingCalls.add(widget.callId);
    answeredAt = widget.initial?.answeredAt;
    _events = RealtimeService.instance.events.where((e) => e.data['callId'] == widget.callId).listen(_onEvent);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // Missed: no answer before ringsUntil (45 s by default).
      final until = widget.ringsUntil ?? widget.initial?.startedAt?.add(const Duration(seconds: 45));
      if (status == 'ringing' && until != null && DateTime.now().isAfter(until.add(const Duration(seconds: 2)))) {
        _ended('missed', 'No answer');
      }
      setState(() {});
    });
  }

  void _onEvent(SocketEvent e) {
    switch (e.name) {
      case 'sos:call:answered':
        setState(() {
          status = 'active';
          answeredAt = DateTime.now();
        });
      case 'sos:call:declined':
        _ended('declined', 'Call declined');
      case 'sos:call:ended':
        _ended('ended', e.data['reason'] == 'incident_ended' ? 'The SOS has ended' : 'Call ended');
    }
  }

  void _ended(String s, String text) {
    if (!mounted || status == 'ended' || status == 'declined' || status == 'missed') return;
    setState(() {
      status = s;
      endText = text;
    });
    _autoClose = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  Future<void> _act(Future<SosCall> Function() f, {String? doneText}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final c = await f();
      if (!mounted) return;
      if (c.live) {
        setState(() {
          status = c.status;
          answeredAt = c.answeredAt ?? answeredAt;
        });
      } else {
        _ended(c.status, doneText ?? 'Call ended');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'SOS_CALL_STATE_CONFLICT' || e.code == 'NOT_FOUND') {
        _ended('ended', e.message.isEmpty ? 'This call is ended.' : e.message);
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _tick?.cancel();
    _autoClose?.cancel();
    SosRuntime.instance.showingCalls.remove(widget.callId);
    super.dispose();
  }

  String get line {
    if (endText != null) return endText!;
    if (status == 'active') {
      final s = answeredAt == null ? 0 : DateTime.now().difference(answeredAt!).inSeconds.clamp(0, 99999);
      return 'Connected · ${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    }
    return widget.incoming ? 'SOS call request' : 'Ringing…';
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final name = widget.otherName ?? (widget.incoming ? 'SOS call' : 'Calling');
    final s = SosService.instance;
    return Scaffold(
      backgroundColor: AppColors.navyDeep,
      body: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.sm, Space.gutter, pad.bottom + Space.lg),
        child: Column(children: [
          const Row(children: [Spacer(), Call112Button(compact: true, light: true)]),
          const Spacer(),
          Avatar(name, size: 96),
          const SizedBox(height: Space.lg),
          Text(name, style: AppText.h1.copyWith(color: Colors.white), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(line, style: AppText.body.copyWith(color: Colors.white70)),
          const SizedBox(height: Space.lg),
          Text(
            'Voice and video calls aren\'t available yet. Once connected, talk in the SOS chat or by phone.',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: Colors.white54),
          ),
          const Spacer(),
          if (endText == null) ...[
            if (widget.incoming && status == 'ringing')
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _RoundAction(icon: LucideIcons.phoneOff, label: 'Decline', color: AppColors.oxblood, onTap: busy ? null : () => _act(() => s.declineCall(widget.incidentId, widget.callId), doneText: 'Call declined')),
                _RoundAction(icon: LucideIcons.phone, label: 'Answer', color: AppColors.green, onTap: busy ? null : () => _act(() => s.answerCall(widget.incidentId, widget.callId))),
              ])
            else
              _RoundAction(icon: LucideIcons.phoneOff, label: 'End', color: AppColors.oxblood, onTap: busy ? null : () => _act(() => s.endCall(widget.incidentId, widget.callId))),
          ],
          const SizedBox(height: Space.md),
        ]),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.color, this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Pressable(
          onTap: onTap,
          child: Container(width: 72, height: 72, decoration: BoxDecoration(color: color, shape: BoxShape.circle), child: Icon(icon, color: Colors.white, size: 28)),
        ),
        const SizedBox(height: 8),
        Text(label, style: AppText.label.copyWith(color: Colors.white)),
      ]);
}
