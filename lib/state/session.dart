import 'package:flutter/foundation.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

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

  void setRole(Role r) {
    role = r;
    notifyListeners();
  }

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
