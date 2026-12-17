import 'dart:async';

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
import 'package:flutter_application_1/services/attestation/station_attestation.dart';

import 'support/attest_fakes.dart';

/// The kiosk's attestation session (contract section 6): opened when the kiosk
/// opens, renewed two minutes before it ends, renewed again when a frame is
/// refused for it, and, while none can be had, a panel and a retry every 30
/// seconds, or frames without one under the emergency switch.

final _kiosk = AttestSubject.station('STATION-01', server: 'http://test');

late FakeAttestServer server;
late FakePlayIntegrity integrity;
late FakeAppAttest appAttest;
late DateTime clock;

/// The timers the keeper asked for, newest last; [fire] runs the newest.
class _Timers {
  final List<(Duration, void Function())> asked = [];
  final List<_FakeTimer> made = [];

  Timer start(Duration after, void Function() run) {
    asked.add((after, run));
    final timer = _FakeTimer(run);
    made.add(timer);
    return timer;
  }

  Duration get lastDelay => asked.last.$1;

  bool get lastIsActive => made.isNotEmpty && made.last.isActive;

  /// Runs the newest timer, as if its time had come.
  Future<void> fire() async {
    made.last.fire();
    await settle();
  }
}

class _FakeTimer implements Timer {
  _FakeTimer(this._run);

  final void Function() _run;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    _run();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

late _Timers _timers;

StationAttestation _keeper({String platform = AppPlatform.android}) =>
    StationAttestation(
      attestation: AppAttestation(
        api: AttestEndpoints(ApiClient.instance),
        integrity: integrity,
        appAttest: appAttest,
        keys: MemoryKeyStore(),
        platform: () => platform,
        now: () => clock,
        cloudProjectNumber: 220580536792,
      ),
      subject: () => _kiosk,
      now: () => clock,
      timer: _timers.start,
    );

Future<StationAttestation> _started({
  String platform = AppPlatform.android,
}) async {
  final keeper = _keeper(platform: platform);
  addTearDown(keeper.dispose);
  keeper.start();
  await settle();
  return keeper;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppVersion.name = '1.0.6';
    AppPlatform.debugOverride(AppPlatform.android);
    server = FakeAttestServer();
    integrity = FakePlayIntegrity();
    appAttest = FakeAppAttest();
    clock = DateTime(2026, 12, 16, 7, 30);
    _timers = _Timers();
    ApiClient.instance.httpClient = MockClient(server.handle);
  });

  tearDown(() {
    AppVersion.name = null;
    AppPlatform.debugReset();
    ApiClient.instance.httpClient = http.Client();
  });

  test('starting: frames wait for the first answer', () {
    final keeper = _keeper();
    addTearDown(keeper.dispose);
    expect(keeper.state, StationAttestState.starting);
    expect(keeper.blocksChecks, isTrue);
    expect(keeper.message, isNull);
  });

  test('opens a session with a token over the station\'s client data', () async {
    server.challenges.add(challengeData('ch-1'));
    final keeper = await _started();

    expect(keeper.state, StationAttestState.ready);
    expect(keeper.blocksChecks, isFalse);
    expect(keeper.session, 'sess-1');
    expect(server.challengeRequests.single.url.path, endsWith('/attest/station/challenge'));
    expect(server.sessionForms.single, {
      'attest_challenge': 'ch-1',
      'integrity_token': 'token-1',
    });
    expect(integrity.requests.single, integrityRequestHash(
      stationClientData(challenge: 'ch-1', deviceCode: 'STATION-01'),
    ));
    expect(
      server.sessionRequests.single.headers['content-type'],
      startsWith('application/x-www-form-urlencoded'),
    );
  });

  test('renews two minutes before the session ends', () async {
    server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
    final keeper = await _started();
    expect(_timers.lastDelay, const Duration(seconds: 900 - 120));

    clock = clock.add(const Duration(seconds: 780));
    await _timers.fire();
    expect(keeper.session, 'sess-2');
    expect(server.sessionForms.last['attest_challenge'], 'ch-2');
  });

  test('a session that has run out is not sent', () async {
    server.challenges.add(challengeData('ch-1'));
    final keeper = await _started();
    clock = clock.add(const Duration(seconds: 900));
    expect(keeper.session, isNull);
  });

  test('a frame refused for its session: a new session, and the frame may go again', () async {
    server.challenges.add(challengeData('ch-1'));
    final keeper = await _started();

    expect(await keeper.renew(), isTrue);
    expect(keeper.session, 'sess-2');
    expect(server.sessionForms, hasLength(2));
  });

  test('refused again after a new session: the kiosk stops and tries later', () async {
    server.challenges.add(challengeData('ch-1'));
    final keeper = await _started();

    keeper.refusedAgain();
    expect(keeper.state, StationAttestState.failed);
    expect(keeper.blocksChecks, isTrue);
    expect(keeper.message, AttestText.kioskFailed);
    expect(_timers.lastDelay, const Duration(seconds: 30));
  });

  test('the server cannot reach Google (503): the panel says so, retries in 30 '
      'seconds, and reports it', () async {
    server.challenges.add(challengeData('ch-1'));
    server.sessionAnswers.addAll([
      () => refusal('google', status: 503),
      () => jsonResponse({
        'ok': true,
        'data': {'session': 'sess-ok', 'expires_in': 900},
      }),
    ]);
    final keeper = await _started();

    expect(keeper.state, StationAttestState.failed);
    expect(keeper.message, AttestText.kioskGoogle);
    expect(_timers.lastDelay, const Duration(seconds: 30));
    expect(server.reports.single, {'kind': 'session_failed', 'detail': 'google'});
    expect(server.reportPaths.single, '/attest/station/failures');

    await _timers.fire();
    expect(keeper.state, StationAttestState.ready);
    expect(keeper.session, 'sess-ok');
    expect(keeper.message, isNull);
  });

  test('no token and the switch off: failed with the cause, and reported', () async {
    server.challenges.add(challengeData('ch-1'));
    integrity.prepareError = const AttestPlatformError('NETWORK_ERROR');
    final keeper = await _started();

    expect(keeper.state, StationAttestState.failed);
    expect(keeper.message, AttestText.kioskNetwork);
    expect(server.sessionForms, isEmpty);
    expect(server.reports.single, {
      'kind': 'session_failed',
      'detail': 'NETWORK_ERROR',
    });
  });

  test('a kiosk that cannot attest at all says "Thiết bị không được hỗ trợ xác thực"', () async {
    server.challenges.add(challengeData('ch-1'));
    integrity.prepareError = const AttestPlatformError('PLAY_STORE_NOT_FOUND');
    final keeper = await _started();

    expect(keeper.message, AttestText.unsupported);
    expect(server.reports.single, {
      'kind': 'unsupported',
      'detail': 'PLAY_STORE_NOT_FOUND',
    });
  });

  test('no token and the switch on: frames go without a session, saying why', () async {
    server.challenges.addAll([
      challengeData('ch-1'),
      challengeData('ch-1', bypass: true),
    ]);
    integrity.prepareError = const AttestPlatformError('GOOGLE_SERVER_UNAVAILABLE');
    final keeper = await _started();

    expect(keeper.state, StationAttestState.bypass);
    expect(keeper.blocksChecks, isFalse);
    expect(keeper.session, isNull);
    expect(keeper.frameFields, {'attest_error': 'GOOGLE_SERVER_UNAVAILABLE'});
    expect(server.reports, isEmpty);
    // A session is still tried for, less often.
    expect(_timers.lastDelay, const Duration(seconds: 60));
  });

  test('a server that verifies nothing: frames go as before', () async {
    final keeper = await _started();

    expect(keeper.state, StationAttestState.notRequired);
    expect(keeper.blocksChecks, isFalse);
    expect(keeper.session, isNull);
    expect(keeper.frameFields, isEmpty);
    expect(integrity.prepares, 0);
  });

  test('the kiosk\'s own credentials refused: frames go, and show that', () async {
    server.challenges.add(401);
    final keeper = await _started();

    expect(keeper.state, StationAttestState.notRequired);
    expect(keeper.blocksChecks, isFalse);
  });

  test('the server unreachable: the panel, and another try in 30 seconds', () async {
    server.challenges.addAll(['network', challengeData('ch-1')]);
    final keeper = await _started();

    expect(keeper.state, StationAttestState.failed);
    expect(keeper.message, AttestText.kioskNetwork);
    expect(server.reports, isEmpty);

    await _timers.fire();
    expect(keeper.state, StationAttestState.ready);
  });

  test('a renewal that fails keeps the session in hand until it ends', () async {
    server.challenges.addAll([challengeData('ch-1'), 'network']);
    final keeper = await _started();
    clock = clock.add(const Duration(seconds: 780));

    await _timers.fire();
    expect(keeper.state, StationAttestState.ready);
    expect(keeper.session, 'sess-1');
    expect(_timers.lastDelay, const Duration(seconds: 30));

    // It ends, and the next try fails too: now nothing can be recorded.
    clock = clock.add(const Duration(seconds: 120));
    await _timers.fire();
    expect(keeper.state, StationAttestState.failed);
    expect(keeper.session, isNull);
  });

  test('a stale challenge at the session route: one more try with a new one', () async {
    server.challenges.addAll([challengeData('ch-1'), challengeData('ch-2')]);
    server.sessionAnswers.addAll([
      () => refusal('challenge'),
      () => jsonResponse({
        'ok': true,
        'data': {'session': 'sess-2', 'expires_in': 900},
      }),
    ]);
    final keeper = await _started();

    expect(keeper.session, 'sess-2');
    expect(server.sessionForms.map((f) => f['attest_challenge']), ['ch-1', 'ch-2']);
  });

  test('iOS: the station\'s key is registered under its own routes, and the '
      'session opened with an assertion', () async {
    AppPlatform.debugOverride(AppPlatform.ios);
    server.challenges.add(challengeData('ch-1'));
    final keeper = await _started(platform: AppPlatform.ios);

    expect(server.log, contains('POST /attest/station/ios/keys'));
    expect(server.registeredKeys.single['key_id'], 'key-1');
    expect(server.sessionForms.single, {
      'attest_challenge': 'ch-1',
      'attest_key_id': 'key-1',
      'attest_assertion': 'assertion-by-key-1-1',
    });
    expect(
      appAttest.asserted.single.$2,
      assertionClientDataHash(
        stationClientData(challenge: 'ch-1', deviceCode: 'STATION-01'),
      ),
    );
    expect(keeper.session, 'sess-1');
  });

  test('disposed: no timer left running', () async {
    server.challenges.add(challengeData('ch-1'));
    final keeper = _keeper();
    keeper.start();
    await settle();
    expect(_timers.lastIsActive, isTrue);
    keeper.dispose();
    expect(_timers.lastIsActive, isFalse);
  });
}
