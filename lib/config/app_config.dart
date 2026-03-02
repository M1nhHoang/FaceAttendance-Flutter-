import '../services/server_config_service.dart';

/// App Configuration
/// Quản lý cấu hình server theo môi trường (dev/production)
class AppConfig {
  // ============================================
  // QUAN TRỌNG: CẬP NHẬT URL SERVER PRODUCTION
  // ============================================
  
  /// Production server - Thay bằng URL server cloud thật của bạn
  /// Ví dụ: "https://faceai.yourdomain.com" hoặc "http://IP_PUBLIC:8000"
  static const String PRODUCTION_SERVER = "http://171.244.41.218:5000";
  
  /// Development server - Dùng cho testing local
  static const String DEV_SERVER = "http://171.244.41.218:5000";
  
  // ============================================
  // DYNAMIC CONFIGURATION
  // ============================================
  
  /// Cached server URL từ SharedPreferences
  static String? _cachedServerUrl;
  
  /// Reload cấu hình server từ SharedPreferences
  static Future<void> reloadServerConfig() async {
    _cachedServerUrl = await ServerConfigService.getServerUrl();
  }
  
  // ============================================
  // AUTO CONFIG - KHÔNG CẦN SỬA
  // ============================================
  
  /// Tự động chọn server dựa trên build mode hoặc cấu hình người dùng
  /// - Ưu tiên: Cấu hình người dùng (nếu có)
  /// - Fallback: Release build dùng PRODUCTION_SERVER, Debug build dùng DEV_SERVER
  static String get serverUrl {
    // Nếu có cấu hình từ người dùng thì dùng cấu hình đó
    if (_cachedServerUrl != null && _cachedServerUrl!.isNotEmpty) {
      return _cachedServerUrl!;
    }
    
    // Nếu không có, fallback về cấu hình mặc định
    const bool isProduction = bool.fromEnvironment('dart.vm.product');
    return isProduction ? PRODUCTION_SERVER : DEV_SERVER;
  }
  
  /// API v1 base URL
  static String get apiBaseUrl => "$serverUrl/api/v1";
  
  /// API root URL
  static String get apiRoot => serverUrl;
  
  // ============================================
  // APP INFO
  // ============================================
  
  static const String appName = "Face Attendance";
  static const String appVersion = "1.0.0";
  
  /// Có log debug info không (chỉ trong debug mode)
  static bool get isDebugMode {
    bool inDebugMode = false;
    assert(inDebugMode = true); // chỉ true ở debug mode
    return inDebugMode;
  }
}
