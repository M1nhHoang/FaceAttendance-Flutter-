import 'server_config.dart';

/// App configuration.
///
/// The server address has two layers. [defaultServerUrl] is the build-time
/// constant: what a fresh install talks to, so the app opens on the login screen
/// instead of asking for an IP and a port before it can do anything. On top of it
/// [ServerConfig] holds an optional per-installation override, entered on the
/// "Cấu hình máy chủ" screen and stored on the device.
///
/// [serverUrl] is the one every request is built from and resolves both. Nothing
/// outside this file should read the constants directly -- doing so would send
/// that one request to the compiled-in host while the rest of the app follows the
/// operator's setting.
///
/// To change what a build ships with, edit [productionServer] / [devServer] here,
/// or pass `--dart-define=SERVER_URL=...` at build time.
abstract final class AppConfig {
  /// Overrides both constants below when supplied at build time:
  /// `flutter build apk --dart-define=SERVER_URL=https://faceai.example.com`
  static const String _override = String.fromEnvironment('SERVER_URL');

  /// The company's own server: nginx with a Let's Encrypt certificate in front
  /// of the app on 171.244.41.218, since 1.0.6 (2026-12-17). Before that the
  /// app talked to it in clear text at http://171.244.41.218:5000.
  static const String productionServer = 'https://chamcong.azvision.ai';
  static const String devServer = 'https://chamcong.azvision.ai';

  /// Every way the company's own server has been written: its bare IP from
  /// before it had a name, and the name itself. An address with one of these
  /// hosts, whatever its scheme and port, means [productionServer]
  /// (`ServerConfig.canonical`).
  static const Set<String> companyServerHosts = {
    '171.244.41.218',
    'chamcong.azvision.ai',
  };

  /// What this build was compiled to talk to, before any device-local setting.
  /// Also what "Khôi phục mặc định" restores to.
  static String get defaultServerUrl {
    if (_override.isNotEmpty) return _override;
    const isProduction = bool.fromEnvironment('dart.vm.product');
    return isProduction ? productionServer : devServer;
  }

  /// The address in force: the device's override when set, else the default.
  static String get serverUrl => ServerConfig.instance.serverUrl;

  /// API v1 base URL. The path is `/api/v1` on the v2 schema server too -- the
  /// version in the URL is the HTTP contract's, not the database schema's.
  static String get apiBaseUrl => '$serverUrl/api/v1';

  static String get apiRoot => serverUrl;

  static const String appName = 'AZ Vision';

  /// The Google Cloud project Play Integrity issues this app's tokens for:
  /// `attendance-dee0e`, the company's own project, which is linked to the app
  /// in Play Console. The server decodes the tokens with a service account of
  /// the same project. Override at build time with
  /// `--dart-define=PLAY_CLOUD_PROJECT_NUMBER=...`.
  static const int playCloudProjectNumber = int.fromEnvironment(
    'PLAY_CLOUD_PROJECT_NUMBER',
    defaultValue: 220580536792,
  );

  // The version is not a constant here: it is read from the installed package
  // at start. See `AppVersion`.

  /// True only in a debug build.
  static bool get isDebugMode {
    var inDebugMode = false;
    assert(inDebugMode = true);
    return inDebugMode;
  }
}
