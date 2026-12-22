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

  /// Incident ids with an SOS screen on top (alert, countdown, active…).
  final showing = <String>{};

  /// Call ids with a call screen open.
  final showingCalls = <String>{};

  StreamSubscription<SocketEvent>? _sub;
  bool _restoring = false;

  bool get _signedIn => Session.instance.user != null;
  bool get isClient => Session.instance.user?.role == Role.client || (!_signedIn && Session.instance.role == Role.client);
  bool get isVerifiedAdvocate {
    final u = Session.instance.user;
    return u != null && u.role == Role.advocate && u.advocateStatus == 'verified';
  }

  /// The signed-in home is on screen.
  void start() {
    _sub ??= RealtimeService.instance.events.listen(_onEvent);
    restore().whenComplete(resumeCall);
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    showing.clear();
    showingCalls.clear();
  }

  /// Client: `GET /v1/sos/active` → open the countdown / active screen.
  /// Called on start and after each socket reconnect.
  Future<void> restore() async {
    if (!_signedIn || !isClient || _restoring) return;
    _restoring = true;
    try {
      final inc = await SosService.instance.active();
      if (inc != null && !showing.contains(inc.id)) _push(SosIncidentScreen(incidentId: inc.id, initial: inc), fullscreen: true);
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
      _push(SosCallScreen(incidentId: incidentId, callId: callId, incoming: !mine, otherName: j['name'] as String?, initial: c), fullscreen: true);
    } on ApiException catch (e) {
      if (e.code == 'NOT_FOUND') await forgetCall();
    } catch (_) {}
  }

  /// After a reconnect: requester → active; advocate → incoming alerts.
  Future<void> catchUp() async {
    if (!_signedIn) return;
    if (isClient) return restore().whenComplete(resumeCall);
    unawaited(resumeCall());
    if (!isVerifiedAdvocate) return;
    try {
      final (items, _) = await SosService.instance.incoming();
      for (final a in items) {
        if (a.myStatus == 'notified' && (a.status == 'active' || a.status == 'responding')) {
          alert(a.incidentId, category: a.category, distanceKm: a.distanceKm);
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
        alert(id, category: data['category'] ?? 'A', distanceKm: double.tryParse(data['distanceKm'] ?? ''));
        return true;
      case 'sos.call':
        final id = data['incidentId'], call = data['callId'];
        if (id == null || call == null) return false;
        if (!showingCalls.contains(call)) _push(SosCallScreen(incidentId: id, callId: call, incoming: true), fullscreen: true);
        return true;
    }
    return false;
  }

  void _onEvent(SocketEvent e) {
    final d = e.data;
    switch (e.name) {
      case 'sos:incoming':
        final id = d['incidentId'];
        if (id != null) alert('$id', category: '${d['category'] ?? 'A'}', distanceKm: (d['distanceKm'] as num?)?.toDouble());
      case 'sos:call:ringing':
        final id = d['incidentId'], call = d['callId'];
        if (id == null || call == null || showingCalls.contains('$call')) return;
        final from = d['from'] is Map ? SosPerson.fromJson(d['from']) : null;
        _push(SosCallScreen(incidentId: '$id', callId: '$call', incoming: true, otherName: from?.name, otherPhotoUrl: from?.photoUrl, ringsUntil: DateTime.tryParse('${d['ringsUntil']}'), videoAvailable: d['videoAvailable'] != false), fullscreen: true);
    }
  }

  /// Full-screen alert (once per incident), with a normal notification.
  void alert(String incidentId, {String category = 'A', double? distanceKm}) {
    if (showing.contains(incidentId)) return;
    PushService.instance.showSosAlert(incidentId: incidentId, category: category, distance: distanceKm == null ? null : '${distanceKm.toStringAsFixed(distanceKm == distanceKm.roundToDouble() ? 0 : 1)} km');
    _push(IncomingSosScreen(incidentId: incidentId), fullscreen: true);
  }

  void _push(Widget page, {bool fullscreen = false}) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => page, fullscreenDialog: fullscreen));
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
