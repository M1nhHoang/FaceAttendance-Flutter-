import 'json_read.dart';

/// `GET /attest/challenge` (and its kiosk twin): the one-time value an
/// attestation is bound to, and what the server verifies.
///
/// The challenge is good for [expiresAt], for the subject that asked for it only
/// (this employee, or this kiosk), and may be used for several attempts while it
/// lasts. [android] and [ios] say whether the server verifies that platform at
/// all: a server that verifies neither (a demo server, a test server) gets no
/// attestation from the app. [bypass] is the emergency switch HR turns on when
/// Google cannot be reached: the server then takes checks without one.
class AttestChallenge {
  const AttestChallenge({
    required this.challenge,
    required this.expiresAt,
    required this.android,
    required this.ios,
    required this.bypass,
  });

  /// [receivedAt] is when the answer arrived, on this device's clock: the
  /// lifetime is counted from it, never from a time the server names.
  factory AttestChallenge.fromJson(
    Map<String, dynamic> json, {
    required DateTime receivedAt,
  }) => AttestChallenge(
    challenge: asString(json['challenge']),
    expiresAt: receivedAt.add(
      Duration(seconds: asIntOrNull(json['expires_in']) ?? 0),
    ),
    android: asBool(json['android']),
    ios: asBool(json['ios']),
    bypass: asBool(json['bypass']),
  );

  final String challenge;
  final DateTime expiresAt;
  final bool android;
  final bool ios;
  final bool bypass;

  /// Whether the server verifies [platform] ("android" or "ios"), and has given
  /// a challenge to do it with.
  bool verifies(String platform) =>
      challenge.isNotEmpty &&
      switch (platform) {
        'android' => android,
        'ios' => ios,
        _ => false,
      };

  @override
  String toString() =>
      'AttestChallenge(expires $expiresAt, android $android, ios $ios, '
      'bypass $bypass)';
}

/// `POST /attest/station/session`: what a kiosk's frames carry in
/// `X-Station-Session` for as long as it lasts.
class StationSession {
  const StationSession({required this.session, required this.expiresAt});

  factory StationSession.fromJson(
    Map<String, dynamic> json, {
    required DateTime receivedAt,
  }) => StationSession(
    session: asString(json['session']),
    expiresAt: receivedAt.add(
      Duration(seconds: asIntOrNull(json['expires_in']) ?? 0),
    ),
  );

  final String session;
  final DateTime expiresAt;
}
