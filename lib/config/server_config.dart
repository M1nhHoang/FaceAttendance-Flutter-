import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// The server address, overridable on the device.
///
/// The address is a build-time constant by default -- see [AppConfig] -- and this
/// holds the per-installation override on top of it. An installation that never
/// visits the configuration screen keeps the compiled-in default, so a fresh
/// install still opens on the login screen rather than on a form.
///
/// Why the override exists at all: one APK is handed to sites that do not share a
/// server, and the address of a self-hosted box is not knowable at build time. The
/// alternative is a separate build per site, which is what a build-time constant
/// forces.
///
/// It is read synchronously through [AppConfig.serverUrl] on every request, so
/// [restore] has to complete before the first one -- `Api.bootstrap()` awaits it.
///
/// Note the reach of this setting: it decides which host receives an employee's
/// password on the next sign-in. That is why the screen behind it is worded for an
/// installer, and why it is offered inside the app only to the roles that manage
/// devices.
class ServerConfig {
  ServerConfig._();

  static final ServerConfig instance = ServerConfig._();

  static const _keyServerUrl = 'fa_server_url';

  String? _override;

  /// The address every request is built from: the stored override when there is
  /// one, otherwise whatever this build was compiled with.
  String get serverUrl => _override ?? AppConfig.defaultServerUrl;

  /// This installation has been pointed somewhere other than the default. Used to
  /// tell the operator which of the two they are looking at -- the addresses may
  /// well be equal, and then the distinction is invisible without this.
  bool get isOverridden => _override != null;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyServerUrl)?.trim();
    // An empty string would compose into "http://:5000" and fail every request
    // with a message about the network rather than about the setting.
    if (saved == null || saved.isEmpty) {
      _override = null;
      return;
    }
    // Saved by hand before the company's server moved to HTTPS (a kiosk set up
    // from a note, say): moved with it, and stored so, once.
    final current = canonical(saved);
    if (current != saved) await prefs.setString(_keyServerUrl, current);
    _override = current;
  }

  Future<void> save(String url) async {
    final cleaned = canonical(url);
    _override = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyServerUrl, cleaned);
  }

  /// Forget the override and fall back to the compiled-in address.
  Future<void> reset() async {
    _override = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyServerUrl);
  }

  /// [url], or [AppConfig.productionServer] when it is the company's own server
  /// written any other way: its old bare IP, or its name with another scheme or
  /// port ([AppConfig.companyServerHosts]). That server answers in clear text
  /// on port 5000 only until every install has moved to HTTPS, and a phone that
  /// kept its old address would go on sending passwords and faces unencrypted
  /// until then, and stop working after. Any other server, such as another
  /// company's reached by IP over plain HTTP, is left as it is.
  static String canonical(String url) {
    final cleaned = url.trim();
    // A bare "host:port" has no scheme, and Uri reads no host out of it.
    final host = Uri.tryParse(
      cleaned.contains('://') ? cleaned : 'http://$cleaned',
    )?.host.toLowerCase();
    return host != null && AppConfig.companyServerHosts.contains(host)
        ? AppConfig.productionServer
        : cleaned;
  }

  /// Compose a base URL from the two fields the form collects.
  ///
  /// The address field is treated as forgiving input: an operator reading an
  /// address off a note types `171.244.41.218`, `http://171.244.41.218:5000` or
  /// `171.244.41.218:5000/` with equal likelihood, and all three have to mean the
  /// same thing. Scheme, trailing path and an embedded port are stripped; the port
  /// field is the single source for the port, because a value typed in a box
  /// labelled "Cổng" losing to one buried in the other field would be indefensible.
  static String compose({required String host, required String port}) {
    var h = host.trim();

    var scheme = 'http';
    if (h.startsWith('https://')) {
      scheme = 'https';
      h = h.substring('https://'.length);
    } else if (h.startsWith('http://')) {
      h = h.substring('http://'.length);
    } else if (port.trim() == '443') {
      // 443 is the HTTPS port: nobody typing it means plain HTTP there.
      scheme = 'https';
    }

    final slash = h.indexOf('/');
    if (slash >= 0) h = h.substring(0, slash);

    // Only a numeric tail is a port. Guarding on digits keeps this from eating the
    // last group of an IPv6 literal, which is all colons.
    final colon = h.lastIndexOf(':');
    if (colon >= 0 && _isDigits(h.substring(colon + 1))) {
      h = h.substring(0, colon);
    }

    return '$scheme://$h:${port.trim()}';
  }

  /// Split a stored base URL back into the two fields, so re-opening the screen
  /// shows the address the app is actually running on rather than an empty form.
  ///
  /// Falls back to putting the whole string in the address field: a value that
  /// cannot be parsed is still the value in use, and hiding it would leave the
  /// operator unable to see what to correct.
  static ({String host, String port}) split(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) {
      return (host: url, port: '');
    }
    final host = uri.scheme == 'https' ? 'https://${uri.host}' : uri.host;
    // `uri.port`, not `uri.hasPort`: Uri normalises a scheme's default port out of
    // the string, so `https://host:443` parses with hasPort false and would reopen
    // the form with an empty port box that then refuses to save. `port` gives the
    // effective one -- 443 for https, 80 for http -- and 0 only for a scheme it
    // has no default for.
    return (host: host, port: uri.port == 0 ? '' : '${uri.port}');
  }

  static bool _isDigits(String value) =>
      value.isNotEmpty && int.tryParse(value) != null;
}
