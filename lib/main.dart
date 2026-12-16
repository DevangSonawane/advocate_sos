import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'data/api/auth_service.dart';
import 'data/api/me_service.dart';
import 'features/onboarding/auth_flow.dart';
import 'features/onboarding/welcome_screen.dart';
import 'services/live_updates.dart';
import 'services/push_service.dart';
import 'state/nav.dart';
import 'state/session.dart';

export 'state/nav.dart' show navigatorKey;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase push (guide M9 §1). Never blocks the app if it fails.
  await PushService.instance.init();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  // A session that ends (reset or signed out elsewhere, advocate suspended)
  // returns to Welcome and says why.
  AuthService.instance.onSessionEnded = (message) {
    navigatorKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
    final ctx = navigatorKey.currentContext;
    if (ctx != null) showToast(ctx, message ?? 'Your session has ended. Please sign in again.', icon: LucideIcons.logOut);
  };
  runApp(const AdvocateSosApp());
}

class AdvocateSosApp extends StatefulWidget {
  const AdvocateSosApp({super.key, this.home});

  /// Override for screenshot tests.
  final Widget? home;

  @override
  State<AdvocateSosApp> createState() => _AdvocateSosAppState();
}

class _AdvocateSosAppState extends State<AdvocateSosApp> {
  // Foreground: re-read GET /v1/me, the bell badge and the push token, and
  // connect the socket. Background: disconnect it; push covers that.
  late final _life = AppLifecycleListener(
    onResume: () {
      MeService.instance.refreshQuietly();
      resumeLiveUpdates();
    },
    onPause: pauseLiveUpdates,
  );

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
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
