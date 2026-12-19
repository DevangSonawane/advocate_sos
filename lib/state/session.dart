import 'package:flutter/foundation.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import '../data/api/auth_models.dart';
import '../data/api/me_service.dart';

enum Role { advocate, client }

/// Minimal app-wide state for the mock build.
class Session extends ChangeNotifier {
  Session._();
  static final instance = Session._();

  Role role = Role.advocate;
  bool premium = false;

  /// True when the person chose Log in (skip enrolment after OTP).
  bool isLogin = false;
  bool sosCategoryA = true;
  bool criticalAlerts = true;
  bool shareLocation = true;

  /// The signed-in account, or null when signed out.
  AppUser? user;

  /// Badge counts and storage from the latest `GET /v1/me`.
  MeCounts counts = const MeCounts();
  MeStorage storage = const MeStorage();

  void setUser(AppUser? u) {
    user = u;
    if (u != null) role = u.role;
    premium = u?.premium ?? false;
    if (u == null) {
      counts = const MeCounts();
      storage = const MeStorage();
    }
    notifyListeners();
  }

  void setMe(Me me) {
    counts = me.counts;
    storage = me.storage;
    setUser(me.user);
  }

  /// Bell badge (unread notifications), from `GET /v1/notifications/unread-count`.
  void setNotificationCount(int n) {
    final v = n < 0 ? 0 : n;
    if (v == counts.notifications) return;
    counts = MeCounts(unreadChat: counts.unreadChat, notifications: v, newLeads: counts.newLeads, clientRequests: counts.clientRequests);
    notifyListeners();
  }

  /// Chats badge: corrected at once when a chat is read or a message comes in;
  /// `GET /v1/me` has the last word.
  void setUnreadChat(int n) {
    final v = n < 0 ? 0 : n;
    if (v == counts.unreadChat) return;
    counts = MeCounts(unreadChat: v, notifications: counts.notifications, newLeads: counts.newLeads, clientRequests: counts.clientRequests);
    notifyListeners();
  }

  void setRole(Role r) {
    role = r;
    notifyListeners();
  }

  /// May act where only verified advocates can (the signed-out demo may too).
  bool get verifiedAdvocate => role == Role.advocate && (user == null || user!.isVerifiedAdvocate);

  bool get dark => appDark;

  /// Switches the whole app between the light and dark palettes.
  void setDark(bool v) {
    if (v == appDark) return;
    appDark = v;
    notifyListeners();
    repaintForTheme();
  }

  void setPremium(bool v) {
    premium = v;
    notifyListeners();
  }
}
