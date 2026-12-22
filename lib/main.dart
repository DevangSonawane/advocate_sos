import 'dart:async';

import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'data/api/auth_service.dart';
import 'data/api/me_service.dart';
import 'features/onboarding/auth_flow.dart';
import 'features/onboarding/suspended_screen.dart';
import 'features/onboarding/welcome_screen.dart';
import 'services/live_updates.dart';
import 'services/places_service.dart';
import 'services/push_service.dart';
import 'state/nav.dart';
import 'state/session.dart';

export 'state/nav.dart' show navigatorKey;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase push (guide M9 §1). Never blocks the app if it fails.
  await PushService.instance.init();
  // Google Maps key and app identity, from the native side.
  await PlacesService.instance.init();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  // A session that ends (reset or signed out elsewhere)
  // returns to Welcome and says why.
  AuthService.instance.onSessionEnded = (message) {
    navigatorKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
    final ctx = navigatorKey.currentContext;
    if (ctx != null) showToast(ctx, message ?? 'Your session has ended. Please sign in again.', icon: LucideIcons.logOut);
  };
  AuthService.instance.onSuspended = (reason, account) {
    final nav = navigatorKey.currentState;
    if (nav != null) openSuspended(nav, reason, account);
  };
  await _preloadEmblem();
  runApp(const AdvocateSosApp());
}

/// Decodes the emblem while the native splash is still up, so the first
/// Flutter frame already shows it and the hand-over has no blank flash.
Future<void> _preloadEmblem() {
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  const AssetImage('assets/images/monogram.png')
      .resolve(ImageConfiguration.empty)
      .addListener(ImageStreamListener((_, _) => finish(), onError: (_, _) => finish()));
  return done.future.timeout(const Duration(seconds: 1), onTimeout: () {});
}

class AdvocateSosApp extends StatefulWidget {
  const AdvocateSosApp({super.key, this.home});

  /// Override for screenshot tests.
  final Widget? home;

  @override
  State<AdvocateSosApp> createState() => _AdvocateSosAppState();
}

class _AdvocateSosAppState extends State<AdvocateSosApp> {
  late final Widget _home = widget.home ?? const AuthGate();
  bool _dark = appDark;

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
  void initState() {
    super.initState();
    Session.instance.addListener(_onSession);
  }

  void _onSession() {
    if (_dark != appDark && mounted) {
      setState(() => _dark = appDark);
    }
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSession);
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Advo360',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      home: _home,
    );
  }
}
