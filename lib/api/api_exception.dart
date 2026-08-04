/// Errors raised by the API layer.
///
/// The v2 server answers every failure as `{"ok": false, "error": "..."}` and
/// keeps the real HTTP status: a wrong method is a 405, a forbidden action is a
/// 403, a bad parameter is a 400. That status is the only thing that tells the
/// caller whether to retry, re-authenticate, or show the message and stop, so it
/// is carried here rather than flattened into a bool.
library;

class ApiException implements Exception {
  /// The message the server put in `error`, or a description of a transport
  /// failure. Safe to show: the server deliberately returns a generic string for
  /// unhandled errors instead of a stack trace.
  final String message;

  /// HTTP status, or null when the request never reached the server.
  final int? statusCode;

  /// Set when the failure happened below HTTP -- no route, DNS, timeout.
  final bool isNetwork;

  const ApiException(this.message, {this.statusCode, this.isNetwork = false});

  const ApiException.network(this.message)
      : statusCode = null,
        isNetwork = true;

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

  @override
  String toString() => statusCode == null
      ? 'ApiException: $message'
      : 'ApiException($statusCode): $message';
}
