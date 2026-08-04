import 'package:flutter/material.dart';

import '../api/api.dart';
import '../pages/checkin_page.dart';
import '../pages/server_config_page.dart';
import '../pages/station_setup_page.dart';
import '../main.dart'; // FCMService
import '../config/app_config.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _showPassword = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    // Server URL được quản lý tự động bởi AppConfig
    // Debug mode: dùng DEV_SERVER
    // Release mode: dùng PRODUCTION_SERVER
    FCMService.initFCM();
  }

  Future<void> login() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      // The token and the signed-in person are stored by the API layer; nothing
      // here has to remember a username to send back on later calls, and nothing
      // decides privilege from one. Everyone lands on the same screen -- what
      // they may do is decided by employee.role, which the server also enforces.
      await Api.auth.login(
        loginName: _usernameController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const CheckinPage()),
      );
    } on ApiException catch (error) {
      setState(() {
        // The server's own message, which distinguishes a wrong password from a
        // deactivated account from an unreachable host.
        _errorText = error.isNetwork
            ? error.message
            : 'Đăng nhập thất bại: ${error.message}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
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
                          minHeight: screenHeight * 0.4,
                          maxHeight: screenHeight * 0.8,
                        ),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              "Username",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _usernameController,
                              style: const TextStyle(color: Colors.black),
                              decoration: InputDecoration(
                                hintText: "Enter username",
                                filled: true,
                                fillColor: Colors.white,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 16,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            const Text(
                              "Password",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _passwordController,
                              obscureText: !_showPassword,
                              style: const TextStyle(color: Colors.black),
                              decoration: InputDecoration(
                                hintText: "Enter password",
                                filled: true,
                                fillColor: Colors.white,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 16,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none,
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: Colors.grey,
                                  ),
                                  onPressed: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                ),
                              ),
                            ),

                            if (_errorText != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _errorText!,
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            ],

                            SizedBox(height: isTablet ? 40 : 30),

                            Align(
                              alignment: Alignment.center,
                              child: SizedBox(
                                width: isTablet ? 240 : 180,
                                height: isTablet ? 60 : 50,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30),
                                    ),
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                  ),
                                  onPressed: _isLoading ? null : login,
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
                                              "Sign In",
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

                            const SizedBox(height: 20),

                            // Kiosk mode replaces the v1 "Change Password" link
                            // here. Changing your own password is not reachable
                            // in v2: the profile route requires HR or admin, so
                            // a reset is done for you from the employee list.
                            TextButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const StationSetupPage(),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.point_of_sale,
                                color: Colors.white,
                                size: 18,
                              ),
                              label: const Text(
                                'Kiosk mode',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                            ),

                            // Nút cấu hình server
                            TextButton.icon(
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const ServerConfigPage(),
                                  ),
                                );
                                // Reload server config sau khi quay lại
                                await AppConfig.reloadServerConfig();
                              },
                              icon: const Icon(
                                Icons.settings,
                                color: Colors.white70,
                                size: 18,
                              ),
                              label: const Text(
                                'Server Configuration',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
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
}
