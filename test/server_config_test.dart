import 'package:flutter_application_1/config/app_config.dart';
import 'package:flutter_application_1/config/server_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The server address is a device-local setting again, and the two ends of it are
/// worth pinning: what an operator's typing composes into, and what the app falls
/// back to when nothing was ever saved.
///
/// The address field is forgiving on purpose -- an installer reading an address
/// off a note types it three different ways -- so most of these are about the
/// forms that must all mean the same thing.
void main() {
  group('composing an address', () {
    test('a bare host takes http and the port from its own field', () {
      expect(
        ServerConfig.compose(host: '171.244.41.218', port: '5000'),
        'http://171.244.41.218:5000',
      );
    });

    test('a pasted URL is accepted, not doubled up', () {
      // The three ways the same address arrives from a note, a chat message and
      // a browser's address bar.
      expect(
        ServerConfig.compose(host: 'http://171.244.41.218', port: '5000'),
        'http://171.244.41.218:5000',
      );
      expect(
        ServerConfig.compose(host: 'http://171.244.41.218:5000', port: '5000'),
        'http://171.244.41.218:5000',
      );
      expect(
        ServerConfig.compose(host: 'http://171.244.41.218:5000/', port: '5000'),
        'http://171.244.41.218:5000',
      );
    });

    test('the port field wins over a port buried in the address', () {
      // Otherwise a value typed in a box labelled "Cổng" would lose to one the
      // operator may not even realise is still there.
      expect(
        ServerConfig.compose(host: '171.244.41.218:8080', port: '5000'),
        'http://171.244.41.218:5000',
      );
    });

    test('https survives, so a server behind TLS stays reachable', () {
      expect(
        ServerConfig.compose(host: 'https://faceai.example.com', port: '443'),
        'https://faceai.example.com:443',
      );
    });

    test('a hostname is not mangled into an IP-shaped thing', () {
      expect(
        ServerConfig.compose(host: 'faceai.example.com', port: '5000'),
        'http://faceai.example.com:5000',
      );
    });

    test('surrounding whitespace is dropped', () {
      expect(
        ServerConfig.compose(host: '  171.244.41.218  ', port: ' 5000 '),
        'http://171.244.41.218:5000',
      );
    });

    test('a trailing path is dropped rather than kept as a base', () {
      // '/api/v1' is appended by AppConfig; leaving it here would produce
      // '/api/v1/api/v1' and 404 every route.
      expect(
        ServerConfig.compose(host: '171.244.41.218/api/v1', port: '5000'),
        'http://171.244.41.218:5000',
      );
    });
  });

  group('splitting an address back into the form', () {
    test('a stored URL reopens as the two fields that made it', () {
      final parts = ServerConfig.split('http://171.244.41.218:5000');
      expect(parts.host, '171.244.41.218');
      expect(parts.port, '5000');
    });

    test('https is shown, not silently downgraded on the next save', () {
      final parts = ServerConfig.split('https://faceai.example.com:443');
      expect(parts.host, 'https://faceai.example.com');
      expect(parts.port, '443');
    });

    test('a value that will not parse is still shown to the operator', () {
      // Hiding it would leave them unable to see what needs correcting.
      final parts = ServerConfig.split('not a url');
      expect(parts.host, 'not a url');
    });

    test('compose and split round-trip', () {
      const original = 'http://10.0.0.7:8000';
      final parts = ServerConfig.split(original);
      expect(
        ServerConfig.compose(host: parts.host, port: parts.port),
        original,
      );
    });
  });

  group('what the app actually talks to', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('with nothing saved, the build-time default is in force', () async {
      await ServerConfig.instance.restore();

      expect(ServerConfig.instance.isOverridden, isFalse);
      expect(AppConfig.serverUrl, AppConfig.defaultServerUrl);
      expect(AppConfig.apiBaseUrl, '${AppConfig.defaultServerUrl}/api/v1');
    });

    test('a saved address is what every request is built from', () async {
      await ServerConfig.instance.save('http://10.0.0.7:8000');

      expect(ServerConfig.instance.isOverridden, isTrue);
      expect(AppConfig.serverUrl, 'http://10.0.0.7:8000');
      // The one that matters: ApiClient reads this, so the override has to reach
      // it without any screen passing the value along.
      expect(AppConfig.apiBaseUrl, 'http://10.0.0.7:8000/api/v1');
    });

    test('an override survives a restart', () async {
      await ServerConfig.instance.save('http://10.0.0.7:8000');
      await ServerConfig.instance.restore();

      expect(AppConfig.serverUrl, 'http://10.0.0.7:8000');
    });

    test('resetting returns to the default', () async {
      await ServerConfig.instance.save('http://10.0.0.7:8000');
      await ServerConfig.instance.reset();

      expect(ServerConfig.instance.isOverridden, isFalse);
      expect(AppConfig.serverUrl, AppConfig.defaultServerUrl);
    });

    test('a blank stored value falls back instead of composing a broken URL',
        () async {
      // '' would otherwise become the base of every request and fail as a
      // network error rather than as the misconfiguration it is.
      SharedPreferences.setMockInitialValues({'fa_server_url': '   '});
      await ServerConfig.instance.restore();

      expect(ServerConfig.instance.isOverridden, isFalse);
      expect(AppConfig.serverUrl, AppConfig.defaultServerUrl);
    });
  });

  // Since 1.0.6 the company's own server is HTTPS at a name, and its old
  // clear-text address closes once every install has moved: a phone that kept
  // the old one would send passwords and faces unencrypted until then, and
  // stop working after.
  group('the company server moved to HTTPS', () {
    const https = 'https://chamcong.azvision.ai';

    test('the build default is the HTTPS address', () {
      expect(AppConfig.productionServer, https);
    });

    test('every old way of writing it means the HTTPS address', () {
      for (final old in [
        'http://171.244.41.218:5000',
        'http://171.244.41.218',
        ' 171.244.41.218:5000 ',
        'https://171.244.41.218',
        'http://chamcong.azvision.ai:5000',
        'http://CHAMCONG.azvision.ai',
        'https://chamcong.azvision.ai:443',
      ]) {
        expect(ServerConfig.canonical(old), https, reason: old);
      }
    });

    test('another company\'s server keeps its address, plain HTTP included', () {
      expect(ServerConfig.canonical('http://192.168.1.10:5000'),
          'http://192.168.1.10:5000');
      expect(ServerConfig.canonical('http://171.244.41.219:5000'),
          'http://171.244.41.219:5000');
      expect(ServerConfig.canonical('https://chamcong.other.vn'),
          'https://chamcong.other.vn');
    });

    test('typing the old IP on the server screen saves the HTTPS address',
        () async {
      SharedPreferences.setMockInitialValues({});
      await ServerConfig.instance.save(
          ServerConfig.compose(host: '171.244.41.218', port: '5000'));
      expect(AppConfig.serverUrl, https);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fa_server_url'), https);
    });

    test('an install that saved the old address is moved on restart', () async {
      SharedPreferences.setMockInitialValues(
          {'fa_server_url': 'http://171.244.41.218:5000'});
      await ServerConfig.instance.restore();
      expect(AppConfig.serverUrl, https);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fa_server_url'), https);
    });

    test('an install that saved another server keeps it on restart', () async {
      SharedPreferences.setMockInitialValues(
          {'fa_server_url': 'http://10.0.0.7:8000'});
      await ServerConfig.instance.restore();
      expect(AppConfig.serverUrl, 'http://10.0.0.7:8000');
    });

    test('port 443 without a scheme means https', () {
      expect(ServerConfig.compose(host: 'cham.example.vn', port: '443'),
          'https://cham.example.vn:443');
      expect(ServerConfig.compose(host: 'http://cham.example.vn', port: '443'),
          'http://cham.example.vn:443');
    });
  });
}
