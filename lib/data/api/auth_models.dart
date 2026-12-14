import '../../state/session.dart' show Role;

/// The signed-in account, as the API returns it in `user`.
class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.fullName,
    this.email,
    this.phone,
    this.emailVerified = false,
    this.phoneVerified = false,
    this.advocateStatus,
    this.premium = false,
    this.avatarUrl,
    this.languages = const [],
    this.city,
    this.bio,
  });

  final String id;
  final Role role;
  final String fullName;
  final String? email;

  /// `+91XXXXXXXXXX`, or null for Google accounts.
  final String? phone;
  final bool emailVerified;
  final bool phoneVerified;

  /// Null for clients; `not_started`, `pending`, `verified`, `rejected` or `suspended`.
  final String? advocateStatus;
  final bool premium;

  /// Profile photo link, valid about an hour. Never stored: take it from the
  /// latest `GET /v1/me`. Null → show initials.
  final String? avatarUrl;
  final List<String> languages;
  final String? city;

  /// Advocates' About text: plain text, up to 500 characters, may hold line
  /// breaks. Always null for clients.
  final String? bio;

  bool get isAdvocate => role == Role.advocate;
  bool get isVerifiedAdvocate => advocateStatus == 'verified';

  /// Cache key for the photo that survives the hourly link change: the link
  /// without its `?token=` (a new photo has a new file id in the path).
  String? get avatarCacheKey => avatarUrl?.split('?').first;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: '${j['id']}',
        role: j['role'] == 'advocate' ? Role.advocate : Role.client,
        fullName: '${j['fullName'] ?? ''}',
        email: j['email'] as String?,
        phone: j['phone'] as String?,
        emailVerified: j['emailVerified'] == true,
        phoneVerified: j['phoneVerified'] == true,
        advocateStatus: j['advocateStatus'] as String?,
        premium: j['premium'] == true,
        avatarUrl: j['avatarUrl'] as String?,
        languages: [for (final l in (j['languages'] as List? ?? const [])) '$l'],
        city: j['city'] as String?,
        bio: j['bio'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role == Role.advocate ? 'advocate' : 'client',
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'emailVerified': emailVerified,
        'phoneVerified': phoneVerified,
        'advocateStatus': advocateStatus,
        'premium': premium,
        // avatarUrl expires within the hour, so it isn't cached.
        'languages': languages,
        'city': city,
        'bio': bio,
      };
}

/// Where to go after sign-in (`next` in the API).
enum NextStep { enrolment, permissions, home }

class AuthResult {
  const AuthResult({required this.user, required this.isNewUser, required this.next});
  final AppUser user;
  final bool isNewUser;
  final NextStep next;

  static NextStep parseNext(Object? v) => switch (v) {
        'enrolment' => NextStep.enrolment,
        'permissions' => NextStep.permissions,
        _ => NextStep.home,
      };
}

/// One logged-in device, from `GET /v1/auth/sessions`.
class DeviceSession {
  const DeviceSession({required this.id, required this.platform, this.model, this.appVersion, this.lastSeenAt, this.current = false});
  final String id;
  final String platform;
  final String? model;
  final String? appVersion;
  final DateTime? lastSeenAt;
  final bool current;

  factory DeviceSession.fromJson(Map<String, dynamic> j) => DeviceSession(
        id: '${j['id']}',
        platform: '${j['platform'] ?? ''}',
        model: j['model'] as String?,
        appVersion: j['appVersion'] as String?,
        lastSeenAt: DateTime.tryParse('${j['lastSeenAt']}'),
        current: j['current'] == true,
      );
}
