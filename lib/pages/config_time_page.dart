import 'package:flutter/material.dart';
import 'logs_page.dart';
import 'package:intl/intl.dart';
import '../globals.dart' as globals;
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'checkin_page.dart';
import 'email_page.dart';
import '../login_page/register_page.dart';
import 'employee_list_page.dart';
import 'package:flutter/services.dart';

class ConfigTimePage extends StatefulWidget {
  const ConfigTimePage({super.key});

  @override
  State<ConfigTimePage> createState() => _ConfigTimePageState();
}

class _ConfigTimePageState extends State<ConfigTimePage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);
  int _lateGraceMinutes = 10;
  int _earlyLeaveGraceMinutes = 10;
  int _allowedLateTimesPerMonth = 3;
  int _allowedEarlyLeavePerMonth = 2;
  int _autoCheckoutOffsetMinutes = 60;
  List<String> _workdays = [];
  String _statusMessage = "";
  bool _isSuccess = true;
  bool _loading = true;
  String? _error;
  int _currentIndex = 3; // Mặc định chọn tab Settings
  late List<bool> _selected;
  late List<String> labels;
  final List<String> _allDays = [
    "Mon",
    "Tue",
    "Wed",
    "Thu",
    "Fri",
    "Sat",
    "Sun",
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _fetchConfig();
    // labels = globals.gUserLogin == "hradmin"
    //     ? ["Time", "Email", "Register"]
    //     : ["Time", "Email"];
    labels = ["Time", "Email"];
    _selected = List.generate(labels.length, (index) => index == 0);
  }

  Future<void> _fetchConfig() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final url = Uri.parse(
        "${globals.API_BASE_URL}/attendance_config",
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _startTime = _parseTime(data['start_time']) ?? _startTime;
          _endTime = _parseTime(data['end_time']) ?? _endTime;
          _lateGraceMinutes = data['late_grace_minutes'] ?? _lateGraceMinutes;
          _earlyLeaveGraceMinutes = data['early_leave_grace_minutes'] ?? _earlyLeaveGraceMinutes;
          _allowedLateTimesPerMonth = data['allowed_late_times_per_month'] ?? _allowedLateTimesPerMonth;
          _allowedEarlyLeavePerMonth = data['allowed_early_leave_per_month'] ?? _allowedEarlyLeavePerMonth;
          _autoCheckoutOffsetMinutes = data['auto_checkout_offset_minutes'] ?? _autoCheckoutOffsetMinutes;
          _workdays = List<String>.from(data['working_days'] ?? []);
          _loading = false;
        });
        _controller.forward();
      } else {
        throw Exception("Server returned error");
      }
    } catch (e) {
      setState(() {
        _loading = false;
        _isSuccess = false;
        _error = "Không thể tải cấu hình, hiển thị mặc định.";
      });
      _controller.forward();
    }
  }

  TimeOfDay? _parseTime(String? timeStr) {
    if (timeStr == null) return null;
    try {
      final format = DateFormat.Hm();
      final dt = format.parse(timeStr);
      return TimeOfDay(hour: dt.hour, minute: dt.minute);
    } catch (_) {
      return null;
    }
  }

  Future<void> _selectTime(bool isStart) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _saveConfig() async {
    setState(() {
      _statusMessage = "";
    });

    final url = Uri.parse(
      "${globals.API_BASE_URL}/attendance_config",
    );
    final body = json.encode({
      'start_time':
          "${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}",
      'end_time':
          "${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}",
      'late_grace_minutes': _lateGraceMinutes,
      'early_leave_grace_minutes': _earlyLeaveGraceMinutes,
      'allowed_late_times_per_month': _allowedLateTimesPerMonth,
      'allowed_early_leave_per_month': _allowedEarlyLeavePerMonth,
      'auto_checkout_offset_minutes': _autoCheckoutOffsetMinutes,
      'working_days': _workdays,
    });

    try {
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: body,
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
    }

    // Ẩn message sau 3 giây
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _statusMessage = "";
        });
      }
    });
  }

  Widget _buildTimeCard(String label, TimeOfDay time, bool isStart) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: Colors.purple[10], // màu nền nhạt cho cả card
      child: ListTile(
        leading: const Icon(Icons.access_time, color: Colors.green),
        title: Text(
          label,
          style: const TextStyle(color: Colors.green, fontSize: 14),
        ),
        subtitle: Text(
          time.format(context),
          style: const TextStyle(fontSize: 14, color: Colors.green),
        ),
        trailing: const Icon(Icons.edit, color: Colors.green),
        onTap: () => _selectTime(isStart),
      ),
    );
  }

  Widget _buildTimeCardEnd(String label, TimeOfDay time, bool isStart) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: Colors.purple[10], // nền nhạt đỏ cho End Time
      child: ListTile(
        leading: const Icon(Icons.access_time, color: Colors.red),
        title: Text(
          label,
          style: const TextStyle(color: Colors.red, fontSize: 14),
        ),
        subtitle: Text(
          time.format(context),
          style: const TextStyle(fontSize: 14, color: Colors.red),
        ),
        trailing: const Icon(Icons.edit, color: Colors.red),
        onTap: () => _selectTime(isStart),
      ),
    );
  }

  Widget _buildStepper(String label, int value, Function(int) onChanged) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      color: Colors.purple[10],
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: Colors.blue),
              ),
            ),
            const SizedBox(width: 8),
            _NumberTextField(
              value: value,
              onChanged: onChanged,
              color: Colors.blue,
              suffix: 'min',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepperEnd(String label, int value, Function(int) onChanged) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      color: Colors.purple[10],
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: Colors.purple),
              ),
            ),
            const SizedBox(width: 8),
            _NumberTextField(
              value: value,
              onChanged: onChanged,
              color: Colors.purple,
              suffix: 'min',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepperTimes(String label, int value, Function(int) onChanged) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      color: Colors.orange[50],
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: Colors.orange),
              ),
            ),
            const SizedBox(width: 8),
            _NumberTextField(
              value: value,
              onChanged: onChanged,
              color: Colors.orange,
              suffix: 'times',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkdays() {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: _allDays.map((day) {
            final isSelected = _workdays.contains(day);
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _workdays.remove(day);
                    } else {
                      _workdays.add(day);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 40, // chiều cao cố định
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.green.shade500
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: Colors.blue.shade200,
                              blurRadius: 6,
                            ),
                          ]
                        : [],
                  ),
                  child: Text(
                    day,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
                    // Time tab -> hiện tại không push
                  } else if (index == 1) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (c) => EmailPage()),
                    );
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

      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : FadeTransition(
              opacity: _fadeAnimation,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ListView(
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const Text(
                      "Working Time",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    _buildTimeCard("Start Time", _startTime, true),
                    _buildTimeCardEnd("End Time", _endTime, false),

                    const SizedBox(height: 12),
                    const Text(
                      "Grace Period (Flexibility)",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    _buildStepper(
                      "Late Grace",
                      _lateGraceMinutes,
                      (val) => setState(() => _lateGraceMinutes = val),
                    ),
                    _buildStepperEnd(
                      "Early Leave Grace",
                      _earlyLeaveGraceMinutes,
                      (val) => setState(() => _earlyLeaveGraceMinutes = val),
                    ),

                    const SizedBox(height: 12),
                    const Text(
                      "Monthly Quota",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    _buildStepperTimes(
                      "Allowed Late Times/Month",
                      _allowedLateTimesPerMonth,
                      (val) => setState(() => _allowedLateTimesPerMonth = val),
                    ),
                    _buildStepperTimes(
                      "Allowed Early Leave/Month",
                      _allowedEarlyLeavePerMonth,
                      (val) => setState(() => _allowedEarlyLeavePerMonth = val),
                    ),

                    const SizedBox(height: 12),
                    const Text(
                      "Auto Checkout",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    _buildStepper(
                      "Auto Checkout Offset",
                      _autoCheckoutOffsetMinutes,
                      (val) => setState(() => _autoCheckoutOffsetMinutes = val),
                    ),

                    const SizedBox(height: 12),
                    const Text(
                      "Workdays",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    _buildWorkdays(),

                    const SizedBox(height: 30),

                    Center(
                      child: SizedBox(
                        width: 200, // chiều ngang cố định
                        height: 45,
                        child: ElevatedButton(
                          onPressed: _saveConfig,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: EdgeInsets.zero,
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
                            color: _isSuccess
                                ? Colors.green[800]
                                : Colors.red[800],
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

// StatefulWidget riêng cho NumberTextField để controller không bị recreate
class _NumberTextField extends StatefulWidget {
  final int value;
  final Function(int) onChanged;
  final Color color;
  final String suffix;

  const _NumberTextField({
    required this.value,
    required this.onChanged,
    required this.color,
    required this.suffix,
  });

  @override
  State<_NumberTextField> createState() => _NumberTextFieldState();
}

class _NumberTextFieldState extends State<_NumberTextField> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(_NumberTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Chỉ update controller nếu giá trị thay đổi từ bên ngoài và khác với text hiện tại
    if (widget.value.toString() != _controller.text) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 80,
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
        ],
        style: TextStyle(fontSize: 14, color: widget.color, fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          suffix: Text(widget.suffix, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color.withOpacity(0.5)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color, width: 2),
          ),
        ),
        onChanged: (val) {
          if (val.isEmpty) return;
          final newValue = int.tryParse(val);
          if (newValue != null && newValue >= 0) {
            widget.onChanged(newValue);
          }
        },
      ),
    );
  }
}
