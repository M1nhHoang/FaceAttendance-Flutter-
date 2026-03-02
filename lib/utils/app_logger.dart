import 'package:flutter/foundation.dart';

/// AppLogger - Utility logging chỉ log ở debug mode
/// Trong production release, tất cả logs sẽ bị disable tự động
class AppLogger {
  /// Log debug info (chỉ hiển thị ở debug mode)
  static void debug(String message, [String? tag]) {
    if (kDebugMode) {
      final prefix = tag != null ? '[$tag] ' : '';
      debugPrint('🐛 DEBUG: $prefix$message');
    }
  }

  /// Log thông tin thông thường
  static void info(String message, [String? tag]) {
    if (kDebugMode) {
      final prefix = tag != null ? '[$tag] ' : '';
      debugPrint('ℹ️ INFO: $prefix$message');
    }
  }

  /// Log cảnh báo (luôn hiển thị, kể cả production)
  static void warning(String message, [String? tag]) {
    final prefix = tag != null ? '[$tag] ' : '';
    debugPrint('⚠️ WARNING: $prefix$message');
  }

  /// Log lỗi (luôn hiển thị, kể cả production)
  static void error(String message, [Object? error, StackTrace? stackTrace, String? tag]) {
    final prefix = tag != null ? '[$tag] ' : '';
    debugPrint('❌ ERROR: $prefix$message');
    if (error != null) {
      debugPrint('   Error object: $error');
    }
    if (stackTrace != null && kDebugMode) {
      debugPrint('   Stack trace:\n$stackTrace');
    }
  }

  /// Log network request (chỉ debug mode)
  static void network(String method, String url, [int? statusCode]) {
    if (kDebugMode) {
      final status = statusCode != null ? ' [$statusCode]' : '';
      debugPrint('🌐 NETWORK: $method $url$status');
    }
  }

  /// Log FCM/Push notification (chỉ debug mode)
  static void fcm(String message) {
    if (kDebugMode) {
      debugPrint('📱 FCM: $message');
    }
  }
}
