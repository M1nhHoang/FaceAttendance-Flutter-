import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

/// AzField draws its label 6pt above the box. The two controls on this form that
/// cannot be an AzField -- the group dropdown and the number field -- copy that
/// gap, or the form visibly changes rhythm halfway down.
const double _labelGap = 6;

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
///
/// Pushed from the settings tab rather than being a tab itself, so it keeps an
/// ordinary back button and leaves the bottom bar to the shell. [initialTab] is
/// 0 for the rules and 1 for the registry: settings lists the two as separate
/// rows and each has to land on the half it named.
class ConfigTimePage extends StatefulWidget {
  const ConfigTimePage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<ConfigTimePage> createState() => _ConfigTimePageState();
}

class _ConfigTimePageState extends State<ConfigTimePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.initialTab,
  );

  late int _tab = widget.initialTab; // 0 = rules, 1 = devices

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
  bool _devicesLoading = false;

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _statusMessage = '';
  bool _isSuccess = true;

  static const _dayNames = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Seven chips cannot each be 44 wide across a phone, so the height carries
  /// the minimum touch target on its own.
  static const double _dayChipHeight = 44;

  /// The device row's leading tile, and therefore the divider's indent.
  static const double _deviceIconBox = 36;

  @override
  void initState() {
    super.initState();
    _tabController.addListener(_onTabChanged);
    _load();
    // Opened straight onto the registry from settings. Nothing else would ever
    // fetch it in that case, because the tab never changes.
    if (_tab == 1) _loadDevices();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  /// The registry is fetched once, the first time the tab is looked at.
  ///
  /// This callback is the only thing that ever calls [_loadDevices] from the UI
  /// -- it inherited that job from the segmented control the tab bar replaced.
  /// The `isEmpty` test is what keeps a glance back at the rules from costing a
  /// second GET.
  void _onTabChanged() {
    if (_tabController.index == _tab) return;
    setState(() => _tab = _tabController.index);
    if (_tab == 1 && _devices.isEmpty) _loadDevices();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final groups = await Api.policies.groups();
      final groupId =
          _groupId ??
          (groups.where((group) => group.isDefault).firstOrNull ??
                  groups.firstOrNull)
              ?.id;
      final policies = await Api.policies.policies(groupId: groupId);

      // Superseded rows come back too -- that is the point of keeping them -- so
      // the one in force is the one with no end date.
      final current =
          policies.where((policy) => policy.isCurrent).firstOrNull ??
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
    setState(() => _devicesLoading = true);
    try {
      final devices = await Api.devices.list();
      if (!mounted) return;
      setState(() => _devices = devices);
    } on ApiException catch (error) {
      if (!mounted) return;
      _report(error.message, false);
    } finally {
      if (mounted) setState(() => _devicesLoading = false);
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
      // Stays a ClockTime: its `format()` is the zero-padded HH:MM that
      // POST /policies accepts, and nothing else on the wire will do.
      final value = ClockTime(picked.hour, picked.minute);
      if (isStart) {
        _startTime = value;
      } else {
        _endTime = value;
      }
    });
  }

  Future<void> _pickEffectiveFrom() async {
    // The day after the current policy starts is exactly the server's 409
    // boundary, so this picker is what stops an overlapping range being sent.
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
    // There is no Form and no validators on this page: these two checks are the
    // whole client-side gate, and they run in this order before any request.
    if (_startTime.compareTo(_endTime) >= 0) {
      _report('Giờ vào phải trước giờ ra', false);
      return;
    }
    if (_workingDays.isEmpty) {
      _report('Chọn ít nhất một ngày làm việc', false);
      return;
    }

    setState(() => _saving = true);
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
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addDevice() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _RegisterDeviceDialog(),
    );
    // Both a cancel (null) and an empty box abort without a request.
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

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return AzPage(
      title: 'Quy định chấm công',
      // Spelled out rather than left to the app bar: AzPage widens its title
      // spacing to the page gutter when it is given no leading, which on a
      // tablet leaves 40pt of nothing between the arrow and the title.
      leading: const BackButton(),
      bottom: TabBar(
        controller: _tabController,
        tabs: const [
          Tab(text: 'Giờ làm'),
          Tab(text: 'Thiết bị'),
        ],
      ),
      floatingActionButton: _tab == 1
          ? FloatingActionButton(
              onPressed: _addDevice,
              tooltip: 'Đăng ký thiết bị',
              child: const Icon(Icons.add),
            )
          : null,
      child: Column(
        children: [
          if (_statusMessage.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            _statusLine(),
          ],
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [_rulesTab(), _devicesTab()],
            ),
          ),
        ],
      ),
    );
  }

  /// The screen's notice line, shared by both tabs and drawn exactly once.
  ///
  /// Two reasons it is not a SnackBar and not per-tab. [_report] schedules an
  /// uncancellable clear four seconds out, which a SnackBar would leave
  /// rebuilding the page for nothing; and the tab view keeps both halves
  /// mounted, so a copy in each would put the same sentence on screen twice.
  /// Above the tab view rather than under it, because the FAB floats over the
  /// bottom of the registry and a long form used to hide it below the fold.
  Widget _statusLine() {
    final tone = _isSuccess ? AzTone.success : AzTone.danger;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            size: 18,
            color: tone.fg,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              _statusMessage,
              style: AppText.meta.copyWith(color: AppColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- rules tab

  Widget _rulesTab() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      // A failed load leaves the form holding whatever it held before -- the
      // hardcoded defaults on a first load. Saving those would post rules
      // nobody chose, so the failure replaces the form rather than sitting
      // above a plausible-looking one.
      return AzError(message: _error!, onRetry: _load);
    }

    return ListView(
      padding: const EdgeInsets.only(top: AppSpace.lg),
      children: [
        if (_groups.length > 1 || _current != null) _provenanceSection(),

        AzSection(
          title: 'Giờ làm việc',
          children: [
            AzPickerField(
              label: 'Giờ vào',
              value: _startTime.format(),
              icon: Icons.schedule,
              onTap: () => _selectTime(true),
            ),
            const SizedBox(height: AppSpace.lg),
            AzPickerField(
              label: 'Giờ ra',
              value: _endTime.format(),
              icon: Icons.schedule,
              onTap: () => _selectTime(false),
            ),
          ],
        ),

        AzSection(
          title: 'Thời gian linh động',
          children: [
            _NumberField(
              label: 'Cho phép vào muộn',
              value: _lateGraceMinutes,
              onChanged: (value) => setState(() => _lateGraceMinutes = value),
              // Worth stating where it is edited: under the current server
              // setting, being inside this window still spends one of the
              // month's allowances -- grace IS the allowance mechanism, as it
              // was in v1.
              help: 'Trong khoảng này vẫn tính là dùng 1 lượt cho phép',
            ),
            const SizedBox(height: AppSpace.lg),
            _NumberField(
              label: 'Cho phép về sớm',
              value: _earlyGraceMinutes,
              onChanged: (value) => setState(() => _earlyGraceMinutes = value),
            ),
          ],
        ),

        AzSection(
          title: 'Lượt cho phép mỗi tháng',
          children: [
            _NumberField(
              label: 'Số lần vào muộn',
              value: _lateQuota,
              suffix: 'lần',
              onChanged: (value) => setState(() => _lateQuota = value),
            ),
            const SizedBox(height: AppSpace.lg),
            _NumberField(
              label: 'Số lần về sớm',
              value: _earlyQuota,
              suffix: 'lần',
              onChanged: (value) => setState(() => _earlyQuota = value),
            ),
          ],
        ),

        AzSection(
          title: 'Tính giờ',
          children: [
            _NumberField(
              label: 'Số phút tối thiểu / ngày',
              value: _minWorkedMinutes,
              onChanged: (value) => setState(() => _minWorkedMinutes = value),
              // The trade-off this figure now carries, said where it is set.
              help:
                  'Tính từ lượt chấm đầu đến lượt cuối, gồm cả thời gian ra ngoài',
            ),
            const SizedBox(height: AppSpace.lg),
            _NumberField(
              label: 'Giờ bắt đầu ngày mới',
              value: _dayBoundaryHour,
              suffix: 'giờ',
              onChanged: (value) => setState(() => _dayBoundaryHour = value),
              help: 'Lượt chấm trước giờ này thuộc về ngày làm việc hôm trước',
            ),
          ],
        ),

        AzSection(title: 'Ngày làm việc', children: [_workdays()]),

        Padding(
          padding: const EdgeInsets.only(top: AppSpace.xl),
          child: AzSection(children: [_effectiveFromField()]),
        ),

        const SizedBox(height: AppSpace.section),
        AzButton(
          label: 'Lưu quy định mới',
          // The save used to stay live while its POST was in flight, and a
          // second tap 409'd on the range the first one had just claimed.
          busy: _saving,
          onPressed: _save,
        ),
      ],
    );
  }

  /// Which group these rules belong to, and when the ones in force started.
  Widget _provenanceSection() {
    final isTablet = AppBreakpoint.isTablet(context);
    final hasPicker = _groups.length > 1;

    return AzSection(
      children: [
        // Hidden on a single-group deployment, where there is nothing to
        // choose -- `_groupId` is still resolved in `_load` and still sent.
        if (hasPicker) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: _labelGap),
            child: Text(
              'Nhóm làm việc',
              style: AppText.scaled(AppText.label, isTablet),
            ),
          ),
          DropdownButtonFormField<int>(
            initialValue: _groupId,
            isExpanded: true,
            items: [
              for (final group in _groups)
                DropdownMenuItem(
                  value: group.id,
                  child: Text(
                    '${group.name}${group.isDefault ? ' (mặc định)' : ''}'
                    ' · ${group.members} người',
                    style: AppText.body,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              setState(() => _groupId = value);
              _load();
            },
          ),
        ],
        if (_current != null) ...[
          if (hasPicker) const SizedBox(height: AppSpace.md),
          Text(
            'Quy định hiện tại áp dụng từ '
            '${DateFormat('dd/MM/yyyy').format(_current!.effectiveFrom)}',
            style: AppText.meta,
          ),
        ],
      ],
    );
  }

  Widget _workdays() {
    return Row(
      children: List.generate(7, (index) {
        // ISO weekday numbers: 1 = Monday, which is what the smallint[] column
        // stores and what the day test uses. Position IS the weekday here, so
        // reordering the chips would send a different array with nothing on
        // screen looking wrong. v1 kept a comma-separated string of names, so
        // nothing stopped 'Mon,Tuu,Wed' being saved.
        final iso = index + 1;
        final selected = _workingDays.contains(iso);
        return Expanded(
          // The fill is the only visual cue for a chosen day, so the state is
          // spelled out for a screen reader rather than left to the colour.
          child: Semantics(
            button: true,
            selected: selected,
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
                height: _dayChipHeight,
                alignment: Alignment.center,
                margin: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                decoration: BoxDecoration(
                  color: selected ? AppColors.accent : AppColors.subtle,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(
                  _dayNames[index],
                  style: AppText.labelStrong.copyWith(
                    color: selected ? AppColors.onBrand : AppColors.inkMuted,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  /// The one consequential field on the form.
  ///
  /// It is the difference between changing the rules and rewriting days that
  /// have already been judged, so it keeps a section to itself and an amber
  /// callout -- the emphasis the old amber card carried, now on the sentence
  /// that explains it.
  Widget _effectiveFromField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AzPickerField(
          label: 'Áp dụng từ ngày',
          value: DateFormat('dd/MM/yyyy').format(_effectiveFrom),
          icon: Icons.event_available,
          onTap: _pickEffectiveFrom,
        ),
        const SizedBox(height: AppSpace.md),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          decoration: BoxDecoration(
            color: AppColors.warningSoft,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.history, size: 18, color: AppColors.warning),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  'Quy định cũ vẫn giữ nguyên cho những ngày đã chốt trước đó.',
                  style: AppText.meta.copyWith(color: AppColors.inkMuted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ devices tab

  Widget _devicesTab() {
    return ListView(
      padding: const EdgeInsets.only(
        top: AppSpace.lg,
        // Clear of the FAB, which floats over the end of the list.
        bottom: AppSpace.section * 2,
      ),
      children: [
        // A station is a registered unit, individually switchable. Disabling one
        // here is the per-unit control the shared station key cannot give: a
        // retired kiosk stops being accepted without rotating the secret and
        // restarting every other one.
        Text(
          'Mỗi máy chấm công là một thiết bị đã đăng ký. Máy bị tắt ở đây sẽ '
          'không gửi được lượt chấm nào.',
          style: AppText.meta,
        ),
        const SizedBox(height: AppSpace.lg),
        if (_devicesLoading && _devices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.section),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_devices.isEmpty)
          // No call to action on this empty state. `_loadDevices` has no error
          // branch -- it only reports through the status line -- so a failed GET
          // lands here too, and "register your first kiosk" would be a lie about
          // what just went wrong.
          const AzEmpty(
            message: 'Chưa có thiết bị nào',
            icon: Icons.point_of_sale_outlined,
          )
        else
          AzSection(
            padding: EdgeInsets.zero,
            children: [
              for (var i = 0; i < _devices.length; i++) ...[
                if (i > 0) const Divider(indent: AppSpace.lg + _deviceIconBox),
                _deviceRow(_devices[i]),
              ],
            ],
          ),
      ],
    );
  }

  Widget _deviceRow(Device device) {
    final tone = device.isActive ? AzTone.success : AzTone.unknown;
    return ListTile(
      leading: Container(
        height: _deviceIconBox,
        width: _deviceIconBox,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.bg,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        // The tint repeats what the switch beside it already says, so the state
        // never rests on colour alone.
        child: Icon(Icons.point_of_sale, size: 20, color: tone.fg),
      ),
      title: Text(device.displayName, style: AppText.bodyStrong),
      subtitle: Text(
        device.hasEverReported
            ? 'Lần cuối: '
                  '${DateFormat('dd/MM HH:mm').format(device.lastSeenAt!)}'
            : 'Chưa từng gửi lượt chấm',
        style: AppText.meta,
      ),
      // The switch inverts the model rather than trusting its own argument, and
      // the thumb only moves once the PATCH and the re-fetch have both returned.
      // There is no optimistic flip here and so nothing to roll back.
      trailing: Switch(
        value: device.isActive,
        onChanged: (_) => _toggleDevice(device),
      ),
    );
  }
}

/// A whole-number field drawn as an [AzField] but not built from one.
///
/// [AzField] takes no `inputFormatters`, and `digitsOnly` plus the empty-input
/// early return below are the entire input validation on this form: a '-' or a
/// '.' reaching `int.tryParse` returns null, the change is dropped in silence,
/// and the box then shows a value the state does not hold.
///
/// The colours the old cards used to group these fields are gone; the section
/// each one sits in says the same thing in words.
class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.suffix = 'phút',
    this.help,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final String suffix;
  final String? help;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(_NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Every accepted keystroke rebuilds the whole page, so this widget is handed
    // a fresh `value` mid-word. Without the comparison, reassigning the text
    // throws the caret back to position 0 on the second digit of '15'.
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
    final isTablet = AppBreakpoint.isTablet(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: _labelGap),
          child: Text(
            widget.label,
            style: AppText.scaled(AppText.label, isTablet),
          ),
        ),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: AppText.scaled(AppText.body, isTablet),
          decoration: InputDecoration(
            helperText: widget.help,
            // The help lines are product copy about a real trade-off, not a
            // hint; one line would ellipsise them into nonsense.
            helperMaxLines: 3,
            suffixText: widget.suffix,
            suffixStyle: AppText.label.copyWith(color: AppColors.inkFaint),
          ),
          onChanged: (raw) {
            // Clearing the box to retype keeps the last committed value.
            // Reading '' as 0 would post zero minutes, zero allowances or hour 0
            // the instant someone hits backspace twice.
            if (raw.isEmpty) return;
            final parsed = int.tryParse(raw);
            if (parsed != null) widget.onChanged(parsed);
          },
        ),
      ],
    );
  }
}

/// The register-device prompt.
///
/// A widget rather than an inline `AlertDialog` so its controller has an owner
/// that disposes it; the inline version leaked one per open.
class _RegisterDeviceDialog extends StatefulWidget {
  const _RegisterDeviceDialog();

  @override
  State<_RegisterDeviceDialog> createState() => _RegisterDeviceDialogState();
}

class _RegisterDeviceDialogState extends State<_RegisterDeviceDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đăng ký thiết bị'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        // The code becomes the kiosk's X-Device-Code header and is printed on
        // the unit in upper case; losing the auto-capitalisation changes what
        // operators actually register.
        textCapitalization: TextCapitalization.characters,
        style: AppText.body,
        decoration: const InputDecoration(hintText: 'STATION-LOBBY-01'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Đăng ký'),
        ),
      ],
    );
  }
}
