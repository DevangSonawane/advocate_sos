import 'dart:async';

import '../../state/session.dart';
import 'demo_backend.dart';

Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

/// One row of the bell list (`GET /v1/notifications`, guide M9 §3).
class AppNotification {
  const AppNotification({required this.id, required this.type, required this.title, this.body, this.data = const {}, this.deepLink, this.priority = 'normal', this.readAt, required this.createdAt});

  final String id;

  /// Event type, e.g. `hearing.reminder` (guide §2). Unknown types are fine.
  final String type;
  final String title;

  /// May be null: show the title only.
  final String? body;

  /// Ids and dates, with real JSON types (push data is all strings).
  final Map<String, dynamic> data;

  /// `advo360://…` route, or null.
  final String? deepLink;

  /// low | normal | high | critical
  final String priority;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get unread => readAt == null;

  AppNotification markedRead() =>
      AppNotification(id: id, type: type, title: title, body: body, data: data, deepLink: deepLink, priority: priority, readAt: readAt ?? DateTime.now(), createdAt: createdAt);

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: '${j['id']}',
    type: '${j['type'] ?? ''}',
    title: '${j['title'] ?? ''}',
    body: j['body'] as String?,
    data: _map(j['data']),
    deepLink: j['deepLink'] as String?,
    priority: '${j['priority'] ?? 'normal'}',
    readAt: DateTime.tryParse('${j['readAt']}'),
    createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime.now(),
  );

  /// From a socket `notification:new` (no data, priority or time: it is new).
  factory AppNotification.fromSocket(Map<String, dynamic> j) => AppNotification(
    id: '${j['notificationId']}',
    type: '${j['type'] ?? ''}',
    title: '${j['title'] ?? ''}',
    body: j['body'] as String?,
    deepLink: j['deepLink'] as String?,
    createdAt: DateTime.now(),
  );
}

/// One switch on the notification settings screen.
class NotificationPref {
  const NotificationPref({required this.type, required this.label, required this.group, required this.push, required this.editable});
  final String type;
  final String label;

  /// reminders | account | sos | work | social | billing
  final String group;
  final bool push;

  /// False → shown on and disabled ("Always on").
  final bool editable;

  NotificationPref withPush(bool v) => NotificationPref(type: type, label: label, group: group, push: v, editable: editable);

  factory NotificationPref.fromJson(Map<String, dynamic> j) =>
      NotificationPref(type: '${j['type']}', label: _ownLabels[j['type']] ?? '${j['label'] ?? j['type']}', group: '${j['group'] ?? 'account'}', push: j['push'] != false, editable: j['editable'] == true);

  static String groupLabel(String g) => switch (g) {
    'reminders' => 'Reminders',
    'account' => 'Account',
    'sos' => 'SOS',
    'work' => 'Work',
    'social' => 'Messages and network',
    'billing' => 'Billing',
    'court' => 'Court data',
    _ => g,
  };
}

class NotificationPrefs {
  const NotificationPrefs({this.showDetailsOnLockScreen = false, this.items = const []});
  final bool showDetailsOnLockScreen;
  final List<NotificationPref> items;

  factory NotificationPrefs.fromJson(Map<String, dynamic>? j) =>
      NotificationPrefs(showDetailsOnLockScreen: j?['showDetailsOnLockScreen'] == true, items: [for (final i in (j?['items'] as List? ?? const [])) NotificationPref.fromJson(_map(i))]);
}

/// Types the backend sends today (M9 guide §2 and the Module 15–20 changelog). Others are listed
/// by the prefs API ahead of their modules and hidden until they ship.
const liveNotificationTypes = {
  'hearing.reminder',
  'diary.reminder',
  'limitation.reminder',
  'verification.in_review',
  'verification.approved',
  'verification.rejected',
  'advocate.suspended',
  'advocate.reinstated',
  'account.restored',
  'system.test',
  // SOS, leads, notes (11–13)
  'sos.incoming',
  'sos.update',
  'sos.contact_alert',
  'sos.ended',
  'sos.call',
  'sos.contact_invite',
  'lead.new',
  'lead.follow_up',
  'note.reminder',
  // Consultations and client cases (15a–15c)
  'consultation.new',
  'consultation.accepted',
  'consultation.declined',
  'consultation.proposed',
  'consultation.confirmed',
  'consultation.expired',
  'consultation.cancelled',
  'consultation.completed',
  'consultation.no_show',
  'consultation.reminder',
  'consultation.reschedule_proposed',
  'consultation.reschedule_rejected',
  'consultation.rescheduled',
  'case.shared',
  // Credits and open requests (15d)
  'credits.added',
  'credits.refunded',
  'open_request.nearby',
  'open_request.accepted',
  'open_request.expired',
  // Chat (16), careers (19), legal updates (20a, off until turned on)
  'chat.message',
  'job.approved',
  'job.rejected',
  'job.removed',
  'job.application_received',
  'job.application_updated',
  'updates.new',
  // Proxy counsel and network (18)
  'proxy.nearby',
  'proxy.accepted',
  'proxy.updated',
  'proxy.expired',
  'network.likes',
  'network.comments',
  'network.follow',
  'network.connection_request',
  'network.connection_accepted',
  'post.removed',
  // Court data (17)
  'court.listed_today',
  'court.order_ai_ready',
  'court.fir_ready',
};

/// Every court-data push is live, the 17-1 court updates included.
bool isLiveNotificationType(String type) => liveNotificationTypes.contains(type) || type.startsWith('court.');

/// Labels the app words itself (guide M17); the server's for the rest.
const _ownLabels = {'court.listed_today': 'Cases listed today', 'court.order_ai_ready': 'AI order summaries', 'court.fir_ready': 'FIR copies'};

/// Types that only exist with the Network tab.
bool isNetworkType(String type) => type.startsWith('network.') || type.startsWith('post.');

/// Module 9: the bell list, unread count, mark read and settings. Keeps the
/// badge in [Session.counts] current.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _incoming = StreamController<void>.broadcast();

  /// Fires when a new notification arrives (push in the foreground or the
  /// socket's `notification:new`): an open bell list reloads.
  Stream<void> get incoming => _incoming.stream;
  void announce() => _incoming.add(null);

  Future<(List<AppNotification>, String?)> list({String? cursor, bool unreadOnly = false, int limit = 20}) async {
    final j = await activeApi().get('/v1/notifications', query: {'limit': '$limit', 'cursor': cursor, 'unread': unreadOnly ? 'true' : null});
    return ([for (final i in (j?['items'] as List? ?? const [])) AppNotification.fromJson(_map(i))], j?['nextCursor'] as String?);
  }

  Future<int> unreadCount() async {
    final j = await activeApi().get('/v1/notifications/unread-count');
    final n = (j?['count'] as num?)?.toInt() ?? 0;
    Session.instance.setNotificationCount(n);
    return n;
  }

  /// Best-effort badge refresh (app start / resume, after a push).
  Future<void> refreshCount() async {
    if (Session.instance.user == null) return;
    try {
      await unreadCount();
    } catch (_) {}
  }

  /// Marks rows read (1–100 ids). Returns how many changed.
  Future<int> markRead(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final j = await activeApi().post('/v1/notifications/read', auth: true, body: {'ids': ids.take(100).toList()});
    final n = (j?['updated'] as num?)?.toInt() ?? 0;
    if (n > 0) Session.instance.setNotificationCount(Session.instance.counts.notifications - n);
    return n;
  }

  /// "Mark all as read".
  Future<int> markAllRead() async {
    final j = await activeApi().post('/v1/notifications/read', auth: true, body: {'all': true});
    Session.instance.setNotificationCount(0);
    return (j?['updated'] as num?)?.toInt() ?? 0;
  }

  /// Fire-and-forget mark read (opening from a push or a row).
  void markReadQuietly(String? id) {
    if (id == null || id.isEmpty || Session.instance.user == null) return;
    markRead([id]).catchError((_) => 0);
  }

  Future<NotificationPrefs> prefs() async => NotificationPrefs.fromJson(await activeApi().get('/v1/notifications/prefs'));

  /// Sends only what changed; returns the full settings.
  Future<NotificationPrefs> updatePrefs({bool? showDetailsOnLockScreen, Map<String, bool>? push}) async {
    final j = await activeApi().put(
      '/v1/notifications/prefs',
      body: {
        'showDetailsOnLockScreen': ?showDetailsOnLockScreen,
        if (push != null && push.isNotEmpty)
          'items': [
            for (final e in push.entries) {'type': e.key, 'push': e.value},
          ],
      },
    );
    return NotificationPrefs.fromJson(j);
  }
}
