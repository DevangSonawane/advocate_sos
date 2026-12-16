import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../data/api/api_config.dart';
import '../data/api/api_error.dart';
import '../data/api/auth_service.dart';
import '../data/api/me_service.dart';
import '../data/api/notification_service.dart';
import '../state/session.dart';
import 'push_service.dart';

/// The live connection while the app is in the foreground (guide M10 §5).
/// One socket per app. Push covers the background; everything here can
/// also be fetched over REST, and missed events are not replayed.
class RealtimeService {
  RealtimeService._();
  static final instance = RealtimeService._();

  io.Socket? _socket;
  Timer? _retry;

  /// Server said stop (signed out, too many sockets): stay off until the
  /// next foreground / sign-in.
  bool _halted = false;

  /// One refresh-and-retry per connect for a rejected token, so a bad
  /// session can't loop.
  bool _authRetried = false;

  bool get connected => _socket?.connected ?? false;

  bool get _signedIn => Session.instance.user != null && AuthService.instance.tokens.refreshToken != null;

  /// After sign-in and whenever the app comes to the foreground.
  void connect() {
    if (!_signedIn) return;
    _halted = false;
    _retry?.cancel();
    final s = _socket ??= _build();
    if (!s.connected) s.connect();
  }

  /// When the app goes to the background, and on logout.
  void disconnect() {
    _retry?.cancel();
    _socket?.disconnect();
  }

  /// Logout / session over: close and forget the socket.
  void reset() {
    _retry?.cancel();
    _socket?.dispose();
    _socket = null;
    _authRetried = false;
  }

  io.Socket _build() {
    final s = io.io(
      ApiConfig.baseUrl,
      io.OptionBuilder()
          .setPath('/v1/realtime')
          .setTransports(['websocket'])
          // Called on every (re)connect, so the handshake always carries the
          // current access token, refreshed first if it has lapsed.
          .setAuthFn((cb) async {
            final tokens = AuthService.instance.tokens;
            try {
              if (!tokens.accessValid) await AuthService.instance.api.refresh();
            } catch (_) {}
            cb({'token': tokens.accessToken ?? ''});
          })
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(30000)
          .build(),
    );
    s
      ..onConnect((_) => _onConnect())
      ..onConnectError(_onConnectError)
      ..on('notification:new', (d) => _onNotification(d))
      ..on('me:changed', (_) => MeService.instance.refreshQuietly())
      ..on('session:expired', (_) => _reconnectFresh())
      ..on('session:ended', (d) => _onSessionEnded(d));
    return s;
  }

  void _onConnect() {
    _authRetried = false;
    // Catch up on anything missed while offline.
    NotificationService.instance.refreshCount();
    NotificationService.instance.announce();
    MeService.instance.refreshQuietly();
  }

  void _onNotification(dynamic d) {
    if (d is! Map) return;
    final n = AppNotification.fromSocket(d.cast<String, dynamic>());
    PushService.instance.showBanner(id: n.id, title: n.title, body: n.body, deepLink: n.deepLink);
  }

  /// Access token expired mid-connection: the server disconnects. Refresh
  /// over REST and connect again.
  Future<void> _reconnectFresh() async {
    if (!_signedIn) return;
    AuthService.instance.tokens.accessToken = null;
    try {
      await AuthService.instance.api.refresh();
    } on ApiException {
      return; // refresh 401 already ended the session
    } catch (_) {}
    if (_signedIn && !_halted) _socket?.connect();
  }

  static String? _code(dynamic err) {
    if (err is Map) {
      final data = err['data'];
      if (data is Map && data['code'] != null) return '${data['code']}';
      if (err['code'] != null) return '${err['code']}';
    }
    return null;
  }

  void _onConnectError(dynamic err) {
    final code = _code(err);
    switch (code) {
      case 'TOKEN_EXPIRED':
        _reconnectFresh();
      case 'UNAUTHENTICATED':
        // Try one REST refresh: a refresh 401 ends the session (and goes to
        // sign-in) through the API client; otherwise retry once.
        _socket?.disconnect();
        if (_authRetried) return;
        _authRetried = true;
        _reconnectFresh();
      case 'ACCOUNT_SUSPENDED':
        _halted = true;
        reset();
        AuthService.instance.endLocally('Your Advo360 account was suspended.');
      case 'RATE_LIMITED':
        _retry?.cancel();
        _retry = Timer(const Duration(minutes: 1), () {
          if (!_halted) _socket?.connect();
        });
      default:
        // Network trouble: the built-in backoff retries.
        if (code != null) debugPrint('Realtime connect refused: $code');
    }
  }

  void _onSessionEnded(dynamic d) {
    final code = d is Map ? '${d['code']}' : null;
    _halted = true;
    _socket?.disconnect();
    if (code == 'SESSION_ENDED') {
      reset();
      PushService.instance.forgetSentToken();
      AuthService.instance.endLocally('You were signed out on this device.');
    }
    // TOO_MANY_CONNECTIONS: stay off until the app opens again.
  }
}
