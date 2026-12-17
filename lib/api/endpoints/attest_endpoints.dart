import '../api_client.dart';
import '../api_exception.dart';
import '../models/attest.dart';

/// `/attest` -- what the server needs to believe a check came from the genuine
/// app on a genuine device: Play Integrity on Android, App Attest on iOS.
///
/// Each route has a twin for the kiosk under `/attest/station/...`,
/// authenticated by the station headers instead of a login ([station]).
/// `services/attestation/` decides when each is called.
class AttestEndpoints {
  const AttestEndpoints(this._client);

  final ApiClient _client;

  /// The challenge, or null when the server has no such route (404): it
  /// predates attestation, and the app attests nothing for it.
  ///
  /// [now] is when the answer is taken to have arrived; the challenge's
  /// lifetime is counted from it.
  Future<AttestChallenge?> challenge({
    bool station = false,
    DateTime Function()? now,
  }) async {
    try {
      final envelope = await _client.get(
        station ? '/attest/station/challenge' : '/attest/challenge',
        station: station,
      );
      return AttestChallenge.fromJson(
        envelope.object,
        receivedAt: (now ?? DateTime.now)(),
      );
    } on ApiException catch (error) {
      if (error.isNotFound) return null;
      rethrow;
    }
  }

  /// Registers an App Attest key: its id as `generateKey` gave it, Apple's
  /// attestation of it (base64), and the challenge whose hash it was attested
  /// over. The same key twice is harmless.
  Future<void> registerIosKey({
    required String keyId,
    required String attestation,
    required String challenge,
    bool station = false,
  }) async {
    await _client.post(
      station ? '/attest/station/ios/keys' : '/attest/ios/keys',
      station: station,
      body: {
        'key_id': keyId,
        'attestation': attestation,
        'challenge': challenge,
      },
    );
  }

  /// A kiosk's session, opened with an attestation over the station's client
  /// data ([fields]: `attest_challenge` and a token, or a key id and an
  /// assertion).
  Future<StationSession> stationSession(
    Map<String, String> fields, {
    DateTime Function()? now,
  }) async {
    final envelope = await _client.postForm(
      '/attest/station/session',
      fields: fields,
      station: true,
    );
    return StationSession.fromJson(
      envelope.object,
      receivedAt: (now ?? DateTime.now)(),
    );
  }

  /// Tells HR's "Lịch sử lỗi chấm công" why an attestation could not be had:
  /// [kind] is `token_failed`, `unsupported`, `register_failed` or
  /// `session_failed`, [detail] the code the platform gave.
  ///
  /// A 401 here signs nobody out: it is a side errand, and the request the
  /// person is waiting on will meet the same answer and handle it.
  Future<void> reportFailure({
    required String kind,
    required String detail,
    bool station = false,
  }) async {
    await _client.post(
      station ? '/attest/station/failures' : '/attest/failures',
      station: station,
      signalUnauthorized: false,
      body: {'kind': kind, 'detail': detail},
    );
  }
}
