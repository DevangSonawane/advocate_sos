import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'data/api/auth_service.dart';
import 'features/onboarding/auth_flow.dart';
import 'features/onboarding/welcome_screen.dart';
import 'state/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  // A session that can't be renewed (e.g. reset elsewhere) returns to Welcome.
  AuthService.instance.onSessionEnded = () => navigatorKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
  runApp(const AdvocateSosApp());
}

final navigatorKey = GlobalKey<NavigatorState>();

class AdvocateSosApp extends StatelessWidget {
  const AdvocateSosApp({super.key, this.home});

  /// Override for screenshot tests.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) => MaterialApp(
        title: 'Advo360',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.current,
        themeAnimationDuration: Duration.zero,
        home: home ?? const AuthGate(),
      ),
    );
  }
}
