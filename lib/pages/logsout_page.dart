import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'config_time_page.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals;
import 'checkin_page.dart';
import 'logs_page.dart';
import 'logsin_page.dart';
import 'employee_list_page.dart';
import 'package:flutter/services.dart';

class LogsOutPage extends StatefulWidget {
  const LogsOutPage({super.key});

  @override
  State<LogsOutPage> createState() => _LogsOutPageState();
}

class _LogsOutPageState extends State<LogsOutPage> {
  List<LogItem> logs = [];
  bool isLoading = true;
  String errorMessage = '';
  String filterMode = 'date';
  String selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());
  late String _urllogs;
  String searchName = '';
  int _currentIndex = 1; // mặc định "History"

  // pagination
  int currentPage = 1;
  int totalPages = 1;
  int limit = 10; // logs per page

  final List<bool> _selected = [false, false, true];

  @override
  void initState() {
    super.initState();
    fetchLogs();
  }

  void _buildUrl() {
    String queryParam = filterMode == 'month'
        ? 'month=$selectedMonth'
        : 'date=$selectedDate';
    _urllogs =
        "${globals.API_BASE_URL}/logs?$queryParam&user=${globals.gUserLogin}&page=$currentPage&limit=$limit";
  }

  Future<void> fetchLogs() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    _buildUrl();

    try {
      final response = await http
          .get(Uri.parse(_urllogs))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final List<dynamic> newLogs = json['logs'] ?? [];
        totalPages = json['total_pages'] ?? 1;

        final freshLogs = newLogs.map((e) {
          return LogItem(
            e['checkout_time'] ?? '',
            e['name'] ?? '',
            e['image_out_base64'],
            Color(int.tryParse(e['dotColor'] ?? '0xff0000ff') ?? 0xff0000ff),
            isStranger: e['isStranger'] ?? false,
            address: e['location'],
            ca: int.tryParse(e['ca']?.toString() ?? '') ?? 0,
          );
        }).toList();

        if (!mounted) return;
        setState(() {
          logs = freshLogs;
          isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          errorMessage = '❌ Server returned error: ${response.statusCode}';
          isLoading = false;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        errorMessage = '⚠️ Connection timed out. Please try again';
        isLoading = false;
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        errorMessage =
            '⚠️ Network connection lost. Please check your Wi-Fi or server.';
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = '❌ Unknown error: $e';
        isLoading = false;
      });
    }
  }

  Widget buildPagination() {
    List<Widget> pages = [];

    void addPageButton(int page) {
      pages.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: page == currentPage
                  ? Colors.blue
                  : Colors.grey.shade300,
              foregroundColor: page == currentPage
                  ? Colors.white
                  : Colors.black,
              minimumSize: const Size(36, 36),
              padding: EdgeInsets.zero,
            ),
            onPressed: page == currentPage
                ? null
                : () {
                    setState(() => currentPage = page);
                    fetchLogs();
                  },
            child: Text("$page", style: const TextStyle(fontSize: 14)),
          ),
        ),
      );
    }

    // Previous button
    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_back_ios, size: 16),
        onPressed: currentPage > 1
            ? () {
                setState(() => currentPage--);
                fetchLogs();
              }
            : null,
      ),
    );

    if (totalPages <= 7) {
      for (int i = 1; i <= totalPages; i++) addPageButton(i);
    } else {
      addPageButton(1);
      int start = currentPage - 1;
      int end = currentPage + 1;
      if (start <= 2) start = 2;
      if (end >= totalPages - 1) end = totalPages - 1;

      if (start > 2) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );
      }

      for (int i = start; i <= end; i++) addPageButton(i);

      if (end < totalPages - 1) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );
      }

      addPageButton(totalPages);
    }

    // Next button
    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_forward_ios, size: 16),
        onPressed: currentPage < totalPages
            ? () {
                setState(() => currentPage++);
                fetchLogs();
              }
            : null,
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: pages),
    );
  }

  Future<void> pickDate() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(selectedDate),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        selectedDate = DateFormat('yyyy-MM-dd').format(picked);
      });
      fetchLogs();
    }
  }

  Future<void> pickMonth() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse('$selectedMonth-01'),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      helpText: 'Select month',
    );
    if (picked != null) {
      setState(() {
        selectedMonth = DateFormat('yyyy-MM').format(picked);
      });
      fetchLogs();
    }
  }

  // Hàm helper để lấy avatar an toàn
  ImageProvider<Object> getAvatar(String? avatarBase64) {
    if (avatarBase64 == null || avatarBase64.isEmpty) {
      return const AssetImage('assets/logo1.png');
    }

    try {
      // Loại bỏ khoảng trắng/newline
      final cleaned = avatarBase64.replaceAll(RegExp(r'\s'), '');
      final bytes = base64Decode(cleaned);
      return MemoryImage(bytes);
    } catch (e) {
      // Nếu decode fail → trả về ảnh mặc định
      return const AssetImage('assets/logo1.png');
    }
  }

  String formatTime(String fullTime) {
    try {
      final dt = DateTime.parse(fullTime);
      return DateFormat('HH:mm:ss').format(dt); // chỉ giờ:phút:giây
    } catch (e) {
      // Nếu parse fail, fallback hiển thị nguyên chuỗi
      return fullTime;
    }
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
      // backgroundColor: Colors.white,
      // extendBodyBehindAppBar: false,
      // resizeToAvoidBottomInset: false,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: SafeArea(
          child: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.purple.shade100,
            elevation: 0,
            centerTitle: true,
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            title: Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.all(0),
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
                      MaterialPageRoute(builder: (c) => Logsinpage()),
                    );
                  } else if (index == 1) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (c) => LogsPage()),
                    );
                  } else if (index == 2) {}
                },
                children: List.generate(3, (index) {
                  final labels = ["Check-in", "All", "Check-out"];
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
      body: SafeArea(
        child: Column(
          children: [
            // Filter row (ngày/tháng)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  // const Text(
                  //   'Check-out logs:',
                  //   style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  // ),
                  const SizedBox(width: 60),
                  DropdownButton<String>(
                    value: filterMode,
                    items: const [
                      DropdownMenuItem(value: 'date', child: Text('📅 By day')),
                      DropdownMenuItem(
                        value: 'month',
                        child: Text('🗓️ By month'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          filterMode = value;
                          currentPage = 1;
                        });
                        fetchLogs();
                      }
                    },
                    isDense: true,
                    iconSize: 20,
                    style: const TextStyle(fontSize: 13, color: Colors.black),
                  ),
                  const SizedBox(width: 20),
                  if (filterMode == 'date')
                    TextButton.icon(
                      onPressed: pickDate,
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(
                        selectedDate,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  if (filterMode == 'month')
                    TextButton.icon(
                      onPressed: pickMonth,
                      icon: const Icon(Icons.calendar_month, size: 18),
                      label: Text(
                        selectedMonth,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
            // ListView logs
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : errorMessage.isNotEmpty
                  ? Center(
                      child: Text(
                        errorMessage,
                        style: const TextStyle(color: Colors.red),
                      ),
                    )
                  : logs.isEmpty
                  ? const Center(
                      child: Text(
                        "No logs found",
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      key: ValueKey(logs.length),
                      padding: const EdgeInsets.all(0),
                      physics: const BouncingScrollPhysics(),
                      itemCount: logs.length,
                      itemBuilder: (context, index) {
                        final item = logs[index];

                        // Nếu không có avatar hoặc dữ liệu cần thiết → skip
                        if (item.avatarBase64 == null ||
                            item.avatarBase64!.isEmpty) {
                          return const SizedBox.shrink(); // không hiển thị gì
                        }

                        return Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black12,
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundImage: getAvatar(item.avatarBase64),
                                backgroundColor: Colors.transparent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: item.isStranger
                                            ? Colors.red
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.address ?? "Unknow address",
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    "Ca ${item.ca}",
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.blueGrey,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatTime(item.time),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            // Pagination widget
            if (!isLoading && logs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: buildPagination(),
              ),
          ],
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
              backgroundColor: Colors.green.shade100,
              currentIndex: _currentIndex,
              selectedItemColor: Colors.purple,
              unselectedItemColor: Colors.grey,
              onTap: (index) async {
                if (index == 0) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => CheckinPage()),
                  );
                } else if (index == 2 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => EmployeeListPage()),
                  );
                } else if (index == 3 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ConfigTimePage()),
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

class LogItem {
  final String time;
  final String name;
  final String? avatarBase64;
  final Color dotColor;
  final bool isStranger;
  final String? address;
  final int ca;

  LogItem(
    this.time,
    this.name,
    this.avatarBase64,
    this.dotColor, {
    this.isStranger = false,
    this.address,
    int? ca, // nhận nullable
  }) : ca = ca ?? 0; // nếu null → 0
}
