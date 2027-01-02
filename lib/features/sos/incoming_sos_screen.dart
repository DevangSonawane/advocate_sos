import 'dart:async';

import '../../core/ui.dart';
import '../../core/widgets/geo_map.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/location_service.dart';
import '../../services/push_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_runtime.dart';
import 'incident_report_screen.dart';
import 'my_responses.dart';
import 'sos_call_screen.dart';
import 'sos_message_widgets.dart';
import 'sos_screen.dart';
import 'sos_widgets.dart';

/// The advocate's side of an SOS (guide §11.b "Advocate: alert").
///
/// **Alert:** `seen` + `brief` → category, rounded distance and time only
/// (no name, no place), and whether a colleague needs help. Slide to accept, or decline. `sos:closed` dismisses.
/// **Responding** (after accept): exact location, note, chat, call,
/// navigation, on the way → reached (with location), withdraw, false alert.
class IncomingSosScreen extends StatefulWidget {
  const IncomingSosScreen({super.key, required this.incidentId});
  final String incidentId;
  @override
  State<IncomingSosScreen> createState() => _IncomingSosScreenState();
}

class _IncomingSosScreenState extends State<IncomingSosScreen> with SosOnScreen {
  @override
  String get sosId => widget.incidentId;
  String get id => widget.incidentId;
  SosBrief? brief;
  SosAccepted? acc;
  late SosResponder? me = acc?.responder;
  SosMessage? message;
  GeoPoint? requesterAt;
  GeoPoint? myAt;
  Object? error;
  bool busy = false;
  bool closed = false;

  /// The server said my own SOS is open.
  bool blocked = false;

  /// Whether calls work now; null until known, and no call button until then.
  bool? video;
  Timer? _videoRetry;
  SosLocationSharer? _sharer;
  StreamSubscription<SocketEvent>? _events;
  StreamSubscription<String>? _gone;

  @override
  void initState() {
    super.initState();
    _events = RealtimeService.instance.events.listen(_onEvent);
    SosService.instance.own.addListener(_onOwn);
    _gone = SosService.instance.messageGone.where((x) => x == id).listen((_) {
      if (mounted) setState(() => message = null);
    });
    _load();
  }

  void _onOwn() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final b = await SosService.instance.brief(id);
      if (!mounted) return;
      setState(() => brief = b);
      if (b.accepted) {
        // Already responding (app restart).
        await _accepted(await SosService.instance.reopen(id));
        return;
      }
      if (b.status != 'active' && b.status != 'responding') {
        _stopAlarm();
        return;
      }
      _preview(b);
      // Stops the repeat pushes.
      SosService.instance.seen(id).catchError((_) {});
    } on ApiException catch (e) {
      if (!mounted) return;
      _stopAlarm();
      if (e.code == 'NOT_FOUND') {
        // While my own SOS is open there are no alerts, but what I accepted stays mine.
        if (_ownOpen && await _fromIncident()) return;
        if (!mounted) return;
        showToast(context, 'This SOS is no longer open.', icon: LucideIcons.circleAlert);
        _close();
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  bool previewing = false, previewFailed = false;

  /// The whole message before accepting, to decide with. Asked for again after
  /// a reconnect: changes may have been missed. 404: not mine to see.
  Future<void> _preview(SosBrief b) async {
    if (b.message != null) setState(() => message = _newer(message, b.message));
    if ((!b.hasMessage && message == null) || previewing) return;
    setState(() {
      previewing = true;
      previewFailed = false;
    });
    try {
      final m = await SosService.instance.message(id);
      if (mounted) setState(() => message = _newer(message, m));
    } catch (e) {
      if (mounted) previewFailed = !(e is ApiException && (e.status == 404 || e.status == 403));
    } finally {
      if (mounted) setState(() => previewing = false);
    }
  }

  bool get _ownOpen => SosService.instance.own.value != null;

  Future<bool> _fromIncident() async {
    try {
      final i = await SosService.instance.incident(id);
      if (i.myRole != 'responder' || !i.open || !mounted) return false;
      setState(() => brief ??= SosBrief(incidentId: id, category: i.category, requesterType: i.requesterType, status: i.status, acceptedCount: i.counts.accepted, myStatus: 'accepted', band: i.band));
      await _accepted(SosService.instance.acceptedFrom(i));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _stopAlarm() => PushService.instance.clearSosAlert(id);

  Future<void> _accepted(SosAccepted a) async {
    _stopAlarm();
    if (!mounted) return;
    setState(() {
      acc = a;
      me = a.responder;
      requesterAt = a.exactLocation;
      message = _newer(message, a.message);
    });
    if (message == null) SosRuntime.instance.refreshMessage(id);
    await RealtimeService.instance.request('sos:join', {'incidentId': id});
    if (me?.status == 'on_the_way') _startSharing();
    _checkVideo();
    LocationService.instance.here(ask: false).then((p) {
      if (p != null && mounted) setState(() => myAt = p);
    });
  }

  /// Answers can overtake each other: the later message stays.
  static SosMessage? _newer(SosMessage? a, SosMessage? b) {
    if (a == null || b == null) return b ?? a;
    return b.before(a) ? a : b;
  }

  Future<void> _checkVideo() async {
    _videoRetry?.cancel();
    try {
      final i = await SosService.instance.incident(id);
      if (mounted) {
        setState(() {
          video = i.videoAvailable;
          message = _newer(message, i.message);
        });
      }
    } catch (_) {
      if (mounted && !closed) _videoRetry = Timer(const Duration(seconds: 5), _checkVideo);
    }
  }

  void _startSharing() {
    _sharer ??= SosLocationSharer(id, interval: const Duration(seconds: 10))..start();
    _sharer!.last.addListener(() {
      if (mounted) setState(() => myAt = _sharer?.last.value ?? myAt);
    });
  }

  void _onEvent(SocketEvent e) {
    if (e.name == 'connect') {
      if (acc != null) RealtimeService.instance.request('sos:join', {'incidentId': id});
      _load();
      return;
    }
    final d = e.data;
    if (d['incidentId'] != id) return;
    switch (e.name) {
      case 'sos:closed':
        if (acc != null) return;
        _stopAlarm();
        showToast(context, d['reason'] == 'enough_responders' ? 'Enough advocates have already accepted this SOS. Thank you.' : 'This SOS has ended.', icon: LucideIcons.circleCheck);
        _close();
      case 'sos:location':
        if (d['from'] == 'requester') {
          final p = GeoPoint.fromJson(d);
          if (p != null) setState(() => requesterAt = p);
        }
      case 'sos:message':
        // Added or replaced, before or after I accepted.
        // Empty: everything was taken out.
        final m = SosMessage.parse(d['message']);
        if (m == null) return;
        final before = message, now = _newer(before, m);
        setState(() => message = now);
        if (identical(now, m) && !m.isEmpty && m.updatedAt != before?.updatedAt) showToast(context, 'New SOS message', icon: LucideIcons.messageSquareText);
      case 'sos:responder':
        final r = SosResponder.fromJson((d['responder'] as Map).cast<String, dynamic>());
        if (r.id == me?.id) setState(() => me = r);
      case 'sos:status':
        setState(() => brief = brief?.copyWith(status: '${d['status']}', acceptedCount: (d['counts'] as Map?)?['accepted'] as int?));
      case 'sos:ended':
        _ended();
    }
  }

  void _ended() {
    if (closed) return;
    closed = true;
    _stopLive();
    if (!mounted) return;
    if (acc == null) {
      closeScreen(context);
      return;
    }
    showToast(context, 'The SOS has ended. Thank you for responding.');
    replaceScreen(context, IncidentReportScreen(incidentId: id));
  }

  void _stopLive() {
    _sharer?.stop();
    _sharer = null;
    _stopAlarm();
    if (acc != null) RealtimeService.instance.emit('sos:leave', {'incidentId': id});
  }

  void _close() {
    if (closed) return;
    closed = true;
    _stopLive();
    if (mounted) closeScreen(context);
  }

  Future<void> _run(Future<void> Function() f) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await f();
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'SOS_ALREADY_ACCEPTED':
          showToast(context, e.message.isEmpty ? 'Enough advocates have already accepted this SOS. Thank you.' : e.message, icon: LucideIcons.circleCheck);
          _close();
        case 'SOS_OWN_ACTIVE':
          // The server's words; the slider goes away, so nothing is retried.
          _stopAlarm();
          showApiError(context, e);
          setState(() => blocked = true);
          SosService.instance.active().then<void>((_) {}, onError: (_) {});
        case 'NOT_FOUND':
          showToast(context, 'This SOS is no longer open.', icon: LucideIcons.circleAlert);
          _close();
        case 'SOS_STATE_CONFLICT':
          showToast(context, e.message, icon: LucideIcons.circleAlert);
          _load();
        case 'ADVOCATE_NOT_VERIFIED' || 'FORBIDDEN':
          showToast(context, 'Only verified advocates can respond to SOS alerts.', icon: LucideIcons.circleAlert);
          _close();
        default:
          showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _accept() => _run(() async => _accepted(await SosService.instance.accept(id)));

  Future<void> _decline() => _run(() async {
        await SosService.instance.decline(id);
        _close();
      });

  Future<void> _onTheWay() => _run(() async {
        final p = await LocationService.instance.here(timeout: const Duration(seconds: 8));
        final r = await SosService.instance.setStatus(id, 'on_the_way', location: p);
        if (!mounted) return;
        setState(() {
          me = r;
          myAt = p ?? myAt;
        });
        _startSharing();
        if (requesterAt != null) navigateTo(context, requesterAt!);
      });

  Future<void> _reached() => _run(() async {
        final p = await LocationService.instance.here(timeout: const Duration(seconds: 10));
        final r = await SosService.instance.setStatus(id, 'reached', location: p);
        _sharer?.stop();
        _sharer = null;
        if (!mounted) return;
        setState(() => me = r);
        showToast(context, r.reachConfirmed ? 'Marked as reached.' : 'Marked as reached. We couldn\'t confirm you\'re within 150 m.', icon: r.reachConfirmed ? LucideIcons.circleCheck : LucideIcons.info);
      });

  Future<void> _withdraw() async {
    final reason = await _askText(title: 'Can\'t go?', hint: 'e.g. Vehicle broke down', action: 'Withdraw', max: 300);
    if (reason == null) return;
    await _run(() async {
      await SosService.instance.withdraw(id, reason: reason);
      if (mounted) showToast(context, 'You\'ve withdrawn from this SOS.');
      _close();
    });
  }

  Future<void> _falseAlert() async {
    final note = await _askText(title: 'Report a false alert', hint: 'What happened? Admins review it.', action: 'Report', max: 500);
    if (note == null) return;
    await _run(() async {
      await SosService.instance.falseAlert(id, note: note);
      if (mounted) showToast(context, 'Reported. You\'ve been taken off this SOS.');
      _close();
    });
  }

  Future<String?> _askText({required String title, required String hint, required String action, required int max}) {
    final c = TextEditingController();
    return showAppSheet<String>(
      context,
      title: title,
      child: Builder(
        builder: (ctx) => Padding(
          padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Reason (optional)', hint: hint, controller: c, maxLines: 3),
            const SizedBox(height: Space.md),
            AppButton(action, tone: ButtonTone.danger, onTap: () {
              final t = c.text.trim();
              Navigator.of(ctx).pop(t.length > max ? t.substring(0, max) : t);
            }),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (!closed) _stopLive();
    _events?.cancel();
    _gone?.cancel();
    SosService.instance.own.removeListener(_onOwn);
    _videoRetry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (acc != null) return _responding(context);
    return _alert(context);
  }

  Widget _alert(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final b = brief;
    final soft = Colors.white.withValues(alpha: 0.72);
    final open = b != null && (b.status == 'active' || b.status == 'responding');
    return Scaffold(
      backgroundColor: AppColors.oxbloodDeep,
      body: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.sm, Space.gutter, pad.bottom + Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleIconButton(LucideIcons.x, size: 40, filled: false, color: Colors.white, onTap: () {
              _stopAlarm();
              Navigator.of(context).maybePop();
            }),
            const Spacer(),
            const Call112Button(compact: true, light: true),
          ]),
          // A message with photos can be taller than the screen.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - Space.sm * 2, minWidth: box.maxWidth),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (error != null)
            ErrorBlock(error: error!, onRetry: _load)
          else if (b == null)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              _tag('SOS · CATEGORY ${b.category}'),
              if (b.fromAdvocate) _tag('ADVOCATE', icon: LucideIcons.scale, solid: true),
              if (_chip(b) case final c?) _tag(c.toUpperCase(), icon: c == 'Has a voice note' ? LucideIcons.mic : LucideIcons.messageSquareText),
            ]),
            const SizedBox(height: Space.md),
            Text(open ? (b.fromAdvocate ? 'A colleague near you needs help' : 'Someone near you needs help') : 'This SOS has ended', style: AppText.display.copyWith(color: Colors.white)),
            const SizedBox(height: Space.sm),
            Text(
              [
                if (b.distanceKm != null) 'About ${sosKm(b.distanceKm)} away',
                if (b.raisedAt != null) agoLabel(b.raisedAt),
                b.acceptedCount == 0 ? 'No one has accepted yet' : '${b.acceptedCount} accepted',
              ].join(' · '),
              style: AppText.body.copyWith(color: soft),
            ),
            const SizedBox(height: Space.md),
            Text(
              switch ((b.fromAdvocate, b.category)) {
                (true, 'A') => 'A fellow advocate may be in danger. ',
                (true, _) => 'A fellow advocate needs urgent legal help. ',
                (_, 'A') => 'A person may be in danger. ',
                _ => 'Urgent legal help is needed. ',
              },
              style: AppText.bodyStrong.copyWith(color: Colors.white),
            ),
            Text(
              message != null || !b.hasMessage ? 'You\'ll see their name and exact location once you accept.' : 'You\'ll see their name, exact location and message once you accept.',
              style: AppText.bodySm.copyWith(color: soft),
            ),
            if (message case final m? when !m.isEmpty) ...[
              const SizedBox(height: Space.md),
              // Looking at it is an answer to the alarm: nobody can hear a
              // voice note over it.
              Listener(onPointerUp: (_) => _stopAlarm(), child: SosMessageCard(incidentId: id, message: m, title: 'Their message')),
            ] else if (previewing) ...[
              const SizedBox(height: Space.md),
              Row(children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                const SizedBox(width: 10),
                Text('Loading their message…', style: AppText.bodySm.copyWith(color: soft)),
              ]),
            ] else if (previewFailed) ...[
              const SizedBox(height: Space.md),
              TextLink('Load their message again', icon: LucideIcons.rotateCw, color: Colors.white, onTap: () => _preview(b)),
            ],
          ],
                  ]),
                ),
              ),
            ),
          ),
          if (open && (blocked || _ownOpen)) ...[
            Text('You have your own open SOS. End it before accepting another.', style: AppText.bodyStrong.copyWith(color: Colors.white)),
            const SizedBox(height: Space.sm),
            if (_ownOpen) AppButton('Open my SOS', tone: ButtonTone.secondary, onTap: () => openOwnSos(context)) else AppButton('Close', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).maybePop()),
          ] else if (open) ...[
            SlideAction(label: busy ? 'Accepting…' : 'Slide to accept', color: AppColors.green, onComplete: _accept),
            const SizedBox(height: Space.sm),
            AppButton('Decline', tone: ButtonTone.secondary, onTap: busy ? null : _decline),
          ] else if (b != null)
            AppButton('Close', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).maybePop()),
        ]),
      ),
    );
  }

  /// What the message has: from the message itself once it is here, as it can
  /// change after the alert went out.
  String? _chip(SosBrief b) => switch (message) {
        null => b.hasMessage ? b.messageChip : null,
        final m when m.isEmpty => null,
        final m => sosMessageChip(m.type, images: m.images.length, video: m.video != null),
      };

  Widget _tag(String text, {IconData? icon, bool solid = false}) {
    final fg = solid ? AppColors.oxbloodDeep : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: solid ? Colors.white : Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 11, color: fg), const SizedBox(width: 5)],
        Text(text, style: AppText.overline.copyWith(color: fg, fontSize: 10, letterSpacing: 1.2)),
      ]),
    );
  }

  Widget _responding(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final a = acc!;
    final r = me ?? a.responder;
    final target = requesterAt ?? a.exactLocation;
    final pins = <LivePin>[
      if (target != null && myAt != null) LivePin(kmOffset(target, myAt!), label: 'You', kind: r.status == 'reached' ? LivePinKind.reached : LivePinKind.accepted, tag: r.etaSec == null ? null : etaLabel(r.etaSec)),
    ];
    final name = a.requester?.name ?? 'The person';
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Stack(children: [
          Positioned.fill(
            child: GeoMap(
              center: target,
              pins: [
                if (target != null) GeoPin('requester', target, label: 'SOS', title: name, color: AppColors.oxblood),
                if (myAt != null) GeoPin('me', myAt!, label: 'You', title: r.etaSec == null ? 'You' : 'You · ${etaLabel(r.etaSec)}', color: AppColors.green),
              ],
              padding: EdgeInsets.only(top: pad.top + 56, bottom: MediaQuery.sizeOf(context).height * 0.62),
              fallback: LiveMap(
              zoom: 120,
              anchor: const Offset(0.5, 0.3),
              selfLabel: name.split(' ').first,
              pins: pins,
              routes: [if (pins.isNotEmpty && r.status != 'reached') [pins.first.km, Offset.zero]],
              ),
            ),
          ),
          Positioned(
            top: pad.top + 6,
            left: Space.gutter,
            right: Space.gutter,
            child: Row(children: [
              CircleIconButton(LucideIcons.chevronLeft, size: 42, onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 8),
              // Not next to a Spacer: that would take half the room.
              Expanded(child: Align(alignment: Alignment.centerLeft, child: SosHeaderPill(text: 'RESPONDING'))),
              const SizedBox(width: 8),
              const Call112Button(compact: true),
            ]),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.62,
            minChildSize: 0.3,
            maxChildSize: 0.92,
            builder: (context, scroll) => Container(
              decoration: const BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [BoxShadow(color: Color(0x1F15181F), blurRadius: 24, offset: Offset(0, -6))],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(Space.gutter, 10, Space.gutter, pad.bottom + Space.lg),
                children: [
                  Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: Space.md),
                  if (_ownOpen) ...[
                    OwnSosBanner(onWithdraw: busy ? null : _withdraw, onOpen: () => openOwnSos(context)),
                    const SizedBox(height: Space.md),
                  ],
                  Row(children: [
                    Avatar(name, size: 48, photoUrl: a.requester?.photoUrl),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name, style: AppText.h3),
                        const SizedBox(height: 2),
                        Text(target?.at == null ? 'Live location' : 'Location ${agoLabel(target!.at)}', style: AppText.caption),
                      ]),
                    ),
                    if (brief != null)
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        CategoryPill(brief!.category),
                        if (brief!.fromAdvocate) ...[const SizedBox(height: 4), const AdvocateBadge()],
                      ]),
                  ]),
                  const SizedBox(height: Space.md),
                  ResponderSteps(step: r.step),
                  if (a.addressText != null) ...[const SizedBox(height: Space.md), NoteBox(a.addressText!, icon: LucideIcons.mapPin)],
                  if (a.note != null && a.note!.isNotEmpty) ...[const SizedBox(height: Space.xs), NoteBox('"${a.note}"', icon: LucideIcons.stickyNote, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft)],
                  if (message != null && !message!.isEmpty) ...[const SizedBox(height: Space.xs), SosMessageCard(incidentId: id, message: message!, title: 'Their message')],
                  const SizedBox(height: Space.md),
                  Row(children: [
                    Expanded(child: AppButton('Navigate', tone: ButtonTone.secondary, icon: LucideIcons.navigation, onTap: target == null ? null : () => navigateTo(context, target))),
                    const SizedBox(width: Space.xs),
                    Expanded(child: AppButton('Chat', tone: ButtonTone.secondary, icon: LucideIcons.messageCircle, onTap: () => openSosChat(context, code: 'SOS', threadId: a.chatThreadId, incidentId: id))),
                  ]),
                  if (video == true) ...[
                    const SizedBox(height: Space.xs),
                    AppButton('Call', tone: ButtonTone.secondary, icon: LucideIcons.video, onTap: () => startSosCall(context, incidentId: id, name: name, photoUrl: a.requester?.photoUrl)),
                  ],
                  if (video == false) ...[const SizedBox(height: Space.xs), const VideoUnavailableNote()],
                  const SizedBox(height: Space.lg),
                  if (r.status == 'accepted')
                    AppButton(busy ? 'Sending…' : 'I\'m on my way', icon: LucideIcons.car, onTap: busy ? null : _onTheWay)
                  else if (r.status == 'on_the_way')
                    AppButton(busy ? 'Sending…' : 'I\'ve reached', tone: ButtonTone.danger, icon: LucideIcons.mapPinCheck, onTap: busy ? null : _reached)
                  else
                    NoteBox(r.reachConfirmed ? 'You\'ve reached them. Stay until they mark themselves safe.' : 'Marked as reached. Stay until they mark themselves safe.', icon: LucideIcons.circleCheck, tone: AppColors.green, bg: AppColors.greenSoft),
                  if (r.status == 'on_the_way') ...[
                    const SizedBox(height: Space.xs),
                    const Center(child: LiveLocationBadge(text: 'Sharing your live location with them')),
                  ],
                  const SizedBox(height: Space.md),
                  GroupedList(margin: EdgeInsets.zero, children: [
                    if (!_ownOpen) ListRow(title: 'I need help too', subtitle: 'Raise your own SOS. You stay on this one', leading: const Icon(LucideIcons.siren, size: 18, color: AppColors.oxblood), onTap: () => push(context, const SosScreen(standalone: true))),
                    if (r.status != 'reached') ListRow(title: 'I can\'t go', subtitle: 'Withdraw so others can respond', leading: const Icon(LucideIcons.undo2, size: 18, color: AppColors.ink2), onTap: busy ? null : _withdraw),
                    ListRow(title: 'Report a false alert', subtitle: 'Goes to admins for review', leading: const Icon(LucideIcons.flag, size: 18, color: AppColors.oxblood), onTap: busy ? null : _falseAlert),
                  ]),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
