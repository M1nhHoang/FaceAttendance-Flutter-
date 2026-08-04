import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import '../login_page/login_page.dart';
import '../widgets/widgets.dart';
import 'config_time_page.dart';
import 'employee_list_page.dart';
import 'identification_page.dart';
import 'logs_page.dart';

/// The employee's own screen: who they are, and what today's record says.
///
/// Rebuilt around two facts of the v2 contract. First, a check has no direction,
/// so the paired Check-In / Check-Out buttons are gone -- there is one action and
/// the server decides at the end of the day which check was the arrival. Second,
/// today is never judged: `GET /checks` returns facts and no verdict, because the
/// day is not over. So nothing here says "late" or "left early"; that appears in
/// History once the day is closed.
class CheckinPage extends StatefulWidget {
  const CheckinPage({super.key});

  @override
  State<CheckinPage> createState() => _CheckinPageState();
}

class _CheckinPageState extends State<CheckinPage> {
  String _timeString = '';
  Timer? _timer;
  bool _isLocaleReady = false;

  Employee? _me;
  DaySummary? _day;
  bool _isLoading = true;
  String _errorMessage = '';
  int _currentIndex = 0;

  final ScrollController _checkListController = ScrollController();

  @override
  void initState() {
    super.initState();

    initializeDateFormatting('vi_VN').then((_) {
      if (!mounted) return;
      setState(() {
        _isLocaleReady = true;
        _timeString = _formatDateTime(DateTime.now());
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_isLocaleReady) _updateTime();
      });
    });

    _load();

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _checkListController.dispose();
    super.dispose();
  }

  void _updateTime() {
    setState(() => _timeString = _formatDateTime(DateTime.now()));
  }

  String _formatDateTime(DateTime moment) {
    if (!_isLocaleReady) return '';
    return DateFormat('EEEE, dd/MM/yyyy', 'vi_VN').format(moment);
  }

  /// Identity and today's checks, in parallel.
  ///
  /// `/me` re-reads the account from the database, so a role change or a
  /// deactivation that happened while the app was closed is picked up here rather
  /// than being discovered later by a 403 on some other screen.
  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final results = await Future.wait([
        Api.auth.me(),
        Api.attendance.today(),
      ]);

      if (!mounted) return;
      setState(() {
        _me = results[0] as Employee;
        _day = results[1] as DaySummary;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // A 401 is already handled globally -- the API layer clears the session
        // and the app returns to the login screen -- so this only has to explain
        // the failures the user can act on.
        _errorMessage = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshDay() async {
    try {
      final day = await Api.attendance.today();
      if (!mounted) return;
      setState(() => _day = day);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    }
  }

  /// One action, no direction.
  Future<void> _onCheck() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const IdentificationPage()),
    );
    await _refreshDay();
  }

  Future<void> _logout() async {
    await Api.auth.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  /// Minutes between the first and last check so far.
  ///
  /// A span, not a payable figure and not a verdict: the day is still running and
  /// a second check means the person stepped out, not that they finished.
  int get _minutesPresent => _day?.minutesSoFar ?? 0;

  int get _targetMinutes => _day?.minWorkedMinutes ?? 480;

  String get _presenceLabel => formatMinutes(_minutesPresent);

  String _timeOnly(DateTime? moment) =>
      moment == null ? '--:--' : DateFormat('HH:mm:ss').format(moment);

  Widget _buildStatusLine() {
    final day = _day;
    if (day == null) return const SizedBox.shrink();

    final expected = day.expectedStart;
    return Column(
      children: [
        Text(
          day.status.label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        if (expected != null)
          Text(
            'Giờ vào theo quy định: ${expected.format()}',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        // Stated as unknown, deliberately. One check means the departure was
        // never recorded; showing the arrival time twice would invent one.
        if (day.departureUnknown)
          const Text(
            'Chưa có lượt chấm ra',
            style: TextStyle(fontSize: 12, color: Colors.deepOrange),
          ),
      ],
    );
  }

  /// The day's checks, earliest first. Replaces v1's shift list: there are no
  /// shifts in v2, only the checks themselves.
  Widget _buildCheckList() {
    final checks = _day?.checks ?? const <TimeCheck>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTablet = MediaQuery.of(context).size.width > 600;
        final maxHeight = (constraints.maxHeight * 0.3).clamp(
          150.0,
          isTablet ? 350.0 : 200.0,
        );

        if (checks.isEmpty) {
          return SizedBox(
            height: maxHeight,
            child: const Center(
              child: Text(
                'Hôm nay chưa có lượt chấm nào',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          );
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Scrollbar(
            controller: _checkListController,
            thumbVisibility: true,
            child: ListView.builder(
              controller: _checkListController,
              itemCount: checks.length,
              itemBuilder: (context, index) {
                final check = checks[index];
                final isFirst = index == 0;
                final isLast = index == checks.length - 1 && checks.length > 1;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      if (check.hasPhoto)
                        AuthImage.check(check.id, size: 32)
                      else
                        const Icon(Icons.face, size: 32, color: Colors.grey),
                      const SizedBox(width: 10),
                      Text(
                        _timeOnly(check.loggedAt),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 10),
                      SourceChip(check.source),
                      const Spacer(),
                      // Which check was the arrival is a property of the day, not
                      // of the row, so it is labelled from its position.
                      if (isFirst)
                        const Text(
                          'Vào',
                          style: TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        )
                      else if (isLast)
                        const Text(
                          'Ra',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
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

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final progress =
        (_minutesPresent / (_targetMinutes == 0 ? 480 : _targetMinutes))
            .clamp(0.0, 1.0);
    final canManage = Session.instance.role.canManage;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(0),
        child: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: const Color.fromARGB(255, 179, 166, 228),
          elevation: 0,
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
                decoration: const BoxDecoration(
                  color: Color.fromARGB(255, 179, 166, 228),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(25),
                    bottomRight: Radius.circular(25),
                  ),
                ),
                child: Row(
                  children: [
                    // The enrolled face, from its own endpoint. v1 shipped a
                    // base64 copy of it inside the user_info JSON.
                    if (_me != null)
                      AuthImage.face(_me!.id, size: 80)
                    else
                      const CircleAvatar(
                        radius: 40,
                        child: Icon(Icons.person, size: 36),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greeting(),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            _me?.displayName ?? 'Đang tải ...',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          Text(
                            _me?.subtitle ?? '',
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
                      tooltip: 'Đăng xuất',
                      onPressed: _logout,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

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
                                  tween: Tween(begin: 0, end: progress),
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
                                  // Not "total working hours": that is decided
                                  // when the day closes, and this span includes
                                  // any time spent away in the middle of it.
                                  const Text(
                                    'Thời gian có mặt',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  Text(
                                    _presenceLabel,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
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
                          const SizedBox(height: 12),
                          _buildStatusLine(),
                          const SizedBox(height: 12),
                          if (_isLoading)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: CircularProgressIndicator(),
                            )
                          else if (_errorMessage.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  Text(
                                    _errorMessage,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.red),
                                  ),
                                  TextButton(
                                    onPressed: _load,
                                    child: const Text('Thử lại'),
                                  ),
                                ],
                              ),
                            )
                          else
                            _buildCheckList(),
                          const SizedBox(height: 15),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // One button. There is nothing to pair it with: the first check of
              // the day is the arrival and the last is the departure, so the app
              // cannot know which this one will turn out to be.
              SizedBox(
                height: 50,
                width: MediaQuery.of(context).size.width * 0.9,
                child: ElevatedButton.icon(
                  onPressed: _onCheck,
                  icon: const Icon(Icons.center_focus_strong),
                  label: const Text('Chấm công'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),

              const SizedBox(height: 25),

              Padding(
                padding: EdgeInsets.zero,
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
                        backgroundColor: Colors.green.shade100,
                        currentIndex: _currentIndex,
                        selectedItemColor: Colors.purple,
                        unselectedItemColor: Colors.grey,
                        onTap: (index) async {
                          if (index == 1) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const LogsPage()),
                            );
                          } else if (index == 2 && canManage) {
                            // Gated on the role the server sent, not on a
                            // username the client held. v1 compared the typed
                            // name to the literal "hradmin" here.
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const EmployeeListPage(),
                              ),
                            );
                          } else if (index == 3 && canManage) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ConfigTimePage(),
                              ),
                            );
                          } else {
                            setState(() => _currentIndex = index);
                          }
                        },
                        items: const [
                          BottomNavigationBarItem(
                            icon: Icon(Icons.check_circle),
                            label: 'Chấm công',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.history),
                            label: 'Lịch sử',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.admin_panel_settings),
                            label: 'Nhân sự',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.settings),
                            label: 'Cài đặt',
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
