// globals.dart
library myapp.globals;

import 'package:http/http.dart' as http;

String gIPAddress = " http://192.168.1.13:5000"; // Có thể dùng late nếu chắc chắn sẽ gán trước khi dùng
String gUserLogin = "";
String gUserId = "";
String gFcmToken = "";

// API Base URL with v1 prefix
String get API_BASE_URL => "http://${gIPAddress}:5000/api/v1";
String get API_ROOT => "http://${gIPAddress}:5000";

// Health check endpoint
Future<bool> checkServerHealth() async {
  try {
    final response = await http.get(Uri.parse('$API_ROOT/'));
    return response.statusCode == 200;
  } catch (e) {
    return false;
  }
}
