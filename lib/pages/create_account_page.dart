import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals; // 👈 file chứa gIPAddress
import 'add_users_page.dart';

class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});

  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _employeeIdController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _positionController = TextEditingController();
  final TextEditingController _teamController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  bool _isLoading = false;
  String? _errorText;
  String? _successText;

  Future<void> _registerUser() async {
    final username = _usernameController.text.trim();
    final fullName = _fullNameController.text.trim();
    final employeeId = _employeeIdController.text.trim();
    final phone = _phoneController.text.trim();
    final position = _positionController.text.trim();
    final team = _teamController.text.trim();
    final email = _emailController.text.trim();

    // Nếu là station → chỉ validate username
    if (username.toLowerCase() == "station") {
      if (username.isEmpty) {
        setState(() {
          _errorText = "Please fill in username";
        });
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _errorText = null);
        });
        return;
      }
    } else {
      // Nếu không phải station → validate tất cả
      if (username.isEmpty ||
          fullName.isEmpty ||
          employeeId.isEmpty ||
          phone.isEmpty ||
          position.isEmpty ||
          team.isEmpty ||
          email.isEmpty) {
        setState(() {
          _errorText = "Please fill in all required fields";
        });
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _errorText = null);
        });
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    try {
      var response = await http.post(
        Uri.parse('${globals.API_BASE_URL}/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': username.toLowerCase(),
          'password': "123",
          'full_name': username.toLowerCase() == "station" ? "" : fullName,
          'employee_id': username.toLowerCase() == "station" ? "" : employeeId,
          'phone': username.toLowerCase() == "station" ? "" : phone,
          'position': username.toLowerCase() == "station" ? "" : position,
          'team': username.toLowerCase() == "station" ? "" : team,
          'email': username.toLowerCase() == "station" ? "" : email,
        }),
      );

      var data = json.decode(response.body);

      if (data['success'] == true) {
        if (_usernameController.text.trim().toLowerCase() == "station") {
          if (mounted) {
            Navigator.pop(context);
          }
          return;
        }

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => AddUserPage(username)),
        );
      } else {
        setState(() {
          _errorText = data['message'] ?? 'Registration failed';
        });
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) setState(() => _errorText = null);
        });
      }
    } catch (e) {
      setState(() {
        _errorText = 'Server error: $e';
      });
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _errorText = null);
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isStation =
        _usernameController.text.trim().toLowerCase() == "station";

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          "Create account",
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
            // Avatar
            CircleAvatar(
              radius: 50,
              backgroundImage: const AssetImage("assets/logo1.png"),
            ),
            const SizedBox(height: 24),

            // Form fields
            _buildTextField(
              _usernameController,
              "User name",
              Icons.person_outline,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),

            if (!isStation) ...[
              _buildTextField(_fullNameController, "Full name", Icons.person),
              const SizedBox(height: 12),
              _buildTextField(
                _positionController,
                "Position",
                Icons.work_outline,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _employeeIdController,
                "Employee ID",
                Icons.badge_outlined,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _phoneController,
                "Phone number",
                Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              _buildTextField(_teamController, "Team", Icons.groups),
              const SizedBox(height: 12),
              _buildTextField(
                _emailController,
                "Email",
                Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
            ],

            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: 200,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _registerUser,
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
                        "Save",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            if (_successText != null)
              Text(_successText!, style: const TextStyle(color: Colors.green)),
            if (_errorText != null)
              Text(_errorText!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    void Function(String)? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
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
