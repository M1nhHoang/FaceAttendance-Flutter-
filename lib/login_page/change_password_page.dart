import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals; // Chứa biến gIPAddress, gUserLogin
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _ChangePasswordPageState createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _usernameController = TextEditingController();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  String? _errorText;
  String? _successText;

  Future<void> changePassword() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    if (_usernameController.text.trim().isEmpty) {
      setState(() {
        _errorText = "Username is required!";
        _isLoading = false;
      });
      return;
    }

    if (_newController.text.trim() != _confirmController.text.trim()) {
      setState(() {
        _errorText = "New passwords do not match!";
        _isLoading = false;
      });
      return;
    }

    try {
      var response = await http.post(
        Uri.parse('${globals.API_BASE_URL}/change_password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': _usernameController.text.trim(),
          'current_password': _currentController.text.trim(),
          'new_password': _newController.text.trim(),
        }),
      );
      var data = json.decode(response.body);

      if (data['success']) {
        setState(() {
          _successText = data['message'] ?? 'Password changed successfully!';
        });
        await Future.delayed(Duration(seconds: 2));
        // ignore: use_build_context_synchronously
        Navigator.pop(context);
      } else {
        setState(() {
          _errorText = data['message'] ?? 'Failed to change password';
        });
      }
    } catch (e) {
      setState(() {
        // _errorText = 'Server error: $e';
        _errorText = 'Please check your connection or server status!';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Widget buildInputField({
    required String title,
    required String hint,
    required TextEditingController controller,
    bool obscure = false,
    bool show = false,
    bool showToggle = false,
    VoidCallback? toggle,
    IconData? prefixIcon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: obscure && !show,
          style: const TextStyle(color: Colors.black),
          decoration: InputDecoration(
            hintText: hint,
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
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, color: Colors.grey[600])
                : null,
            suffixIcon: showToggle
                ? IconButton(
                    icon: Icon(
                      show ? Icons.visibility_off : Icons.visibility,
                      color: Colors.grey[600],
                    ),
                    onPressed: toggle,
                  )
                : null,
          ),
        ),
      ],
    );
  }

  Widget buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool show,
    required VoidCallback toggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: !show,
      style: TextStyle(fontSize: 16), // font input
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontSize: 14,
          color: Colors.indigo.shade700,
          fontWeight: FontWeight.w600,
        ),
        prefixIcon: Icon(Icons.lock, color: Colors.indigo.shade700),
        suffixIcon: IconButton(
          icon: Icon(show ? Icons.visibility_off : Icons.visibility),
          onPressed: toggle,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.indigo.shade50,
        contentPadding: EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 16,
        ), // tăng chiều cao
      ),
    );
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
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: 40),
                // Logo
                Image.asset(
                  'assets/logo2.png',
                  width: 200,
                  height: 60,
                  fit: BoxFit.contain,
                ),
                // SizedBox(height: 8),
                Text(
                  'Change Password',
                  style: TextStyle(
                    fontSize: 14,
                    // fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                SizedBox(height: 8),

                Card(
                  elevation: 0,
                  color: Colors.white.withOpacity(0.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Column(
                      children: [
                        // Username
                        buildInputField(
                          title: "User Name",
                          hint: "Enter user name",
                          controller: _usernameController,
                          // prefixIcon: Icons.person,
                        ),
                        SizedBox(height: 16),
                        buildInputField(
                          title: "Current Password",
                          hint: "Enter current password",
                          controller: _currentController,
                          obscure: true,
                          show: _showCurrent,
                          showToggle: true,
                          toggle: () =>
                              setState(() => _showCurrent = !_showCurrent),
                          // prefixIcon: Icons.lock_clock,
                        ),
                        SizedBox(height: 16),
                        buildInputField(
                          title: "New Password",
                          hint: "Enter new password",
                          controller: _newController,
                          obscure: true,
                          show: _showNew,
                          showToggle: true,
                          toggle: () => setState(() => _showNew = !_showNew),
                          // prefixIcon: Icons.lock_open,
                        ),
                        SizedBox(height: 16),
                        buildInputField(
                          title: "Confirm New Password",
                          hint: "Re-enter new password",
                          controller: _confirmController,
                          obscure: true,
                          show: _showConfirm,
                          showToggle: true,
                          toggle: () =>
                              setState(() => _showConfirm = !_showConfirm),
                          // prefixIcon: Icons.lock_reset,
                        ),

                        if (_errorText != null) ...[
                          SizedBox(height: 12),
                          Text(
                            _errorText!,
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ],
                        if (_successText != null) ...[
                          SizedBox(height: 12),
                          Text(
                            _successText!,
                            style: TextStyle(color: Colors.green),
                          ),
                        ],

                        SizedBox(height: 24),
                        SizedBox(
                          width: 180,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : changePassword,
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              backgroundColor:
                                  Colors.transparent, // để lộ gradient
                              shadowColor:
                                  Colors.transparent, // bỏ shadow mặc định
                            ),
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color.fromARGB(255, 91, 50, 136), // tím đậm
                                    Color.fromARGB(
                                      255,
                                      22,
                                      88,
                                      201,
                                    ), // xanh sáng
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Container(
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 28,
                                ),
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
                                        'Update Password',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),

                        // SizedBox(height: 12),
                        // Link quay lại login
                        // TextButton(
                        //   onPressed: () {
                        //     Navigator.pop(context);
                        //   },
                        //   child: Text(
                        //     'Already have an account? Login',
                        //     style: TextStyle(color: Colors.blue.shade700),
                        //   ),
                        // ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
