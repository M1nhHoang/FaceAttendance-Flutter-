import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import 'checkin_page.dart';
import 'employee_list_page.dart';
import 'logs_page.dart';

/// Attendance rules, and the kiosk registry. HR or admin.
///
/// Replaces v1's single global `/attendance_config` row. Rules belong to a work
/// group and to a date range now: a default policy governs everyone ungrouped and
/// a group can have its own, so changing one team's hours no longer changes the
/// whole company's.
///
/// Saving does not edit a policy in place. Each closed day names the policy that
/// judged it, so an edit would silently rewrite history -- the server inserts a new
/// row from [_effectiveFrom] and closes the previous one the day before.
class ConfigTimePage extends StatefulWidget {
  const ConfigTimePage({super.key});

  @override
  State<ConfigTimePage> createState() => _ConfigTimePageState();
}

class _ConfigTimePageState extends State<ConfigTimePage> {
  int _tab = 0; // 0 = rules, 1 = devices

  List<WorkGroup> _groups = [];
  int? _groupId;
  WorkPolicy? _current;

  ClockTime _startTime = const ClockTime(8, 0);
  ClockTime _endTime = const ClockTime(17, 0);
  int _lateGraceMinutes = 15;
  int _earlyGraceMinutes = 15;
  int _lateQuota = 3;
  int _earlyQuota = 2;
  int _minWorkedMinutes = 480;
  int _dayBoundaryHour = 4;
  Set<int> _workingDays = {1, 2, 3, 4, 5};

  /// A new policy must start after the current one does, so tomorrow is the
  /// earliest date that never collides. The server answers 409 otherwise.
  DateTime _effectiveFrom = DateTime.now().add(const Duration(days: 1));

  List<Device> _devices = [];

  bool _loading = true;
  String? _error;
  String _statusMessage = '';
  bool _isSuccess = true;
  int _currentIndex = 3;

  static const _dayNames = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final groups = await Api.policies.groups();
      final groupId = _groupId ??
          (groups.where((group) => group.isDefault).firstOrNull ??
                  groups.firstOrNull)
              ?.id;
      final policies = await Api.policies.policies(groupId: groupId);

      // Superseded rows come back too -- that is the point of keeping them -- so
      // the one in force is the one with no end date.
      final current = policies.where((policy) => policy.isCurrent).firstOrNull ??
          policies.firstOrNull;

      if (!mounted) return;
      setState(() {
        _groups = groups;
        _groupId = groupId;
        _current = current;
        if (current != null) _adoptPolicy(current);
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  void _adoptPolicy(WorkPolicy policy) {
    _startTime = policy.startTime;
    _endTime = policy.endTime;
    _lateGraceMinutes = policy.lateGraceMinutes;
    _earlyGraceMinutes = policy.earlyGraceMinutes;
    _lateQuota = policy.lateQuotaPerMonth;
    _earlyQuota = policy.earlyQuotaPerMonth;
    _minWorkedMinutes = policy.minWorkedMinutes;
    _dayBoundaryHour = policy.dayBoundaryHour;
    _workingDays = policy.workingDays.toSet();

    final earliest = policy.effectiveFrom.add(const Duration(days: 1));
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _effectiveFrom = earliest.isAfter(tomorrow) ? earliest : tomorrow;
  }

  Future<void> _loadDevices() async {
    try {
      final devices = await Api.devices.list();
      if (!mounted) return;
      setState(() => _devices = devices);
    } on ApiException catch (error) {
      if (!mounted) return;
      _report(error.message, false);
    }
  }

  Future<void> _selectTime(bool isStart) async {
    final initial = isStart ? _startTime : _endTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    if (picked == null) return;
    setState(() {
      final value = ClockTime(picked.hour, picked.minute);
      if (isStart) {
        _startTime = value;
      } else {
        _endTime = value;
      }
    });
  }

  Future<void> _pickEffectiveFrom() async {
    final earliest =
        _current?.effectiveFrom.add(const Duration(days: 1)) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _effectiveFrom,
      firstDate: earliest,
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Áp dụng từ ngày',
    );
    if (picked != null) setState(() => _effectiveFrom = picked);
  }

  Future<void> _save() async {
    if (_startTime.compareTo(_endTime) >= 0) {
      _report('Giờ vào phải trước giờ ra', false);
      return;
    }
    if (_workingDays.isEmpty) {
      _report('Chọn ít nhất một ngày làm việc', false);
      return;
    }

    try {
      await Api.policies.createPolicy(
        groupId: _groupId,
        effectiveFrom: _effectiveFrom,
        startTime: _startTime,
        endTime: _endTime,
        workingDays: _workingDays.toList()..sort(),
        lateGraceMinutes: _lateGraceMinutes,
        earlyGraceMinutes: _earlyGraceMinutes,
        lateQuotaPerMonth: _lateQuota,
        earlyQuotaPerMonth: _earlyQuota,
        minWorkedMinutes: _minWorkedMinutes,
        dayBoundaryHour: _dayBoundaryHour,
      );
      if (!mounted) return;
      _report(
        'Đã lưu, áp dụng từ ${DateFormat('dd/MM/yyyy').format(_effectiveFrom)}',
        true,
      );
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      // The database is the authority on these limits, so its complaint is what
      // reaches the operator: an overlapping range, a value out of bounds, a
      // start after the end.
      _report(error.message, false);
    }
  }

  Future<void> _addDevice() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng ký thiết bị'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'STATION-LOBBY-01'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Đăng ký'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty) return;

    try {
      await Api.devices.create(deviceCode: code);
      if (!mounted) return;
      _report('Đã đăng ký $code', true);
      await _loadDevices();
    } on ApiException catch (error) {
      if (!mounted) return;
      _report(error.message, false);
    }
  }

  Future<void> _toggleDevice(Device device) async {
    try {
      await Api.devices.update(device.id, isActive: !device.isActive);
      if (!mounted) return;
      await _loadDevices();
    } on ApiException catch (error) {
      if (!mounted) return;
      _report(error.message, false);
    }
  }

  void _report(String message, bool success) {
    setState(() {
      _statusMessage = message;
      _isSuccess = success;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _statusMessage = '');
    });
  }

  // ---------------------------------------------------------------- rule cards

  Widget _timeCard(String label, ClockTime time, bool isStart, Color color) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        leading: Icon(Icons.access_time, color: color),
        title: Text(label, style: TextStyle(color: color, fontSize: 14)),
        subtitle:
            Text(time.format(), style: TextStyle(fontSize: 14, color: color)),
        trailing: Icon(Icons.edit, color: color),
        onTap: () => _selectTime(isStart),
      ),
    );
  }

  Widget _numberCard(
    String label,
    int value,
    ValueChanged<int> onChanged, {
    required Color color,
    String suffix = 'phút',
    String? help,
  }) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 14, color: color)),
                  if (help != null)
                    Text(
                      help,
                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _NumberTextField(
              value: value,
              onChanged: onChanged,
              color: color,
              suffix: suffix,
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
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(7, (index) {
            // ISO weekday numbers: 1 = Monday, which is what the smallint[]
            // column stores and what the day test uses. v1 kept a comma-separated
            // string of names, so nothing stopped 'Mon,Tuu,Wed' being saved.
            final iso = index + 1;
            final selected = _workingDays.contains(iso);
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    if (selected) {
                      _workingDays.remove(iso);
                    } else {
                      _workingDays.add(iso);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 40,
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: selected ? Colors.green.shade500 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    _dayNames[index],
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.teal,
          ),
        ),
      );

  Widget _buildRulesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
          ),

        if (_groups.length > 1)
          DropdownButtonFormField<int>(
            initialValue: _groupId,
            decoration: const InputDecoration(
              labelText: 'Nhóm làm việc',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final group in _groups)
                DropdownMenuItem(
                  value: group.id,
                  child: Text(
                    '${group.name}${group.isDefault ? ' (mặc định)' : ''}'
                    ' · ${group.members} người',
                  ),
                ),
            ],
            onChanged: (value) {
              setState(() => _groupId = value);
              _load();
            },
          ),

        if (_current != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Quy định hiện tại áp dụng từ '
              '${DateFormat('dd/MM/yyyy').format(_current!.effectiveFrom)}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),

        _sectionTitle('Giờ làm việc'),
        _timeCard('Giờ vào', _startTime, true, Colors.green),
        _timeCard('Giờ ra', _endTime, false, Colors.red),

        _sectionTitle('Thời gian linh động'),
        _numberCard(
          'Cho phép vào muộn',
          _lateGraceMinutes,
          (value) => setState(() => _lateGraceMinutes = value),
          color: Colors.blue,
          // Worth stating where it is edited: under the current server setting,
          // being inside this window still spends one of the month's allowances --
          // grace IS the allowance mechanism, as it was in v1.
          help: 'Trong khoảng này vẫn tính là dùng 1 lượt cho phép',
        ),
        _numberCard(
          'Cho phép về sớm',
          _earlyGraceMinutes,
          (value) => setState(() => _earlyGraceMinutes = value),
          color: Colors.purple,
        ),

        _sectionTitle('Lượt cho phép mỗi tháng'),
        _numberCard(
          'Số lần vào muộn',
          _lateQuota,
          (value) => setState(() => _lateQuota = value),
          color: Colors.orange,
          suffix: 'lần',
        ),
        _numberCard(
          'Số lần về sớm',
          _earlyQuota,
          (value) => setState(() => _earlyQuota = value),
          color: Colors.orange,
          suffix: 'lần',
        ),

        _sectionTitle('Tính giờ'),
        _numberCard(
          'Số phút tối thiểu / ngày',
          _minWorkedMinutes,
          (value) => setState(() => _minWorkedMinutes = value),
          color: Colors.indigo,
          // The trade-off this figure now carries, said where it is set.
          help: 'Tính từ lượt chấm đầu đến lượt cuối, gồm cả thời gian ra ngoài',
        ),
        _numberCard(
          'Giờ bắt đầu ngày mới',
          _dayBoundaryHour,
          (value) => setState(() => _dayBoundaryHour = value),
          color: Colors.brown,
          suffix: 'giờ',
          help: 'Lượt chấm trước giờ này thuộc về ngày làm việc hôm trước',
        ),

        _sectionTitle('Ngày làm việc'),
        _buildWorkdays(),

        const SizedBox(height: 12),
        Card(
          color: Colors.amber.shade50,
          child: ListTile(
            leading: const Icon(Icons.event_available, color: Colors.brown),
            title: const Text('Áp dụng từ ngày', style: TextStyle(fontSize: 14)),
            subtitle: Text(DateFormat('dd/MM/yyyy').format(_effectiveFrom)),
            trailing: const Icon(Icons.edit),
            onTap: _pickEffectiveFrom,
          ),
        ),
        // Said plainly, because it is the difference between this screen and v1's:
        // saving does not rewrite the past.
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Quy định cũ vẫn giữ nguyên cho những ngày đã chốt trước đó.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),

        const SizedBox(height: 12),
        Center(
          child: SizedBox(
            width: 220,
            height: 45,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade400,
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'Lưu quy định mới',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        if (_statusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _statusMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _isSuccess ? Colors.green.shade800 : Colors.red.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDevicesTab() {
    return Column(
      children: [
        // A station is a registered unit, individually switchable. Disabling one
        // here is the per-unit control the shared station key cannot give: a
        // retired kiosk stops being accepted without rotating the secret and
        // restarting every other one.
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Mỗi máy chấm công là một thiết bị đã đăng ký. Máy bị tắt ở đây sẽ '
            'không gửi được lượt chấm nào.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        Expanded(
          child: _devices.isEmpty
              ? const Center(child: Text('Chưa có thiết bị nào'))
              : ListView.builder(
                  itemCount: _devices.length,
                  itemBuilder: (context, index) {
                    final device = _devices[index];
                    return ListTile(
                      leading: Icon(
                        Icons.point_of_sale,
                        color: device.isActive ? Colors.green : Colors.grey,
                      ),
                      title: Text(device.displayName),
                      subtitle: Text(
                        device.hasEverReported
                            ? 'Lần cuối: '
                                '${DateFormat('dd/MM HH:mm').format(device.lastSeenAt!)}'
                            : 'Chưa từng gửi lượt chấm',
                      ),
                      trailing: Switch(
                        value: device.isActive,
                        onChanged: (_) => _toggleDevice(device),
                      ),
                    );
                  },
                ),
        ),
        if (_statusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _statusMessage,
              style: TextStyle(
                color: _isSuccess ? Colors.green.shade800 : Colors.red.shade800,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.purple.shade100,
        elevation: 0,
        centerTitle: true,
        title: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Giờ làm')),
            ButtonSegment(value: 1, label: Text('Thiết bị')),
          ],
          selected: {_tab},
          showSelectedIcon: false,
          onSelectionChanged: (selection) {
            setState(() => _tab = selection.first);
            if (_tab == 1 && _devices.isEmpty) _loadDevices();
          },
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(child: _tab == 0 ? _buildRulesTab() : _buildDevicesTab()),
      floatingActionButton: _tab == 1
          ? FloatingActionButton(
              onPressed: _addDevice,
              child: const Icon(Icons.add),
            )
          : null,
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
                } else if (index == 2) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EmployeeListPage()),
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
}

class _NumberTextField extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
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
      width: 88,
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: TextStyle(
          fontSize: 14,
          color: widget.color,
          fontWeight: FontWeight.bold,
        ),
        decoration: InputDecoration(
          suffix: Text(
            widget.suffix,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color.withValues(alpha: 0.5)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: widget.color, width: 2),
          ),
        ),
        onChanged: (raw) {
          if (raw.isEmpty) return;
          final parsed = int.tryParse(raw);
          if (parsed != null) widget.onChanged(parsed);
        },
      ),
    );
  }
}
