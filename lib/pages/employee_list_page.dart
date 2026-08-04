import 'package:flutter/material.dart';

import '../api/api.dart';
import '../login_page/change_password_page.dart';
import '../widgets/widgets.dart';
import 'add_users_page.dart';
import 'checkin_page.dart';
import 'config_time_page.dart';
import 'create_account_page.dart';
import 'logs_page.dart';

/// The roster. HR and admin.
///
/// The local `Employee` class this file used to declare is gone: the API layer's
/// model is the one thing that knows `employee_code` is not `id`. v1 conflated
/// them under a JSON key named `employee_id`, and the real data shows why that
/// cannot hold -- three separate accounts there share the code `001`.
class EmployeeListPage extends StatefulWidget {
  const EmployeeListPage({super.key});

  @override
  State<EmployeeListPage> createState() => _EmployeeListPageState();
}

class _EmployeeListPageState extends State<EmployeeListPage> {
  static const _pageSize = 50;

  List<Employee> _employees = [];
  String? _filterTeam;
  bool _showInactive = false;
  bool _isLoading = true;
  String? _errorText;
  int _offset = 0;
  int _total = 0;
  int _currentIndex = 2;

  bool get _isAdmin => Session.instance.role.isAdmin;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    try {
      final page = await Api.employees.list(
        includeInactive: _showInactive,
        limit: _pageSize,
        offset: _offset,
      );
      if (!mounted) return;
      setState(() {
        _employees = page.items;
        _total = page.total;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  /// Soft delete. The person stops being recognised; their history stays.
  ///
  /// Their face rows are removed, which is why reactivating someone is not enough
  /// to make the camera know them again -- the face has to be enrolled afresh.
  Future<void> _deactivate(Employee employee) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Vô hiệu hoá ${employee.displayName}?'),
        content: const Text(
          'Người này sẽ không được nhận diện nữa và dữ liệu khuôn mặt bị xoá. '
          'Lịch sử chấm công vẫn được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Vô hiệu hoá', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final removed = await Api.employees.deactivate(employee.id);
      if (!mounted) return;
      _toast('Đã vô hiệu hoá, xoá $removed bản ghi khuôn mặt', true);
      await _fetch();
    } on ApiException catch (error) {
      if (!mounted) return;
      // 403 covers the two guards that make this route safe: nobody may
      // deactivate their own account, and only an admin may deactivate an admin.
      _toast(error.message, false);
    }
  }

  Future<void> _reactivate(Employee employee) async {
    try {
      await Api.employees.reactivate(employee.id);
      if (!mounted) return;
      _toast('Đã kích hoạt lại. Cần đăng ký lại khuôn mặt.', true);
      await _fetch();
    } on ApiException catch (error) {
      if (!mounted) return;
      _toast(error.message, false);
    }
  }

  void _toast(String message, bool good) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textAlign: TextAlign.center),
        backgroundColor: good ? Colors.green : Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openFaceEnrolment(Employee employee) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddUserPage(employee)),
    );
    await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _employees
        .where((e) => _filterTeam == null || e.team == _filterTeam)
        .toList();

    final grouped = <String, List<Employee>>{};
    for (final employee in visible) {
      grouped.putIfAbsent(employee.team ?? 'Chưa phân nhóm', () => []).add(employee);
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: const Text(
          'Danh sách nhân viên',
          style: TextStyle(
            fontSize: 18,
            color: Colors.purple,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _showInactive ? 'Ẩn người đã nghỉ' : 'Hiện người đã nghỉ',
            icon: Icon(_showInactive ? Icons.visibility_off : Icons.visibility),
            onPressed: () {
              setState(() {
                _showInactive = !_showInactive;
                _offset = 0;
              });
              _fetch();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorText != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_errorText!, style: const TextStyle(color: Colors.red)),
                      TextButton(onPressed: _fetch, child: const Text('Thử lại')),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.group),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(30),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        hint: const Text('Tất cả nhóm'),
                        initialValue: _filterTeam,
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('Tất cả nhóm'),
                          ),
                          ..._employees
                              .map((e) => e.team)
                              .whereType<String>()
                              .toSet()
                              .map((team) => DropdownMenuItem(
                                    value: team,
                                    child: Text(team),
                                  )),
                        ],
                        onChanged: (value) => setState(() => _filterTeam = value),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        children: grouped.entries.map((entry) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 16,
                                ),
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              ...entry.value.map(_buildRow),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                    if (_total > _pageSize)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_ios, size: 16),
                              onPressed: _offset == 0
                                  ? null
                                  : () {
                                      setState(() => _offset = (_offset - _pageSize)
                                          .clamp(0, _total));
                                      _fetch();
                                    },
                            ),
                            Text('${_offset + 1}–${_offset + visible.length} / $_total'),
                            IconButton(
                              icon: const Icon(Icons.arrow_forward_ios, size: 16),
                              onPressed: _offset + _pageSize >= _total
                                  ? null
                                  : () {
                                      setState(() => _offset += _pageSize);
                                      _fetch();
                                    },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(right: 24),
        child: FloatingActionButton(
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CreateAccountPage()),
            );
            await _fetch();
          },
          backgroundColor: Colors.blueAccent,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 28),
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
                    MaterialPageRoute(builder: (_) => const CheckinPage()),
                  );
                } else if (index == 1) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LogsPage()),
                  );
                } else if (index == 3) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ConfigTimePage()),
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
    );
  }

  Widget _buildRow(Employee employee) {
    final inactive = !employee.isActive;
    // Nobody can be recognised without an enrolled face, so this is the one
    // roster fact worth flagging on the row itself.
    final needsFace = employee.faceEnrolled == false;

    return ListTile(
      leading: AuthImage.face(employee.id, size: 44),
      title: Text(
        employee.fullName,
        style: TextStyle(
          decoration: inactive ? TextDecoration.lineThrough : null,
          color: inactive ? Colors.grey : null,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${employee.position ?? '—'} · Mã: ${employee.employeeCode}'),
          if (needsFace)
            const Text(
              'Chưa đăng ký khuôn mặt',
              style: TextStyle(color: Colors.deepOrange, fontSize: 12),
            ),
        ],
      ),
      isThreeLine: needsFace,
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          switch (value) {
            case 'face':
              await _openFaceEnrolment(employee);
            case 'password':
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChangePasswordPage(employee: employee),
                ),
              );
            case 'deactivate':
              await _deactivate(employee);
            case 'reactivate':
              await _reactivate(employee);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            value: 'face',
            child: Row(
              children: [
                Icon(Icons.face_retouching_natural, color: Colors.blue),
                SizedBox(width: 8),
                Text('Đăng ký khuôn mặt'),
              ],
            ),
          ),
          // Admin only, and disabled rather than hidden so it is clear the action
          // exists: the server reserves setting ANOTHER person's password for an
          // admin, so offering it to HR would only produce a 403.
          PopupMenuItem(
            value: 'password',
            enabled: _isAdmin,
            child: const Row(
              children: [
                Icon(Icons.key, color: Colors.orange),
                SizedBox(width: 8),
                Text('Đặt lại mật khẩu'),
              ],
            ),
          ),
          if (inactive)
            // Reversal exists now. In v1 deactivation was reachable and undoing it
            // was not, so a mistake was permanent. Admin only.
            PopupMenuItem(
              value: 'reactivate',
              enabled: _isAdmin,
              child: const Row(
                children: [
                  Icon(Icons.restore, color: Colors.green),
                  SizedBox(width: 8),
                  Text('Kích hoạt lại'),
                ],
              ),
            )
          else
            const PopupMenuItem(
              value: 'deactivate',
              child: Row(
                children: [
                  Icon(Icons.block, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Vô hiệu hoá'),
                ],
              ),
            ),
        ],
        child: const Icon(Icons.more_vert),
      ),
    );
  }
}
