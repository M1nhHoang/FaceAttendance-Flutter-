import 'package:flutter/material.dart';

import '../api/api.dart';
import 'add_users_page.dart';

/// Add a person. HR or admin.
///
/// Replaces v1's `/register`, which was also the public sign-up route and which
/// created a `station` account when the username happened to be the word
/// "station". There is no self-registration in v2 and a kiosk is a device, so this
/// screen has one job: create an employee, then enrol their face.
class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});

  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final _loginNameController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _employeeCodeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _positionController = TextEditingController();
  final _teamController = TextEditingController();
  final _emailController = TextEditingController();

  Role _role = Role.employee;
  bool _isLoading = false;
  String? _errorText;

  @override
  void dispose() {
    _loginNameController.dispose();
    _fullNameController.dispose();
    _employeeCodeController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _positionController.dispose();
    _teamController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final code = _employeeCodeController.text.trim();
    final fullName = _fullNameController.text.trim();

    // Only these two are required by the server. A person with no login name and
    // no password still exists and can be recognised at a kiosk -- they simply
    // cannot sign in, which is the right shape for staff who never use the app.
    if (code.isEmpty || fullName.isEmpty) {
      setState(() => _errorText = 'Cần mã nhân viên và họ tên');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final employee = await Api.employees.create(
        employeeCode: code,
        fullName: fullName,
        loginName: _loginNameController.text.trim(),
        password: _passwordController.text,
        role: _role,
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        position: _positionController.text.trim(),
        team: _teamController.text.trim(),
      );

      if (!mounted) return;
      // Straight into enrolment: an employee with no face cannot be recognised,
      // so the account on its own does nothing yet.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => AddUserPage(employee)),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // 409 is a duplicate employee_code or login_name, and the server names
        // which one -- worth showing verbatim.
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: true,
        title: const Text(
          'Thêm nhân viên',
          style: TextStyle(
            color: Colors.purple,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 50,
              backgroundImage: AssetImage('assets/logo1.png'),
            ),
            const SizedBox(height: 24),
            _field(_employeeCodeController, 'Mã nhân viên *', Icons.badge_outlined),
            const SizedBox(height: 12),
            _field(_fullNameController, 'Họ tên *', Icons.person),
            const SizedBox(height: 12),
            _field(_loginNameController, 'Tên đăng nhập', Icons.person_outline),
            const SizedBox(height: 12),
            _field(
              _passwordController,
              'Mật khẩu',
              Icons.lock_outline,
              obscure: true,
            ),
            const SizedBox(height: 12),
            _field(_positionController, 'Chức vụ', Icons.work_outline),
            const SizedBox(height: 12),
            _field(_teamController, 'Nhóm', Icons.groups),
            const SizedBox(height: 12),
            _field(
              _phoneController,
              'Số điện thoại',
              Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            _field(
              _emailController,
              'Email',
              Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            // The role is the whole authorisation model now, so it is set here
            // explicitly rather than inferred from the login name.
            //
            // Only an admin may create an admin. The server does NOT enforce this
            // on creation -- it takes whatever role the body names -- which means
            // an HR account could otherwise mint an admin and sign in as it,
            // going around the rule that only an admin may change a role. Not
            // offering it here is a courtesy, not a control; the server still
            // needs the same check.
            DropdownButtonFormField<Role>(
              initialValue: _role,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.security),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(30)),
                ),
              ),
              items: [
                for (final role in Role.values)
                  if (role != Role.admin || Session.instance.role.isAdmin)
                    DropdownMenuItem(value: role, child: Text(role.label)),
              ],
              onChanged: (value) => setState(() => _role = value ?? Role.employee),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 200,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _create,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple.shade400,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'Lưu và đăng ký khuôn mặt',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (_errorText != null)
              Text(
                _errorText!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      decoration: InputDecoration(
        prefixIcon: Icon(icon),
        hintText: hint,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(30)),
        ),
      ),
    );
  }
}
