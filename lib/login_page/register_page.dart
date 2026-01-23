import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals;
import "../pages/add_users_page.dart";
class RegisterPage extends StatefulWidget {
  @override
  _RegisterPageState createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _usernameController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _codeController = TextEditingController();
  final _phoneController = TextEditingController();
  final _positionController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _showPassword = false;
  bool _showConfirm = false;
  bool _isLoading = false;
  bool _isFormValid = false;

  String? _errorText;
  String? _successText;

  @override
  void initState() {
    super.initState();
    _usernameController.addListener(_validateForm);
    _fullNameController.addListener(_validateForm);
    _codeController.addListener(_validateForm);
    _phoneController.addListener(_validateForm);
    _positionController.addListener(_validateForm);
    _emailController.addListener(_validateForm);
    _passwordController.addListener(_validateForm);
    _confirmController.addListener(_validateForm);
  }

  void _validateForm() {
    final emailValid = RegExp(
      r"^[a-zA-Z0-9._%-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,4}$",
    ).hasMatch(_emailController.text.trim());
    final phoneValid = RegExp(
      r'^\+?\d{6,15}$',
    ).hasMatch(_phoneController.text.trim());

    setState(() {
      _isFormValid =
          _usernameController.text.trim().isNotEmpty &&
          _fullNameController.text.trim().isNotEmpty &&
          _codeController.text.trim().isNotEmpty &&
          _phoneController.text.trim().isNotEmpty &&
          _positionController.text.trim().isNotEmpty &&
          _emailController.text.trim().isNotEmpty &&
          _passwordController.text.trim().isNotEmpty &&
          _confirmController.text.trim().isNotEmpty &&
          emailValid &&
          phoneValid;
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _fullNameController.dispose();
    _codeController.dispose();
    _phoneController.dispose();
    _positionController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> register() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    final emailValid = RegExp(
      r"^[a-zA-Z0-9._%-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,4}$",
    ).hasMatch(_emailController.text.trim());
    final phoneValid = RegExp(
      r'^\+?\d{6,15}$',
    ).hasMatch(_phoneController.text.trim());

    if (!emailValid) {
      setState(() {
        _errorText = "Invalid email format";
        _isLoading = false;
      });
      return;
    }

    if (!phoneValid) {
      setState(() {
        _errorText = "Invalid phone number";
        _isLoading = false;
      });
      return;
    }

    if (_passwordController.text.trim() != _confirmController.text.trim()) {
      setState(() {
        _errorText = "Passwords do not match!";
        _isLoading = false;
      });
      return;
    }

    try {
      var response = await http.post(
        Uri.parse('${globals.API_BASE_URL}/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': _usernameController.text.trim(),
          'password': _passwordController.text.trim(),
          'full_name': _fullNameController.text.trim(),
          'employee_id': _codeController.text.trim(),
          'phone': _phoneController.text.trim(),
          'position': _positionController.text.trim(),
          'email': _emailController.text.trim(),
        }),
      );

      var data = json.decode(response.body);

      if (data['success']) {
        setState(() {
          _successText =
              "${_usernameController.text.trim()} Registration success!";
          _errorText = null;

          // Xóa dữ liệu trong các ô nhập
          _usernameController.clear();
          _fullNameController.clear();
          _codeController.clear();
          _phoneController.clear();
          _positionController.clear();
          _emailController.clear();
          _passwordController.clear();
          _confirmController.clear();

          _isFormValid = false;
        });
      } else {
        setState(() {
          _errorText = data['message'] ?? 'Registration failed';
          _successText = null;
        });
      }
    } catch (e) {
      setState(() {
        _errorText = 'Server error: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool obscure = false,
    Widget? suffix,
    double height = 50,
    double fontSizeLabel = 14,
    double fontSizeInput = 16,
    Color? color, // thêm màu tùy chỉnh
  }) {
    final c = color ?? Colors.blue; // mặc định xanh dương
    return Container(
      height: height,
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: TextStyle(fontSize: fontSizeInput),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: c,
            fontWeight: FontWeight.w600,
            fontSize: fontSizeLabel,
          ),
          prefixIcon: Icon(icon, color: c),
          suffixIcon: suffix,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: c.withOpacity(0.4)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: c, width: 2),
          ),
          contentPadding: EdgeInsets.symmetric(
            vertical: (height - fontSizeInput - 16) / 2,
            horizontal: 16,
          ),
        ),
      ),
    );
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
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/logo2.png', width: 200, height: 60),
                // SizedBox(height: 8),
                Text(
                  'Create Account',
                  style: TextStyle(
                    fontSize: 14,
                    // fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 4),
                Card(
                  elevation: 8,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  // color: Colors.white,
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        _buildTextField(
                          _usernameController,
                          'Username',
                          Icons.person,
                          color: Colors.blue,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _fullNameController,
                          'Full Name',
                          Icons.person_outline,
                          color: Colors.green,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _codeController,
                          'Employee ID',
                          Icons.numbers,
                          color: Colors.orange,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _phoneController,
                          'Phone',
                          Icons.phone,
                          color: Colors.red,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _positionController,
                          'Position',
                          Icons.work,
                          color: Colors.purple,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _emailController,
                          'Email',
                          Icons.email,
                          color: Colors.teal,
                        ),
                        SizedBox(height: 8),
                        _buildTextField(
                          _passwordController,
                          'Password',
                          Icons.lock,
                          obscure: !_showPassword,
                          suffix: IconButton(
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                        SizedBox(height: 16),
                        _buildTextField(
                          _confirmController,
                          'Confirm Password',
                          Icons.lock_outline,
                          obscure: !_showConfirm,
                          suffix: IconButton(
                            icon: Icon(
                              _showConfirm
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () =>
                                setState(() => _showConfirm = !_showConfirm),
                          ),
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
                        SizedBox(height: 16),
                        SizedBox(
                          width: 180,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: (_isFormValid && !_isLoading)
                                ? register
                                : null,
                            style: ButtonStyle(
                              padding: MaterialStateProperty.all(
                                EdgeInsets.zero,
                              ),
                              shape: MaterialStateProperty.all(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(30),
                                ),
                              ),
                              backgroundColor: MaterialStateProperty.all(
                                Colors.transparent,
                              ),
                              elevation: MaterialStateProperty.all(0),
                              // Remove default shadow
                            ),
                            child: Ink(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color.fromARGB(255, 93, 58, 131), // tím đậm
                                    Color.fromARGB(
                                      255,
                                      22,
                                      88,
                                      201,
                                    ), // xanh sáng
                                  ],
                                ),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(30),
                                ),
                              ),
                              child: Container(
                                alignment: Alignment.center,
                                child: _isLoading
                                    ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 3,
                                        ),
                                      )
                                    : Text(
                                        'Register',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 8),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AddUserPage(
                                  _usernameController.text.trim(),
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'Already have an account? Login',
                            style: TextStyle(color: Colors.blueAccent),
                          ),
                        ),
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
