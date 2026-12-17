import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../data/api/sos_service.dart' show GeoPoint;

/// Where the phone can get a fix from (guide M14 §14.h: ask "While in use"
/// first; "Always" only after explaining why).
enum LocationAccess { off, denied, deniedForever, whileInUse, always }

/// GPS for Nearby, the Available heartbeat and SOS. Never throws: every
/// method returns null / [LocationAccess.off] when there is no fix.
class LocationService {
  LocationService._();
  static final instance = LocationService._();

  /// The last fix we got, any source.
  GeoPoint? last;

  static bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<LocationAccess> access() async {
    if (!_supported) return LocationAccess.off;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.off;
      return _map(await Geolocator.checkPermission());
    } catch (_) {
      return LocationAccess.off;
    }
  }

  static LocationAccess _map(LocationPermission p) => switch (p) {
        LocationPermission.always => LocationAccess.always,
        LocationPermission.whileInUse => LocationAccess.whileInUse,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        LocationPermission.denied => LocationAccess.denied,
        LocationPermission.unableToDetermine => LocationAccess.denied,
      };

  /// Asks "While in use" when not decided yet.
  Future<LocationAccess> ask() async {
    if (!_supported) return LocationAccess.off;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.off;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      return _map(p);
    } catch (_) {
      return LocationAccess.off;
    }
  }

  /// Asks for background ("Allow all the time" / "Always"). Call only after
  /// telling the user why: "So SOS alerts can reach you while the app is
  /// closed." Android shows the system settings page for this.
  Future<LocationAccess> askBackground() async {
    if (!_supported) return LocationAccess.off;
    try {
      final now = await ask();
      if (now != LocationAccess.whileInUse) return now;
      return _map(await Geolocator.requestPermission());
    } catch (_) {
      return LocationAccess.off;
    }
  }

  Future<void> openSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {}
  }

  Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {}
  }

  /// The last known point, at once (fine for raising an SOS: don't wait for
  /// a perfect fix).
  Future<GeoPoint?> lastKnown() async {
    if (!_supported) return last;
    try {
      final p = await Geolocator.getLastKnownPosition();
      if (p != null) last = _point(p);
    } catch (_) {}
    return last;
  }

  /// A fresh fix, asking permission if [ask]. Falls back to the last known
  /// point after [timeout].
  Future<GeoPoint?> here({bool ask = true, Duration timeout = const Duration(seconds: 10)}) async {
    final a = ask ? await this.ask() : await access();
    if (a != LocationAccess.whileInUse && a != LocationAccess.always) return null;
    try {
      final p = await Geolocator.getCurrentPosition(locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeout));
      return last = _point(p);
    } catch (_) {
      return lastKnown();
    }
  }

  /// A stream of fixes. With [background] (and "Always" permission) Android
  /// runs a foreground service of type `location` with a notification, and
  /// iOS keeps updating with the blue indicator.
  Stream<GeoPoint> watch({Duration interval = const Duration(seconds: 10), int distanceFilterM = 0, bool background = false, String? title, String? text}) {
    if (!_supported) return const Stream.empty();
    final LocationSettings settings;
    if (Platform.isAndroid) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterM,
        intervalDuration: interval,
        foregroundNotificationConfig: background
            ? ForegroundNotificationConfig(
                notificationTitle: title ?? 'Advo360 is using your location',
                notificationText: text ?? 'So SOS alerts can reach you while the app is closed.',
                notificationChannelName: 'Location while Available',
                setOngoing: true,
              )
            : null,
      );
    } else {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterM,
        activityType: ActivityType.other,
        pauseLocationUpdatesAutomatically: !background,
        allowBackgroundLocationUpdates: background,
        showBackgroundLocationIndicator: background,
      );
    }
    return Geolocator.getPositionStream(locationSettings: settings).map((p) => last = _point(p)).handleError((_) {});
  }

  static GeoPoint _point(Position p) => GeoPoint(p.latitude, p.longitude, at: p.timestamp.toUtc(), accuracyM: p.accuracy);
}
