/// Build-time settings. Defaults are the Google Cloud project `adv360sos`
/// (client IDs are public, not secrets). Override with `--dart-define`, e.g.
///
///   flutter run --dart-define=API_BASE_URL=https://staging.example.com
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://api.advsos360.com');

  /// Google Cloud **Web** OAuth client ID. The backend checks that the ID
  /// token was issued for it (see the API guide, §4.3).
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID', defaultValue: '88502904003-sntfl506ieueui7g8jh63p560uq4d1de.apps.googleusercontent.com');

  /// Google Cloud **iOS** OAuth client ID (also set as GIDClientID in
  /// ios/Runner/Info.plist). Optional on Android.
  static const googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID', defaultValue: '88502904003-5sq92amccu9elmaej9a02t2mr6i7k076.apps.googleusercontent.com');

  static bool get googleConfigured => googleServerClientId.isNotEmpty;

  /// Where "Contact support" writes to.
  static const supportEmail = 'advosos360@gmail.com';

  static const timeout = Duration(seconds: 20);
}
