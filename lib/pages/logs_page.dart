import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';
import 'checkin_page.dart';
import 'config_time_page.dart';
import 'employee_list_page.dart';

/// History.
///
/// Split along the line the schema draws, which v1's four tabs could not express:
///
/// * **A day** reads `time_logs` and shows FACTS -- the checks themselves, with
///   their evidence photos. It works for today, for which no verdict can exist,
///   and for any past day, which is how HR reaches the evidence behind a violation
///   it is being asked to excuse.
/// * **A month** reads `timesheets` and shows VERDICTS, for closed days only.
///
/// The old Check-in / Check-out tabs are gone with the direction field: a check
/// has no side any more, so filtering by one is not a question the data answers.
class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  static const _pageSize = 50;

  int _tab = 0; // 0 = history, 1 = violations
  String _filterMode = 'month'; // 'date' = facts, 'month' = verdicts
  DateTime _selectedDate = DateTime.now();
  DateTime _selectedMonth = DateTime.now();

  /// HR and above may read the whole roster; an ordinary employee may not, and
  /// asking would be a 403 rather than an empty list.
  bool _scopeAll = false;

  /// Which person the day view is about. Timesheets can span the roster but
  /// `/checks` is per employee -- it refuses `all` -- so a day needs someone.
  int? _focusEmployeeId;

  String _searchName = '';

  List<TimesheetDay> _days = [];
  DaySummary? _day;
  List<TimesheetDay> _violations = [];
  AllowanceUsage? _allowance;
  ViolationKind? _violationKind;

  /// id -> name. Timesheet rows carry `employee_id` and no name, so a roster view
  /// resolves them once here instead of expecting the server to repeat a name on
  /// every row of every month.
  Map<int, String> _roster = {};

  int _offset = 0;
  int _total = 0;
  bool _isLoading = true;
  String _errorMessage = '';
  int _currentIndex = 1;

  bool get _canSeeEveryone => Session.instance.role.canSeeEveryone;
  bool get _canManage => Session.instance.role.canManage;

  EmployeeScope get _scope {
    if (_scopeAll && _canSeeEveryone) return EmployeeScope.everyone;
    final focus = _focusEmployeeId;
    if (focus != null && focus != Session.instance.employeeId) {
      return EmployeeScope.of(focus);
    }
    return EmployeeScope.me;
  }

  @override
  void initState() {
    super.initState();
    _focusEmployeeId = Session.instance.employeeId;
    _loadRoster();
    _reload();
  }

  Future<void> _loadRoster() async {
    if (!_canSeeEveryone) return;
    try {
      final page = await Api.employees.list(limit: 500);
      if (!mounted) return;
      setState(() {
        _roster = {for (final e in page.items) e.id: e.displayName};
      });
    } on ApiException {
      // A missing roster costs names on the rows, not the rows themselves.
    }
  }

  String _nameOf(int employeeId) =>
      _roster[employeeId] ??
      (employeeId == Session.instance.employeeId
          ? Session.instance.employee?.displayName ?? 'Tôi'
          : 'NV #$employeeId');

  Future<void> _reload() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      if (_tab == 1) {
        await _loadViolations();
      } else if (_filterMode == 'date') {
        await _loadDay();
      } else {
        await _loadMonth();
      }
      if (!mounted) return;
      setState(() => _isLoading = false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadDay() async {
    final employeeId = _focusEmployeeId ?? Session.instance.employeeId;
    if (employeeId == null) {
      // No signed-in id and nobody picked: there is no day to ask about. Saying
      // so beats dereferencing a null and crashing the screen.
      setState(() => _day = null);
      throw const ApiException('Chọn một nhân viên để xem theo ngày');
    }
    final day = await Api.attendance.checks(
      // Never `everyone` here: the route answers 400 for it, deliberately.
      scope: EmployeeScope.of(employeeId),
      workDate: _selectedDate,
    );
    if (!mounted) return;
    setState(() => _day = day);
  }

  Future<void> _loadMonth() async {
    final page = await Api.timesheets.list(
      scope: _scope,
      month: _selectedMonth,
      limit: _pageSize,
      offset: _offset,
    );
    if (!mounted) return;
    setState(() {
      _days = page.items;
      _total = page.total;
    });
  }

  Future<void> _loadViolations() async {
    final results = await Future.wait([
      Api.timesheets.violations(
        scope: _scope,
        kind: _violationKind,
        month: _selectedMonth,
      ),
      // Allowances are per employee, so this is only meaningful for one person.
      if (!_scope.isEveryone)
        Api.timesheets.allowances(scope: _scope, month: _selectedMonth),
    ]);

    if (!mounted) return;
    setState(() {
      _violations = results[0] as List<TimesheetDay>;
      _allowance = results.length > 1 ? results[1] as AllowanceUsage : null;
    });
  }

  List<TimesheetDay> _applySearch(List<TimesheetDay> rows) {
    if (_searchName.isEmpty) return rows;
    final needle = _searchName.toLowerCase();
    return rows
        .where((row) => _nameOf(row.employeeId).toLowerCase().contains(needle))
        .toList();
  }

  // ------------------------------------------------------------------ actions

  /// Record a check the system never saw. HR or admin.
  ///
  /// This is what replaced automatic check-out: rather than inventing a departure
  /// nobody observed, a person decides and the decision is stamped with their
  /// name. The day is re-closed immediately, however old it is.
  Future<void> _addManualCheck() async {
    final employeeId = _focusEmployeeId;
    if (employeeId == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: 'Giờ của lượt chấm',
    );
    if (time == null || !mounted) return;

    final note = await _askText('Lý do bổ sung lượt chấm', 'VD: quên chấm ra');
    if (note == null || !mounted) return;

    final moment = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      time.hour,
      time.minute,
    );

    try {
      final outcome = await Api.attendance.manualCheck(
        employeeId: employeeId,
        loggedAt: moment,
        note: note.isEmpty ? null : note,
      );
      if (!mounted) return;
      _toast(
        outcome.recorded
            ? 'Đã ghi lượt chấm${outcome.reclosed == null ? '' : ' và chốt lại ngày ${DateFormat('dd/MM').format(outcome.reclosed!)}'}'
            : outcome.reason ?? 'Không ghi được',
        outcome.recorded,
      );
      await _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      // 403 here is separation of duty: HR may not file its own attendance.
      _toast(error.message, false);
    }
  }

  /// Forgive a day, or withdraw the forgiveness. HR or admin, never your own day.
  Future<void> _toggleExcuse(TimesheetDay day) async {
    try {
      if (day.isExcused) {
        await Api.timesheets.unexcuse(
          employeeId: day.employeeId,
          workDate: day.workDate,
        );
        if (!mounted) return;
        _toast('Đã bỏ miễn trừ', true);
      } else {
        final reason = await _askText('Lý do miễn trừ', 'VD: đi công tác');
        if (reason == null || reason.isEmpty || !mounted) return;
        await Api.timesheets.excuse(
          employeeId: day.employeeId,
          workDate: day.workDate,
          reason: reason,
        );
        if (!mounted) return;
        // The allowance this day consumed is released and every later day in the
        // month is re-judged on the next read, so a plain reload is enough.
        _toast('Đã miễn trừ', true);
      }
      await _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      _toast(error.message, false);
    }
  }

  /// Close a day by hand, or catch up everything that was missed. HR or admin.
  Future<void> _closeDays({required bool catchUp}) async {
    try {
      if (catchUp) {
        final results = await Api.timesheets.catchUp();
        if (!mounted) return;
        final closed = results.fold<int>(0, (sum, r) => sum + r.closed);
        _toast('Đã chốt $closed bản ghi trên ${results.length} ngày', true);
      } else {
        final result = await Api.timesheets.close(workDate: _selectedDate);
        if (!mounted) return;
        _toast(
          'Ngày ${DateFormat('dd/MM').format(result.workDate)}: '
          'chốt ${result.closed}, bỏ qua ${result.skipped}',
          true,
        );
      }
      await _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      _toast(error.message, false);
    }
  }

  Future<String?> _askText(String title, String hint) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _toast(String message, bool good) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: good ? Colors.green : Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // --------------------------------------------------------------------- views

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked == null) return;
    setState(() {
      _selectedDate = picked;
      _offset = 0;
    });
    await _reload();
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      helpText: 'Chọn tháng',
    );
    if (picked == null) return;
    setState(() {
      _selectedMonth = picked;
      _offset = 0;
    });
    await _reload();
  }

  Widget _buildFilterBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              if (_tab == 0)
                DropdownButton<String>(
                  value: _filterMode,
                  isDense: true,
                  style: const TextStyle(fontSize: 12, color: Colors.black),
                  items: const [
                    DropdownMenuItem(
                      value: 'month',
                      child: Text('🗓️ Theo tháng', style: TextStyle(fontSize: 12)),
                    ),
                    DropdownMenuItem(
                      value: 'date',
                      child: Text('📅 Theo ngày', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _filterMode = value;
                      _offset = 0;
                    });
                    _reload();
                  },
                ),
              const SizedBox(width: 8),
              if (_tab == 0 && _filterMode == 'date')
                TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 14),
                  label: Text(
                    DateFormat('dd/MM/yyyy').format(_selectedDate),
                    style: const TextStyle(fontSize: 13),
                  ),
                )
              else
                TextButton.icon(
                  onPressed: _pickMonth,
                  icon: const Icon(Icons.calendar_month, size: 16),
                  label: Text(
                    DateFormat('MM/yyyy').format(_selectedMonth),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              const Spacer(),
              if (_canSeeEveryone && !(_tab == 0 && _filterMode == 'date'))
                Row(
                  children: [
                    const Text('Cả công ty', style: TextStyle(fontSize: 12)),
                    Switch(
                      value: _scopeAll,
                      onChanged: (value) {
                        setState(() {
                          _scopeAll = value;
                          _offset = 0;
                        });
                        _reload();
                      },
                    ),
                  ],
                ),
            ],
          ),
          // Whose day. `/checks` is per employee, so this is a choice and not a
          // filter that can be left off.
          if (_canSeeEveryone && _tab == 0 && _filterMode == 'date')
            DropdownButton<int>(
              value: _focusEmployeeId,
              isExpanded: true,
              hint: const Text('Chọn nhân viên'),
              items: [
                for (final entry in _roster.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                setState(() => _focusEmployeeId = value);
                _reload();
              },
            ),
          if (_scopeAll && _canSeeEveryone)
            TextField(
              onChanged: (value) => setState(() => _searchName = value),
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                labelText: '🔍 Tìm theo tên',
                labelStyle: TextStyle(fontSize: 12, color: Colors.grey),
                isDense: true,
                border: OutlineInputBorder(borderSide: BorderSide.none),
              ),
            ),
          if (_tab == 1)
            Row(
              children: [
                Expanded(
                  child: DropdownButton<ViolationKind?>(
                    value: _violationKind,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Tất cả vi phạm')),
                      DropdownMenuItem(
                        value: ViolationKind.late,
                        child: Text('Đi muộn'),
                      ),
                      DropdownMenuItem(
                        value: ViolationKind.early,
                        child: Text('Về sớm'),
                      ),
                      DropdownMenuItem(
                        value: ViolationKind.missing,
                        child: Text('Thiếu lượt chấm / vắng'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _violationKind = value);
                      _reload();
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// One closed day: the facts, then the verdict on each axis.
  Widget _buildDayCard(TimesheetDay day) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('EEE dd/MM/yyyy').format(day.workDate),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (_scopeAll)
                  Text(
                    _nameOf(day.employeeId),
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                  ),
                if (_canManage && day.employeeId != Session.instance.employeeId)
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'excuse') _toggleExcuse(day);
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'excuse',
                        child: Text(
                          day.isExcused ? 'Bỏ miễn trừ' : 'Miễn trừ ngày này',
                        ),
                      ),
                    ],
                    child: const Icon(Icons.more_vert, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.login, size: 14, color: Colors.green),
                const SizedBox(width: 4),
                Text(_hm(day.firstCheck)),
                const SizedBox(width: 16),
                const Icon(Icons.logout, size: 14, color: Colors.red),
                const SizedBox(width: 4),
                Text(_hm(day.lastCheck)),
                const Spacer(),
                // Rendered as unknown when the departure was never recorded, not
                // as 00:00 -- the null is the information.
                Text(
                  'Tổng ${formatMinutes(day.workedMinutes)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: day.workedMinutesKnown
                        ? Colors.black87
                        : Colors.deepOrange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PenaltyBadges(day: day),
            if (day.excuseReason != null) ...[
              const SizedBox(height: 6),
              Text(
                'Miễn trừ: ${day.excuseReason}',
                style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
              ),
            ],
            if (day.sourceMismatch) ...[
              const SizedBox(height: 4),
              Text(
                'Vào ${day.firstSource?.label} · Ra ${day.lastSource?.label}',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// One check. Facts only: time, source, evidence.
  Widget _buildCheckCard(TimeCheck check, {required bool isFirst, required bool isLast}) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: ListTile(
        leading: check.hasPhoto
            ? AuthImage.check(check.id, size: 48)
            : const Icon(Icons.face, size: 44, color: Colors.grey),
        title: Text(
          DateFormat('HH:mm:ss').format(check.loggedAt),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SourceChip(check.source),
            if (check.hasCoordinates)
              Text(
                '📍 ${check.latitude!.toStringAsFixed(5)}, ${check.longitude!.toStringAsFixed(5)}',
                style: const TextStyle(fontSize: 12),
              ),
            if (check.matchScore != null)
              Text(
                'Độ khớp ${(check.matchScore! * 100).toStringAsFixed(0)}%',
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ),
        trailing: isFirst
            ? const Text('Vào', style: TextStyle(color: Colors.green))
            : isLast
                ? const Text('Ra', style: TextStyle(color: Colors.red))
                : null,
      ),
    );
  }

  Widget _buildAllowanceCard() {
    final usage = _allowance;
    if (usage == null) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: Colors.indigo.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _counter('Muộn đã dùng', '${usage.lateUsed}/${usage.lateTotal}',
                usage.lateExhausted),
            _counter('Về sớm đã dùng', '${usage.earlyUsed}/${usage.earlyTotal}',
                usage.earlyExhausted),
            _counter('Vi phạm', '${usage.violations}', usage.violations > 0),
          ],
        ),
      ),
    );
  }

  Widget _counter(String label, String value, bool warn) => Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: warn ? Colors.red : Colors.indigo,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      );

  String _hm(DateTime? moment) =>
      moment == null ? '--:--' : DateFormat('HH:mm').format(moment);

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_errorMessage.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_errorMessage, style: const TextStyle(color: Colors.red)),
            TextButton(onPressed: _reload, child: const Text('Thử lại')),
          ],
        ),
      );
    }

    if (_tab == 1) {
      final rows = _applySearch(_violations);
      return Column(
        children: [
          _buildFilterBar(),
          _buildAllowanceCard(),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('Không có vi phạm trong tháng này'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) => _buildDayCard(rows[i]),
                  ),
          ),
        ],
      );
    }

    if (_filterMode == 'date') {
      final day = _day;
      final checks = day?.checks ?? const <TimeCheck>[];
      return Column(
        children: [
          _buildFilterBar(),
          if (day != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Text(day.status.label,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('${day.checkCount} lượt · ${formatMinutes(day.minutesSoFar)}'),
                ],
              ),
            ),
          Expanded(
            child: checks.isEmpty
                ? const Center(child: Text('Ngày này không có lượt chấm nào'))
                : ListView.builder(
                    itemCount: checks.length,
                    itemBuilder: (context, i) => _buildCheckCard(
                      checks[i],
                      isFirst: i == 0,
                      isLast: i == checks.length - 1 && checks.length > 1,
                    ),
                  ),
          ),
        ],
      );
    }

    final rows = _applySearch(_days);
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child: rows.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Chưa có ngày nào được chốt trong tháng này.\n'
                      'Một ngày chỉ có kết luận sau khi đã kết thúc.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) => _buildDayCard(rows[i]),
                ),
        ),
        // Offset paging, matching what the server reports. There is no page
        // number to keep in step.
        if (_total > _pageSize)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios, size: 16),
                  onPressed: _offset == 0
                      ? null
                      : () {
                          setState(() => _offset =
                              (_offset - _pageSize).clamp(0, _total));
                          _reload();
                        },
                ),
                Text('${_offset + 1}–${_offset + rows.length} / $_total'),
                IconButton(
                  icon: const Icon(Icons.arrow_forward_ios, size: 16),
                  onPressed: _offset + _pageSize >= _total
                      ? null
                      : () {
                          setState(() => _offset += _pageSize);
                          _reload();
                        },
                ),
              ],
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

    final showManualCheck =
        _canManage && _tab == 0 && _filterMode == 'date' && _focusEmployeeId != null;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.purple.shade100,
        elevation: 0,
        centerTitle: true,
        title: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Lịch sử')),
            ButtonSegment(value: 1, label: Text('Vi phạm')),
          ],
          selected: {_tab},
          showSelectedIcon: false,
          onSelectionChanged: (selection) {
            setState(() {
              _tab = selection.first;
              _offset = 0;
            });
            _reload();
          },
        ),
        actions: [
          if (_canManage)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                if (value == 'close') _closeDays(catchUp: false);
                if (value == 'catchup') _closeDays(catchUp: true);
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'close',
                  child: Text('Chốt ngày đang chọn'),
                ),
                const PopupMenuItem(
                  value: 'catchup',
                  child: Text('Chốt bù các ngày còn thiếu'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(child: _buildBody()),
      floatingActionButton: showManualCheck
          ? FloatingActionButton.extended(
              onPressed: _addManualCheck,
              icon: const Icon(Icons.add),
              label: const Text('Thêm lượt chấm'),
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
                } else if (index == 2 && _canManage) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EmployeeListPage()),
                  );
                } else if (index == 3 && _canManage) {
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
}
