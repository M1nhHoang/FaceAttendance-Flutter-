/// Errors raised by the API layer.
///
/// The v2 server answers every failure as `{"ok": false, "error": "..."}` and
/// keeps the real HTTP status: a wrong method is a 405, a forbidden action is a
/// 403, a bad parameter is a 400. That status is the only thing that tells the
/// caller whether to retry, re-authenticate, or show the message and stop, so it
/// is carried here rather than flattened into a bool.
library;

import 'vi_messages.dart';

class ApiException implements Exception {
  /// Exactly what the server put in `error`, in the English it was written in.
  ///
  /// Kept because decisions must not be made on translated text: see
  /// [isNoFaceEnrolled], and `vi_messages.dart` for why the translation lives at
  /// this boundary rather than at each screen.
  final String rawMessage;

  /// The message to show somebody, in Vietnamese.
  ///
  /// Safe to show: the server deliberately returns a generic string for
  /// unhandled errors instead of a stack trace. Screens print this directly, so
  /// translating here is what keeps English out of the interface without asking
  /// twenty call sites to remember.
  String get message => viMessage(rawMessage);

  /// HTTP status, or null when the request never reached the server.
  final int? statusCode;

  /// Set when the failure happened below HTTP -- no route, DNS, timeout.
  final bool isNetwork;

  /// Why the server refused a check for want of attestation, beside a 428:
  /// "missing", "unsupported", "challenge", "register" or, at a kiosk, "session";
  /// "google" beside a 503 from the kiosk's session route. Null for every other
  /// answer.
  final String? attest;

  const ApiException(
    this.rawMessage, {
    this.statusCode,
    this.isNetwork = false,
    this.attest,
  });

  const ApiException.network(this.rawMessage)
    : statusCode = null,
      isNetwork = true,
      attest = null;

  /// The session token is missing, expired, or names a deactivated account.
  /// The only correct response is to sign in again -- retrying will not help.
  bool get isUnauthorized => statusCode == 401;

  /// Authenticated, but not entitled. Distinct from [isUnauthorized]: signing in
  /// again changes nothing, because the server decided this on `employees.role`.
  bool get isForbidden => statusCode == 403;

  bool get isNotFound => statusCode == 404;

  /// A face was not detected or not recognised. The server uses 422 for "the
  /// request was well formed but the image cannot be used", which is a normal
  /// outcome at a camera and should be shown as guidance, not as an error.
  bool get isUnprocessable => statusCode == 422;

  /// The resource already exists -- a duplicate `employee_code`, `login_name`,
  /// group name, or device code.
  bool get isConflict => statusCode == 409;

  /// Station check-in is not configured on this server (no STATION_SHARED_KEY).
  bool get isStationDisabled => statusCode == 503;

  /// This version of the app is older than the server's minimum, so the server
  /// takes no checks from it. The client has already opened the update dialog
  /// (`ApiClient.onUpgradeRequired`); a screen only has to stay quiet.
  bool get isUpgradeRequired => statusCode == 426;

  /// The server refused a check because it carried no valid attestation (428).
  /// [attest] says why.
  bool get isAttestRefusal => statusCode == 428;

  /// This account has no enrolled face, so no frame will ever be recognised.
  ///
  /// A 422 at a camera is normally transient -- hold still, move into the light
  /// -- and the check-in screen answers it by encouraging the person and trying
  /// again a second later. This one is terminal: standing there longer cannot
  /// help, and only HR can put it right. Without separating it, the screen sat
  /// in a loop telling somebody with no enrolled face that their face had been
  /// recognised and to hold still.
  bool get isNoFaceEnrolled =>
      isUnprocessable && meansNoFaceEnrolled(rawMessage);

  @override
  String toString() => statusCode == null
      ? 'ApiException: $message'
      : 'ApiException($statusCode): $message';
}
