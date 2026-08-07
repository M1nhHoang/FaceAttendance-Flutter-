import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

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

  /// Pickers and pills. 48 clears the 44pt minimum touch target.
  static const double _controlHeight = 48;

  /// The evidence thumbnail. One number for the photo, its placeholder and the
  /// no-photo box, so a row cannot change height as the image lands.
  static const double _photoSize = 48;

  int _tab = 0; // 0 = history, 1 = violations
  String _filterMode = 'month'; // 'date' = facts, 'month' = verdicts
  DateTime _selectedDate = DateTime.now();
  DateTime _selectedMonth = DateTime.now();

  /// The month row currently opened, and the checks fetched for it.
  ///
  /// One at a time. A month row is a VERDICT read from `timesheets`, which holds
  /// only the two timestamps and no way to reach the evidence behind them -- so
  /// opening a row asks `/checks` for that day and shows the individual checks,
  /// each with the photograph the crop endpoints are keyed by. Keeping one open
  /// bounds this to one extra request and one day of thumbnails, where opening
  /// every row of a month would be thirty of each.
  ///
  /// The key carries the employee as well as the date: on the roster view two
  /// rows can share a date and they are not the same day's evidence.
  String? _openDayKey;
  List<TimeCheck>? _openDayChecks;
  bool _openDayLoading = false;
  String? _openDayError;

  /// Whether this screen is showing the whole roster.
  ///
  /// Decided by the role, not by a switch. HR and admin open this screen to see
  /// the company, so that is what it opens on; an employee may only ever see
  /// themselves, and asking for more would be a 403 rather than an empty list.
  /// The switch this replaces defaulted to off, so an admin's first sight of
  /// history was their OWN attendance -- which for an administrator account is
  /// usually nothing at all, and reads as the screen being broken.
  bool get _scopeAll => _canSeeEveryone;

  /// Which person the day view is about. Timesheets can span the roster but
  /// `/checks` is per employee -- it refuses `all` -- so a day needs someone.
  int? _focusEmployeeId;

  /// The filter bar now stays mounted while a request runs, where the v1 body was
  /// replaced wholesale by a spinner. That means the search box no longer clears
  /// itself on every reload, so the needle needs an owner: without one the field
  /// would drop its text while `_searchName` kept filtering the list by it.
  final _searchController = TextEditingController();
  String _searchName = '';

  List<TimesheetDay> _days = [];
  DaySummary? _day;
  List<TimesheetDay> _violations = [];
  AllowanceUsage? _allowance;
  ViolationKind? _violationKind;

  /// id -> the person. Timesheet rows carry `employee_id` and nothing else about
  /// who it is, so a roster view resolves them once here instead of expecting the
  /// server to repeat a name on every row of every month.
  ///
  /// The whole [Employee] rather than just the name, because the row also draws
  /// their portrait and `faceEnrolled` is what says whether there is one to draw.
  /// Without it every un-enrolled person costs a 404 per row.
  Map<int, Employee> _roster = {};

  int _offset = 0;
  int _total = 0;
  bool _isLoading = true;
  String _errorMessage = '';

  bool get _canSeeEveryone => Session.instance.role.canSeeEveryone;
  bool get _canManage => Session.instance.role.canManage;

  /// Facts for one day, rather than verdicts for a month.
  bool get _isDayMode => _tab == 0 && _filterMode == 'date';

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRoster() async {
    if (!_canSeeEveryone) return;
    try {
      final page = await Api.employees.list(limit: 500);
      if (!mounted) return;
      setState(() {
        _roster = {for (final e in page.items) e.id: e};
      });
    } on ApiException {
      // A missing roster costs names on the rows, not the rows themselves.
    }
  }

  /// The person behind a timesheet row, when this screen knows them.
  ///
  /// Null for an ordinary employee, who never loads a roster -- their own row is
  /// answered from the session instead.
  Employee? _employeeOf(int employeeId) =>
      _roster[employeeId] ??
      (employeeId == Session.instance.employeeId
          ? Session.instance.employee
          : null);

  String _nameOf(int employeeId) =>
      _employeeOf(employeeId)?.displayName ??
      (employeeId == Session.instance.employeeId ? 'Tôi' : 'NV #$employeeId');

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

  /// Correct one end of a closed day: the arrival, or the departure.
  ///
  /// Both are the same act underneath -- filing a check at a chosen minute --
  /// because a v2 check carries no direction. Arrival is simply the first check
  /// of the day and departure the last, so a check filed at 17:30 becomes the
  /// departure by being the latest one, and nothing has to be told which end it
  /// is. That is also why the two are guarded below rather than trusted: a
  /// "departure" earlier than the current last check would be filed, accepted,
  /// and change nothing, which reads as the app ignoring the correction.
  ///
  /// The day is re-closed immediately, however old it is, and nothing else ever
  /// rewrites it: `close_day` only ever reads checks and recomputes, so a
  /// correction survives every later run rather than needing to be protected
  /// from one. v1's auto-checkout, which invented departures nobody observed,
  /// was deleted with the refactor.
  Future<void> _amendCheck(TimesheetDay day, {required bool departure}) async {
    final existing = departure ? day.lastCheck : day.firstCheck;
    final label = departure ? 'giờ ra' : 'giờ vào';

    final time = await showTimePicker(
      context: context,
      initialTime: existing != null
          ? TimeOfDay.fromDateTime(existing)
          : TimeOfDay(hour: departure ? 17 : 8, minute: departure ? 30 : 0),
      helpText: 'Chọn $label',
    );
    if (time == null || !mounted) return;

    final moment = DateTime(
      day.workDate.year,
      day.workDate.month,
      day.workDate.day,
      time.hour,
      time.minute,
    );

    // Stated before anything is written. Filing the check anyway would leave a
    // row in the person's day that moved neither end of it.
    if (departure && day.lastCheck != null && !moment.isAfter(day.lastCheck!)) {
      _toast(
        'Giờ ra phải muộn hơn ${DateFormat('HH:mm').format(day.lastCheck!)}',
        false,
      );
      return;
    }
    if (!departure &&
        day.firstCheck != null &&
        !moment.isBefore(day.firstCheck!)) {
      _toast(
        'Giờ vào phải sớm hơn ${DateFormat('HH:mm').format(day.firstCheck!)}',
        false,
      );
      return;
    }

    final note = await _askText('Lý do sửa $label', 'VD: quên chấm ra');
    if (note == null || !mounted) return;

    try {
      final outcome = await Api.attendance.manualCheck(
        employeeId: day.employeeId,
        loggedAt: moment,
        note: note.isEmpty ? 'Sửa $label' : note,
      );
      if (!mounted) return;
      _toast(
        outcome.recorded
            ? 'Đã sửa $label thành ${DateFormat('HH:mm').format(moment)}'
            : outcome.reason ?? 'Không ghi được',
        outcome.recorded,
      );
      await _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      // 403 is separation of duty: nobody may file their own attendance.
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

  /// Ask what to export, then mail it.
  ///
  /// Everything the dialog offers is decided by what is already on screen -- the
  /// tab, the period, and whether a name is being searched for. There is no
  /// second set of pickers: a report that does not match the list the user is
  /// looking at is a report they have to check before trusting.
  Future<void> _openExport() async {
    final me = Session.instance.employee;
    // Asked for an address when this account has no mailbox anyone reads. Two
    // separate cases: no e-mail on record at all, and the shared `ADMIN` login,
    // which the installer gives a placeholder address -- so it looks deliverable
    // and is not. The server enforces the same rule; this only spares the user a
    // round trip that would come back as an error.
    final needsAddress =
        _canManage &&
        ((me?.email ?? '').isEmpty || me?.employeeCode == 'ADMIN');

    final choice = await showDialog<_ExportChoice>(
      context: context,
      builder: (_) => _ExportDialog(
        isViolations: _tab == 1,
        isDayMode: _isDayMode,
        selectedDate: _selectedDate,
        selectedMonth: _selectedMonth,
        searchName: _searchName,
        matchCount: _searchName.isEmpty ? 0 : _searchMatches().length,
        focusName: _isDayMode
            ? _nameOf(_focusEmployeeId ?? Session.instance.employeeId ?? 0)
            : null,
        needsAddress: needsAddress,
        ownEmail: me?.email,
      ),
    );
    if (choice == null || !mounted) return;

    _toast('Đang tạo báo cáo…', true);
    try {
      final result = await _runExport(choice);
      if (!mounted) return;
      _toast('Đã gửi báo cáo tới ${result.recipients}', true);
    } on ApiException catch (error) {
      if (!mounted) return;
      _toast(error.message, false);
    }
  }

  /// The people the name search currently matches, as ids.
  ///
  /// Resolved on the client because the search is a client-side filter over the
  /// page already loaded -- the server has no name parameter. That is also why
  /// the dialog shows the count: "everyone matching 'ng'" means something
  /// different once a second page has been turned, and the number is the only
  /// honest way to say which set is about to be exported.
  List<int> _searchMatches() {
    final needle = _searchName.toLowerCase();
    final ids = <int>{};
    for (final day in _tab == 1 ? _violations : _days) {
      if (_nameOf(day.employeeId).toLowerCase().contains(needle)) {
        ids.add(day.employeeId);
      }
    }
    return ids.toList();
  }

  Future<ExportResult> _runExport(_ExportChoice choice) {
    final ids = choice.scopeToSearch ? _searchMatches() : null;
    final to = choice.recipient;

    if (_tab == 1) {
      final (from, until) = _isDayMode
          ? (_selectedDate, _selectedDate)
          : (
              DateTime(_selectedMonth.year, _selectedMonth.month, 1),
              DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0),
            );
      return Api.reports.emailViolations(
        from: from,
        to: until,
        kind: _violationKind,
        recipient: to,
        employeeIds: ids,
      );
    }

    if (_isDayMode) {
      return Api.reports.emailDaily(
        workDate: _selectedDate,
        to: to,
        // A day is about one person on this screen -- `/checks` refuses `all` --
        // so the export follows the same focus the list is showing.
        employeeId: _canManage ? _focusEmployeeId : null,
      );
    }

    return Api.reports.emailMonthly(
      month: _selectedMonth,
      to: to,
      employeeIds: ids,
    );
  }

  /// Three-valued on purpose, and both callers read it differently: null is a
  /// cancellation, `''` is OK with nothing typed. A manual check accepts the
  /// empty string as "no note"; an excusal refuses it, because the endpoint
  /// requires a reason.
  Future<String?> _askText(String title, String hint) {
    // No TextEditingController, deliberately. There was one, created here and
    // disposed in a `finally` around the await -- but `showDialog` completes the
    // moment `Navigator.pop` is called, while the dialog route is still
    // animating out and its TextField is still mounted and still reading the
    // controller. Disposing it there tore the field's state out from under it,
    // and the framework then failed `_dependents.isEmpty` when the route finally
    // deactivated: a full-screen red error, from both callers.
    //
    // Keeping the text in a local closed over by `onChanged` removes the object
    // whose lifetime was the problem. A dialog this small has nothing else a
    // controller was buying.
    var text = '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          style: AppText.body,
          onChanged: (value) => text = value,
          decoration: InputDecoration(hintText: hint),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg,
        ),
        actions: [
          AzLink(
            label: 'Huỷ',
            color: AppColors.inkMuted,
            onPressed: () => Navigator.pop(dialogContext),
          ),
          AzButton(
            label: 'OK',
            expand: false,
            onPressed: () => Navigator.pop(dialogContext, text.trim()),
          ),
        ],
      ),
    );
  }

  void _toast(String message, bool good) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        // The icon carries the outcome alongside the colour: green and red on
        // their own say nothing to a colour-blind reader.
        content: Row(
          children: [
            Icon(
              good ? Icons.check_circle_outline : Icons.error_outline,
              size: 20,
              color: AppColors.onBrand,
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: good ? AppColors.success : AppColors.danger,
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
    // `/checks` refuses `employee_id=all`, so day mode still needs a person
    // chosen; the roster picker is how a manager does that.
    final showRoster = _canSeeEveryone && _isDayMode;
    final showSearch = _scopeAll && _canSeeEveryone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_tab == 0) ...[
          _AzSegmented(
            labels: const ['Theo tháng', 'Theo ngày'],
            selected: _filterMode == 'month' ? 0 : 1,
            onChanged: (index) {
              setState(() {
                _filterMode = index == 0 ? 'month' : 'date';
                _offset = 0;
              });
              _reload();
            },
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        Row(
          children: [
            Expanded(
              child: _isDayMode
                  ? _periodPill(
                      icon: Icons.calendar_today_outlined,
                      label: DateFormat('dd/MM/yyyy').format(_selectedDate),
                      tooltip: 'Chọn ngày',
                      onTap: _pickDate,
                    )
                  : _periodPill(
                      icon: Icons.calendar_month_outlined,
                      label: DateFormat('MM/yyyy').format(_selectedMonth),
                      tooltip: 'Chọn tháng',
                      onTap: _pickMonth,
                    ),
            ),
            // No scope switch. Who this screen is about follows from who is
            // reading it -- see [_scopeAll].
          ],
        ),
        // Whose day. `/checks` is per employee, so this is a choice and not a
        // filter that can be left off.
        if (showRoster) ...[
          const SizedBox(height: AppSpace.sm),
          _rosterPicker(),
        ],
        if (showSearch) ...[
          const SizedBox(height: AppSpace.sm),
          AzField(
            controller: _searchController,
            label: 'Tìm theo tên',
            prefixIcon: Icons.search,
            onChanged: (value) => setState(() => _searchName = value),
            suffix: _searchName.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Xoá tìm kiếm',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchName = '');
                    },
                  ),
          ),
        ],
        if (_tab == 1) ...[const SizedBox(height: AppSpace.sm), _kindPicker()],
        const SizedBox(height: AppSpace.md),
      ],
    );
  }

  Widget _periodPill({
    required IconData icon,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final radius = BorderRadius.circular(AppRadius.pill);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            height: _controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: AppColors.inkMuted),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    label,
                    style: AppText.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.expand_more,
                  size: 20,
                  color: AppColors.inkFaint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pickerShell({required Widget child}) => Container(
    height: _controlHeight,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.border),
    ),
    child: DropdownButtonHideUnderline(child: child),
  );

  Widget _rosterPicker() {
    // `_focusEmployeeId` can name somebody the roster does not hold: the fetch is
    // capped at 500 rows, leaves out inactive people and swallows its own error.
    // A DropdownButton asserts when its value matches no item, so the picker
    // falls back to the hint -- the query still goes out for the real id.
    final shown = _roster.containsKey(_focusEmployeeId)
        ? _focusEmployeeId
        : null;

    return _pickerShell(
      child: DropdownButton<int>(
        value: shown,
        isExpanded: true,
        hint: Text(
          'Chọn nhân viên',
          style: AppText.body.copyWith(color: AppColors.inkFaint),
        ),
        icon: const Icon(
          Icons.expand_more,
          size: 20,
          color: AppColors.inkFaint,
        ),
        style: AppText.body,
        dropdownColor: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        items: [
          for (final entry in _roster.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(
                entry.value.displayName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (value) {
          setState(() => _focusEmployeeId = value);
          _reload();
        },
      ),
    );
  }

  Widget _kindPicker() => _pickerShell(
    child: DropdownButton<ViolationKind?>(
      value: _violationKind,
      isExpanded: true,
      icon: const Icon(Icons.expand_more, size: 20, color: AppColors.inkFaint),
      style: AppText.body,
      dropdownColor: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      items: const [
        DropdownMenuItem(value: null, child: Text('Tất cả vi phạm')),
        DropdownMenuItem(value: ViolationKind.late, child: Text('Đi muộn')),
        DropdownMenuItem(value: ViolationKind.early, child: Text('Về sớm')),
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
  );

  /// Identifies a month row. The date alone collides across the roster view.
  String _dayKey(TimesheetDay day) =>
      '${day.employeeId}@${LocalTime.formatDate(day.workDate)}';

  /// Open a month row onto the checks behind it, or close the one already open.
  ///
  /// The row itself is a verdict from `timesheets`, which stores the arrival and
  /// departure as bare timestamps -- no link to the `time_logs` rows they came
  /// from, so there is no id to ask the photo endpoints for. Fetching the day is
  /// what turns two numbers back into the checks that produced them.
  Future<void> _toggleDay(TimesheetDay day) async {
    final key = _dayKey(day);
    if (_openDayKey == key) {
      setState(() {
        _openDayKey = null;
        _openDayChecks = null;
        _openDayError = null;
      });
      return;
    }

    setState(() {
      _openDayKey = key;
      _openDayChecks = null;
      _openDayError = null;
      _openDayLoading = true;
    });

    try {
      final summary = await Api.attendance.checks(
        scope: EmployeeScope.of(day.employeeId),
        workDate: day.workDate,
      );
      // A second tap, or another row, while this was in flight. Landing this
      // response would fill the newly-opened row with the previous row's day.
      if (!mounted || _openDayKey != key) return;
      setState(() {
        _openDayChecks = summary.checks;
        _openDayLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || _openDayKey != key) return;
      setState(() {
        _openDayError = error.message;
        _openDayLoading = false;
      });
    }
  }

  /// One closed day: the facts, then the verdict on each axis.
  Widget _buildDayCard(TimesheetDay day) {
    final isTablet = AppBreakpoint.isTablet(context);
    final isOpen = _openDayKey == _dayKey(day);

    // The summary opens the day; the opened part does not close it. Wrapping the
    // whole card in the gesture meant a tap anywhere in the list of checks --
    // including a tap that was meant to be the start of a scroll -- folded the
    // day away under the reader. Closing has its own bar at the bottom instead.
    return AzSection(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleDay(day),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Their enrolled portrait, not a photograph from a check: the
                  // row is about a whole day, and picking one of the day's checks
                  // to represent it would be choosing arbitrarily between them.
                  //
                  // Shown on the same terms as the name below, and for the same
                  // reason -- on a roster the face is what tells one row from the
                  // next, while on your own history it is your own face repeated
                  // down the month.
                  if (_scopeAll) ...[
                    AzAvatar(
                      employeeId: day.employeeId,
                      name: _nameOf(day.employeeId),
                      size: isTablet ? 44 : 40,
                      // Null means the roster never loaded, which is not the same
                      // as knowing they have no face -- try, and fall back to
                      // initials if it 404s.
                      hasPhoto:
                          _employeeOf(day.employeeId)?.faceEnrolled ?? true,
                    ),
                    const SizedBox(width: AppSpace.md),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // A Wrap, not a Row. The portrait to the left took 52
                        // pixels off this line, and a Flexible date beside a
                        // fixed-width chip spends the shortfall by wrapping the
                        // date itself -- which broke `07/08/2026` across lines
                        // mid-number. Wrapping moves the CHIP to its own line
                        // instead and leaves the date whole, which is the only
                        // one of the two that cannot be read in pieces.
                        Wrap(
                          spacing: AppSpace.sm,
                          runSpacing: AppSpace.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              LocalTime.formatDayVi(day.workDate),
                              style: AppText.scaled(
                                AppText.bodyStrong,
                                isTablet,
                              ),
                            ),
                            // Says the one thing about the day a reader can act on.
                            // Whether the closing job has reached it is the server's
                            // business; what the person wants to know is that no
                            // departure has been recorded — the same fact, in the same
                            // words, that the attendance screen already uses. A day
                            // still in progress shows this and then loses it, which is
                            // exactly what happens.
                            if (day.lastCheck == null) ...[
                              const AzChip(
                                label: 'Chưa có lượt chấm ra',
                                tone: AzTone.warning,
                                icon: Icons.pending_outlined,
                                dense: true,
                              ),
                            ],
                          ],
                        ),
                        // Keyed off `_scopeAll` rather than `_scope.isEveryone`, as it
                        // always was: a roster view is what makes the name worth room.
                        if (_scopeAll)
                          Text(
                            _nameOf(day.employeeId),
                            style: AppText.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (_canManage &&
                      day.employeeId != Session.instance.employeeId)
                    PopupMenuButton<String>(
                      tooltip: 'Tuỳ chọn ngày',
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: const Icon(
                        Icons.more_vert,
                        color: AppColors.inkFaint,
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'in':
                            _amendCheck(day, departure: false);
                          case 'out':
                            _amendCheck(day, departure: true);
                          case 'excuse':
                            _toggleExcuse(day);
                        }
                      },
                      itemBuilder: (context) => [
                        // The common correction first: somebody left and the camera
                        // never saw them go, which is the case this menu exists for.
                        PopupMenuItem(
                          value: 'out',
                          child: _menuRow(Icons.logout, 'Sửa giờ ra'),
                        ),
                        PopupMenuItem(
                          value: 'in',
                          child: _menuRow(Icons.login, 'Sửa giờ vào'),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'excuse',
                          child: _menuRow(
                            day.isExcused
                                ? Icons.undo
                                : Icons.verified_outlined,
                            day.isExcused ? 'Bỏ miễn trừ' : 'Miễn trừ ngày này',
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              // A Wrap, not a Row: at the 1.3x text scale the app allows, the two
              // times and the total no longer share a 320pt line, and a Row would
              // throw rather than reflow. The total drops to its own line instead.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.lg,
                runSpacing: AppSpace.xs,
                children: [
                  // Arrival and departure stay one unit: they are read as a pair.
                  //
                  // A day with no departure prints no departure. It used to show a
                  // dash and a 'Tổng chưa rõ', which is two pieces of furniture
                  // saying the same nothing -- and on today's row, which is every
                  // row somebody actually looks at, it made a working day look
                  // broken. The chip beside the date already states the fact.
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.login,
                        size: 16,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      _clock(day.firstCheck),
                      if (day.lastCheck != null) ...[
                        const SizedBox(width: AppSpace.lg),
                        const Icon(
                          Icons.logout,
                          size: 16,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        _clock(day.lastCheck),
                      ],
                    ],
                  ),
                  // A bare duration, with no noun in front of it.
                  //
                  // The figure is `last_check - first_check` and nothing else, so
                  // it counts the lunch hour and every other absence in the middle
                  // of the day. Every name tried on it claimed more than that:
                  // "Tổng" reads as payable hours, and "Có mặt" asserts a presence
                  // the number cannot vouch for either. The two times it is
                  // derived from are printed immediately to its left, so in that
                  // company it needs no label to be understood as the gap between
                  // them -- and with no label there is nothing left to be wrong.
                  //
                  // Muted rather than bodyStrong for the same reason. It used to
                  // carry the weight of the arrival and departure beside it, which
                  // presented a derived number as a fact of the same standing.
                  if (day.workedMinutesKnown)
                    Text(
                      '(${formatMinutes(day.workedMinutes)})',
                      style: AppText.meta.copyWith(color: AppColors.inkMuted),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              PenaltyBadges(day: day),
              if (day.excuseReason != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  'Miễn trừ: ${day.excuseReason}',
                  style: AppText.meta.copyWith(color: AppColors.info),
                ),
              ],
              if (day.sourceMismatch) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Vào ${day.firstSource?.label} · Ra ${day.lastSource?.label}',
                  style: AppText.meta.copyWith(color: AppColors.warning),
                ),
              ],
            ],
          ),
        ),
        if (isOpen) _openedDay(day),
      ],
    );
  }

  /// The checks behind an opened month row.
  ///
  /// Separated from the row above by a dashed rule, as the design draws it: the
  /// row is a judgement about the day and these are the events it was judged
  /// from, which is a different kind of statement and reads better with a seam.
  Widget _openedDay(TimesheetDay day) {
    final isTablet = AppBreakpoint.isTablet(context);
    final checks = _openDayChecks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpace.md),
        const _DashedRule(),
        const SizedBox(height: AppSpace.md),
        if (_openDayLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpace.md),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_openDayError != null)
          Text(
            _openDayError!,
            style: AppText.meta.copyWith(color: AppColors.danger),
          )
        else if (checks == null || checks.isEmpty)
          Text(
            'Ngày này không có lượt chấm nào',
            style: AppText.meta.copyWith(color: AppColors.inkFaint),
          )
        else
          // Capped, and scrolls inside the cap. A day can hold a dozen checks --
          // the kiosk records one per glance -- and letting the card grow to fit
          // them pushes every other day of the month off the screen, so opening
          // one row costs the reader their place in the list.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: isTablet ? 360 : 280),
            child: ListView.separated(
              shrinkWrap: true,
              // Clamping, not the platform default: this list sits inside the
              // month list, and a bouncing inner edge reads as the outer one
              // having come loose.
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: checks.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpace.sm),
              itemBuilder: (context, i) => _checkRow(
                checks[i],
                isTablet: isTablet,
                // Arrival and departure are the first and last check, decided
                // here exactly as the day view decides them -- the schema stores
                // no direction, and inventing one for the checks in between
                // would claim a person left at lunchtime and came back.
                isFirst: i == 0,
                isLast: i == checks.length - 1 && checks.length > 1,
              ),
            ),
          ),
        const SizedBox(height: AppSpace.sm),
        const _DashedRule(),
        // Closing is its own target now that the summary above only opens. A bar
        // rather than a link: it is the full width of the card, so it is findable
        // by aiming at the bottom of the thing being closed.
        InkWell(
          onTap: () => _toggleDay(day),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Thu gọn',
                  style: AppText.meta.copyWith(color: AppColors.accent),
                ),
                const SizedBox(width: AppSpace.xs),
                const Icon(
                  Icons.expand_less,
                  size: 16,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One check inside an opened day: photograph, what it was, when, and where.
  Widget _checkRow(
    TimeCheck check, {
    required bool isTablet,
    required bool isFirst,
    required bool isLast,
  }) {
    // Colour carries the direction, and never on its own -- the label beside it
    // says the same thing in words, which is the rule the palette sets out for
    // every status colour in this app.
    final (label, tone) = switch ((isFirst, isLast)) {
      (true, _) => ('Vào', AppColors.success),
      (_, true) => ('Ra', AppColors.danger),
      _ => ('Lượt chấm', AppColors.unknown),
    };

    return Row(
      children: [
        GestureDetector(
          onTap: check.hasPhoto
              ? () => _openEvidence(check, isFirst: isFirst, isLast: isLast)
              : null,
          child: Container(
            width: _photoSize,
            height: _photoSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tone, width: 2),
            ),
            // Inset so the ring reads as a ring rather than as a border the
            // photograph is pressed against.
            padding: const EdgeInsets.all(2),
            child: check.hasPhoto
                ? AuthImage.check(check.id, size: _photoSize - 8)
                : Icon(Icons.face, size: 20, color: AppColors.inkDisabled),
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.scaled(AppText.body, isTablet)),
              if (check.hasCoordinates)
                _CheckAddress(
                  latitude: check.latitude!,
                  longitude: check.longitude!,
                )
              else
                Text(
                  check.source.label,
                  style: AppText.meta.copyWith(color: AppColors.inkFaint),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Text(
          DateFormat('HH:mm:ss').format(check.loggedAt),
          style: AppText.scaled(AppText.body, isTablet).copyWith(color: tone),
        ),
      ],
    );
  }

  /// One check. Facts only: time, source, evidence.
  Widget _buildCheckCard(
    TimeCheck check, {
    required bool isFirst,
    required bool isLast,
  }) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzSection(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        Row(
          children: [
            // The photo endpoint needs the Bearer header, so this stays an
            // AuthImage. Its `size` also drives the spinner and the fallback, so
            // the row keeps one height from placeholder to loaded image.
            //
            // Tappable, because at 48 pixels this thumbnail can confirm who was
            // recognised and nothing else. Judging whether a check was honest
            // needs the room it happened in, at a size somebody can actually
            // look at -- see [_EvidenceViewer].
            if (check.hasPhoto)
              GestureDetector(
                onTap: () =>
                    _openEvidence(check, isFirst: isFirst, isLast: isLast),
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    AuthImage.check(check.id, size: _photoSize),
                    // Only advertised when there is a wider image behind the tap.
                    // A badge on a check that kept just the crop would promise a
                    // scene that was never stored.
                    if (check.hasFrame)
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: AppColors.ink,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.zoom_out_map,
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              )
            else
              _noPhoto(),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('HH:mm:ss').format(check.loggedAt),
                    style: AppText.scaled(AppText.figureSm, isTablet),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  SourceChip(check.source),
                  if (check.hasCoordinates) ...[
                    const SizedBox(height: AppSpace.xs),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: AppColors.inkFaint,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(
                          child: _CheckAddress(
                            latitude: check.latitude!,
                            longitude: check.longitude!,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (check.matchScore != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      // Already a percentage. `Match.confidence` on the server is
                      // `(1 - distance) * 100` rounded to two places, and the
                      // column is constrained to 0..100 -- scaling it again here
                      // printed a genuine 86.69% match as 8669%.
                      'Độ khớp ${check.matchScore!.toStringAsFixed(0)}%',
                      style: AppText.meta,
                    ),
                  ],
                ],
              ),
            ),
            // A day with exactly one check gets 'Vào' and no 'Ra': the departure
            // is genuinely unknown, not equal to the arrival.
            if (isFirst)
              const AzChip(
                label: 'Vào',
                tone: AzTone.success,
                icon: Icons.login,
              )
            else if (isLast)
              const AzChip(
                label: 'Ra',
                tone: AzTone.danger,
                icon: Icons.logout,
              ),
          ],
        ),
      ],
    );
  }

  /// Open the evidence for one check at a size it can be judged at.
  ///
  /// A route rather than a dialog: this is a full-bleed image the user pans and
  /// zooms, and a dialog would keep the page's white card and bottom bar behind
  /// a scrim that fights the photograph for contrast.
  void _openEvidence(
    TimeCheck check, {
    required bool isFirst,
    required bool isLast,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _EvidenceViewer(
          check: check,
          direction: isFirst ? 'Vào' : (isLast ? 'Ra' : null),
        ),
      ),
    );
  }

  Widget _noPhoto() => Container(
    width: _photoSize,
    height: _photoSize,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.subtle,
      shape: BoxShape.circle,
    ),
    child: const Icon(Icons.face, size: 24, color: AppColors.inkFaint),
  );

  Widget _buildAllowanceCard() {
    final usage = _allowance;
    // Null whenever the scope is the whole company -- allowances are per person,
    // so the request is not even sent.
    if (usage == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: AzSection(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AzStat(
                  label: 'Muộn đã dùng',
                  value: '${usage.lateUsed}/${usage.lateTotal}',
                  tone: usage.lateExhausted ? AzTone.danger : AzTone.neutral,
                ),
              ),
              Expanded(
                child: AzStat(
                  label: 'Về sớm đã dùng',
                  value: '${usage.earlyUsed}/${usage.earlyTotal}',
                  tone: usage.earlyExhausted ? AzTone.danger : AzTone.neutral,
                ),
              ),
              Expanded(
                child: AzStat(
                  label: 'Vi phạm',
                  value: '${usage.violations}',
                  tone: usage.violations > 0 ? AzTone.danger : AzTone.neutral,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Presence, never a verdict: `/checks` does not judge.
  Widget _buildDayHeader(DaySummary day) {
    final (tone, icon) = switch (day.status) {
      PresenceStatus.notStarted => (AzTone.unknown, Icons.schedule),
      PresenceStatus.working => (AzTone.success, Icons.work_outline),
      PresenceStatus.steppedOut => (AzTone.info, Icons.logout),
      PresenceStatus.unknown => (AzTone.neutral, Icons.help_outline),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      // Wrap rather than Row + Spacer: at the 1.3x text scale the app allows,
      // a chip and the counts together are wider than a 320pt handset, and a
      // Row would overflow rather than drop the counts to a second line.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.lg,
        runSpacing: AppSpace.xs,
        children: [
          AzChip(label: day.status.label, tone: tone, icon: icon),
          Text(
            '${day.checkCount} lượt · ${formatMinutes(day.minutesSoFar)}',
            style: AppText.labelStrong.copyWith(color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }

  /// Offset paging, matching what the server reports. There is no page number to
  /// keep in step.
  Widget _buildPager(int shown) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Trang trước',
            icon: const Icon(Icons.chevron_left),
            onPressed: _offset == 0
                ? null
                : () {
                    setState(
                      () => _offset = (_offset - _pageSize).clamp(0, _total),
                    );
                    _reload();
                  },
          ),
          // `shown` is what the name filter left while `_total` is the server's
          // unfiltered count, so the range overstates during a search. Left as it
          // was: the two numbers answer different questions.
          Text(
            '${_offset + 1}–${_offset + shown} / $_total',
            style: AppText.meta,
          ),
          IconButton(
            tooltip: 'Trang sau',
            icon: const Icon(Icons.chevron_right),
            onPressed: _offset + _pageSize >= _total
                ? null
                : () {
                    setState(() => _offset += _pageSize);
                    _reload();
                  },
          ),
        ],
      ),
    );
  }

  Widget _menuRow(IconData icon, String label, [String? detail]) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.inkMuted),
        const SizedBox(width: AppSpace.md),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppText.body),
            if (detail != null) Text(detail, style: AppText.meta),
          ],
        ),
      ],
    );
  }

  /// The overflow menu. Export, and nothing else.
  ///
  /// It used to hold "Chốt ngày đang chọn" and "Chốt bù các ngày còn thiếu".
  /// Both are gone: closing a day is not something anybody does by hand in this
  /// business, the nightly job in `services/scheduler.py` does it, and a
  /// correction re-closes its own day the moment it is filed. Worse, the first
  /// item defaulted to TODAY -- so pressing it mid-morning finalised a day that
  /// was still running and recorded everyone as having left at whatever time it
  /// happened to be. One row on production read "Sớm 457p" for somebody who had
  /// simply not gone home yet.
  Widget _closeMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Xuất báo cáo',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        if (value == 'export') _openExport();
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'export',
          child: _menuRow(
            Icons.file_download_outlined,
            'Xuất Excel',
            _exportSubtitle(),
          ),
        ),
      ],
    );
  }

  /// What the export would cover if it were pressed now, said on the menu item.
  ///
  /// The dialog says it again in full, but the menu is where somebody decides
  /// whether to open the dialog at all -- and the answer depends on filters that
  /// live above the fold on this screen.
  String _exportSubtitle() {
    final what = _tab == 1 ? 'Vi phạm' : 'Chấm công';
    if (_isDayMode) {
      return '$what · ngày ${DateFormat('dd/MM/yyyy').format(_selectedDate)}';
    }
    return '$what · tháng ${DateFormat('MM/yyyy').format(_selectedMonth)}';
  }

  Widget _clock(DateTime? moment) => Text(
    _hm(moment),
    style: AppText.figureSm.copyWith(
      color: moment == null ? AppColors.inkDisabled : AppColors.ink,
    ),
  );

  String _hm(DateTime? moment) =>
      moment == null ? '--:--' : DateFormat('HH:mm').format(moment);

  Widget _dayList(List<TimesheetDay> rows) => ListView.separated(
    padding: EdgeInsets.zero,
    itemCount: rows.length,
    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
    itemBuilder: (context, i) => _buildDayCard(rows[i]),
  );

  Widget _buildContent(List<TimesheetDay> monthRows) {
    // The filter bar stays mounted above all three of these. A spinner that
    // replaces the whole body also takes away the control that caused the
    // request -- which, on an error, left the user re-issuing it forever.
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_errorMessage.isNotEmpty) {
      return AzError(message: _errorMessage, onRetry: _reload);
    }

    if (_tab == 1) {
      final rows = _applySearch(_violations);
      if (rows.isEmpty) {
        return const AzEmpty(
          message: 'Không có vi phạm trong tháng này',
          icon: Icons.verified_outlined,
        );
      }
      return _dayList(rows);
    }

    if (_isDayMode) {
      final checks = _day?.checks ?? const <TimeCheck>[];
      if (checks.isEmpty) {
        return const AzEmpty(
          message: 'Ngày này không có lượt chấm nào',
          icon: Icons.photo_camera_outlined,
        );
      }
      return ListView.separated(
        itemCount: checks.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
        itemBuilder: (context, i) => _buildCheckCard(
          checks[i],
          isFirst: i == 0,
          isLast: i == checks.length - 1 && checks.length > 1,
        ),
      );
    }

    if (monthRows.isEmpty) {
      // This message is teaching, not apologising: it says why today is never
      // in the list.
      return const AzEmpty(
        message:
            'Chưa có ngày nào được chốt trong tháng này.\n'
            'Một ngày chỉ có kết luận sau khi đã kết thúc.',
        icon: Icons.event_available_outlined,
      );
    }
    return _dayList(monthRows);
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;
    final ready = !_isLoading && _errorMessage.isEmpty;
    final monthRows = _tab == 0 && !_isDayMode
        ? _applySearch(_days)
        : const <TimesheetDay>[];

    return AzPage(
      title: 'Lịch sử',
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(_AzSegmented.height + AppSpace.md),
        child: Padding(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, AppSpace.md),
          child: _AzSegmented(
            labels: const ['Lịch sử', 'Vi phạm'],
            selected: _tab,
            onChanged: (index) {
              setState(() {
                _tab = index;
                _offset = 0;
              });
              _reload();
            },
          ),
        ),
      ),
      // Everyone, not just HR. The menu used to hold the two closing actions,
      // which are a managerial write -- but it now holds only the export, and an
      // employee is entitled to their own attendance: the server mails them
      // their own month at their own registered address and refuses to widen
      // that, whatever the request asks for. Gating this on `_canManage` left
      // them looking at their record with no way to take a copy of it.
      actions: [_closeMenu()],
      // No "Thêm lượt chấm" button. Filing a check that never happened is not
      // how a wrong record gets corrected -- correcting the check that IS there
      // is. That needs a server route to amend one, which does not exist yet:
      // `time_logs` is append-only by design.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildFilterBar(),
          if (ready && _tab == 1) _buildAllowanceCard(),
          if (ready && _isDayMode && _day != null) _buildDayHeader(_day!),
          Expanded(child: _buildContent(monthRows)),
          if (ready && _tab == 0 && !_isDayMode && _total > _pageSize)
            _buildPager(monthRows.length),
        ],
      ),
    );
  }
}

/// A two-way switch drawn as one control: a tinted track with the selected half
/// lifted out of it in white.
///
/// Local to this screen because it is the only one with two of them -- the tab
/// switcher and the day/month split. Both are a choice between two views of the
/// same data, which is what a segmented control says and what a pair of buttons
/// or a dropdown does not.
class _AzSegmented extends StatelessWidget {
  const _AzSegmented({
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// The tappable half is the segment, not the whole control: the 4pt track
  /// inset around it is padding on the parent and takes no taps. So the segment
  /// itself carries the 44pt minimum, which makes the control 52 overall.
  static const double _segment = 44;
  static const double height = _segment + AppSpace.xs * 2;

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final radius = BorderRadius.circular(AppRadius.pill);

    return Container(
      height: height,
      padding: const EdgeInsets.all(AppSpace.xs),
      decoration: BoxDecoration(color: AppColors.subtle, borderRadius: radius),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => onChanged(i),
                    borderRadius: radius,
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selected ? AppColors.surface : null,
                        borderRadius: radius,
                        boxShadow: i == selected ? AppShadow.xs : null,
                      ),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.scaled(
                          i == selected
                              ? AppText.labelStrong.copyWith(
                                  color: AppColors.ink,
                                )
                              : AppText.label.copyWith(
                                  color: AppColors.inkFaint,
                                ),
                          isTablet,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What the user chose in [_ExportDialog].
class _ExportChoice {
  const _ExportChoice({required this.scopeToSearch, this.recipient});

  /// Narrow to the people the name search matches, rather than everyone.
  final bool scopeToSearch;

  /// Only ever set for an account with no mailbox of its own. Everyone else is
  /// mailed at the address on their record, and the server ignores this field
  /// for them -- so leaving it null is not a default, it is the rule.
  final String? recipient;
}

/// Asks what to export, in the terms of what the user is already looking at.
///
/// No pickers. The screen behind this dialog already carries a tab, a period and
/// possibly a name search, and offering a second set of controls here invites
/// exporting something other than the list on display -- which the reader would
/// then have to verify before trusting. The only genuine question is whether a
/// name search should narrow the export, and that is only asked when one is
/// active.
class _ExportDialog extends StatefulWidget {
  const _ExportDialog({
    required this.isViolations,
    required this.isDayMode,
    required this.selectedDate,
    required this.selectedMonth,
    required this.searchName,
    required this.matchCount,
    required this.focusName,
    required this.needsAddress,
    required this.ownEmail,
  });

  final bool isViolations;
  final bool isDayMode;
  final DateTime selectedDate;
  final DateTime selectedMonth;
  final String searchName;
  final int matchCount;
  final String? focusName;
  final bool needsAddress;
  final String? ownEmail;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  bool _scopeToSearch = true;
  String _address = '';

  bool get _hasSearch => widget.searchName.isNotEmpty && widget.matchCount > 0;

  String get _what => widget.isViolations ? 'vi phạm' : 'chấm công';

  String get _period => widget.isDayMode
      ? 'ngày ${DateFormat('dd/MM/yyyy').format(widget.selectedDate)}'
      : 'tháng ${DateFormat('MM/yyyy').format(widget.selectedMonth)}';

  /// The sentence the whole dialog exists to get right.
  String get _question {
    if (widget.isDayMode && !widget.isViolations) {
      final who = widget.focusName;
      return 'Xuất báo cáo $_what $_period'
          '${who == null ? '' : ' của $who'}?';
    }
    return 'Xuất báo cáo $_what $_period?';
  }

  @override
  Widget build(BuildContext context) {
    final canSend = !widget.needsAddress || _address.trim().isNotEmpty;

    return AlertDialog(
      title: const Text('Xuất Excel'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_question, style: AppText.body),

          if (_hasSearch) ...[
            const SizedBox(height: AppSpace.md),
            // Offered rather than assumed. A search is a way of reading the list,
            // not necessarily a statement about what the report should contain.
            CheckboxListTile(
              value: _scopeToSearch,
              onChanged: (value) =>
                  setState(() => _scopeToSearch = value ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              title: Text(
                'Chỉ xuất ${widget.matchCount} người khớp với '
                '"${widget.searchName}"',
                style: AppText.body,
              ),
              subtitle: Text(
                'Bỏ chọn để xuất toàn bộ danh sách',
                style: AppText.meta.copyWith(color: AppColors.inkFaint),
              ),
            ),
          ],

          const SizedBox(height: AppSpace.md),
          if (widget.needsAddress)
            // Only for an account with no mailbox. Everyone else is told where it
            // is going instead of being asked, because they cannot change it.
            TextField(
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email nhận báo cáo',
                hintText: 'vd: ketoan@congty.vn',
                helperText: 'Tài khoản này chưa có email nên cần nhập',
              ),
              onChanged: (value) => setState(() => _address = value),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.mail_outline,
                  size: 16,
                  color: AppColors.inkFaint,
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    'Báo cáo sẽ được gửi tới email bạn đã đăng ký'
                    '${(widget.ownEmail ?? '').isEmpty ? '' : ': ${widget.ownEmail}'}',
                    style: AppText.meta.copyWith(color: AppColors.inkMuted),
                  ),
                ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: canSend
              ? () => Navigator.pop(
                  context,
                  _ExportChoice(
                    scopeToSearch: _hasSearch && _scopeToSearch,
                    recipient: widget.needsAddress ? _address.trim() : null,
                  ),
                )
              : null,
          child: const Text('Gửi'),
        ),
      ],
    );
  }
}

/// The dashed seam the design puts between a day and the checks inside it.
///
/// Painted rather than assembled from a Row of boxes: the number of dashes
/// depends on the width, which is not known until layout, and a fixed count
/// either overflows a narrow phone or stops short on a tablet.
class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    child: CustomPaint(painter: _DashedRulePainter(), child: Container()),
  );
}

class _DashedRulePainter extends CustomPainter {
  static const double _dash = 4;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += _dash + _gap) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(math.min(x + _dash, size.width), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedRulePainter oldDelegate) => false;
}

/// The evidence for one check, at a size somebody can form a judgement from.
///
/// The list thumbnail is 48 pixels of face, which is enough to agree that the
/// right person was recognised and not enough for anything else. What tells an
/// honest check from a staged one is everything the crop removed: a phone held
/// up with a photograph on it, somebody standing just out of frame, an office
/// that turns out to be a car park. So this screen prefers the stored frame and
/// only falls back to the crop when there is no frame to show.
///
/// Nothing but the picture and the time it was taken. A caption naming which of
/// the two images this is, and the match score beside it, were both here and were
/// removed as noise on 2026-08-07 -- the wide shot is recognisable as one on
/// sight, and the score is already on the day view for anyone who wants it.
class _EvidenceViewer extends StatelessWidget {
  const _EvidenceViewer({required this.check, this.direction});

  final TimeCheck check;

  /// 'Vào', 'Ra', or null for a check in the middle of a day.
  final String? direction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${DateFormat('HH:mm:ss').format(check.loggedAt)}'
          '${direction == null ? '' : ' · $direction'}',
        ),
      ),
      body: Column(
        children: [
          Expanded(
            // Pan and zoom, because detail near the edge of the frame is the
            // whole reason the edge was kept.
            child: InteractiveViewer(
              maxScale: 5,
              // Expand, not Center. `BoxFit.contain` only scales when the box
              // differs from the image, and a Center hands down loose
              // constraints -- so the stored JPEG drew at its own size, which
              // for the 160x160 face crop is a stamp in the middle of a black
              // screen. Filling the space makes `contain` do the enlarging while
              // still keeping the frame's proportions.
              child: SizedBox.expand(
                child: check.hasFrame
                    ? AuthImage.checkFrame(check.id)
                    : AuthImage(
                        url: Api.attendance.checkPhotoUrl(check.id),
                        expand: true,
                        fit: BoxFit.contain,
                        circle: false,
                        fallbackIcon: Icons.image_not_supported_outlined,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where a check was taken, as a place rather than as two decimals.
///
/// The row used to print `10.90420, 106.76540`. Nobody reads a record of their
/// own attendance and recognises a coordinate pair; a street and a district are
/// the same fact in the form the reader already has an opinion about, and it is
/// what the design shows under every check.
///
/// The lookup is a platform call over the network, so it is done once per place
/// and remembered: a month of days at one office is one lookup, not thirty.
/// Coordinates are the fallback and not a failure -- the record is the pair, and
/// a geocoder that is offline or rate-limited has not lost anything.
class _CheckAddress extends StatefulWidget {
  const _CheckAddress({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  /// Keyed at four decimals -- about eleven metres, so two checks at the same
  /// door share an entry while two genuinely different sites do not.
  static final Map<String, String> _cache = {};

  static String _key(double latitude, double longitude) =>
      '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';

  @override
  State<_CheckAddress> createState() => _CheckAddressState();
}

class _CheckAddressState extends State<_CheckAddress> {
  String? _address;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _CheckAddress oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A recycled row in a scrolling list is a different check with the same
    // element, so the address has to be looked up again for the new pair.
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      _address = null;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final key = _CheckAddress._key(widget.latitude, widget.longitude);
    final known = _CheckAddress._cache[key];
    if (known != null) {
      setState(() => _address = known);
      return;
    }

    try {
      final places = await placemarkFromCoordinates(
        widget.latitude,
        widget.longitude,
      );
      if (places.isEmpty) return;
      final place = places.first;
      final address = [
        place.street,
        place.subAdministrativeArea,
        place.administrativeArea,
      ].where((part) => part != null && part.isNotEmpty).join(', ');
      if (address.isEmpty) return;

      _CheckAddress._cache[key] = address;
      if (mounted) setState(() => _address = address);
    } catch (_) {
      // Offline, throttled, or no such place. The coordinates stay on screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _address ??
          '${widget.latitude.toStringAsFixed(5)}, '
              '${widget.longitude.toStringAsFixed(5)}',
      style: AppText.meta,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
