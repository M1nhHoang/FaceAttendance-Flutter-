import 'package:shared_preferences/shared_preferences.dart';

/// Service quản lý cấu hình server
/// Cho phép người dùng nhập IP và Port của server riêng
class ServerConfigService {
  static const String _keyServerIp = 'server_ip';
  static const String _keyServerPort = 'server_port';
  static const String _keyIsConfigured = 'is_server_configured';

  /// Kiểm tra xem đã cấu hình server chưa
  static Future<bool> isConfigured() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsConfigured) ?? false;
  }

  /// Lưu cấu hình server (IP và Port)
  static Future<bool> saveServerConfig({
    required String ip,
    required String port,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Xóa khoảng trắng thừa
      final cleanIp = ip.trim();
      final cleanPort = port.trim();
      
      // Kiểm tra input không rỗng
      if (cleanIp.isEmpty || cleanPort.isEmpty) {
        return false;
      }
      
      // Lưu vào SharedPreferences
      await prefs.setString(_keyServerIp, cleanIp);
      await prefs.setString(_keyServerPort, cleanPort);
      await prefs.setBool(_keyIsConfigured, true);
      
      return true;
    } catch (e) {
      print('Error saving server config: $e');
      return false;
    }
  }

  /// Lấy địa chỉ IP server đã lưu
  static Future<String?> getServerIp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyServerIp);
  }

  /// Lấy Port server đã lưu
  static Future<String?> getServerPort() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyServerPort);
  }

  /// Lấy URL server đầy đủ (http://IP:Port)
  static Future<String?> getServerUrl() async {
    final ip = await getServerIp();
    final port = await getServerPort();
    
    if (ip == null || port == null) {
      return null;
    }
    
    // Kiểm tra xem IP đã có http:// hoặc https:// chưa
    String formattedIp = ip;
    if (!ip.startsWith('http://') && !ip.startsWith('https://')) {
      formattedIp = 'http://$ip';
    }
    
    return '$formattedIp:$port';
  }

  /// Xóa cấu hình server (để cấu hình lại)
  static Future<bool> clearServerConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyServerIp);
      await prefs.remove(_keyServerPort);
      await prefs.setBool(_keyIsConfigured, false);
      return true;
    } catch (e) {
      print('Error clearing server config: $e');
      return false;
    }
  }

  /// Validate IP address format (cơ bản)
  static bool validateIp(String ip) {
    if (ip.isEmpty) return false;
    
    // Cho phép domain hoặc IP
    // Nếu có http:// hoặc https:// thì bỏ qua phần đó
    String checkIp = ip;
    if (ip.startsWith('http://')) {
      checkIp = ip.substring(7);
    } else if (ip.startsWith('https://')) {
      checkIp = ip.substring(8);
    }
    
    // Kiểm tra cơ bản: không chứa khoảng trắng
    return !checkIp.contains(' ');
  }

  /// Validate port number
  static bool validatePort(String port) {
    if (port.isEmpty) return false;
    
    // Kiểm tra là số
    final portNumber = int.tryParse(port);
    if (portNumber == null) return false;
    
    // Kiểm tra trong khoảng hợp lệ
    return portNumber > 0 && portNumber <= 65535;
  }
}
