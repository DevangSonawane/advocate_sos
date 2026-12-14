import '../../state/session.dart';
import 'api_client.dart';
import 'auth_models.dart';
import 'auth_service.dart';

/// Badge counts from `GET /v1/me`. All 0 until chat, notifications, leads
/// and consultations ship; badges hide at 0 and start working on their own.
class MeCounts {
  const MeCounts({this.unreadChat = 0, this.notifications = 0, this.newLeads = 0, this.clientRequests = 0});
  final int unreadChat;
  final int notifications;
  final int newLeads;
  final int clientRequests;

  factory MeCounts.fromJson(Map<String, dynamic>? j) => MeCounts(
        unreadChat: (j?['unreadChat'] as num?)?.toInt() ?? 0,
        notifications: (j?['notifications'] as num?)?.toInt() ?? 0,
        newLeads: (j?['newLeads'] as num?)?.toInt() ?? 0,
        clientRequests: (j?['clientRequests'] as num?)?.toInt() ?? 0,
      );
}

/// Storage used by files that count toward the quota (5 GB, 50 GB Premium).
class MeStorage {
  const MeStorage({this.bytesUsed = 0, this.quotaBytes = 5368709120});
  final int bytesUsed;
  final int quotaBytes;

  factory MeStorage.fromJson(Map<String, dynamic>? j) => MeStorage(
        bytesUsed: (j?['bytesUsed'] as num?)?.toInt() ?? 0,
        quotaBytes: (j?['quotaBytes'] as num?)?.toInt() ?? 5368709120,
      );
}

/// The whole `GET /v1/me` / `PATCH /v1/me` answer.
class Me {
  const Me({required this.user, this.counts = const MeCounts(), this.storage = const MeStorage()});
  final AppUser user;
  final MeCounts counts;
  final MeStorage storage;

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        user: AppUser.fromJson((j['user'] as Map).cast<String, dynamic>()),
        counts: MeCounts.fromJson((j['counts'] as Map?)?.cast<String, dynamic>()),
        storage: MeStorage.fromJson((j['storage'] as Map?)?.cast<String, dynamic>()),
      );
}

/// Module 1: my account. Keeps [Session] current with every answer.
class MeService {
  MeService._();
  static final instance = MeService._();

  ApiClient get api => AuthService.instance.api;

  /// Marks "leave this field out" in [update], as opposed to `null` (clear it).
  static const unchanged = Object();

  /// Fresh from the database: call on start, resume, after an enrolment
  /// submit, on pull-to-refresh, and whenever a new `avatarUrl` is needed.
  Future<Me> fetch() async => _apply(await api.get('/v1/me'));

  /// Sends only the fields given. [city] and [avatarFileId] accept `null` to
  /// clear; leave them as [unchanged] to keep them. [languages] replaces the
  /// whole list (`[]` clears it).
  Future<Me> update({String? fullName, List<String>? languages, Object? city = unchanged, Object? avatarFileId = unchanged}) async {
    final body = <String, Object?>{
      'fullName': ?fullName?.trim(),
      'languages': ?languages,
      if (!identical(city, unchanged)) 'city': (city as String?)?.trim(),
      if (!identical(avatarFileId, unchanged)) 'avatarFileId': avatarFileId,
    };
    return _apply(await api.patch('/v1/me', body: body));
  }

  Future<Me> _apply(Map<String, dynamic>? j) async {
    final me = Me.fromJson(j!);
    Session.instance.setMe(me);
    await AuthService.instance.tokens.saveUser(me.user);
    return me;
  }

  /// Best-effort refresh that never throws (app resume, screen open).
  Future<void> refreshQuietly() async {
    if (Session.instance.user == null || AuthService.instance.tokens.refreshToken == null) return;
    try {
      await fetch();
    } catch (_) {}
  }
}
