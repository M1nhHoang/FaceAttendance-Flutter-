import 'package:flutter/foundation.dart';

/// Debug logging, compiled out of a release build.
///
/// [warning] and [error] are the two exceptions: they print in release too,
/// because a problem that only reproduces on a customer's handset is exactly the
/// one nobody can attach a debugger to.
class AppLogger {
  /// Verbose tracing. Debug builds only.
  static void debug(String message, [String? tag]) {
    if (kDebugMode) {
      final prefix = tag != null ? '[$tag] ' : '';
      debugPrint('DEBUG: $prefix$message');
    }
  }

  /// Ordinary progress information. Debug builds only.
  static void info(String message, [String? tag]) {
    if (kDebugMode) {
      final prefix = tag != null ? '[$tag] ' : '';
      debugPrint('INFO: $prefix$message');
    }
  }

  /// Something recoverable that a developer should still see. Always printed.
  static void warning(String message, [String? tag]) {
    final prefix = tag != null ? '[$tag] ' : '';
    debugPrint('WARNING: $prefix$message');
  }

  /// A failure. Always printed; the stack trace is debug-only, because it is
  /// long and a release log is read by whoever has the device, not the source.
  static void error(
    String message, [
    Object? error,
    StackTrace? stackTrace,
    String? tag,
  ]) {
    final prefix = tag != null ? '[$tag] ' : '';
    debugPrint('ERROR: $prefix$message');
    if (error != null) {
      debugPrint('   Error object: $error');
    }
    if (stackTrace != null && kDebugMode) {
      debugPrint('   Stack trace:\n$stackTrace');
    }
  }

  /// One HTTP round trip. Debug builds only.
  static void network(String method, String url, [int? statusCode]) {
    if (kDebugMode) {
      final status = statusCode != null ? ' [$statusCode]' : '';
      debugPrint('NETWORK: $method $url$status');
    }
  }

  /// Push-notification plumbing. Debug builds only.
  static void fcm(String message) {
    if (kDebugMode) {
      debugPrint('FCM: $message');
    }
  }
}
