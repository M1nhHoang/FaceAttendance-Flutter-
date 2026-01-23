import 'package:flutter/material.dart';
import 'identification_page.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals;
import 'logs_page.dart';
import 'config_time_page.dart';
import 'employee_list_page.dart';
import '../login_page/login_page.dart';

class CheckinPage extends StatefulWidget {
  const CheckinPage({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _CheckinPageState createState() => _CheckinPageState();
}

final String avatarUrl = "https://i.pravatar.cc/150";

class _CheckinPageState extends State<CheckinPage> {
  String _timeString = '';
  Timer? _timer;
  bool _isLocaleReady = false;

  DateTime? _checkinTime;
  DateTime? _checkoutTime;

  // --- New fields ---
  List<Map<String, dynamic>> logs = [];
  bool isLoadingLogs = false;
  String errorMessage = '';
  int totalTimeSecondsFromServer = 0; // lấy từ row đầu tiên

  // --- User info fields ---
  String userFullName = '';
  String userPosition = '';
  String? userImageBase64;
  ImageProvider? _avatarImageProvider;
  int _currentIndex = 0;
  @override
  void initState() {
    super.initState();

    // Initialize locale
    initializeDateFormatting('vi_VN').then((_) {
      setState(() {
        _isLocaleReady = true;
        _timeString = _formatDateTime(DateTime.now());
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (_isLocaleReady) _updateTime();
      });
    });

    fetchUserInfo(); // <-- API user_info
    fetchTodayLogs(); // <-- API logs

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
    );
  }

  final ScrollController _shiftListController = ScrollController();
  @override
  void dispose() {
    _timer?.cancel();
    _shiftListController.dispose();
    super.dispose();
  }

  void _updateTime() {
    setState(() {
      _timeString = _formatDateTime(DateTime.now());
    });
  }

  String _formatDateTime(DateTime dateTime) {
    if (!_isLocaleReady) return '';
    return DateFormat('EEEE, dd/MM/yyyy', 'en_US').format(dateTime);
  }

  Future<void> _onCheckIn() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IdentificationPage(title: "check_in"),
      ),
    );
    fetchTodayLogs();
  }

  void _onCheckOut() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IdentificationPage(title: "check_out"),
      ),
    );
    fetchTodayLogs();
  }

  Duration get totalDuration {
    if (_checkinTime != null && _checkoutTime != null) {
      return _checkoutTime!.difference(_checkinTime!);
    }
    return Duration.zero;
  }

  double get totalHoursDouble => totalDuration.inSeconds / 3600.0;

  Duration get serverTotalDuration =>
      Duration(seconds: totalTimeSecondsFromServer);
  double get serverTotalHoursDouble => totalTimeSecondsFromServer / 3600.0;

  double get displayHours => (totalTimeSecondsFromServer > 0)
      ? serverTotalHoursDouble
      : totalHoursDouble;
  Duration get displayDuration =>
      (totalTimeSecondsFromServer > 0) ? serverTotalDuration : totalDuration;

  String get formattedTotal => _formatDuration(displayDuration);

  String _formatDuration(Duration duration) {
    return "${duration.inHours.toString().padLeft(2, '0')} : "
        "${duration.inMinutes.remainder(60).toString().padLeft(2, '0')} : "
        "${duration.inSeconds.remainder(60).toString().padLeft(2, '0')}";
  }

  // --- User info API ---
  Future<void> fetchUserInfo() async {
         final url =
           "${globals.API_BASE_URL}/user_info?user=${globals.gUserLogin}";
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);
        if (jsonData['status'] == 'success') {
          final user = jsonData['user'];
          setState(() {
            userFullName = user['full_name'] ?? '';
            userPosition = user['position'] ?? '';
            userImageBase64 = user['image_normal_base64'];

            if (userImageBase64 != null) {
              _avatarImageProvider = MemoryImage(
                base64Decode(userImageBase64!),
              );
            } else {
              _avatarImageProvider = NetworkImage("https://i.pravatar.cc/150");
            }
          });
        }
      }
    } catch (e) {
      print("fetchUserInfo error: $e");
    }
  }

  // --- Logs API ---
  String _buildTodayUrl() {
    String today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      return "${globals.API_BASE_URL}/logs/daily?date=$today&user=${globals.gUserLogin}";
  }

  DateTime? _parseDateTime(dynamic v) {
    if (v == null) return null;
    try {
      if (v is int) return DateTime.fromMillisecondsSinceEpoch(v * 1000);
      if (v is double)
        return DateTime.fromMillisecondsSinceEpoch((v * 1000).toInt());
      if (v is String) {
        final s = v.trim();
        if (s.contains(' ')) return DateTime.parse(s.replaceFirst(' ', 'T'));
        return DateTime.parse(s);
      }
    } catch (e) {}
    return null;
  }

  int _parseInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  Future<void> fetchTodayLogs() async {
    if (!mounted) return;
    setState(() {
      isLoadingLogs = true;
      errorMessage = '';
    });

    final url = _buildTodayUrl();

    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);
        final List<dynamic> newLogs = jsonData['logs'] ?? [];

        if (!mounted) return;
        setState(() {
          logs = newLogs.map((e) => Map<String, dynamic>.from(e)).toList();
          if (logs.isNotEmpty) {
            totalTimeSecondsFromServer =
                _parseInt(logs.first['total_time']) * 60;
            _checkinTime = _parseDateTime(logs.last['checkin_time']);
            _checkoutTime = _parseDateTime(logs.last['checkout_time']);
          } else {
            totalTimeSecondsFromServer = 0;
            _checkinTime = null;
            _checkoutTime = null;
          }
          isLoadingLogs = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          errorMessage = '❌ Server trả về lỗi: ${response.statusCode}';
          isLoadingLogs = false;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        errorMessage = '⚠️ Kết nối quá thời gian. Vui lòng thử lại.';
        isLoadingLogs = false;
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        errorMessage = '⚠️ Mất kết nối mạng. Kiểm tra wifi/server.';
        isLoadingLogs = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = '❌ Lỗi không xác định: $e';
        isLoadingLogs = false;
      });
    }
  }

  String _formatTime(String? datetime) {
    if (datetime == null || datetime.isEmpty) return "--";
    try {
      final dt = DateTime.parse(datetime);
      return DateFormat("HH:mm:ss").format(dt);
    } catch (_) {
      return "--";
    }
  }

  Widget _buildShiftList() {
    if (logs.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // ✅ Chiều cao tính theo phần trăm vùng hiển thị
          double height = constraints.maxHeight * 0.3;

          // ✅ Xác định thiết bị: tablet nếu chiều rộng > 600px
          bool isTablet = MediaQuery.of(context).size.width > 600;

          // ✅ Giới hạn linh hoạt theo thiết bị
          double maxClamp = isTablet ? 350 : 200;
          return SizedBox(
            height: height.clamp(150, maxClamp), // Giới hạn min-max
            child: Padding(
              padding: const EdgeInsets.only(top: 16.0),
              child: Row(
                children: const [
                  Text(
                    "Shift 1:",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Online --:--:--",
                      style: TextStyle(color: Colors.green),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Offline --:--:--",
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    final sortedLogs = List<Map<String, dynamic>>.from(logs)
      ..sort((a, b) => (b['ca'] ?? 0).compareTo(a['ca'] ?? 0));

    return LayoutBuilder(
      builder: (context, constraints) {
        double listHeight = constraints.maxHeight * 0.3;
        // ✅ Xác định tablet hay không
        bool isTablet = MediaQuery.of(context).size.width > 600;

        // ✅ Giới hạn khác nhau cho tablet / phone
        double maxClamp = isTablet ? 350 : 200;
        return ConstrainedBox(
          constraints: BoxConstraints(
        maxHeight: listHeight.clamp(150, maxClamp),
      ),
          child: Scrollbar(
            controller: _shiftListController,
            thumbVisibility: true,
            child: ListView.builder(
              controller: _shiftListController,
              itemCount: sortedLogs.length,
              itemBuilder: (context, index) {
                final log = sortedLogs[index];
                final ca = log['ca'] ?? index + 1;
                final checkin = _formatTime(log['checkin_time']);
                final checkout = _formatTime(log['checkout_time']);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    children: [
                      SizedBox(
                        width: constraints.maxWidth * 0.2,
                        child: Text(
                          "Shift $ca:",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: constraints.maxWidth * 0.4,
                        child: Text(
                          "Online $checkin",
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: constraints.maxWidth * 0.4,
                        child: Text(
                          "Offline $checkout",
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }


  String getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return "Good Morning";
    } else if (hour >= 12 && hour < 18) {
      return "Good Afternoon";
    } else {
      return "Good Evening";
    }
  }

  @override
  Widget build(BuildContext context) {
    double progressValue = displayHours / 8.0;
    if (progressValue > 1) progressValue = 1.0;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(0),
        child: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color.fromARGB(255, 179, 166, 228),
                  const Color.fromARGB(255, 179, 166, 228),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFF7367F0), Color(0xFF74ABE2)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color.fromARGB(255, 179, 166, 228),
                      const Color.fromARGB(255, 179, 166, 228),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(25),
                    bottomRight: Radius.circular(25),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundImage:
                          _avatarImageProvider ??
                          NetworkImage("https://i.pravatar.cc/150"),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            getGreeting(),
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            userFullName.isNotEmpty
                                ? userFullName
                                : "Loading ...",
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          Text(
                            userPosition.isNotEmpty ? userPosition : "",
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.keyboard_return,
                        color: Colors.purple,
                      ),
                      tooltip: "Logout",
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginPage()),
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              // Work Time Card
              Expanded(
                child: SingleChildScrollView(
                  child: Center(
                    child: Container(
                      width: MediaQuery.of(context).size.width * 0.9,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 206, 198, 207),
                        borderRadius: BorderRadius.circular(40),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 10),

                          // Vòng tròn progress
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              const SizedBox(
                                width: 180,
                                height: 180,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 180,
                                height: 180,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: progressValue),
                                  duration: const Duration(seconds: 2),
                                  builder: (context, value, child) {
                                    return CircularProgressIndicator(
                                      value: value,
                                      strokeWidth: 10,
                                      backgroundColor: Colors.blue,
                                      color: Colors.green.shade500,
                                    );
                                  },
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(height: 16),
                                  const Text(
                                    "Total working hours",
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  Text(
                                    formattedTotal,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _timeString,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          const SizedBox(height: 15),

                          // Danh sách ca làm việc
                          _buildShiftList(), // Bỏ Flexible, dùng SingleChildScrollView

                          const SizedBox(height: 15),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 20),
              // Check-in / Check-out buttons
              SizedBox(
                height: 50,
                width: MediaQuery.of(context).size.width * 0.9,
                child: Row(
                  children: [
                    if (_checkinTime == null && _checkoutTime == null) ...[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _onCheckIn,
                          icon: const Icon(Icons.login),
                          label: const Text("Check-In"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.logout),
                          label: const Text("Check-Out"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.grey,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ] else if (_checkinTime != null &&
                        _checkoutTime == null) ...[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.login),
                          label: const Text("Check-In"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.grey,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _onCheckOut,
                          icon: const Icon(Icons.logout),
                          label: const Text("Check-Out"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent.shade100,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ] else if (_checkinTime != null &&
                        _checkoutTime != null) ...[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            await fetchTodayLogs();
                            setState(() {
                              _checkinTime = null;
                              _checkoutTime = null;
                            });
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text("New Time"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.deepPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: 25),
              // BottomNavigationBar với gradient
              Padding(
                padding: const EdgeInsets.all(0),
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30),
                  ),
                  child: SizedBox(
                    height: 70,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white,
                            Color(0xFF7367F0),
                            Color(0xFF74ABE2),
                          ],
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
                        backgroundColor:
                            Colors.green.shade100, // để hiện gradient
                        currentIndex: _currentIndex,
                        selectedItemColor: Colors.purple,
                        unselectedItemColor: Colors.grey,
                        onTap: (index) async {
                          if (index == 1) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => LogsPage(),
                              ),
                            );
                          } else if (index == 2 &&
                              (globals.gUserLogin == "hradmin" ||
                                  globals.gUserLogin == "hradmin1")) {
                            // await Navigator.push(
                            //   context,
                            //   MaterialPageRoute(
                            //     builder: (context) => CreateAccountPage(),
                            //   ),
                            // );
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => EmployeeListPage(),
                              ),
                            );
                          } else if (index == 3 &&
                              (globals.gUserLogin == "hradmin" ||
                                  globals.gUserLogin == "hradmin1")) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ConfigTimePage(),
                              ),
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
