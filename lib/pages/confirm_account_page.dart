import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/pages/employee_list_page.dart';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals;

class ConfirmAccountPage extends StatefulWidget {
  final String name; // thêm tham số

  const ConfirmAccountPage(this.name, {super.key});

  @override
  State<ConfirmAccountPage> createState() => _ConfirmAccountPageState();
}

class _ConfirmAccountPageState extends State<ConfirmAccountPage> {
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

  MemoryImage? _avatarImage;
  @override
  void initState() {
    super.initState();
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    String loginName = widget.name; // Thay bằng login hiện tại

    try {
      var response = await http.get(
        Uri.parse('${globals.API_BASE_URL}/register_info?user=$loginName'),
        headers: {'Content-Type': 'application/json'},
      );

      var data = json.decode(response.body);

      if (data['status'] == 'success' && data['user'] != null) {
        var user = data['user'];

        setState(() {
          _usernameController.text = user['login_name'] ?? '';
          _fullNameController.text = user['full_name'] ?? '';
          _employeeIdController.text = user['employee_id'] ?? '';
          _phoneController.text = user['phone'] ?? '';
          _positionController.text = user['position'] ?? '';
          _teamController.text = user['team'] ?? '';
          _emailController.text = user['email'] ?? '';

          if (user['image_normal_base64'] != null) {
            _avatarImage = MemoryImage(
              base64Decode(user['image_normal_base64']),
            );
          }
        });
      } else {
        setState(() {
          _errorText = data['message'] ?? 'Cannot load user info';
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

  Future<void> _registerUser() async {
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
          'username': _usernameController.text.trim(),
          'password': "123",
          'full_name': _fullNameController.text.trim(),
          'employee_id': _employeeIdController.text.trim(),
          'phone': _phoneController.text.trim(),
          'position': _positionController.text.trim(),
          'team': _teamController.text.trim(),
          'email': _emailController.text.trim(),
        }),
      );

      var data = json.decode(response.body);

      if (data['success'] == true) {
        setState(() {
          _usernameController.clear();
          _fullNameController.clear();
          _employeeIdController.clear();
          _phoneController.clear();
          _positionController.clear();
          _teamController.clear();
          _emailController.clear();

          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const EmployeeListPage()),
          );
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

  Future<void> _deleteUser() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    String username = _usernameController.text.trim();

    try {
      var response = await http.delete(
        Uri.parse('${globals.API_BASE_URL}/delete_user?username=$username'),
        headers: {'Content-Type': 'application/json'},
      );

      var data = json.decode(response.body);

      if (data['success'] == true) {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const EmployeeListPage()),
        );
      } else {
        setState(() {
          _errorText = data['message'] ?? 'Delete failed';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Edit account"),
        centerTitle: true,
        backgroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            CircleAvatar(
              radius: 50,
              backgroundImage:
                  _avatarImage ?? const AssetImage("assets/logo1.png"),
            ),
            const SizedBox(height: 24),

            _buildTextField(
              _usernameController,
              "User name",
              Icons.person_outline,
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 24),

            // 3 nút: Save, Cancel, Delete
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const EmployeeListPage(),
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey.shade400,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: const Text(
                      "Cancel",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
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
                const SizedBox(width: 10), // khoảng cách giữa các nút
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _deleteUser,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade400,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: const Text(
                      "Delete",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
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
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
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
