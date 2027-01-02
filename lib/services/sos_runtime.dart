import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/api/api_error.dart';
import '../data/api/sos_service.dart';
import '../features/sos/incoming_sos_screen.dart';
import '../features/sos/sos_call_screen.dart';
import '../features/sos/sos_incident_screen.dart';
import '../state/nav.dart';
import '../state/session.dart';
import 'location_service.dart';
import 'push_service.dart';
import 'realtime_service.dart';

/// App-wide SOS glue (guide M11 §11.b, §11.g): restores an open SOS after a
/// restart, opens alerts and calls from the socket or a push, and catches
/// up after every reconnect. Screens register what they show so nothing
/// opens twice.
class SosRuntime {
  SosRuntime._();
  static final instance = SosRuntime._();

  /// The SOS screens that are open (alert, countdown, active…).
  final _screens = <SosOnScreen>[];

  /// Pushed, but not built yet.
  final _opening = <String>{};

  bool showing(String incidentId) => _opening.contains(incidentId) || _screens.any((s) => s.sosId == incidentId);

  /// Any SOS screen is open: nothing about plans or payments may show then.
  bool get sosOnScreen => _screens.isNotEmpty || _opening.isNotEmpty || showingCalls.isNotEmpty;

  /// Call ids with a call screen open.
  final showingCalls = <String>{};

  StreamSubscription<SocketEvent>? _sub;
  bool _restoring = false;

  bool get _signedIn => Session.instance.user != null;
  bool get isVerifiedAdvocate {
    final u = Session.instance.user;
    return u != null && u.role == Role.advocate && u.advocateStatus == 'verified';
  }

  /// The signed-in home is on screen.
  void start() {
    _sub ??= RealtimeService.instance.events.listen(_onEvent);
    SosService.instance.own
      ..removeListener(_onOwn)
      ..addListener(_onOwn);
    _hadOwn = SosService.instance.own.value != null;
    restore().whenComplete(resumeCall);
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    SosService.instance.own.removeListener(_onOwn);
    _screens.clear();
    _opening.clear();
    showingCalls.clear();
  }

  /// My own SOS is open: no alerts until it ends (11a §c).
  bool get ownOpen => SosService.instance.own.value != null;
  bool _hadOwn = false;

  /// My own SOS ended: alerts come again, so fetch what is open now.
  void _onOwn() {
    final had = _hadOwn;
    _hadOwn = ownOpen;
    if (had && !_hadOwn) _openAlerts();
  }

  /// `GET /v1/sos/active` → open the countdown / active screen.
  /// Called on start and after each socket reconnect.
  Future<void> restore() async {
    if (!_signedIn || _restoring) return;
    _restoring = true;
    try {
      final inc = await SosService.instance.active();
      if (inc != null && !showing(inc.id)) _pushSos(inc.id, SosIncidentScreen(incidentId: inc.id, initial: inc));
    } catch (_) {
    } finally {
      _restoring = false;
    }
  }

  // ---- The call I'm in, across an app restart (11v §1f) ----

  static const _storage = FlutterSecureStorage();
  static const _kCall = 'sos_open_call';

  /// Ids only: a token is never stored.
  Future<void> rememberCall(String incidentId, String callId, {String? name}) =>
      _storage.write(key: _kCall, value: jsonEncode({'incidentId': incidentId, 'callId': callId, 'name': ?name})).catchError((_) {});

  Future<void> forgetCall() => _storage.delete(key: _kCall).catchError((_) {});

  /// Reopens the call I was in when the app was killed, if it is still on.
  Future<void> resumeCall() async {
    if (!_signedIn) return;
    try {
      final raw = await _storage.read(key: _kCall);
      if (raw == null) return;
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final incidentId = '${j['incidentId']}', callId = '${j['callId']}';
      if (showingCalls.contains(callId)) return;
      final c = await SosService.instance.call(incidentId, callId);
      if (!c.live) return await forgetCall();
      if (showingCalls.contains(callId)) return;
      final mine = c.callerId == Session.instance.user?.id;
      openCall(SosCallScreen(incidentId: incidentId, callId: callId, incoming: !mine, otherName: j['name'] as String?, initial: c));
    } on ApiException catch (e) {
      if (e.code == 'NOT_FOUND') await forgetCall();
    } catch (_) {}
  }

  /// After a reconnect: my own SOS first, then an advocate's alerts.
  Future<void> catchUp() async {
    if (!_signedIn) return;
    await restore();
    unawaited(resumeCall());
    await _openAlerts();
  }

  Future<void> _openAlerts() async {
    if (!isVerifiedAdvocate || ownOpen) return;
    try {
      final (items, _) = await SosService.instance.incoming();
      for (final a in items) {
        if (a.myStatus == 'notified' && (a.status == 'active' || a.status == 'responding')) {
          alert(a.incidentId, category: a.category, distanceKm: a.distanceKm, requesterType: a.requesterType);
          break;
        }
      }
    } catch (_) {}
  }

  /// A push that arrived in the foreground. True when handled here.
  bool onPush(Map<String, String> data) {
    switch (data['type']) {
      case 'sos.incoming':
        final id = data['incidentId'];
        if (id == null) return false;
        alert(id, category: data['category'] ?? 'A', distanceKm: double.tryParse(data['distanceKm'] ?? ''), requesterType: data['requesterType'] ?? 'client');
        return true;
      case 'sos.call':
        final id = data['incidentId'], call = data['callId'];
        if (id == null || call == null) return false;
        openCall(SosCallScreen(incidentId: id, callId: call, incoming: true));
        return true;
      case 'sos.message':
        // On that SOS already: the new message shows there. Else a banner,
        // and its chat, which may be open, still gets it.
        final id = data['incidentId'];
        if (id == null) return false;
        refreshMessage(id);
        return showing(id);
    }
    return false;
  }

  /// Fetches the message again (a push says it changed, never what it says)
  /// and hands it to the open screen like the socket does.
  Future<void> refreshMessage(String incidentId) async {
    try {
      final j = await SosService.instance.api.get('/v1/sos/$incidentId/message');
      if (j != null) RealtimeService.instance.handle('sos:message', {'incidentId': incidentId, 'message': j});
    } catch (_) {
      // The next connect or visit brings it.
    }
  }

  void _onEvent(SocketEvent e) {
    final d = e.data;
    switch (e.name) {
      case 'sos:incoming':
        final id = d['incidentId'];
        if (id != null) alert('$id', category: '${d['category'] ?? 'A'}', distanceKm: (d['distanceKm'] as num?)?.toDouble(), requesterType: '${d['requesterType'] ?? 'client'}');
      case 'sos:ended':
        SosService.instance.ownEnded('${d['incidentId']}');
      case 'sos:call:ringing':
        final id = d['incidentId'], call = d['callId'];
        if (id == null || call == null) return;
        final from = d['from'] is Map ? SosPerson.fromJson(d['from']) : null;
        openCall(SosCallScreen(incidentId: '$id', callId: '$call', incoming: true, otherName: from?.name, otherPhotoUrl: from?.photoUrl, ringsUntil: DateTime.tryParse('${d['ringsUntil']}'), videoAvailable: d['videoAvailable'] != false));
    }
  }

  /// Full-screen alert (once per incident), with a normal notification.
  /// Never over my own open SOS, should one still be on its way.
  void alert(String incidentId, {String category = 'A', double? distanceKm, String requesterType = 'client'}) {
    if (ownOpen || showing(incidentId)) return;
    PushService.instance.showSosAlert(incidentId: incidentId, category: category, requesterType: requesterType, distance: distanceKm == null ? null : '${distanceKm.toStringAsFixed(distanceKm == distanceKm.roundToDouble() ? 0 : 1)} km');
    _pushSos(incidentId, IncomingSosScreen(incidentId: incidentId));
  }

  /// Opens a call on top of its SOS, so closing the call always lands on the
  /// map, chat, responders and Call 112. [tapped]: from a notification, which
  /// also closes whatever covered the SOS.
  void openCall(SosCallScreen call, {bool tapped = false}) {
    final nav = navigatorKey.currentState;
    if (nav == null || showingCalls.contains(call.callId)) return;
    if (!showing(call.incidentId)) {
      _pushSos(call.incidentId, SosIncidentScreen(incidentId: call.incidentId));
    } else if (tapped && showingCalls.isEmpty) {
      final sos = _screens.where((s) => s.sosId == call.incidentId && s.mounted).lastOrNull;
      final route = sos == null ? null : ModalRoute.of(sos.context);
      if (route != null && route.isActive) nav.popUntil((r) => identical(r, route));
    }
    showingCalls.add(call.callId);
    _push(call, fullscreen: true);
  }

  ModalRoute<dynamic>? _routeOf(String incidentId) {
    final sos = _screens.where((s) => s.sosId == incidentId && s.mounted).lastOrNull;
    final route = sos == null ? null : ModalRoute.of(sos.context);
    return route != null && route.isActive ? route : null;
  }

  /// Goes back to the SOS that is open underneath. False when the caller has
  /// to open it: it isn't there, or my own SOS lies over it. That one stays
  /// (11a §d), so the covered screen goes and never shows twice.
  bool reveal(String incidentId) {
    final nav = navigatorKey.currentState, route = _routeOf(incidentId);
    if (nav == null || route == null) return false;
    final own = SosService.instance.own.value?.id;
    if (own != null && own != incidentId && _routeOf(own) != null) {
      nav.removeRoute(route);
      return false;
    }
    nav.popUntil((r) => identical(r, route));
    return true;
  }

  /// I'm off this SOS: its screen goes, wherever it is.
  void close(String incidentId) {
    final route = _routeOf(incidentId);
    if (route != null) navigatorKey.currentState?.removeRoute(route);
  }

  void _pushSos(String incidentId, Widget page) {
    if (navigatorKey.currentState == null) return;
    _opening.add(incidentId);
    _push(page, fullscreen: true);
  }

  void _push(Widget page, {bool fullscreen = false}) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => page, fullscreenDialog: fullscreen));
  }
}

/// A screen that shows an SOS: tells [SosRuntime] while it is open.
mixin SosOnScreen<T extends StatefulWidget> on State<T> {
  String get sosId;

  @override
  void initState() {
    super.initState();
    SosRuntime.instance._opening.remove(sosId);
    SosRuntime.instance._screens.add(this);
  }

  @override
  void dispose() {
    SosRuntime.instance._screens.remove(this);
    super.dispose();
  }
}

/// Live location during an SOS (requester every 5–10 s while open; accepted
/// responder every 10 s while on the way). Over the socket (`sos:location`,
/// at most one per 2 s); when the socket is down or in the background,
/// points are batched to `POST /v1/sos/{id}/location`.
class SosLocationSharer {
  SosLocationSharer(this.incidentId, {this.interval = const Duration(seconds: 7)});
  final String incidentId;
  final Duration interval;

  StreamSubscription<GeoPoint>? _sub;
  Timer? _flush;
  final _buffer = <GeoPoint>[];
  DateTime? _lastSocket;
  bool _stopped = false;

  /// The newest point we sent (to move our own marker).
  final last = ValueNotifier<GeoPoint?>(null);

  void start() {
    _stopped = false;
    _sub ??= LocationService.instance
        .watch(interval: interval, background: true, title: 'SOS in progress', text: 'Sharing your live location with those helping you.')
        .listen(_onFix);
    _flush ??= Timer.periodic(const Duration(seconds: 15), (_) => _flushRest());
    // Send a first point at once, don't wait for the stream.
    LocationService.instance.here(ask: false).then((p) {
      if (p != null) _onFix(p);
    });
  }

  Future<void> _onFix(GeoPoint p) async {
    if (_stopped) return;
    last.value = p;
    final rt = RealtimeService.instance;
    final now = DateTime.now();
    if (rt.connected) {
      if (_lastSocket != null && now.difference(_lastSocket!) < const Duration(seconds: 2)) return;
      _lastSocket = now;
      final ack = await rt.request('sos:location', {
        'incidentId': incidentId,
        'lat': p.lat,
        'lng': p.lng,
        if (p.accuracyM != null) 'accuracyM': p.accuracyM!.clamp(0, 5000),
        'at': (p.at ?? now).toUtc().toIso8601String(),
      });
      if (ack != null && ack['ok'] == true) return;
      if (ack != null && (ack['code'] == 'RATE_LIMITED' || ack['code'] == 'NOT_FOUND')) return;
    }
    _buffer.add(p);
    if (_buffer.length > 20) _buffer.removeAt(0);
  }

  Future<void> _flushRest() async {
    if (_buffer.isEmpty || _stopped) return;
    final batch = List<GeoPoint>.of(_buffer);
    try {
      await SosService.instance.postLocations(incidentId, batch);
      _buffer.removeWhere(batch.contains);
    } on ApiException catch (e) {
      // Ended / no longer allowed: stop trying.
      if (e.code == 'NOT_FOUND' || e.code == 'SOS_STATE_CONFLICT') stop();
    } catch (_) {}
  }

  void stop() {
    _stopped = true;
    _sub?.cancel();
    _sub = null;
    _flush?.cancel();
    _flush = null;
    _buffer.clear();
  }
}
