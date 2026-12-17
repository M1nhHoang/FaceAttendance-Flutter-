/// The two native halves of attestation, behind interfaces the service can be
/// tested without: Play Integrity (`IntegrityChannel.kt`) and App Attest
/// (`AppAttestPlugin` in `AppDelegate.swift`).
///
/// Both answer a failure with the NAME of the platform's error code
/// ("NETWORK_ERROR", "serverUnavailable"), carried here as [AttestPlatformError].
/// That name is what the server's failure log shows HR, and what decides which
/// message the person is shown ([attestCauseOf]).
library;

import 'package:flutter/services.dart';

/// A failure of the platform's attestation API, by its code name.
class AttestPlatformError implements Exception {
  const AttestPlatformError(this.code, [this.message]);

  /// "NETWORK_ERROR", "PLAY_STORE_NOT_FOUND", "invalidKey", ...
  final String code;
  final String? message;

  @override
  String toString() => 'AttestPlatformError($code${message == null ? '' : ': $message'})';
}

/// Whether the two apps Play Integrity runs through are installed at all.
class IntegrityAvailability {
  const IntegrityAvailability({
    required this.playStore,
    required this.playServices,
  });

  final bool playStore;
  final bool playServices;

  bool get complete => playStore && playServices;

  /// The code a device missing one of them is reported with.
  String get missingCode =>
      playStore ? 'PLAY_SERVICES_NOT_FOUND' : 'PLAY_STORE_NOT_FOUND';
}

/// Play Integrity's standard requests.
abstract class PlayIntegrity {
  Future<IntegrityAvailability> availability();

  /// Warms up a token provider for [cloudProjectNumber]; [force] drops the one
  /// held first. Takes a few seconds.
  Future<void> prepare(int cloudProjectNumber, {bool force = false});

  /// A token bound to [requestHash].
  Future<String> request(String requestHash);
}

/// App Attest.
abstract class AppAttest {
  Future<bool> isSupported();

  /// A new key's id, base64, exactly as the server is to be given it.
  Future<String> generateKey();

  /// Apple's attestation of [keyId] over [clientDataHash], base64.
  Future<String> attestKey(String keyId, Uint8List clientDataHash);

  /// An assertion by [keyId] over [clientDataHash], base64.
  Future<String> generateAssertion(String keyId, Uint8List clientDataHash);
}

/// Runs [call] and turns what the platform threw into an [AttestPlatformError].
Future<T> _guarded<T>(Future<T?> Function() call) async {
  try {
    final value = await call();
    if (value == null) throw const AttestPlatformError('EMPTY_RESULT');
    return value;
  } on PlatformException catch (error) {
    throw AttestPlatformError(error.code, error.message);
  } on MissingPluginException {
    // A build without the native half (a desktop or web build, a test).
    throw const AttestPlatformError('API_NOT_AVAILABLE');
  }
}

class MethodChannelPlayIntegrity implements PlayIntegrity {
  const MethodChannelPlayIntegrity();

  static const MethodChannel _channel = MethodChannel(
    'ai.azvision.faceattendance/integrity',
  );

  @override
  Future<IntegrityAvailability> availability() async {
    final answer = await _guarded(
      () => _channel.invokeMapMethod<String, Object?>('availability'),
    );
    return IntegrityAvailability(
      playStore: answer['playStore'] == true,
      playServices: answer['playServices'] == true,
    );
  }

  @override
  Future<void> prepare(int cloudProjectNumber, {bool force = false}) async {
    try {
      await _channel.invokeMethod<void>('prepare', {
        'cloudProjectNumber': cloudProjectNumber,
        'force': force,
      });
    } on PlatformException catch (error) {
      throw AttestPlatformError(error.code, error.message);
    } on MissingPluginException {
      throw const AttestPlatformError('API_NOT_AVAILABLE');
    }
  }

  @override
  Future<String> request(String requestHash) => _guarded(
    () => _channel.invokeMethod<String>('request', {
      'requestHash': requestHash,
    }),
  );
}

class MethodChannelAppAttest implements AppAttest {
  const MethodChannelAppAttest();

  static const MethodChannel _channel = MethodChannel(
    'ai.azvision.faceattendance/app_attest',
  );

  @override
  Future<bool> isSupported() =>
      _guarded(() => _channel.invokeMethod<bool>('isSupported'));

  @override
  Future<String> generateKey() =>
      _guarded(() => _channel.invokeMethod<String>('generateKey'));

  @override
  Future<String> attestKey(String keyId, Uint8List clientDataHash) => _guarded(
    () => _channel.invokeMethod<String>('attestKey', {
      'keyId': keyId,
      'clientDataHash': clientDataHash,
    }),
  );

  @override
  Future<String> generateAssertion(String keyId, Uint8List clientDataHash) =>
      _guarded(
        () => _channel.invokeMethod<String>('generateAssertion', {
          'keyId': keyId,
          'clientDataHash': clientDataHash,
        }),
      );
}

/// What a failure means for the person in front of the phone: whether a
/// message can name a cause they can do something about.
enum AttestCause {
  /// No connection: to the server, or the platform to Google or Apple.
  network,

  /// Google Play (the Play Store or Play services) is too old or not working
  /// on this device: updating it is the fix.
  updatePlay,

  /// This device cannot attest at all: no Play Store or Play services, or App
  /// Attest not supported.
  unsupported,

  /// Anything else: retrying, or HR.
  other,
}

/// The cause behind a platform's error code. A code not listed is [AttestCause.other].
AttestCause attestCauseOf(String code) => switch (code) {
  'NETWORK_ERROR' => AttestCause.network,
  'PLAY_STORE_VERSION_OUTDATED' ||
  'PLAY_SERVICES_VERSION_OUTDATED' ||
  'API_NOT_AVAILABLE' ||
  'CANNOT_BIND_TO_SERVICE' => AttestCause.updatePlay,
  'PLAY_STORE_NOT_FOUND' ||
  'PLAY_SERVICES_NOT_FOUND' ||
  'featureUnsupported' => AttestCause.unsupported,
  _ => AttestCause.other,
};
