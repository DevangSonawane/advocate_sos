import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../data/api/api_config.dart';
import '../data/api/api_error.dart';
import '../data/api/auth_service.dart';
import '../data/api/chat_service.dart';
import '../data/api/me_service.dart';
import '../data/api/network_service.dart';
import '../data/api/notification_service.dart';
import '../data/api/open_request_service.dart';
import '../features/notifications/deep_link.dart';
import '../state/session.dart';
import 'push_service.dart';
import 'sos_runtime.dart';

/// One server event: its name and payload.
typedef SocketEvent = ({String name, Map<String, dynamic> data});

/// SOS events screens listen to (guide M11 §11.g).
const sosSocketEvents = [
  'sos:incoming',
  'sos:status',
  'sos:responder',
  'sos:location',
  'sos:message',
  'sos:closed',
  'sos:ended',
  'sos:call:ringing',
  'sos:call:answered',
  'sos:call:declined',
  'sos:call:media',
  'sos:call:ended',
];

/// Events of Modules 15–19 (changelog 15a → 20b, and the M18 guide). Each says only what
/// changed: open screens fetch the new state over REST.
const appSocketEvents = [
  'consultation:updated',
  'chat:message',
  'chat:updated',
  'chat:read',
  'chat:thread',
  'chat:typing',
  'chat:group',
  'jobs:updated',
  'application:updated',
  'open_request:updated',
  'proxy:updated',
  'connection:updated',
];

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

  final _events = StreamController<SocketEvent>.broadcast();

  /// Every SOS and app event, plus `me:changed` and `connect` after each (re)connect: events sent
  /// while offline are not replayed, so open screens refetch on it.
  Stream<SocketEvent> get events => _events.stream;

  /// Events named [name] only.
  Stream<Map<String, dynamic>> on(String name) => _events.stream.where((e) => e.name == name).map((e) => e.data);

  /// Emit with an acknowledgement (`{ ok: true }` / `{ ok: false, code }`).
  /// Null when not connected or no answer within [timeout].
  Future<Map<String, dynamic>?> request(String event, Map<String, dynamic> data, {Duration timeout = const Duration(seconds: 6)}) async {
    final s = _socket;
    if (s == null || !s.connected) return null;
    final c = Completer<Map<String, dynamic>?>();
    try {
      s.emitWithAck(event, data, ack: (dynamic r, [dynamic _]) {
        if (!c.isCompleted) c.complete(r is Map ? r.cast<String, dynamic>() : (r is List && r.isNotEmpty && r.first is Map ? (r.first as Map).cast<String, dynamic>() : {'ok': true}));
      });
    } catch (_) {
      return null;
    }
    return c.future.timeout(timeout, onTimeout: () => null);
  }

  /// Fire and forget (e.g. `sos:leave`).
  void emit(String event, Map<String, dynamic> data) {
    final s = _socket;
    if (s != null && s.connected) s.emit(event, data);
  }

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
      ..on('me:changed', _onMeChanged)
      ..on('session:expired', (_) => _reconnectFresh())
      ..on('session:ended', (d) => _onSessionEnded(d));
    for (final name in [...sosSocketEvents, ...appSocketEvents]) {
      s.on(name, (d) {
        if (d is Map) handle(name, d.cast<String, dynamic>());
      });
    }
    return s;
  }

  /// Passes an event on to the open screens. A chat message I'm not looking
  /// at also moves the Chats badge. Pushes and the app's own changes come
  /// this way too.
  void handle(String name, Map<String, dynamic> data) {
    if (name == 'chat:message' && data['kind'] != 'system' && data['senderId'] != ChatService.instance.myId && data['threadId'] != ChatService.instance.openThreadId) {
      Session.instance.setUnreadChat(Session.instance.counts.unreadChat + 1);
    }
    if (name == 'connection:updated') NetworkService.instance.sync(force: true);
    if (!_events.isClosed) _events.add((name: name, data: data));
  }

  /// `{ fields: [...] }`: what changed on my account.
  void _onMeChanged(dynamic d) {
    MeService.instance.refreshQuietly();
    final data = d is Map ? d.cast<String, dynamic>() : const <String, dynamic>{};
    if ((data['fields'] as List? ?? const []).contains('credits')) CreditService.instance.refreshQuietly();
    _events.add((name: 'me:changed', data: data));
  }

  void _onConnect() {
    _authRetried = false;
    // Catch up on anything missed while offline.
    NotificationService.instance.refreshCount();
    NotificationService.instance.announce();
    MeService.instance.refreshQuietly();
    NetworkAccess.instance.check().then((_) => NetworkService.instance.sync(force: true));
    _events.add((name: 'connect', data: const {}));
    // Requester → GET /sos/active; advocate → GET /sos/incoming (§11.g).
    SosRuntime.instance.catchUp();
  }

  void _onNotification(dynamic d) {
    if (d is! Map) return;
    final n = AppNotification.fromSocket(d.cast<String, dynamic>());
    if (n.type.startsWith('credits.')) CreditService.instance.refreshQuietly();
    PushService.instance.showBanner(id: n.id, title: n.title, body: n.body, deepLink: deepLinkForPush({'type': n.type, for (final e in n.data.entries) e.key: '${e.value}', 'deepLink': ?n.deepLink}));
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
        AuthService.instance.suspendedAtConnect();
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
