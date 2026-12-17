import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/api/api_error.dart';
import '../data/api/nearby_service.dart';
import '../state/session.dart';
import 'location_service.dart';

/// The verified advocate's one "Available" switch (Nearby **and** SOS) and
/// the live location heartbeat (guide M14 §14.b): send at once when turned
/// on, when the app opens, and every 5–10 min while Available.
class AvailabilityTracker extends ChangeNotifier {
  AvailabilityTracker._();
  static final instance = AvailabilityTracker._();

  static const _every = Duration(minutes: 5);
  static const _slow = Duration(minutes: 10);

  Availability? state;
  bool loading = false;
  bool saving = false;
  Object? error;

  /// The last answer said the advocate isn't verified (403): hide the switch.
  bool locked = false;

  Timer? _timer;
  StreamSubscription<dynamic>? _bg;
  DateTime? _lastSent;
  Duration _interval = _every;
  bool _foreground = true;

  /// Only verified advocates have the switch. Clients and unverified
  /// advocates never call these routes.
  bool get eligible {
    final u = Session.instance.user;
    return u != null && u.role == Role.advocate && u.advocateStatus == 'verified';
  }

  bool get available => state?.available ?? false;

  /// After sign-in / on the home screen.
  Future<void> start() async {
    if (!eligible) {
      _stop();
      state = null;
      notifyListeners();
      return;
    }
    await load();
    if (available) _run(sendNow: true);
  }

  Future<void> load() async {
    if (!eligible) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      state = await NearbyService.instance.availability();
      locked = false;
    } on ApiException catch (e) {
      if (e.code == 'ADVOCATE_NOT_VERIFIED' || e.code == 'FORBIDDEN') locked = true;
      error = e;
    } catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Turning on asks for location and sends a point at once.
  Future<void> setAvailable(bool v) async {
    saving = true;
    notifyListeners();
    try {
      state = await NearbyService.instance.setAvailability(available: v);
      if (v) {
        await LocationService.instance.ask();
        _run(sendNow: true);
      } else {
        _stop();
      }
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  /// Off deletes the live point at once; Nearby then uses the chamber point.
  Future<void> setSharing(bool v) async {
    saving = true;
    notifyListeners();
    try {
      state = await NearbyService.instance.setAvailability(locationSharing: v);
      if (v && available) await _beat(force: true);
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  /// App back in the foreground: send now if it's due.
  void resume() {
    _foreground = true;
    if (eligible && available) _run(sendNow: true);
  }

  /// App in the background: keep going only with "Always" permission (an
  /// Android foreground service of type `location` / iOS background updates).
  void pause() {
    _foreground = false;
    _timer?.cancel();
    _timer = null;
  }

  void signOut() {
    _stop();
    state = null;
    locked = false;
    notifyListeners();
  }

  Future<void> _run({bool sendNow = false}) async {
    _timer?.cancel();
    if (sendNow) await _beat();
    if (!available) return;
    final access = await LocationService.instance.access();
    if (access == LocationAccess.always) {
      _bg ??= LocationService.instance
          .watch(interval: _every, distanceFilterM: 200, background: true, title: 'You are Available', text: 'So SOS alerts can reach you while the app is closed.')
          .listen((p) => _beat(point: p));
    }
    if (_foreground) _timer = Timer.periodic(_interval, (_) => _beat());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _bg?.cancel();
    _bg = null;
  }

  Future<void> _beat({dynamic point, bool force = false}) async {
    if (!eligible || !available || state?.locationSharing == false) return;
    final last = _lastSent;
    if (!force && last != null && DateTime.now().difference(last) < _interval - const Duration(seconds: 20)) return;
    final p = point ?? await LocationService.instance.here(ask: false);
    if (p == null) return;
    try {
      final fresh = await NearbyService.instance.sendLocation(lat: p.lat, lng: p.lng, accuracyM: p.accuracyM, recordedAt: p.at);
      _lastSent = DateTime.now();
      _interval = _every;
      final s = state;
      if (s != null) {
        state = Availability(available: s.available, sosRadiusKm: s.sosRadiusKm, locationSharing: fresh != null || s.locationSharing, liveLocationFreshUntil: fresh);
        notifyListeners();
      }
    } on ApiException catch (e) {
      // 12 per minute: slow the timer down.
      if (e.code == 'RATE_LIMITED') {
        _interval = _slow;
        if (_foreground && available) {
          _timer?.cancel();
          _timer = Timer.periodic(_interval, (_) => _beat());
        }
      }
      if (e.code == 'ADVOCATE_NOT_VERIFIED') {
        locked = true;
        _stop();
        notifyListeners();
      }
    } catch (_) {}
  }
}
