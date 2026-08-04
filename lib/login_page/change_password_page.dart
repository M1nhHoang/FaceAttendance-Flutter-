import 'package:flutter/material.dart';

import '../api/api.dart';

/// Reset one person's password. HR or admin.
///
/// This is a reset, not a change: the profile route takes a new password and does
/// not ask for the old one, so there is no "current password" field to fill in and
/// pretending otherwise would suggest a check that does not happen.
///
/// It is also not self-service. `PATCH /employees/<id>` requires HR or admin, so
/// the v1 change-password screen -- reachable from the login page by anyone who
/// typed a username -- has no v2 equivalent an employee can use alone. The entry
/// point is now the employee list, and [employee] is who is being reset.
class ChangePasswordPage extends StatefulWidget {
  final Employee employee;

  const ChangePasswordPage({super.key, required this.employee});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _showNew = false;
  bool _showConfirm = false;

  String? _errorText;
  String? _successText;

  @override
  void dispose() {
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _newController.text;
    if (password.isEmpty) {
      setState(() => _errorText = 'Nhập mật khẩu mới');
      return;
    }
    if (password != _confirmController.text) {
      setState(() => _errorText = 'Hai mật khẩu không khớp');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    try {
      await Api.employees.update(widget.employee.id, password: password);
      if (!mounted) return;
      setState(() {
        _successText = 'Đã đặt lại mật khẩu';
        _isLoading = false;
      });
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // 403 when an HR account tries to set someone else's password and the
        // server reserves that for an admin.
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  Widget _passwordField({
    required String title,
    required TextEditingController controller,
    required bool show,
    required VoidCallback toggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: !show,
          style: const TextStyle(color: Colors.black),
          decoration: InputDecoration(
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
                show ? Icons.visibility_off : Icons.visibility,
                color: Colors.grey[600],
              ),
              onPressed: toggle,
            ),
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
              Color(0xFFCE9FFC),
              Color(0xFF7367F0),
              Color(0xFF74ABE2),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 40),
                  Image.asset(
                    'assets/logo2.png',
                    width: 200,
                    height: 60,
                    fit: BoxFit.contain,
                  ),
                  const Text(
                    'Đặt lại mật khẩu',
                    style: TextStyle(fontSize: 14, color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 0,
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          // Who this affects, stated and not editable: an editable
                          // username here was how v1 let a reset land on the wrong
                          // account.
                          Text(
                            widget.employee.displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            widget.employee.loginName == null
                                ? 'Chưa có tên đăng nhập'
                                : 'Đăng nhập: ${widget.employee.loginName}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 20),
                          _passwordField(
                            title: 'Mật khẩu mới',
                            controller: _newController,
                            show: _showNew,
                            toggle: () => setState(() => _showNew = !_showNew),
                          ),
                          const SizedBox(height: 16),
                          _passwordField(
                            title: 'Nhập lại mật khẩu mới',
                            controller: _confirmController,
                            show: _showConfirm,
                            toggle: () =>
                                setState(() => _showConfirm = !_showConfirm),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _errorText!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ],
                          if (_successText != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _successText!,
                              style: const TextStyle(color: Colors.green),
                            ),
                          ],
                          const SizedBox(height: 24),
                          SizedBox(
                            width: 180,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                              ),
                              child: Ink(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color.fromARGB(255, 91, 50, 136),
                                      Color.fromARGB(255, 22, 88, 201),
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
                                          'Cập nhật',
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
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
