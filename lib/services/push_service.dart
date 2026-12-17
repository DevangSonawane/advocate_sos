import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/ui.dart';
import '../data/api/auth_service.dart';
import '../data/api/notification_service.dart';
import '../features/notifications/deep_link.dart';
import '../state/nav.dart';
import '../state/session.dart';
import 'sos_runtime.dart';

/// Pushes that arrive while the app is in the background or closed are shown
/// by the OS; nothing to do here until the user taps.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {}

/// Firebase Cloud Messaging (guide M9 §1): permission, token sync, the
/// foreground banner and opening a tapped push.
class PushService {
  PushService._();
  static final instance = PushService._();

  static const _kPromptShown = 'push.promptShown';
  static const _storage = FlutterSecureStorage();

  /// Every push today uses this channel (the manifest default).
  static const defaultChannel = AndroidNotificationChannel(
    'default',
    'Reminders and updates',
    description: 'Hearing, diary and limitation reminders, and account updates.',
    importance: Importance.high,
  );

  /// SOS pushes are `critical` and come on this channel (guide M11 §0):
  /// importance max, alarm sound, vibration. They ignore the user's
  /// notification settings.
  static const sosChannel = AndroidNotificationChannel(
    'sos_alarm',
    'SOS alerts',
    description: 'Someone near you needs help. Rings like an alarm.',
    importance: Importance.max,
    playSound: true,
    sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.alarm,
  );

  final _local = FlutterLocalNotificationsPlugin();
  bool _localReady = false;

  bool _ready = false;
  bool get ready => _ready;

  /// A tap that arrived before the signed-in home was on screen.
  RemoteMessage? _pendingOpen;

  /// `notificationId`s already shown as a banner: push and the socket's
  /// `notification:new` can both bring the same item.
  final _shown = <String>{};

  String? _lastSentToken;
  StreamSubscription<String>? _refreshSub;

  /// Call once from `main`, before `runApp`. Never throws: without Firebase
  /// the bell list and socket still work.
  Future<void> init() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    // Channels first, on their own: the SOS alarm must work even when
    // Firebase isn't configured (socket alerts).
    try {
      await _createChannels();
    } catch (e) {
      debugPrint('Notification channels failed: $e');
    }
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      // iOS: we show our own in-app banner in the foreground, so the system
      // one stays off (one banner per notification).
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: false, badge: true, sound: false);
      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      // The backend sends to the FCM registration token (`message.token`).
      // register()/onRegistered give an installation id (FID) instead, so
      // the token API stays until the backend moves to FID.
      // ignore: deprecated_member_use
      _refreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((t) => _sendToken(t));
      _ready = true;
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _pendingOpen = initial;
    } catch (e) {
      debugPrint('Push setup failed: $e');
    }
  }

  Future<void> _createChannels() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      // A tap on our own local alert (in-app SOS alarm).
      onDidReceiveNotificationResponse: (r) {
        final link = r.payload;
        if (link != null && link.isNotEmpty) openDeepLink(link);
      },
    );
    _localReady = true;
    if (!Platform.isAndroid) return;
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(defaultChannel);
    await android?.createNotificationChannel(sosChannel);
  }

  /// Rings the alarm for an SOS alert while the app is open (the system
  /// doesn't show pushes in the foreground). Fixed text: never names or
  /// places. iOS: time-sensitive (critical alerts wait for Apple).
  Future<void> ringSosAlarm({required String incidentId, String category = 'A', String? distance}) async {
    if (!_localReady) return;
    try {
      await _local.show(
        id: incidentId.hashCode & 0x7fffffff,
        title: 'SOS nearby',
        body: 'Category $category${distance == null ? '' : ' · $distance away'}',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            sosChannel.id,
            sosChannel.name,
            channelDescription: sosChannel.description,
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            timeoutAfter: 60000,
          ),
          iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
        ),
        payload: 'advo360://sos/$incidentId/incoming',
      );
    } catch (e) {
      debugPrint('SOS alarm failed: $e');
    }
  }

  /// Stop the ringing (alert seen, accepted, declined or closed).
  Future<void> stopSosAlarm(String incidentId) async {
    if (!_localReady) return;
    try {
      await _local.cancel(id: incidentId.hashCode & 0x7fffffff);
    } catch (_) {}
  }

  bool get _signedIn => Session.instance.user != null && AuthService.instance.tokens.refreshToken != null;

  /// The signed-in home is on screen (after sign-in or a restored session):
  /// open a pending tap, then explain-and-ask once or just sync the token.
  Future<void> onHomeShown(BuildContext context) async {
    if (!_signedIn) return;
    final pending = _pendingOpen;
    _pendingOpen = null;
    if (pending != null) _open(pending);
    if (!_ready) return;
    try {
      final status = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
      if (status == AuthorizationStatus.notDetermined) {
        if (await _storage.read(key: _kPromptShown) == null && context.mounted) {
          await _storage.write(key: _kPromptShown, value: '1');
          if (!context.mounted) return;
          final allow = await _explain(context);
          if (allow == true) await requestPermission();
        }
        return;
      }
      await syncToken();
    } catch (e) {
      debugPrint('Push permission check failed: $e');
    }
  }

  /// Asks the OS (after the user tapped Allow on our screen), then syncs.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      await syncToken();
      return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('Push permission request failed: $e');
      return false;
    }
  }

  /// Whether the OS allows notifications for this app.
  Future<AuthorizationStatus?> status() async {
    if (!_ready) return null;
    try {
      return (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
    } catch (_) {
      return null;
    }
  }

  /// Sends the current FCM token, or `null` when notifications are off. Call
  /// on every app start / resume (the token may change). Never throws.
  Future<void> syncToken() async {
    if (!_ready || !_signedIn) return;
    try {
      final status = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
      if (status == AuthorizationStatus.denied) {
        if (_lastSentToken != '') {
          await AuthService.instance.updateDevice(clearPushToken: true);
          _lastSentToken = '';
        }
        return;
      }
      if (status == AuthorizationStatus.notDetermined) return;
      // iOS hands out an FCM token only once APNs has one. Until the APNs key
      // is uploaded to Firebase this stays null: skip quietly.
      if (Platform.isIOS && await FirebaseMessaging.instance.getAPNSToken() == null) return;
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _sendToken(token);
    } catch (e) {
      debugPrint('Push token sync skipped: $e');
    }
  }

  Future<void> _sendToken(String token) async {
    if (!_signedIn || token == _lastSentToken) return;
    try {
      await AuthService.instance.updateDevice(pushToken: token);
      _lastSentToken = token;
    } catch (e) {
      debugPrint('Push token upload failed: $e');
    }
  }

  /// Logout / session end: the server already cleared the token, so the next
  /// sign-in must send it again.
  void forgetSentToken() => _lastSentToken = null;

  void _onForeground(RemoteMessage m) {
    final data = m.data.map((k, v) => MapEntry(k, '$v'));
    // SOS: an alert opens at once (with the alarm); a call opens the call
    // screen. Both may also come over the socket: the runtime de-duplicates.
    if (SosRuntime.instance.onPush(data)) {
      final id = data['notificationId'];
      if (id != null) _shown.add(id);
      NotificationService.instance.refreshCount();
      return;
    }
    showBanner(id: data['notificationId'], title: m.notification?.title ?? 'Advo360', body: m.notification?.body, deepLink: deepLinkForPush(data));
  }

  /// In-app banner for a new notification, at most once per id. Refreshes
  /// the bell badge and tells an open bell list.
  void showBanner({required String? id, required String title, String? body, String? deepLink}) {
    if (id != null && !_shown.add(id)) return;
    if (_shown.length > 200) _shown.remove(_shown.first);
    NotificationService.instance.refreshCount();
    NotificationService.instance.announce();
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
          elevation: 0,
          duration: const Duration(seconds: 5),
          margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
          content: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              messenger.hideCurrentSnackBar();
              openDeepLink(deepLink ?? 'advo360://notifications');
              NotificationService.instance.markReadQuietly(id);
            },
            child: Row(
              children: [
                const Icon(LucideIcons.bell, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      if (body != null && body.isNotEmpty)
                        Text(
                          body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(color: Colors.white70),
                        ),
                    ],
                  ),
                ),
                const Icon(LucideIcons.chevronRight, color: Colors.white70, size: 18),
              ],
            ),
          ),
        ),
      );
  }

  /// A tapped push: open its screen, mark it read. Waits for the signed-in
  /// home when the app is still starting.
  void _open(RemoteMessage m) {
    if (!_signedIn || navigatorKey.currentState == null) {
      _pendingOpen = m;
      return;
    }
    final id = m.data['notificationId'] as String?;
    if (id != null) _shown.add(id);
    openDeepLink(deepLinkForPush(m.data.map((k, v) => MapEntry(k, '$v'))));
    NotificationService.instance.markReadQuietly(id);
    NotificationService.instance.refreshCount();
  }

  Future<bool?> _explain(BuildContext context) => showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, Space.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconTile(LucideIcons.bellRing, bg: AppColors.navySoft, fg: AppColors.navy, size: 48, radius: 14),
            const SizedBox(height: Space.md),
            Text('Turn on notifications', style: AppText.title),
            const SizedBox(height: 6),
            Text('So we can remind you about hearings, diary items and limitation deadlines.', style: AppText.body.copyWith(color: AppColors.ink3)),
            const SizedBox(height: 4),
            Text('Lock-screen alerts stay generic unless you choose to show details.', style: AppText.caption),
            const SizedBox(height: Space.lg),
            AppButton('Allow', onTap: () => Navigator.of(ctx).pop(true)),
            const SizedBox(height: 6),
            AppButton('Not now', tone: ButtonTone.ghost, onTap: () => Navigator.of(ctx).pop(false)),
          ],
        ),
      ),
    ),
  );

  @visibleForTesting
  Future<void> dispose() async => _refreshSub?.cancel();
}
