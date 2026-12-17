/// App attestation: a check counts only when it comes from the genuine store app
/// on a genuine device (decided with the user, 2026-12-16).
///
/// Android proves it with a Play Integrity token, iOS with an App Attest
/// assertion; either is bound to a hash of the check's client data
/// ([phoneClientData]) and to a one-time challenge from the server, so it cannot
/// be lifted off one check and put on another. The server refuses a check from
/// app 1.0.6 or later that has none (HTTP 428), records one whose token proves
/// tampering, and has an emergency switch ("bypass") for when Google cannot be
/// reached.
///
/// What this file decides, per check:
///
///  * whether to attest at all. A server that has no challenge route (404), or
///    says it does not verify this platform (a demo or test server), gets the
///    check exactly as before, with nothing added;
///  * the token or assertion, made from a challenge kept fresh in the
///    background, a Play Integrity provider prepared ahead, and an App Attest
///    key registered after sign-in, so that attesting adds a few hundred
///    milliseconds to a check and never seconds;
///  * when none can be had: the challenge route is asked again, and with the
///    switch on the check goes without (`attest_error` says why); otherwise it
///    is NOT sent, the person is told why ([AttestRefusal]), and the failure is
///    reported for HR's "Lịch sử lỗi chấm công";
///  * a 428 for a stale challenge, or an iOS key the server does not know: one
///    new attempt, automatically.
///
/// The kiosk's session ([stationSession]) is made the same way; keeping it alive
/// is `station_attestation.dart`'s job.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../api/api.dart';
import '../../api/endpoints/attest_endpoints.dart';
import '../../config/app_config.dart';
import '../../config/app_platform.dart';
import 'attest_messages.dart';
import 'attest_platform.dart';
import 'client_data.dart';

/// Who an attestation is for: the signed-in employee on this server, or this
/// kiosk on this server. A challenge is good only for the subject that asked
/// for it, and an App Attest key is registered for one.
@immutable
class AttestSubject {
  const AttestSubject._({
    required this.server,
    this.employeeId,
    this.deviceCode,
  });

  factory AttestSubject.employee(int employeeId, {String? server}) =>
      AttestSubject._(
        server: server ?? AppConfig.serverUrl,
        employeeId: employeeId,
      );

  factory AttestSubject.station(String deviceCode, {String? server}) =>
      AttestSubject._(
        server: server ?? AppConfig.serverUrl,
        deviceCode: deviceCode,
      );

  /// The signed-in employee, or null when nobody is.
  static AttestSubject? get signedIn {
    final id = Session.instance.employeeId;
    return id == null ? null : AttestSubject.employee(id);
  }

  /// This kiosk, by the device code it sends, or null when it has none.
  static AttestSubject? get kiosk {
    final code = StationConfig.instance.deviceCode;
    return code == null || code.isEmpty ? null : AttestSubject.station(code);
  }

  /// The server address in force when the subject was made.
  final String server;
  final int? employeeId;

  /// Exactly as it goes out in `X-Device-Code`.
  final String? deviceCode;

  bool get station => deviceCode != null;

  /// Where this subject's App Attest key id is kept: per server and per
  /// employee (or kiosk), so a phone shared by two people, or pointed at
  /// another server, registers a key for each.
  String get keyStorageKey => station
      ? 'fa_attest_key|$server|device:$deviceCode'
      : 'fa_attest_key|$server|employee:$employeeId';

  @override
  bool operator ==(Object other) =>
      other is AttestSubject &&
      other.server == server &&
      other.employeeId == employeeId &&
      other.deviceCode == deviceCode;

  @override
  int get hashCode => Object.hash(server, employeeId, deviceCode);

  @override
  String toString() => station
      ? 'AttestSubject(kiosk $deviceCode at $server)'
      : 'AttestSubject(employee $employeeId at $server)';
}

/// Where App Attest key ids are kept between runs.
abstract class AttestKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The platform keystore (the iOS Keychain). Never throws: a key id that cannot
/// be read is a key that gets registered again.
class SecureAttestKeyStore implements AttestKeyStore {
  const SecureAttestKeyStore();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      final value = await _storage.read(key: key);
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

/// Why an attestation could not be had, as HR's failure log records it.
class AttestFailure implements Exception {
  const AttestFailure(this.kind, this.code, {this.cause = AttestCause.other});

  /// `token_failed`, `unsupported`, `register_failed` or `session_failed`.
  final String kind;

  /// The platform's error code ("NETWORK_ERROR", "serverUnavailable"),
  /// "timeout", or the server's reason.
  final String code;

  final AttestCause cause;

  bool get unsupported => cause == AttestCause.unsupported;

  /// What a check sent without attestation, under the emergency switch,
  /// carries instead: why there is none.
  Map<String, String> get bypassFields => {
    'attest_error': code,
    if (unsupported) 'attest_unsupported': '1',
  };

  @override
  String toString() => 'AttestFailure($kind, $code, $cause)';
}

/// A check that was not sent, because it could not be attested and the server
/// would refuse it. [message] is what the screen says.
class AttestRefusal implements Exception {
  const AttestRefusal(this.message, {this.failure});

  final String message;

  /// The failure behind it, when it was one of the app's own.
  final AttestFailure? failure;

  @override
  String toString() => 'AttestRefusal($message, $failure)';
}

/// What a check carries.
enum AttestPlanKind {
  /// Nothing: the server does not verify this platform.
  none,

  /// A challenge and a token or an assertion.
  attested,

  /// `attest_error`: the emergency switch is on and none could be had.
  bypass,
}

@immutable
class AttestPlan {
  const AttestPlan._(this.kind, this.fields);

  static const AttestPlan none = AttestPlan._(AttestPlanKind.none, {});

  const AttestPlan.attested(Map<String, String> fields)
    : this._(AttestPlanKind.attested, fields);

  const AttestPlan.bypass(Map<String, String> fields)
    : this._(AttestPlanKind.bypass, fields);

  final AttestPlanKind kind;

  /// The multipart (or form) fields to add.
  final Map<String, String> fields;
}

/// What a kiosk can send its frames with.
sealed class StationAttestOutcome {
  const StationAttestOutcome();
}

/// Nothing: the server does not verify this platform, or (with [unknown]) it
/// refused the kiosk's own credentials, which the frames will show.
final class StationNoAttestation extends StationAttestOutcome {
  const StationNoAttestation({this.unknown = false});

  final bool unknown;
}

/// A session for the frames' `X-Station-Session`.
final class StationSessionOpened extends StationAttestOutcome {
  const StationSessionOpened(this.session);

  final StationSession session;
}

/// No session could be had and the emergency switch is on: frames go without
/// one, carrying [fields].
final class StationBypass extends StationAttestOutcome {
  const StationBypass(this.fields);

  final Map<String, String> fields;
}

/// What the server last said about attesting for a subject: its challenge, or
/// that it has no challenge route at all ([absent]).
class _Known {
  _Known.challenge(AttestChallenge this.challenge, this.at) : absent = false;

  _Known.absent(this.at) : challenge = null, absent = true;

  final AttestChallenge? challenge;
  final bool absent;
  final DateTime at;

  bool verifies(String platform) =>
      challenge != null && challenge!.verifies(platform);
}

class AppAttestation {
  AppAttestation({
    AttestEndpoints? api,
    PlayIntegrity? integrity,
    AppAttest? appAttest,
    AttestKeyStore? keys,
    String? Function()? platform,
    DateTime Function()? now,
    int? cloudProjectNumber,
    this.prepareTimeout = const Duration(seconds: 20),
    this.tokenTimeout = const Duration(seconds: 12),
    this.registerTimeout = const Duration(seconds: 30),
  }) : _api = api ?? Api.attest,
       _integrity = integrity ?? const MethodChannelPlayIntegrity(),
       _appAttest = appAttest ?? const MethodChannelAppAttest(),
       _keys = keys ?? const SecureAttestKeyStore(),
       _platform = platform ?? (() => AppPlatform.wire),
       _now = now ?? DateTime.now,
       _cloudProjectNumber =
           cloudProjectNumber ?? AppConfig.playCloudProjectNumber;

  /// The one the app uses; tests make their own.
  static final AppAttestation instance = AppAttestation();

  final AttestEndpoints _api;
  final PlayIntegrity _integrity;
  final AppAttest _appAttest;
  final AttestKeyStore _keys;
  final String? Function() _platform;
  final DateTime Function() _now;
  final int _cloudProjectNumber;

  /// How long preparing Play Integrity may take in the background.
  final Duration prepareTimeout;

  /// How long a check waits for its token or assertion, a prepare still in
  /// flight included. Past it the check is not sent: the person tries again or
  /// tells HR.
  final Duration tokenTimeout;

  /// How long registering an App Attest key may take (Apple's attestation
  /// alone takes seconds).
  final Duration registerTimeout;

  /// A challenge is fetched again when less than this is left of it.
  static const Duration refreshBefore = Duration(seconds: 60);

  /// How long a server's "no challenge route" is believed before asking again.
  static const Duration absentFor = Duration(minutes: 10);

  /// The same failure is reported once in this long.
  static const Duration reportEvery = Duration(minutes: 10);

  final Map<AttestSubject, _Known> _known = {};
  final Map<AttestSubject, Future<_Known>> _fetching = {};
  final Map<AttestSubject, Future<String>> _registering = {};

  /// Subjects whose key the server judged invalid (422): not registered again
  /// in this run, or every check would ask Apple and the server once more.
  final Set<AttestSubject> _registrationRefused = {};
  final Map<String, DateTime> _reportedAt = {};

  bool _prepared = false;
  Future<void>? _preparing;

  // ------------------------------------------------------------ warming up

  bool _attached = false;
  AttestSubject? _warmed;

  /// Warms up for whoever signs in: now, if somebody is, and after every
  /// sign-in. Call once, after `Api.bootstrap`.
  void attach() {
    if (_attached) return;
    _attached = true;
    Session.instance.addListener(_onSession);
    _onSession();
  }

  void _onSession() {
    // A kiosk attests as itself, not as whoever last signed in on it.
    if (Api.isKiosk) return;
    final subject = AttestSubject.signedIn;
    if (subject == null) {
      _warmed = null;
      return;
    }
    if (subject == _warmed) return;
    _warmed = subject;
    unawaited(warmUp(subject));
  }

  /// Gets ready to attest for [subject] without being asked to yet: a fresh
  /// challenge (and the emergency switch with it), then on Android a prepared
  /// Play Integrity provider, on iOS a registered App Attest key. Called after
  /// sign-in, when the check screen or the kiosk opens, and when the app comes
  /// back to the front. Never throws.
  Future<void> warmUp(AttestSubject subject) async {
    final platform = _platform();
    if (platform == null) return;
    final _Known known;
    try {
      known = await _challengeFor(subject, fresh: true);
    } catch (_) {
      return;
    }
    if (!known.verifies(platform)) return;

    if (platform == AppPlatform.android) {
      try {
        await _prepare();
      } catch (_) {
        // Met again, and handled, by the check that needs it.
      }
      return;
    }
    try {
      await _ensureKey(subject).timeout(registerTimeout);
    } catch (error) {
      final failure = _failureOf(error, kind: 'register_failed');
      if (!failure.unsupported) _report(subject, failure);
    }
  }

  // ------------------------------------------------------------ phone checks

  /// Sends a phone check through [send], attested.
  ///
  /// [image] is the photo exactly as uploaded and [fields] the location fields
  /// exactly as sent: the attestation is bound to both. [send] is called with
  /// what to add to the form, empty when the server verifies nothing, and at
  /// most twice: once more after a 428 for a stale challenge or an unknown key.
  ///
  /// Throws [AttestRefusal] when the check was not sent, or was refused for
  /// want of an attestation; its message is for the screen. Anything else
  /// [send] throws comes out as it was.
  Future<T> sendCheck<T>({
    required List<int> image,
    required Map<String, String> fields,
    required Future<T> Function(Map<String, String> attest) send,
    AttestSubject? subject,
  }) async {
    final platform = _platform();
    final who = subject ?? AttestSubject.signedIn;
    if (platform == null || who == null) return send(const {});

    final imageHash = sha256Hex(image);
    String clientData(String challenge) => phoneClientData(
      challenge: challenge,
      imageSha256Hex: imageHash,
      fields: fields,
    );

    final first = await _plan(who, platform, clientData);
    try {
      return await send(first.fields);
    } on ApiException catch (error) {
      if (!error.isAttestRefusal) rethrow;
      final second = await _afterRefusal(who, platform, clientData, error, first);
      try {
        return await send(second.fields);
      } on ApiException catch (again) {
        if (!again.isAttestRefusal) rethrow;
        throw AttestRefusal(_refusalMessage(again));
      }
    }
  }

  /// The one more attempt a 428 allows, or the refusal it ends in.
  Future<AttestPlan> _afterRefusal(
    AttestSubject subject,
    String platform,
    String Function(String challenge) clientData,
    ApiException error,
    AttestPlan used,
  ) async {
    switch (error.attest) {
      case 'challenge':
        return _plan(subject, platform, clientData, fresh: true);
      case 'register':
        // The server does not know this key for this person: forgotten here,
        // and a new one registered before the second attempt.
        await _forgetKey(subject);
        return _plan(subject, platform, clientData, fresh: true);
      case 'unsupported':
        throw const AttestRefusal(AttestText.unsupported);
      default:
        // "missing": an attestation was wanted and none came. From this app
        // that means it believed the server verified nothing (an answer from
        // before the server began to), so it asks again; anything else is
        // final, in the server's own words.
        if (used.kind == AttestPlanKind.none) {
          final next = await _plan(
            subject,
            platform,
            clientData,
            fresh: true,
          );
          if (next.kind != AttestPlanKind.none) return next;
        }
        throw AttestRefusal(_refusalMessage(error));
    }
  }

  static String _refusalMessage(ApiException error) => switch (error.attest) {
    'unsupported' => AttestText.unsupported,
    'challenge' || 'register' => AttestText.failed,
    _ => error.message,
  };

  /// What a check for [subject] carries, or the refusal to send it.
  Future<AttestPlan> _plan(
    AttestSubject subject,
    String platform,
    String Function(String challenge) clientData, {
    bool fresh = false,
  }) async {
    final _Known known;
    try {
      known = await _challengeFor(subject, fresh: fresh);
    } on ApiException catch (error) {
      // The server cannot be asked. If its last answer was that it verifies
      // nothing, the check goes as it always did; otherwise there is no
      // telling, and nothing is sent. Not reported: the trouble is between
      // the phone and the server, which the report would have to cross too.
      final last = _known[subject];
      if (last != null && !last.verifies(platform)) return AttestPlan.none;
      throw AttestRefusal(
        error.isNetwork ? AttestText.network : AttestText.failed,
      );
    }
    final challenge = known.challenge;
    if (challenge == null || !challenge.verifies(platform)) {
      return AttestPlan.none;
    }
    try {
      return AttestPlan.attested(
        await _attest(
          subject,
          platform,
          challenge.challenge,
          clientData(challenge.challenge),
        ),
      );
    } catch (error) {
      if (kDebugMode) debugPrint('attestation failed: $error');
      return _fallback(subject, platform, _failureOf(error));
    }
  }

  /// No attestation could be had: the challenge route is asked again, for the
  /// emergency switch. On, the check goes without one; off, it is not sent.
  Future<AttestPlan> _fallback(
    AttestSubject subject,
    String platform,
    AttestFailure failure,
  ) async {
    _Known? again;
    try {
      again = await _challengeFor(subject, fresh: true);
    } catch (_) {
      // Unreachable: the switch cannot be known to be on.
    }
    if (again != null) {
      if (!again.verifies(platform)) return AttestPlan.none;
      if (again.challenge!.bypass) return AttestPlan.bypass(failure.bypassFields);
    }
    _report(subject, failure);
    throw AttestRefusal(AttestText.phone(failure.cause), failure: failure);
  }

  /// The fields of an attestation over [clientData]: the challenge, and a Play
  /// Integrity token, or an App Attest key id and assertion.
  Future<Map<String, String>> _attest(
    AttestSubject subject,
    String platform,
    String challenge,
    String clientData,
  ) async {
    if (platform == AppPlatform.android) {
      final token = await _androidToken(
        integrityRequestHash(clientData),
      ).timeout(tokenTimeout);
      return {'attest_challenge': challenge, 'integrity_token': token};
    }
    final (keyId, assertion) = await _iosAssertion(
      subject,
      assertionClientDataHash(clientData),
    );
    return {
      'attest_challenge': challenge,
      'attest_key_id': keyId,
      'attest_assertion': assertion,
    };
  }

  // ------------------------------------------------------------ the kiosk

  /// A session for this kiosk's frames, made from an attestation over the
  /// station's client data ([stationClientData]).
  ///
  /// Throws [AttestRefusal] with the kiosk's message when there is none and the
  /// emergency switch is off; the failure has been reported.
  Future<StationAttestOutcome> stationSession(AttestSubject subject) async {
    final platform = _platform();
    final deviceCode = subject.deviceCode;
    if (platform == null || deviceCode == null) {
      return const StationNoAttestation();
    }

    _Known known;
    try {
      known = await _challengeFor(subject, fresh: true);
    } on ApiException catch (error) {
      // The station key or the device code was refused, or station checks are
      // off on this server: whether it verifies anything is not known, and
      // the frames will show the real trouble, as they always have.
      if (_refusesStation(error)) {
        return const StationNoAttestation(unknown: true);
      }
      throw AttestRefusal(
        error.isNetwork ? AttestText.kioskNetwork : AttestText.kioskFailed,
      );
    }

    AttestFailure failure;
    for (var attempt = 0; ; attempt++) {
      final challenge = known.challenge;
      if (challenge == null || !challenge.verifies(platform)) {
        return const StationNoAttestation();
      }
      try {
        final fields = await _attest(
          subject,
          platform,
          challenge.challenge,
          stationClientData(
            challenge: challenge.challenge,
            deviceCode: deviceCode,
          ),
        );
        return StationSessionOpened(
          await _api.stationSession(fields, now: _now),
        );
      } on ApiException catch (error) {
        final retry =
            attempt == 0 &&
            error.isAttestRefusal &&
            (error.attest == 'challenge' || error.attest == 'register');
        if (!retry) {
          failure = _sessionFailureOf(error);
          break;
        }
        if (error.attest == 'register') await _forgetKey(subject);
        try {
          known = await _challengeFor(subject, fresh: true);
        } on ApiException catch (again) {
          failure = _sessionFailureOf(again);
          break;
        }
      } catch (error) {
        final cause = _failureOf(error);
        failure = AttestFailure(
          cause.unsupported ? 'unsupported' : 'session_failed',
          cause.code,
          cause: cause.cause,
        );
        break;
      }
    }

    _Known? again;
    try {
      again = await _challengeFor(subject, fresh: true);
    } catch (_) {}
    if (again != null) {
      if (!again.verifies(platform)) return const StationNoAttestation();
      if (again.challenge!.bypass) return StationBypass(failure.bypassFields);
    }
    _report(subject, failure);
    throw AttestRefusal(
      failure.code == 'google'
          ? AttestText.kioskGoogle
          : AttestText.kiosk(failure.cause),
      failure: failure,
    );
  }

  static bool _refusesStation(ApiException error) =>
      error.statusCode == 401 ||
      error.statusCode == 403 ||
      (error.statusCode == 503 && error.attest == null);

  static AttestFailure _sessionFailureOf(ApiException error) {
    if (error.statusCode == 503 && error.attest == 'google') {
      return const AttestFailure('session_failed', 'google');
    }
    if (error.isAttestRefusal && error.attest == 'unsupported') {
      return const AttestFailure(
        'unsupported',
        'unsupported',
        cause: AttestCause.unsupported,
      );
    }
    if (error.isNetwork) {
      return const AttestFailure(
        'session_failed',
        'NETWORK_ERROR',
        cause: AttestCause.network,
      );
    }
    return AttestFailure(
      'session_failed',
      error.attest ?? 'http_${error.statusCode}',
    );
  }

  // ------------------------------------------------------------ challenges

  /// What the server says for [subject]: the last answer while its challenge
  /// has more than [refreshBefore] left (or, for a server without the route,
  /// for [absentFor]), a new one when [fresh] or when it does not. Two callers
  /// at once share one request.
  Future<_Known> _challengeFor(AttestSubject subject, {bool fresh = false}) {
    final known = _known[subject];
    if (!fresh && known != null) {
      final now = _now();
      if (known.absent) {
        if (now.difference(known.at) < absentFor) return Future.value(known);
      } else if (known.challenge!.expiresAt.difference(now) > refreshBefore) {
        return Future.value(known);
      }
    }
    // A block, not an arrow: `remove` answers the future it removes, and a
    // `whenComplete` callback that answers a future is waited for, which here
    // would be this very future waiting on itself.
    return _fetching[subject] ??= _fetchChallenge(subject).whenComplete(() {
      _fetching.remove(subject);
    });
  }

  Future<_Known> _fetchChallenge(AttestSubject subject) async {
    final challenge = await _api.challenge(
      station: subject.station,
      now: _now,
    );
    final known = challenge == null
        ? _Known.absent(_now())
        : _Known.challenge(challenge, _now());
    _known[subject] = known;
    return known;
  }

  // ------------------------------------------------------------ Android

  /// Prepares the Play Integrity provider, once; [force] prepares a new one.
  Future<void> _prepare({bool force = false}) {
    if (force) _prepared = false;
    if (_prepared) return Future.value();
    return _preparing ??= () async {
      try {
        await _integrity
            .prepare(_cloudProjectNumber, force: force)
            .timeout(prepareTimeout);
        _prepared = true;
      } finally {
        _preparing = null;
      }
    }();
  }

  /// A Play Integrity token bound to [requestHash]. A provider that has gone
  /// stale is prepared again, once. A failure on a device missing the Play
  /// Store or Play services is reported as the device being unable to attest.
  Future<String> _androidToken(String requestHash) async {
    try {
      await _prepare();
      try {
        return await _integrity.request(requestHash);
      } on AttestPlatformError catch (error) {
        if (error.code != 'INTEGRITY_TOKEN_PROVIDER_INVALID') rethrow;
        await _prepare(force: true);
        return await _integrity.request(requestHash);
      }
    } on AttestPlatformError catch (error) {
      if (attestCauseOf(error.code) == AttestCause.unsupported) rethrow;
      IntegrityAvailability? available;
      try {
        available = await _integrity.availability();
      } catch (_) {}
      if (available != null && !available.complete) {
        throw AttestFailure(
          'unsupported',
          available.missingCode,
          cause: AttestCause.unsupported,
        );
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------ iOS

  Future<bool> _supported() async {
    try {
      return await _appAttest.isSupported();
    } catch (_) {
      return false;
    }
  }

  /// An assertion over [clientDataHash] by [subject]'s key, and the key's id.
  /// A key the device no longer has (the app was reinstalled, the phone
  /// restored from a backup) is replaced by a new one, once.
  Future<(String, String)> _iosAssertion(
    AttestSubject subject,
    Uint8List clientDataHash,
  ) async {
    if (!await _supported()) {
      throw const AttestFailure(
        'unsupported',
        'featureUnsupported',
        cause: AttestCause.unsupported,
      );
    }
    var keyId = await _ensureKey(subject).timeout(registerTimeout);
    try {
      final assertion = await _appAttest
          .generateAssertion(keyId, clientDataHash)
          .timeout(tokenTimeout);
      return (keyId, assertion);
    } on AttestPlatformError catch (error) {
      if (error.code != 'invalidKey') rethrow;
      await _forgetKey(subject);
      keyId = await _ensureKey(subject).timeout(registerTimeout);
      final assertion = await _appAttest
          .generateAssertion(keyId, clientDataHash)
          .timeout(tokenTimeout);
      return (keyId, assertion);
    }
  }

  /// [subject]'s registered key id: the stored one, or a new one registered
  /// now (joining a registration already running).
  Future<String> _ensureKey(AttestSubject subject) async {
    final stored = await _keys.read(subject.keyStorageKey);
    if (stored != null) return stored;
    if (_registrationRefused.contains(subject)) {
      throw const AttestFailure('register_failed', 'attestation');
    }
    // A block, for the reason given at [_challengeFor].
    return _registering[subject] ??= _register(subject).whenComplete(() {
      _registering.remove(subject);
    });
  }

  /// Generates a key, has Apple attest it over the challenge's hash, and
  /// registers it with the server. A 428 for the challenge gets one more try
  /// with a new challenge and a new key; a 422 (the attestation is invalid)
  /// gets none.
  Future<String> _register(AttestSubject subject) async {
    if (!await _supported()) {
      throw const AttestFailure(
        'unsupported',
        'featureUnsupported',
        cause: AttestCause.unsupported,
      );
    }
    for (var attempt = 0; ; attempt++) {
      final _Known known;
      try {
        known = await _challengeFor(subject, fresh: attempt > 0);
      } catch (error) {
        throw _failureOf(error, kind: 'register_failed');
      }
      final challenge = known.challenge;
      if (challenge == null || !challenge.verifies(AppPlatform.ios)) {
        throw const AttestFailure('register_failed', 'not_verified');
      }
      final String keyId;
      final String attestation;
      try {
        keyId = await _appAttest.generateKey();
        attestation = await _appAttest.attestKey(
          keyId,
          keyAttestationHash(challenge.challenge),
        );
      } catch (error) {
        throw _failureOf(error, kind: 'register_failed');
      }
      try {
        await _api.registerIosKey(
          keyId: keyId,
          attestation: attestation,
          challenge: challenge.challenge,
          station: subject.station,
        );
      } on ApiException catch (error) {
        if (attempt == 0 &&
            error.isAttestRefusal &&
            error.attest == 'challenge') {
          continue;
        }
        if (error.statusCode == 422) {
          _registrationRefused.add(subject);
          throw const AttestFailure('register_failed', 'attestation');
        }
        throw _failureOf(error, kind: 'register_failed');
      }
      await _keys.write(subject.keyStorageKey, keyId);
      return keyId;
    }
  }

  Future<void> _forgetKey(AttestSubject subject) =>
      _keys.delete(subject.keyStorageKey);

  // ------------------------------------------------------------ failures

  /// [error] as a failure for HR's log.
  static AttestFailure _failureOf(Object error, {String kind = 'token_failed'}) {
    if (error is AttestFailure) return error;
    if (error is TimeoutException) return AttestFailure(kind, 'timeout');
    if (error is AttestPlatformError) {
      final cause = attestCauseOf(error.code);
      return AttestFailure(
        cause == AttestCause.unsupported ? 'unsupported' : kind,
        error.code,
        cause: cause,
      );
    }
    if (error is ApiException) {
      return error.isNetwork
          ? AttestFailure(kind, 'NETWORK_ERROR', cause: AttestCause.network)
          : AttestFailure(kind, error.attest ?? 'http_${error.statusCode}');
    }
    return AttestFailure(kind, 'unknown');
  }

  /// Tells the server, once in [reportEvery] for the same failure, and without
  /// waiting or minding whether it arrives.
  void _report(AttestSubject subject, AttestFailure failure) {
    final key = '$subject|${failure.kind}|${failure.code}';
    final now = _now();
    final last = _reportedAt[key];
    if (last != null && now.difference(last) < reportEvery) return;
    _reportedAt[key] = now;
    unawaited(
      _api
          .reportFailure(
            kind: failure.kind,
            detail: failure.code,
            station: subject.station,
          )
          .then<void>((_) {}, onError: (_) {}),
    );
  }
}
