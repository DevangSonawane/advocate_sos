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

  bool get isAdvocate => role == Role.advocate;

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
