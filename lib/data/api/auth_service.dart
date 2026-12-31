import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../features/onboarding/suspended_screen.dart' show SuspendedAccount, suspensionReason;
import '../../services/push_service.dart';
import '../../services/availability_tracker.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_message.dart';
import '../../services/sos_runtime.dart';
import '../../state/session.dart';
import 'api_client.dart';
import 'api_config.dart';
import 'api_error.dart';
import 'auth_models.dart';
import 'court_data_service.dart';
import 'legal_news_service.dart';
import 'me_service.dart';
import 'network_service.dart';
import 'open_request_service.dart';
import 'plan_service.dart';
import 'sos_service.dart';
import 'police_service.dart';
import 'updates_service.dart';
import 'token_store.dart';

/// Everything auth: sign-up, log in, Google, password reset, session restore,
/// devices and account deletion. Keeps [Session.user] current.
class AuthService {
  AuthService._() {
    api.onSessionEnded = (message) {
      // Already left: a late answer must not replace that screen.
      if (Session.instance.user == null) return;
      _dropLive();
      Session.instance.setUser(null);
      onSessionEnded?.call(message);
    };
    api.onSuspended = (e) => endSuspended(suspensionReason(e));
  }

  /// Set by the app to show the suspended screen.
  void Function(String? reason, SuspendedAccount? account)? onSuspended;
  bool _suspended = false;

  /// The account last suspended here. Kept in memory only, so signing in to it
  /// again still knows its id.
  SuspendedAccount? lastSuspended;

  /// The Google account last picked, for the same reason.
  String? googleEmail;

  /// Set by the app to leave the signed-in screens when the session ends.
  /// [message] is the server's reason, if any.
  void Function(String? message)? onSessionEnded;
  static final instance = AuthService._();

  final tokens = TokenStore();
  late final api = ApiClient(tokens: tokens);

  Map<String, dynamic>? _device;

  /// The `device` object every sign-in call carries (API guide §2).
  Future<Map<String, dynamic>> device() async {
    if (_device != null) return _device!;
    final id = await tokens.deviceId();
    String? model;
    String? version;
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isIOS) {
        final i = await info.iosInfo;
        model = i.utsname.machine;
      } else if (Platform.isAndroid) {
        final a = await info.androidInfo;
        model = '${a.manufacturer} ${a.model}';
      }
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    return _device = {
      'deviceId': id,
      'platform': Platform.isIOS ? 'ios' : 'android',
      if (model != null) 'model': model.length > 100 ? model.substring(0, 100) : model,
      'appVersion': ?version,
    };
  }

  static String roleName(Role r) => r == Role.advocate ? 'advocate' : 'client';

  Future<AuthResult> _complete(Map<String, dynamic>? j) async {
    if (j == null || j['accessToken'] == null) throw ApiException('BAD_RESPONSE', 'Something went wrong. Try again.');
    await tokens.save(access: j['accessToken'] as String, refresh: j['refreshToken'] as String, expiresIn: (j['expiresIn'] as num).toInt());
    final user = AppUser.fromJson((j['user'] as Map).cast<String, dynamic>());
    await tokens.saveUser(user);
    _suspended = false;
    Session.instance.setUser(user);
    return AuthResult(user: user, isNewUser: j['isNewUser'] == true, next: AuthResult.parseNext(j['next']));
  }

  /// `phone` is the 10-digit number, no +91.
  Future<AuthResult> signUp({required String fullName, required String email, required String phone, required String password, required Role role}) async {
    final j = await api.post('/v1/auth/signup', body: {
      'fullName': fullName.trim(),
      'email': email.trim(),
      'phone': phone,
      'password': password,
      'role': roleName(role),
      'device': await device(),
    });
    return _complete(j);
  }

  /// [identifier] is an email or a 10-digit phone number.
  Future<AuthResult> logIn({required String identifier, required String password}) async {
    final j = await api.post('/v1/auth/login', body: {'identifier': identifier.trim(), 'password': password, 'device': await device()});
    return _complete(j);
  }

  bool _googleReady = false;

  /// Shows Google's account picker, then signs in with the ID token. Returns
  /// null if the person closed the picker. A new account needs [role]; the
  /// server answers `ROLE_REQUIRED` without it.
  Future<AuthResult?> google({Role? role}) async {
    if (!ApiConfig.googleConfigured) {
      throw ApiException('GOOGLE_NOT_CONFIGURED', 'Google sign-in isn\'t set up in this build yet.');
    }
    final g = GoogleSignIn.instance;
    if (!_googleReady) {
      await g.initialize(
        serverClientId: ApiConfig.googleServerClientId,
        clientId: Platform.isIOS && ApiConfig.googleIosClientId.isNotEmpty ? ApiConfig.googleIosClientId : null,
      );
      _googleReady = true;
    }
    final GoogleSignInAccount account;
    try {
      account = await g.authenticate(scopeHint: const ['email', 'profile']);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) return null;
      debugPrint('Google sign-in failed: ${e.code} ${e.description}');
      throw ApiException('GOOGLE_FAILED', 'Google sign-in didn\'t work. Try again or use email.');
    }
    googleEmail = account.email;
    final idToken = account.authentication.idToken;
    if (idToken == null) throw ApiException('GOOGLE_FAILED', 'Google didn\'t return a sign-in token. Try again.');
    try {
      final j = await api.post('/v1/auth/google', body: {'idToken': idToken, 'role': ?(role == null ? null : roleName(role)), 'device': await device()});
      return await _complete(j);
    } on ApiException {
      // Let the next attempt show the account picker again.
      await g.signOut();
      rethrow;
    }
  }

  /// Step 1 of reset: returns the short-lived reset token.
  Future<String> forgotPassword(String identifier) async {
    final j = await api.post('/v1/auth/password/forgot', body: {'identifier': identifier.trim()});
    return j!['resetToken'] as String;
  }

  /// Step 2 of reset. Every device is logged out afterwards.
  Future<void> resetPassword({required String resetToken, required String newPassword}) =>
      api.post('/v1/auth/password/reset', body: {'resetToken': resetToken, 'newPassword': newPassword});

  /// On launch: is there a session to resume? Returns the cached user if so.
  /// A network failure keeps the session (the person may be offline); only a
  /// rejected refresh token ends it.
  Future<AppUser?> restore() async {
    await tokens.load();
    if (tokens.refreshToken == null) return null;
    final user = await tokens.readUser();
    if (user == null) {
      await tokens.clear();
      return null;
    }
    Session.instance.setUser(user);
    try {
      await api.refresh();
      // Fresh status, photo link and badges (Module 1).
      return (await MeService.instance.fetch()).user;
    } on ApiException catch (e) {
      // Offline or a server hiccup: keep the cached account. Only a
      // rejected session (401) or a suspended account (403) ends it.
      if (e.status == 401 || e.code == 'ACCOUNT_SUSPENDED') {
        Session.instance.setUser(null);
        return null;
      }
    }
    return user;
  }

  /// Closes the socket and forgets the sent push token. Done before logout
  /// so our own `session:ended` doesn't race the sign-out screen.
  void _dropLive() {
    RealtimeService.instance.reset();
    PushService.instance.forgetSentToken();
    SosRuntime.instance.stop();
    AvailabilityTracker.instance.signOut();
  }

  /// What the next account on this phone must not see.
  void _forget() {
    api.clearCache();
    CreditService.instance.clear();
    PlanService.instance.clear();
    CourtDataService.instance.clear();
    SosService.instance.clear();
    SosMessageOutbox.instance.clear();
    NetworkService.instance.clear();
    UpdatesService.instance.clear();
    LegalNewsService.instance.clear();
    PoliceService.instance.clearCache();
  }

  /// Logout clears the push token on the server (guide M9 §1.2).
  Future<void> logOut() async {
    _dropLive();
    final rt = tokens.refreshToken;
    try {
      if (rt != null) await api.post('/v1/auth/logout', body: {'refreshToken': rt});
    } catch (_) {
      // Logging out locally is what matters; the server session expires anyway.
    }
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await tokens.clear();
    _forget();
    Session.instance.setUser(null);
  }

  Future<List<DeviceSession>> sessions() async {
    final j = await api.get('/v1/auth/sessions');
    return [for (final i in (j?['items'] as List? ?? const [])) DeviceSession.fromJson((i as Map).cast<String, dynamic>())];
  }

  Future<void> endSession(String id) => api.delete('/v1/auth/sessions/$id');

  /// Push token and permission state for this device (call after sign-in and
  /// whenever they change). [clearPushToken] sends `pushToken: null` (OS
  /// notifications turned off): no pushes reach this device.
  Future<void> updateDevice({String? pushToken, bool clearPushToken = false, bool? criticalAlertsGranted, String? locationPermission}) async {
    final d = await device();
    try {
      await api.put('/v1/me/devices/${d['deviceId']}', body: {
        if (clearPushToken) 'pushToken': null else 'pushToken': ?pushToken,
        'criticalAlertsGranted': ?criticalAlertsGranted,
        'locationPermission': ?locationPermission,
        if (d['appVersion'] != null) 'appVersion': d['appVersion'],
        if (d['model'] != null) 'model': d['model'],
        'platform': d['platform'],
      });
    } on ApiException catch (e) {
      // "No active session for this device" (guide M9 §1.2, §7): this
      // device's session is gone on the server. Sign in again.
      if (e.status == 404 && e.code == 'NOT_FOUND') {
        await endLocally('Your session on this device has ended. Please sign in again.');
      }
      rethrow;
    }
  }

  /// Best-effort device sync; never blocks the UI or throws.
  Future<void> syncDevice({bool? criticalAlertsGranted, String? locationPermission}) async {
    if (Session.instance.user == null || tokens.refreshToken == null) return;
    try {
      await updateDevice(criticalAlertsGranted: criticalAlertsGranted, locationPermission: locationPermission);
    } catch (e) {
      debugPrint('Device sync failed: $e');
    }
  }

  /// The server ended this session (realtime `session:ended`): forget it here and leave the signed-in screens.
  Future<void> endLocally(String? message) async {
    if (Session.instance.user == null && tokens.refreshToken == null) return;
    _dropLive();
    await tokens.clear();
    _forget();
    Session.instance.setUser(null);
    onSessionEnded?.call(message);
  }

  /// The account is suspended: forget the session and say so, once.
  Future<void> endSuspended(String? reason) async {
    if (_suspended) return;
    _suspended = true;
    final u = Session.instance.user;
    if (u != null) lastSuspended = SuspendedAccount(id: u.id, email: u.email, phone: u.phone);
    _dropLive();
    Session.instance.setUser(null);
    await tokens.clear();
    _forget();
    onSuspended?.call(reason, u == null ? null : lastSuspended);
  }

  /// The socket refused a suspended account without saying why: ask the API,
  /// whose answer carries the reason.
  Future<void> suspendedAtConnect() async {
    try {
      await api.get('/v1/me');
    } catch (_) {}
    await endSuspended(null);
  }

  /// Schedules deletion after 30 days and logs out everywhere.
  Future<void> deleteAccount({String? reason}) async {
    _dropLive();
    await api.delete('/v1/me', body: {'reason': ?reason});
    await tokens.clear();
    _forget();
    Session.instance.setUser(null);
  }
}
