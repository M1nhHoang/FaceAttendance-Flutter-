// globals.dart
library myapp.globals;

import 'package:http/http.dart' as http;
import 'config/app_config.dart';

// ⚠️ DEPRECATED: Không dùng trực tiếp gIPAddress nữa
// Dùng AppConfig.serverUrl thay thế
String gUserLogin = "";
String gUserId = "";
String gFcmToken = "";

// API Base URL with v1 prefix - tự động dùng production server khi build release
String get API_BASE_URL => AppConfig.apiBaseUrl;
String get API_ROOT => AppConfig.apiRoot;

// Health check endpoint
Future<bool> checkServerHealth() async {
  try {
    final response = await http.get(Uri.parse('$API_ROOT/'));
    return response.statusCode == 200;
  } catch (e) {
    return false;
  }
}
