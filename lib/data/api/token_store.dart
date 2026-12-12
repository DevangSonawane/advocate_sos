import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import 'auth_models.dart';

/// Keychain / Keystore-backed storage for the session.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;

  static const _kRefresh = 'auth.refreshToken';
  static const _kUser = 'auth.user';
  static const _kDevice = 'device.id';

  String? accessToken;
  DateTime? accessExpiresAt;
  String? _refresh;
  String? _deviceId;

  String? get refreshToken => _refresh;

  bool get accessValid => accessToken != null && accessExpiresAt != null && DateTime.now().isBefore(accessExpiresAt!);

  Future<void> load() async {
    _refresh = await _s.read(key: _kRefresh);
  }

  Future<void> save({required String access, required String refresh, required int expiresIn}) async {
    accessToken = access;
    // Refresh a little early so a call never leaves with a token about to lapse.
    accessExpiresAt = DateTime.now().add(Duration(seconds: (expiresIn - 30).clamp(10, expiresIn)));
    _refresh = refresh;
    await _s.write(key: _kRefresh, value: refresh);
  }

  Future<void> saveUser(AppUser u) => _s.write(key: _kUser, value: jsonEncode(u.toJson()));

  Future<AppUser?> readUser() async {
    final raw = await _s.read(key: _kUser);
    if (raw == null) return null;
    try {
      return AppUser.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  /// Created once per install and kept forever: the backend keeps one
  /// session per device id.
  Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    var id = await _s.read(key: _kDevice);
    if (id == null || id.length < 8) {
      id = const Uuid().v4();
      await _s.write(key: _kDevice, value: id);
    }
    return _deviceId = id;
  }

  Future<void> clear() async {
    accessToken = null;
    accessExpiresAt = null;
    _refresh = null;
    await _s.delete(key: _kRefresh);
    await _s.delete(key: _kUser);
  }
}
