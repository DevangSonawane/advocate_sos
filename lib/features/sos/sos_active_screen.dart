import 'dart:async';

import '../diary/police_admin_screen.dart';
import '../../core/ui.dart';
import '../../core/widgets/geo_map.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_message.dart';
import '../../services/sos_runtime.dart';
import 'incident_report_screen.dart';
import 'my_responses.dart';
import 'sos_call_screen.dart';
import 'sos_media_widgets.dart';
import 'sos_message_widgets.dart';
import 'sos_screen.dart' show PulseDot;
import 'sos_widgets.dart';

/// The live SOS (guide §11.b "Client: raise" 3–5, "Trusted contact" 2).
///
/// The requester sees counts, responders with their live position, chat,
/// call and **I'm safe**; a confirmed trusted contact sees the same map and
/// responders but not the note or chat, and can't end it. Joins the
/// `sos:{id}` room, refetches after a reconnect and closes on `sos:ended`.
class SosActiveScreen extends StatefulWidget {
  const SosActiveScreen({super.key, required this.incident});
  final SosIncident incident;
  @override
  State<SosActiveScreen> createState() => _SosActiveScreenState();
}

class _SosActiveScreenState extends State<SosActiveScreen> with SosOnScreen {
  @override
  String get sosId => widget.incident.id;
  late SosIncident inc = widget.incident;
  final responderAt = <String, GeoPoint>{};
  GeoPoint? requesterAt;
  SosLocationSharer? _sharer;
  StreamSubscription<SocketEvent>? _events;
  Timer? _clock;
  bool ending = false;
  bool closed = false;

  bool get mine => inc.isRequester;

  @override
  void initState() {
    super.initState();
    requesterAt = inc.lastLocation;
    _join();
    _events = RealtimeService.instance.events.listen(_onEvent);
    if (mine) {
      _sharer = SosLocationSharer(inc.id)..start();
      _sharer!.last.addListener(() {
        if (mounted) setState(() => requesterAt = _sharer!.last.value);
      });
    }
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _checkRing();
    });
    SosMessageOutbox.instance.addListener(_onMessageSent);
    _refresh();
  }

  /// The ring should have widened but no `sos:status` came: ask.
  DateTime? _askedAt;
  void _checkRing() {
    final next = inc.nextRingAt, now = DateTime.now();
    if (next == null || now.difference(next) < const Duration(seconds: 3)) return;
    if (_askedAt != null && now.difference(_askedAt!) < const Duration(seconds: 10)) return;
    _askedAt = now;
    _refresh();
  }

  /// My message arrived at the server.
  void _onMessageSent() {
    final m = SosMessageOutbox.instance.sent(inc.id);
    // An older answer, or one the incident has already (with fresher links).
    if (!mounted || !mine || m == null || m.before(inc.message) || (m.updatedAt != null && m.updatedAt == inc.message?.updatedAt)) return;
    setState(() => inc = inc.copyWith(message: m));
  }

  Future<void> _join() async {
    final r = await RealtimeService.instance.request('sos:join', {'incidentId': inc.id});
    if (r?['ok'] == false && r?['code'] == 'NOT_FOUND') _refresh();
  }

  Future<void> _refresh() async {
    try {
      final now = await SosService.instance.incident(inc.id);
      if (!mounted) return;
      setState(() => inc = now);
      _onMessageSent();
      if (now.ended) _onEnded();
    } on ApiException catch (e) {
      if (e.code == 'NOT_FOUND' && mounted) _close();
    } catch (_) {}
  }

  void _onEvent(SocketEvent e) {
    if (e.name == 'connect') {
      _join();
      _refresh();
      return;
    }
    final d = e.data;
    if (d['incidentId'] != inc.id) return;
    switch (e.name) {
      case 'sos:status':
        setState(() => inc = inc.withStatus(d));
      case 'sos:responder':
        final r = SosResponder.fromJson((d['responder'] as Map).cast<String, dynamic>());
        final list = [...inc.responders];
        final i = list.indexWhere((x) => x.id == r.id);
        if (r.status == 'withdrawn' || r.status == 'declined') {
          if (i >= 0) list.removeAt(i);
        } else if (i >= 0) {
          list[i] = r;
        } else {
          list.add(r);
          // Chat and video as they are now that someone accepted.
          _refresh();
        }
        setState(() => inc = inc.copyWith(responders: list));
      case 'sos:location':
        final p = GeoPoint.fromJson(d);
        if (p == null) return;
        setState(() {
          if (d['from'] == 'responder') {
            responderAt['${d['userId']}'] = p;
          } else if (!mine) {
            requesterAt = p;
          }
        });
      case 'sos:ended':
        setState(() => inc = inc.copyWith(status: d['status'] as String?, resolution: d['resolution'] as String?));
        _onEnded();
    }
  }

  void _stopLive() {
    _sharer?.stop();
    _sharer = null;
    _clock?.cancel();
    RealtimeService.instance.emit('sos:leave', {'incidentId': inc.id});
  }

  void _onEnded() {
    if (closed) return;
    closed = true;
    _stopLive();
    if (mine) SosMessageOutbox.instance.drop(inc.id);
    if (!mounted) return;
    replaceScreen(context, IncidentReportScreen(incidentId: inc.id));
  }

  void _close() {
    if (closed) return;
    closed = true;
    _stopLive();
    if (mounted) closeScreen(context);
  }

  Future<void> _safe() async {
    final ok = await confirm(
      context,
      title: 'Are you safe?',
      message: 'This ends the SOS for everyone helping you and stops sharing your location.',
      action: 'I\'m safe',
      destructive: false,
    );
    if (!ok || !mounted) return;
    setState(() => ending = true);
    try {
      inc = await SosService.instance.resolve(inc.id);
      _onEnded();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'SOS_STATE_CONFLICT') {
        showToast(context, e.message, icon: LucideIcons.circleAlert);
        _refresh();
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => ending = false);
    }
  }

  Future<void> _editMessage() => editSosMessage(context, incidentId: inc.id, current: inc.message);

  Future<void> _call(SosResponder r) => startSosCall(context, incidentId: inc.id, calleeId: r.id, name: r.name, photoUrl: r.photoUrl);

  @override
  void dispose() {
    if (!closed) _stopLive();
    SosMessageOutbox.instance.removeListener(_onMessageSent);
    _events?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  String get clock {
    final from = inc.activatedAt ?? inc.createdAt;
    if (from == null) return '';
    final s = DateTime.now().difference(from).inSeconds.clamp(0, 359999);
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(ss)}' : '${two(m)}:${two(ss)}';
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final origin = requesterAt ?? inc.lastLocation;
    final band = (inc.band ?? 1).clamp(1, sosMaxRingKm);
    final pins = <LivePin>[
      if (origin != null)
        for (final r in inc.responders)
          if (responderAt[r.id] != null)
            LivePin(kmOffset(origin, responderAt[r.id]!), label: _initials(r.name), kind: r.status == 'reached' ? LivePinKind.reached : LivePinKind.accepted, tag: r.etaSec == null ? null : etaLabel(r.etaSec)),
    ];
    final counts = inc.counts;
    return PopScope(
      canPop: !mine,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Stack(children: [
          Positioned.fill(
            child: GeoMap(
              center: origin,
              pins: [
                if (origin != null) GeoPin('requester', origin, label: mine ? 'You' : 'SOS', title: mine ? 'You' : 'Their location', color: AppColors.oxblood),
                for (final r in inc.responders)
                  if (responderAt[r.id] != null)
                    GeoPin(r.id, responderAt[r.id]!, label: _initials(r.name), title: r.status == 'reached' ? '${r.name} · reached' : (r.etaSec == null ? r.name : '${r.name} · ${etaLabel(r.etaSec)}'), color: AppColors.green),
              ],
              padding: EdgeInsets.only(top: pad.top + 56, bottom: MediaQuery.sizeOf(context).height * 0.52),
              fallback: LiveMap(
              zoom: (105 + 15 * band) / band,
              anchor: const Offset(0.5, 0.3),
              rings: const [1, 2, 3, 4, 5, 6, 7],
              activeRing: band - 1,
              sweep: inc.counts.accepted == 0,
              pins: pins,
              selfLabel: mine ? 'You' : 'Them',
              ),
            ),
          ),
          Positioned(
            top: pad.top + 6,
            left: Space.gutter,
            right: Space.gutter,
            child: Row(children: [
              if (!mine) ...[CircleIconButton(LucideIcons.chevronLeft, size: 42, onTap: () => Navigator.of(context).maybePop()), const SizedBox(width: 8)],
              Flexible(child: SosHeaderPill(text: '${inc.code} · ${sosStatusLabel(inc.status).toUpperCase()} · $clock')),
              const Spacer(),
              const Call112Button(compact: true),
            ]),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.52,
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
                padding: EdgeInsets.fromLTRB(0, 10, 0, pad.bottom + Space.lg),
                children: [
                  Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: Space.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const PulseDot(color: AppColors.oxblood),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            counts.accepted > 0
                                ? '${counts.accepted} advocate${counts.accepted == 1 ? '' : 's'} coming'
                                : (mine ? 'Finding advocates near you' : 'Finding advocates near them'),
                            style: AppText.h2,
                          ),
                        ),
                        CategoryPill(inc.category),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                        counts.accepted > 0
                            ? 'Stay where you are if it\'s safe. Responders see your live location.'
                            : ringLine(inc),
                        style: AppText.body,
                      ),
                      if (counts.accepted == 1 && inc.nextRingAt != null) ...[const SizedBox(height: 4), Text(ringLine(inc), style: AppText.caption)],
                      const SizedBox(height: Space.md),
                      Row(children: [
                        _Count('Alerted', counts.notified),
                        _Count('Seen', counts.seen),
                        _Count('Accepted', counts.accepted, hot: counts.accepted > 0),
                        _Count('Reached', counts.reached, hot: counts.reached > 0),
                      ]),
                    ]),
                  ),
                  if (mine) ...[
                    const SizedBox(height: Space.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: Row(children: [
                        Expanded(child: AppButton('Chat', tone: ButtonTone.secondary, icon: LucideIcons.messageCircle, onTap: () => openSosChat(context, code: inc.code, threadId: inc.counts.accepted > 0 ? inc.chatThreadId : null, incidentId: inc.id))),
                        const SizedBox(width: Space.sm),
                        Expanded(child: AppButton('Police', tone: ButtonTone.secondary, icon: LucideIcons.shield, onTap: () => push(context, const PoliceAdminScreen()))),
                      ]),
                    ),
                  ],
                  if (mine && inc.responders.isNotEmpty && !inc.videoAvailable) ...[
                    const SizedBox(height: Space.xs),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: VideoUnavailableNote()),
                  ],
                  if (inc.addressText != null) ...[
                    const SizedBox(height: Space.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: NoteBox(inc.addressText!, icon: LucideIcons.mapPin),
                    ),
                  ],
                  if (mine && inc.note != null && inc.note!.isNotEmpty) ...[
                    const SizedBox(height: Space.xs),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: NoteBox('Your note: ${inc.note}', icon: LucideIcons.stickyNote)),
                  ],
                  if (mine) ...[
                    SosMessageProgress(incidentId: inc.id, padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                      child: inc.message?.hasWords ?? false
                          ? SosMessageCard(incidentId: inc.id, message: inc.message!, title: 'Your message', onEdit: _editMessage)
                          : AppButton('Add a message', tone: ButtonTone.secondary, icon: LucideIcons.mic, onTap: _editMessage),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
                      child: SosMediaEditor.live(incidentId: inc.id, message: inc.message),
                    ),
                  ] else if (inc.hasMessage)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                      child: NoteBox('${inc.messageChip} for the advocates.', icon: LucideIcons.messageSquareText),
                    ),
                  SectionHeader('Responders'),
                  if (inc.responders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: AppCard(child: Text('No one has accepted yet. You\'ll see them here the moment they do.', style: AppText.bodySm)),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: AppCard(
                        padding: EdgeInsets.zero,
                        child: Column(children: [
                          for (var i = 0; i < inc.responders.length; i++) ...[
                            if (i > 0) const Hairline(indent: Space.md),
                            ResponderTile(r: inc.responders[i], onCall: mine && inc.videoAvailable && const {'accepted', 'on_the_way', 'reached'}.contains(inc.responders[i].status) ? () => _call(inc.responders[i]) : null),
                          ],
                        ]),
                      ),
                    ),
                  if (!mine) ...[
                    const SizedBox(height: Space.md),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: NoteBox('You\'re a trusted contact. You see their live location and who is helping. If you think they\'re in danger, call 112.', icon: LucideIcons.heartHandshake),
                    ),
                  ],
                  if (mine) const MyResponses(onOwnSos: true),
                  if (mine) ...[
                    const SizedBox(height: Space.xl),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: AppButton(ending ? 'Ending…' : 'I\'m safe', icon: LucideIcons.shieldCheck, onTap: ending ? null : _safe),
                    ),
                    const SizedBox(height: Space.xs),
                    Text('Only you can end this SOS.', textAlign: TextAlign.center, style: AppText.caption),
                  ],
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  static String _initials(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.first[0] + (p.length > 1 ? p.last[0] : '')).toUpperCase();
  }
}

/// "Searching within 3 km… widening to 4 km in 9 s".
String ringLine(SosIncident i, {DateTime? now}) {
  final km = i.band;
  if (km == null) return 'Searching for advocates nearby.';
  final next = i.nextRingAt;
  if (next == null) return km >= sosMaxRingKm ? 'Searching within $sosMaxRingKm km. Advocates who become available are alerted too.' : 'Searching within $km km.';
  final s = (next.difference(now ?? DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, sosRingStep.inSeconds);
  return 'Searching within $km km… widening to ${km + 1} km ${s == 0 ? 'now' : 'in $s s'}';
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.value, {this.hot = false});
  final String label;
  final int value;
  final bool hot;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: hot ? AppColors.greenSoft : AppColors.surfaceSunk, borderRadius: BorderRadius.circular(Radii.md)),
          child: Column(children: [
            Text('$value', style: AppText.h3.copyWith(color: hot ? AppColors.green : AppColors.ink)),
            const SizedBox(height: 2),
            Text(label, style: AppText.caption.copyWith(fontSize: 11)),
          ]),
        ),
      );
}
