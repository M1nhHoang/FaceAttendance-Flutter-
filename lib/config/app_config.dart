/// App configuration.
///
/// The server address is a build-time constant. It used to be editable from a
/// screen in the app, with the chosen value cached in SharedPreferences and the
/// whole app held behind a "have you configured a server yet?" gate on first
/// launch. That is gone: the address is fixed per build, so an employee cannot
/// point the app at the wrong host, and a fresh install opens on the login
/// screen instead of asking for an IP and a port.
///
/// To point a build somewhere else, change [productionServer] / [devServer]
/// here, or pass `--dart-define=SERVER_URL=...` at build time.
abstract final class AppConfig {
  /// Overrides both constants below when supplied at build time:
  /// `flutter build apk --dart-define=SERVER_URL=https://faceai.example.com`
  static const String _override = String.fromEnvironment('SERVER_URL');

  static const String productionServer = 'http://171.244.41.218:5000';
  static const String devServer = 'http://171.244.41.218:5000';

  static String get serverUrl {
    if (_override.isNotEmpty) return _override;
    const isProduction = bool.fromEnvironment('dart.vm.product');
    return isProduction ? productionServer : devServer;
  }

  /// API v1 base URL. The path is `/api/v1` on the v2 schema server too -- the
  /// version in the URL is the HTTP contract's, not the database schema's.
  static String get apiBaseUrl => '$serverUrl/api/v1';

  static String get apiRoot => serverUrl;

  static const String appName = 'AZ Vision';
  static const String appVersion = '1.0.0';

  /// True only in a debug build.
  static bool get isDebugMode {
    var inDebugMode = false;
    assert(inDebugMode = true);
    return inDebugMode;
  }
}
