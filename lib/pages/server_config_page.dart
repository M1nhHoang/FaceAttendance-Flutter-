import 'package:flutter/material.dart';
import '../services/server_config_service.dart';
import '../config/app_config.dart';
import 'package:http/http.dart' as http;

/// Màn hình cấu hình server
/// Cho phép người dùng nhập IP và Port của server riêng
class ServerConfigPage extends StatefulWidget {
  const ServerConfigPage({Key? key}) : super(key: key);

  @override
  State<ServerConfigPage> createState() => _ServerConfigPageState();
}

class _ServerConfigPageState extends State<ServerConfigPage> {
  final _formKey = GlobalKey<FormState>();
  final _ipController = TextEditingController();
  final _portController = TextEditingController();
  
  bool _isLoading = false;
  bool _isTesting = false;
  String? _testResultMessage;
  bool? _testSuccess;

  @override
  void initState() {
    super.initState();
    _loadExistingConfig();
  }

  /// Load cấu hình hiện tại (nếu có)
  Future<void> _loadExistingConfig() async {
    final ip = await ServerConfigService.getServerIp();
    final port = await ServerConfigService.getServerPort();
    
    if (ip != null) {
      _ipController.text = ip;
    }
    if (port != null) {
      _portController.text = port;
    }
  }

  /// Test kết nối tới server
  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isTesting = true;
      _testResultMessage = null;
      _testSuccess = null;
    });

    try {
      final serverUrl = _buildServerUrl();
      final response = await http
          .get(Uri.parse('$serverUrl/'))
          .timeout(const Duration(seconds: 10));

      setState(() {
        _isTesting = false;
        if (response.statusCode == 200) {
          _testSuccess = true;
          _testResultMessage = 'Kết nối thành công! ✓';
        } else {
          _testSuccess = false;
          _testResultMessage = 'Server phản hồi không hợp lệ (${response.statusCode})';
        }
      });
    } catch (e) {
      setState(() {
        _isTesting = false;
        _testSuccess = false;
        _testResultMessage = 'Không thể kết nối: ${e.toString()}';
      });
    }
  }

  /// Build server URL từ IP và Port
  String _buildServerUrl() {
    String ip = _ipController.text.trim();
    final port = _portController.text.trim();
    
    // Thêm http:// nếu chưa có
    if (!ip.startsWith('http://') && !ip.startsWith('https://')) {
      ip = 'http://$ip';
    }
    
    return '$ip:$port';
  }

  /// Lưu cấu hình và chuyển sang màn hình login
  Future<void> _saveAndContinue() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    final success = await ServerConfigService.saveServerConfig(
      ip: _ipController.text,
      port: _portController.text,
    );

    setState(() => _isLoading = false);

    if (success) {
      // Cập nhật AppConfig để dùng cấu hình mới
      await AppConfig.reloadServerConfig();
      
      // Chuyển sang màn hình login
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/login');
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể lưu cấu hình. Vui lòng thử lại.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFCE9FFC), // tím hồng
              Color(0xFF7367F0), // tím đậm
              Color(0xFF74ABE2), // xanh nhạt
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final screenHeight = constraints.maxHeight;
              final screenWidth = constraints.maxWidth;
              final isTablet = screenWidth > 600; // tablet threshold

              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: isTablet ? 80 : 24,
                    vertical: isTablet ? 60 : 40,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 🔹 Logo động
                      Image.asset(
                        'assets/logo2.png',
                        width: isTablet ? 280 : 200,
                        height: isTablet ? 90 : 60,
                        fit: BoxFit.contain,
                      ),
                      SizedBox(height: isTablet ? 20 : 10),

                      // 🔹 Form Container
                      Container(
                        width: isTablet ? screenWidth * 0.9 : double.infinity,
                        constraints: BoxConstraints(
                          minHeight: screenHeight * 0.5,
                          maxHeight: screenHeight * 0.9,
                        ),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 🔹 Icon và tiêu đề
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.storage,
                                    size: 28,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Cấu hình Server',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Nhập địa chỉ IP và Port của server',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 20),

                              // 🔹 Trường nhập IP
                              const Text(
                                'Địa chỉ IP Server',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _ipController,
                                style: const TextStyle(color: Colors.black),
                                decoration: InputDecoration(
                                  hintText: 'Ví dụ: 192.168.1.100',
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                    horizontal: 16,
                                  ),
                                  prefixIcon: const Icon(Icons.computer, color: Colors.grey),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                keyboardType: TextInputType.url,
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Vui lòng nhập địa chỉ IP';
                                  }
                                  if (!ServerConfigService.validateIp(value)) {
                                    return 'Địa chỉ IP không hợp lệ';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              // 🔹 Trường nhập Port
                              const Text(
                                'Port',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _portController,
                                style: const TextStyle(color: Colors.black),
                                decoration: InputDecoration(
                                  hintText: 'Ví dụ: 5000',
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                    horizontal: 16,
                                  ),
                                  prefixIcon: const Icon(Icons.settings_ethernet, color: Colors.grey),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                keyboardType: TextInputType.number,
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Vui lòng nhập Port';
                                  }
                                  if (!ServerConfigService.validatePort(value)) {
                                    return 'Port không hợp lệ (1-65535)';
                                  }
                                  return null;
                                },
                              ),

                              const SizedBox(height: 20),

                              // 🔹 Nút Test Connection
                              OutlinedButton.icon(
                                onPressed: _isTesting ? null : _testConnection,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white70),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                ),
                                icon: _isTesting
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                        ),
                                      )
                                    : const Icon(Icons.wifi_find),
                                label: Text(
                                  _isTesting ? 'Đang kiểm tra...' : 'Kiểm tra kết nối',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),

                              // 🔹 Kết quả test
                              if (_testResultMessage != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _testSuccess == true
                                        ? Colors.green.withOpacity(0.2)
                                        : Colors.red.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _testSuccess == true ? Colors.green : Colors.red,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _testSuccess == true ? Icons.check_circle : Icons.error,
                                        color: _testSuccess == true ? Colors.green : Colors.red,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _testResultMessage!,
                                          style: TextStyle(
                                            color: _testSuccess == true ? Colors.green : Colors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 24),

                              // 🔹 Nút Lưu và Tiếp tục
                              Align(
                                alignment: Alignment.center,
                                child: SizedBox(
                                  width: 200,
                                  height: 50,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(30),
                                      ),
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                    ),
                                    onPressed: _isLoading ? null : _saveAndContinue,
                                    child: Ink(
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF6A11CB),
                                            Color(0xFF2575FC),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(30),
                                      ),
                                      child: Container(
                                        alignment: Alignment.center,
                                        child: _isLoading
                                            ? const SizedBox(
                                                width: 24,
                                                height: 24,
                                                child: CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 3,
                                                ),
                                              )
                                            : const Text(
                                                'Lưu cấu hình',
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }
}
