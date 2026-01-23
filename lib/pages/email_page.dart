import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../globals.dart' as globals;
import "checkin_page.dart";
import '../login_page/register_page.dart';
import 'config_time_page.dart';
import 'logs_page.dart';
import 'employee_list_page.dart';
import 'package:flutter/services.dart';

class EmailPage extends StatefulWidget {
  const EmailPage({super.key});

  @override
  State<EmailPage> createState() => _EmailPageState();
}

class _EmailPageState extends State<EmailPage> {
  final TextEditingController _customerController = TextEditingController();
  final TextEditingController _email1Controller = TextEditingController();
  final TextEditingController _email2Controller = TextEditingController();
  final TextEditingController _email3Controller = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  int? _selectedDay;
  late String url;
  bool _isLoading = false;
  String _statusMessage = "";
  bool _isSuccess = true;
  int _currentIndex = 3; // Mặc định chọn tab Settings
  late List<bool> _selected;
  late List<String> labels;
  @override
  void initState() {
    super.initState();
    url = "${globals.API_BASE_URL}/config";
    loadConfig();
    // labels = globals.gUserLogin == "hradmin"
    //     ? ["Time", "Email", "Register"]
    //     : ["Time", "Email"];
    labels = ["Time", "Email"];

    _selected = List.generate(labels.length, (index) => index == 1);
  }

  Future<void> loadConfig() async {
   

    try {
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        setState(() {
          _customerController.text = data['customer_name'] ?? 'VIP';
          _email1Controller.text =
              data['email_address1'] ?? 'baolan1385@gmail.com';
          _email2Controller.text =
              data['email_address2'] ?? 'baolan1385@gmail.com';
          _email3Controller.text =
              data['email_address3'] ?? 'baolan1385@gmail.com';
          _timeController.text = data['email_time'] ?? '08:00';
          _selectedDay = data['email_day'] != null
              ? int.tryParse(data['email_day'])
              : 1;
        });
      } else {
        setDefaults();
      }
    } catch (e) {
      setDefaults();
    }
  }

  void setDefaults() {
    setState(() {
      _customerController.text = 'VIP';
      _email1Controller.text = 'baolan1385@gmail.com';
      _email2Controller.text = 'baolan1385@gmail.com';
      _email3Controller.text = 'baolan1385@gmail.com';
      _timeController.text = '08:00';
      _selectedDay = 1;
    });
  }

  Future<void> sendConfig() async {
    setState(() {
      _isLoading = true;
      _statusMessage = "";
    });

    Map<String, dynamic> payload = {
      "customer_name": _customerController.text,
      "email_address1": _email1Controller.text,
      "email_address2": _email2Controller.text,
      "email_address3": _email3Controller.text,
      "email_day": _selectedDay.toString(),
      "email_time": _timeController.text,
    };

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200) {
        setState(() {
          _statusMessage = "Configuration successful ✅";
          _isSuccess = true;
        });
      } else {
        setState(() {
          _statusMessage = "Lỗi server: ${response.statusCode}";
          _isSuccess = false;
        });
      }
    } catch (e) {
      setState(() {
        _statusMessage = "Lỗi kết nối: $e";
        _isSuccess = false;
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
    // Ẩn message sau 3 giây
    Future.delayed(const Duration(seconds: 3), () {
      setState(() {
        _statusMessage = "";
      });
    });
  }

  @override
  void dispose() {
    _customerController.dispose();
    _email1Controller.dispose();
    _email2Controller.dispose();
    _email3Controller.dispose();
    _timeController.dispose();
    super.dispose();
  }

  InputDecoration buildInputDecoration(
    String label,
    IconData icon, {
    Color? color,
    String? hint,
  }) {
    final c = color ?? Colors.blue;

    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: c),
      floatingLabelStyle: TextStyle(color: c),
      prefixIcon: Icon(icon, color: c),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.withOpacity(0.4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent, // nền trong suốt (hoặc tím nhạt)
        statusBarIconBrightness: Brightness.dark, // icon + chữ đen
        statusBarBrightness: Brightness.light, // cho iOS
      ),
    );
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: SafeArea(
          child: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.purple.shade100,
            elevation: 0,
            centerTitle: true,
            title: Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(20),
              ),
              padding: EdgeInsets.zero,
              child: ToggleButtons(
                borderRadius: BorderRadius.zero,
                borderWidth: 0,
                renderBorder: false,
                fillColor: Colors.transparent,
                selectedBorderColor: Colors.transparent,
                selectedColor: Colors.white,
                color: Colors.grey.shade700,
                constraints: const BoxConstraints(minWidth: 110, minHeight: 40),
                isSelected: _selected,
                onPressed: (index) async {
                  setState(() {
                    for (int i = 0; i < _selected.length; i++) {
                      _selected[i] = i == index;
                    }
                  });

                  if (index == 0) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (c) => ConfigTimePage()),
                    );
                  } else if (index == 1) {
                  } else if (index == 2) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (c) => RegisterPage()),
                    );
                  }
                },
                children: List.generate(labels.length, (index) {
                  final bool isActive = _selected[index];
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeInOut,
                    width: 90,
                    height: 28,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isActive ? Colors.blue : Colors.transparent,
                      borderRadius: BorderRadius.circular(isActive ? 18 : 8),
                      border: Border.all(
                        color: isActive ? Colors.blue : Colors.transparent,
                        width: isActive ? 1.4 : 0,
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: Colors.blue.withOpacity(0.15),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        color: isActive ? Colors.white : Colors.grey.shade800,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              TextField(
                controller: _customerController,
                decoration: buildInputDecoration(
                  "Customer name*",
                  Icons.person,
                  color: Colors.red,
                ),
                // style: TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email1Controller,
                decoration: buildInputDecoration(
                  "Sender email",
                  Icons.email,
                  color: Colors.blue,
                ),
                // style: TextStyle(color: Colors.blue),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email2Controller,
                decoration: buildInputDecoration(
                  "Recipient email 1",
                  Icons.email_outlined,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email3Controller,
                decoration: buildInputDecoration(
                  "Recipient email 2",
                  Icons.email_outlined,
                  color: Colors.orange,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _selectedDay,
                      decoration: buildInputDecoration(
                        "Ngày gửi",
                        Icons.date_range,
                      ),
                      items: List.generate(31, (index) => index + 1)
                          .map(
                            (day) => DropdownMenuItem(
                              value: day,
                              child: Text(day.toString().padLeft(2, '0')),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedDay = value;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _timeController,
                      readOnly: true,
                      decoration: buildInputDecoration(
                        "Giờ gửi",
                        Icons.access_time,
                      ),
                      onTap: () async {
                        TimeOfDay? pickedTime = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.now(),
                        );

                        if (pickedTime != null) {
                          final String formattedTime =
                              pickedTime.hour.toString().padLeft(2, '0') +
                              ':' +
                              pickedTime.minute.toString().padLeft(2, '0');
                          setState(() {
                            _timeController.text = formattedTime;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _isLoading
                  ? const CircularProgressIndicator()
                  : SizedBox(
                      width: 200,
                      height: 40,
                      child: ElevatedButton(
                        onPressed: sendConfig,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.all(0),
                        ),
                        child: Ink(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.blue[400]!,
                                Colors.blueGrey[400]!,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Container(
                            alignment: Alignment.center,
                            child: const Text(
                              "Save Config",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
              const SizedBox(height: 20),
              if (_statusMessage.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  // decoration: BoxDecoration(
                  //   color: _isSuccess ? Colors.green[100] : Colors.red[100],
                  //   borderRadius: BorderRadius.circular(8),
                  // ),
                  child: Text(
                    _statusMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _isSuccess ? Colors.green[800] : Colors.red[800],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          child: Container(
            height: 70,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Color(0xFF7367F0), Color(0xFF74ABE2)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              backgroundColor: Colors.green.shade100, // để hiện gradient
              currentIndex: _currentIndex,
              selectedItemColor: Colors.purple,
              unselectedItemColor: Colors.grey,
              onTap: (index) async {
                if (index == 0) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => CheckinPage()),
                  );
                } else if (index == 1) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => LogsPage()),
                  );
                } else if (index == 2 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => EmployeeListPage()),
                  );
                } else {
                  setState(() {
                    _currentIndex = index;
                  });
                }
              },
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.check_circle),
                  label: "Timekeeping",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.history),
                  label: "History",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.admin_panel_settings),
                  label: "HR",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person),
                  label: "Settings",
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
