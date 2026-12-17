import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/api/endpoints/attest_endpoints.dart';
import 'package:flutter_application_1/config/app_platform.dart';
import 'package:flutter_application_1/config/app_version.dart';
import 'package:flutter_application_1/services/attestation/attest_messages.dart';
import 'package:flutter_application_1/services/attestation/attest_platform.dart';
import 'package:flutter_application_1/services/attestation/attestation.dart';
import 'package:flutter_application_1/services/attestation/client_data.dart';

import 'support/attest_fakes.dart';
import 'support/multipart.dart';

/// What the app does with a phone check, against a server that verifies (or
/// does not) and platforms that give a token (or do not): contract sections
/// 1, 2, 4, 5, 7 and 8.

final List<int> _image = [for (var i = 0; i < 300; i++) i % 251];
const _fields = {
  'lat': '16.054322',
  'lng': '108.202381',
  'accuracy': '12.5',
  'location_age': '3',
  'mocked': 'false',
};
final _subject = AttestSubject.employee(1, server: 'http://test');

late FakeAttestServer server;
late FakePlayIntegrity integrity;
late FakeAppAttest appAttest;
late MemoryKeyStore keys;
late DateTime clock;

AppAttestation _service({
  String? platform = AppPlatform.android,
  Duration tokenTimeout = const Duration(seconds: 12),
}) => AppAttestation(
  api: AttestEndpoints(ApiClient.instance),
  integrity: integrity,
  appAttest: appAttest,
  keys: keys,
  platform: () => platform,
  now: () => clock,
  cloudProjectNumber: 220580536792,
  tokenTimeout: tokenTimeout,
);

/// Sends the check the way the check screen does.
Future<CheckOutcome> _check(AppAttestation service) => service.sendCheck(
  image: _image,
  fields: _fields,
  subject: _subject,
  send: (attest) => Api.attendance.sendMobileCheck(
    image: _image,
    fields: _fields,
    attest: attest,
  ),
);

String _clientData(String challenge) => phoneClientData(
  challenge: challenge,
  imageSha256Hex: sha256Hex(_image),
  fields: _fields,
);

Matcher _refusedWith(String message) => throwsA(
  isA<AttestRefusal>().having((r) => r.message, 'message', message),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppVersion.name = '1.0.6';
    server = FakeAttestServer();
    integrity = FakePlayIntegrity();
    appAttest = FakeAppAttest();
    keys = MemoryKeyStore();
    clock = DateTime(2026, 12, 16, 8);
    ApiClient.instance.httpClient = MockClient(server.handle);
  });

  tearDown(() {
    AppVersion.name = null;
    AppPlatform.debugReset();
    ApiClient.instance.httpClient = http.Client();
  });

  group('a server that verifies nothing gets the check as before', () {
    test('no challenge route (404): sent with nothing added, no Play Integrity', () async {
      final outcome = await _check(_service());

      expect(outcome.recorded, isTrue);
      expect(server.checks, hasLength(1));
      expect(server.checkFields(0), _fields);
      expect(multipartFile(server.checks.single, 'image'), _image);
      expect(integrity.prepares, 0);
      expect(integrity.requests, isEmpty);
    });

    test('a challenge that says android:false: the same', () async {
      server.challenges.add(challengeData('ch-1', android: false));
      await _check(_service());

      expect(server.checkFields(0), _fields);
      expect(integrity.requests, isEmpty);
    });

    test('a build that is neither Android nor iOS asks for no challenge at all', () async {
      server.challenges.add(challengeData('ch-1'));
      await _check(_service(platform: null));

      expect(server.challengeCalls, 0);
      expect(server.checkFields(0), _fields);
    });

    test('the answer "no route" is believed for a while, then asked again', () async {
      final service = _service();
      await _check(service);
      await _check(service);
      expect(server.challengeCalls, 1);

      clock = clock.add(AppAttestation.absentFor);
      await _check(service);
      expect(server.challengeCalls, 2);
    });
  });

  group('Android', () {
    test('the check carries the challenge and a token bound to its client data', () async {
      server.challenges.add(challengeData('ch-1'));
      await _check(_service());

      final sent = server.checkFields(0);
      expect(sent, {
        ..._fields,
        'attest_challenge': 'ch-1',
        'integrity_token': 'token-1',
      });
      expect(integrity.requests, [integrityRequestHash(_clientData('ch-1'))]);
      // The image the hash is of is the image that went up.
      expect(multipartFile(server.checks.single, 'image'), _image);
      expect(integrity.projects, [220580536792]);
    });

    test('prepared ahead by warmUp: the check neither prepares nor asks for a '
        'challenge again', () async {
      server.challenges.add(challengeData('ch-1'));
      final service = _service();
      await service.warmUp(_subject);
      expect(integrity.prepares, 1);
      expect(server.challengeCalls, 1);

      await _check(service);
      await _check(service);
      expect(integrity.prepares, 1);
      expect(server.challengeCalls, 1);
      expect(integrity.requests, hasLength(2));
    });

    test('a challenge with less than a minute left is fetched again first', () async {
      server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
      final service = _service();
      await _check(service);
      clock = clock.add(const Duration(seconds: 541));
      await _check(service);

      expect(server.challengeCalls, 2);
      expect(server.checkFields(1)['attest_challenge'], 'ch-2');
    });

    test('a provider gone stale is prepared again, once, and the token follows', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.requestAnswers.add(
        const AttestPlatformError('INTEGRITY_TOKEN_PROVIDER_INVALID'),
      );
      await _check(_service());

      expect(integrity.forces, [false, true]);
      expect(integrity.requests, hasLength(2));
      expect(server.checkFields(0)['integrity_token'], 'token-2');
    });

    test('no token and the switch off: nothing is sent, the reason is shown and '
        'reported', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.requestAnswers.add(const AttestPlatformError('NETWORK_ERROR'));

      await expectLater(_check(_service()), _refusedWith(AttestText.network));
      await settle();

      expect(server.checks, isEmpty);
      // The challenge route was asked again, for the switch.
      expect(server.challengeCalls, 2);
      expect(server.reports, [
        {'kind': 'token_failed', 'detail': 'NETWORK_ERROR'},
      ]);
      expect(server.reportPaths, ['/attest/failures']);
    });

    test('no token and the switch on: sent without one, saying why, and not '
        'reported', () async {
      server.challenges.addAll([
        challengeData('ch-1'),
        challengeData('ch-1', bypass: true),
      ]);
      integrity.requestAnswers.add(
        const AttestPlatformError('GOOGLE_SERVER_UNAVAILABLE'),
      );

      final outcome = await _check(_service());
      await settle();

      expect(outcome.recorded, isTrue);
      expect(server.checkFields(0), {
        ..._fields,
        'attest_error': 'GOOGLE_SERVER_UNAVAILABLE',
      });
      expect(server.reports, isEmpty);
    });

    test('no Play Store: "Thiết bị không được hỗ trợ xác thực", reported as '
        'unsupported', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.prepareError = const AttestPlatformError('PLAY_STORE_NOT_FOUND');

      await expectLater(_check(_service()), _refusedWith(AttestText.unsupported));
      await settle();
      expect(server.checks, isEmpty);
      expect(server.reports, [
        {'kind': 'unsupported', 'detail': 'PLAY_STORE_NOT_FOUND'},
      ]);
    });

    test('no Play Store under the switch: sent with attest_unsupported=1', () async {
      server.challenges.addAll([
        challengeData('ch-1'),
        challengeData('ch-1', bypass: true),
      ]);
      integrity.prepareError = const AttestPlatformError('PLAY_SERVICES_NOT_FOUND');

      await _check(_service());
      expect(server.checkFields(0), {
        ..._fields,
        'attest_error': 'PLAY_SERVICES_NOT_FOUND',
        'attest_unsupported': '1',
      });
    });

    test('an unclear failure on a device missing Play services counts as unable '
        'to attest', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.prepareError = const AttestPlatformError('API_NOT_AVAILABLE');
      integrity.available = const IntegrityAvailability(
        playStore: true,
        playServices: false,
      );

      await expectLater(_check(_service()), _refusedWith(AttestText.unsupported));
      await settle();
      expect(server.reports.single, {
        'kind': 'unsupported',
        'detail': 'PLAY_SERVICES_NOT_FOUND',
      });
    });

    test('an outdated Google Play asks for an update', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.requestAnswers.add(
        const AttestPlatformError('PLAY_SERVICES_VERSION_OUTDATED'),
      );

      await expectLater(_check(_service()), _refusedWith(AttestText.updatePlay));
      await settle();
      expect(server.reports.single['detail'], 'PLAY_SERVICES_VERSION_OUTDATED');
    });

    test('a token that does not come in time: not sent, reported as "timeout"', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.requestAnswers.add(Completer<String>());

      await expectLater(
        _check(_service(tokenTimeout: const Duration(milliseconds: 50))),
        _refusedWith(AttestText.failed),
      );
      await settle();
      expect(server.checks, isEmpty);
      expect(server.reports.single, {'kind': 'token_failed', 'detail': 'timeout'});
    });

    test('the same failure is reported once, however often it happens', () async {
      server.challenges.add(challengeData('ch-1'));
      integrity.prepareError = const AttestPlatformError('TOO_MANY_REQUESTS');
      final service = _service();

      for (var i = 0; i < 3; i++) {
        await expectLater(_check(service), throwsA(isA<AttestRefusal>()));
      }
      await settle();
      expect(server.reports, hasLength(1));

      clock = clock.add(AppAttestation.reportEvery);
      await expectLater(_check(service), throwsA(isA<AttestRefusal>()));
      await settle();
      expect(server.reports, hasLength(2));
    });

    test('the server cannot be asked for a challenge: nothing sent, not reported', () async {
      server.challenges.add('network');

      await expectLater(_check(_service()), _refusedWith(AttestText.network));
      await settle();
      expect(server.checks, isEmpty);
      expect(server.reports, isEmpty);
    });

    test('...unless its last answer was that it verifies nothing', () async {
      server.challenges.addAll([challengeData('ch-1', android: false), 'network']);
      final service = _service();
      await service.warmUp(_subject);

      await _check(service);
      expect(server.checkFields(0), _fields);
    });
  });

  group('a 428 from the check route', () {
    test('"challenge": a new challenge, a new token, sent once more', () async {
      server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
      server.checkAnswers.addAll([() => refusal('challenge'), recorded]);

      final outcome = await _check(_service());

      expect(outcome.recorded, isTrue);
      expect(server.checks, hasLength(2));
      expect(server.checkFields(1)['attest_challenge'], 'ch-2');
      expect(integrity.requests.last, integrityRequestHash(_clientData('ch-2')));
    });

    test('"challenge" twice: shown, and not sent a third time', () async {
      server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
      server.checkAnswers.add(() => refusal('challenge'));

      await expectLater(_check(_service()), _refusedWith(AttestText.failed));
      expect(server.checks, hasLength(2));
    });

    test('"unsupported": the user\'s sentence, not sent again', () async {
      server.challenges.add(challengeData('ch-1'));
      server.checkAnswers.add(() => refusal('unsupported'));

      await expectLater(_check(_service()), _refusedWith(AttestText.unsupported));
      expect(server.checks, hasLength(1));
    });

    test('"missing" for a token that was sent: the server\'s words, not sent again', () async {
      server.challenges.add(challengeData('ch-1'));
      server.checkAnswers.add(() => refusal('missing'));

      await expectLater(_check(_service()), _refusedWith('Thiếu mã xác thực'));
      expect(server.checks, hasLength(1));
    });

    test('"missing" from a server that said it verified nothing: asked again, '
        'attested, sent once more', () async {
      server.challenges.addAll([
        challengeData('ch-1', android: false),
        challengeData('ch-2'),
      ]);
      server.checkAnswers.addAll([() => refusal('missing'), recorded]);
      final service = _service();
      await service.warmUp(_subject);

      await _check(service);
      expect(server.checks, hasLength(2));
      expect(server.checkFields(0), _fields);
      expect(server.checkFields(1)['attest_challenge'], 'ch-2');
      expect(server.checkFields(1)['integrity_token'], isNotNull);
    });

    test('any other refusal is the screen\'s to handle, as before', () async {
      server.challenges.add(challengeData('ch-1'));
      server.checkAnswers.add(
        () => jsonResponse({'ok': false, 'error': 'face not recognised'}, status: 422),
      );

      await expectLater(
        _check(_service()),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 422)),
      );
      expect(server.checks, hasLength(1));
    });

    test('the reason of a 428 is read into the exception', () async {
      server.checkAnswers.add(() => refusal('session'));
      await expectLater(
        Api.attendance.stationCheck(bytes: const [1]),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isAttestRefusal, 'isAttestRefusal', isTrue)
              .having((e) => e.attest, 'attest', 'session'),
        ),
      );
    });
  });

  group('iOS', () {
    setUp(() => AppPlatform.debugOverride(AppPlatform.ios));

    test('after sign-in a key is made, attested over the challenge, registered and '
        'kept', () async {
      server.challenges.add(challengeData('ch-1'));
      await _service(platform: AppPlatform.ios).warmUp(_subject);

      expect(appAttest.keys, 1);
      expect(appAttest.attested.single.$1, 'key-1');
      expect(appAttest.attested.single.$2, keyAttestationHash('ch-1'));
      expect(server.registeredKeys.single, {
        'key_id': 'key-1',
        'attestation': 'attestation-of-key-1',
        'challenge': 'ch-1',
      });
      expect(keys.values, {_subject.keyStorageKey: 'key-1'});
      expect(server.log, contains('POST /attest/ios/keys'));
    });

    test('a check carries the key id and an assertion over its client data', () async {
      server.challenges.add(challengeData('ch-1'));
      keys.values[_subject.keyStorageKey] = 'key-7';

      await _check(_service(platform: AppPlatform.ios));

      expect(appAttest.keys, 0);
      expect(appAttest.asserted.single.$1, 'key-7');
      expect(
        appAttest.asserted.single.$2,
        assertionClientDataHash(_clientData('ch-1')),
      );
      expect(server.checkFields(0), {
        ..._fields,
        'attest_challenge': 'ch-1',
        'attest_key_id': 'key-7',
        'attest_assertion': 'assertion-by-key-7-1',
      });
    });

    test('"register": the key is forgotten, a new one registered, sent once more', () async {
      server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
      keys.values[_subject.keyStorageKey] = 'key-old';
      server.checkAnswers.addAll([() => refusal('register'), recorded]);

      await _check(_service(platform: AppPlatform.ios));

      expect(server.checks, hasLength(2));
      expect(server.registeredKeys.single['key_id'], 'key-1');
      expect(server.checkFields(1)['attest_key_id'], 'key-1');
      expect(keys.values[_subject.keyStorageKey], 'key-1');
    });

    test('a key the device no longer has is replaced, once', () async {
      server.challenges.add(challengeData('ch-1'));
      keys.values[_subject.keyStorageKey] = 'key-old';
      appAttest.assertionAnswers.add(const AttestPlatformError('invalidKey'));

      await _check(_service(platform: AppPlatform.ios));

      expect(appAttest.asserted.map((a) => a.$1), ['key-old', 'key-1']);
      expect(server.checkFields(0)['attest_key_id'], 'key-1');
    });

    test('App Attest not supported: refused with the user\'s sentence, reported', () async {
      server.challenges.add(challengeData('ch-1'));
      appAttest.supported = false;

      await expectLater(
        _check(_service(platform: AppPlatform.ios)),
        _refusedWith(AttestText.unsupported),
      );
      await settle();
      expect(server.checks, isEmpty);
      expect(server.reports.single, {
        'kind': 'unsupported',
        'detail': 'featureUnsupported',
      });
    });

    test('a stale challenge at registration: one more try with a new one and a new '
        'key', () async {
      server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
      server.keyAnswers.addAll([
        () => refusal('challenge'),
        () => jsonResponse({
          'ok': true,
          'data': {'registered': true},
        }),
      ]);

      await _service(platform: AppPlatform.ios).warmUp(_subject);

      expect(server.registeredKeys.map((k) => k['key_id']), ['key-1', 'key-2']);
      expect(server.registeredKeys.last['challenge'], 'ch-2');
      expect(appAttest.attested.last.$2, keyAttestationHash('ch-2'));
      expect(keys.values[_subject.keyStorageKey], 'key-2');
    });

    test('an attestation the server finds invalid (422): reported, and not tried '
        'again on every check', () async {
      server.challenges.add(challengeData('ch-1'));
      server.keyAnswers.add(
        () => jsonResponse({
          'ok': false,
          'error': 'invalid attestation',
          'attest': 'attestation',
        }, status: 422),
      );
      final service = _service(platform: AppPlatform.ios);

      await service.warmUp(_subject);
      await settle();
      expect(server.reports.single, {
        'kind': 'register_failed',
        'detail': 'attestation',
      });

      await expectLater(_check(service), throwsA(isA<AttestRefusal>()));
      expect(server.registeredKeys, hasLength(1));
      expect(server.checks, isEmpty);
    });

    test('Apple unreachable while attesting the key: reported as register_failed', () async {
      server.challenges.add(challengeData('ch-1'));
      appAttest.attestError = const AttestPlatformError('serverUnavailable');

      await _service(platform: AppPlatform.ios).warmUp(_subject);
      await settle();
      expect(server.reports.single, {
        'kind': 'register_failed',
        'detail': 'serverUnavailable',
      });
      expect(keys.values, isEmpty);
    });
  });

  group('the subject', () {
    test('keys are kept per server and per employee or kiosk', () {
      expect(
        AttestSubject.employee(1, server: 'http://a').keyStorageKey,
        'fa_attest_key|http://a|employee:1',
      );
      expect(
        AttestSubject.station('STATION-01', server: 'http://a').keyStorageKey,
        'fa_attest_key|http://a|device:STATION-01',
      );
      expect(
        AttestSubject.employee(1, server: 'http://a'),
        AttestSubject.employee(1, server: 'http://a'),
      );
      expect(
        AttestSubject.employee(1, server: 'http://a'),
        isNot(AttestSubject.employee(1, server: 'http://b')),
      );
    });
  });

  group('X-App-Platform, on every kind of request', () {
    late List<http.BaseRequest> seen;

    setUp(() {
      seen = [];
      ApiClient.instance.httpClient = MockClient((request) async {
        seen.add(request);
        if (request.url.path.endsWith('/photo')) {
          return http.Response.bytes([0xFF, 0xD8, 0xFF], 200);
        }
        return http.Response(
          jsonEncode({'ok': true, 'data': <String, dynamic>{}}),
          200,
        );
      });
    });

    Future<void> everyKind() async {
      final client = ApiClient.instance;
      await client.get('/checks');
      await client.post('/login', body: {'login': 'x'});
      await client.postForm('/attest/station/session', fields: {'a': 'b'});
      await client.patch('/me', body: {'phone': '1'});
      await client.delete('/groups/1');
      await client.getImage('/checks/1/photo');
      await Api.attendance.sendMobileCheck(image: const [1, 2, 3], fields: const {});
      await Api.attendance.stationCheck(bytes: const [1, 2, 3], session: 's-1');
    }

    test('android', () async {
      AppPlatform.debugOverride(AppPlatform.android);
      await everyKind();
      expect(seen, hasLength(8));
      for (final request in seen) {
        expect(
          request.headers['X-App-Platform'],
          'android',
          reason: '${request.method} ${request.url.path}',
        );
        expect(request.headers['X-App-Version'], '1.0.6');
      }
      expect(seen[2].headers['content-type'], startsWith('application/x-www-form-urlencoded'));
      expect(seen[6].headers['content-type'], startsWith('multipart/form-data'));
      // The kiosk's frame carries its session, beside the station headers.
      expect(seen[7].headers['X-Station-Session'], 's-1');
      expect(ApiClient.instance.imageHeaders['X-App-Platform'], 'android');
    });

    test('ios', () async {
      AppPlatform.debugOverride(AppPlatform.ios);
      await everyKind();
      for (final request in seen) {
        expect(request.headers['X-App-Platform'], 'ios');
      }
      expect(ApiClient.instance.imageHeaders['X-App-Platform'], 'ios');
    });

    test('neither: left out, not made up', () async {
      AppPlatform.debugOverride(null);
      await everyKind();
      for (final request in seen) {
        expect(request.headers.containsKey('X-App-Platform'), isFalse);
      }
      expect(seen[7].headers.containsKey('X-Station-Session'), isTrue);
    });

    test('a frame without a session sends no session header', () async {
      await Api.attendance.stationCheck(bytes: const [1]);
      expect(seen.single.headers.containsKey('X-Station-Session'), isFalse);
    });
  });
}
