import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'features/onboarding/welcome_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  runApp(const AdvocateSosApp());
}

class AdvocateSosApp extends StatelessWidget {
  const AdvocateSosApp({super.key, this.home});

  /// Override for screenshot tests.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AdvocateSOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: home ?? const WelcomeScreen(),
    );
  }
}
