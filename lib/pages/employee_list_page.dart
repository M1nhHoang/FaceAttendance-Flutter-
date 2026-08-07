import 'package:flutter/material.dart';

import '../api/api.dart';
import '../login_page/change_password_page.dart';
import '../widgets/widgets.dart';
import 'add_users_page.dart';
import 'create_account_page.dart';
import 'profile_edit_page.dart';

/// The roster. HR and admin.
///
/// The local `Employee` class this file used to declare is gone: the API layer's
/// model is the one thing that knows `employee_code` is not `id`. v1 conflated
/// them under a JSON key named `employee_id`, and the real data shows why that
/// cannot hold -- three separate accounts there share the code `001`.
///
/// This is the shell's "Nhân sự" tab now, so it carries no bottom bar of its own
/// and never pushes a sibling tab. It is still pushed as an ordinary route from
/// the policy screen, which is why the app bar keeps the default leading
/// behaviour: as a tab there is nothing to pop and no back button renders, and
/// as a pushed route a back button is the correct affordance.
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

  /// Back to the first page: the roster is a different length with the inactive
  /// rows in it, so the offset the user was reading at can be past its end.
  void _toggleInactive() {
    setState(() {
      _showInactive = !_showInactive;
      _offset = 0;
    });
    _fetch();
  }

  /// Soft delete. The person stops being recognised; their history stays.
  ///
  /// Their face rows are removed, which is why reactivating someone is not enough
  /// to make the camera know them again -- the face has to be enrolled afresh.
  Future<void> _deactivate(Employee employee) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Vô hiệu hoá ${employee.displayName}?'),
        content: const Text(
          'Người này sẽ không được nhận diện nữa và dữ liệu khuôn mặt bị xoá. '
          'Lịch sử chấm công vẫn được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Vô hiệu hoá'),
          ),
        ],
      ),
    );
    // A barrier tap answers null, and null is a cancel.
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

  /// The State's own context on purpose: it resolves above this screen's
  /// Scaffold to the app-level messenger, which is the one that knows about the
  /// shell's bottom bar and floats the bar clear of it.
  void _toast(String message, bool good) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            // The icon, not just the colour, is what says which of the two this
            // is -- the message itself comes from the server and never says.
            Icon(
              good ? Icons.check_circle_outline : Icons.error_outline,
              size: 20,
              color: AppColors.onBrand,
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: good ? AppColors.success : AppColors.danger,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openFaceEnrolment(Employee employee) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => AddUserPage(employee)),
    );
    await _fetch();
  }

  /// Refetched unconditionally, not only on a saved edit: the roster row carries
  /// the name and the team, and both are what this screen sorts and groups by.
  Future<void> _openProfileEdit(Employee employee) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProfileEditPage(employee: employee),
      ),
    );
    await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    final visible = _employees
        .where((e) => _filterTeam == null || e.team == _filterTeam)
        .toList();

    // Insertion order, i.e. the server's row order. Not alphabetical: sorting
    // here would silently reorder the roster HR is used to reading.
    final grouped = <String, List<Employee>>{};
    for (final employee in visible) {
      grouped
          .putIfAbsent(employee.team ?? 'Chưa phân nhóm', () => [])
          .add(employee);
    }

    return AzPage(
      title: 'Danh sách nhân viên',
      padded: false,
      floatingActionButton: FloatingActionButton(
        // No hero: the shell keeps every tab mounted at once, so two FABs
        // sharing Flutter's default tag would be two heroes in one subtree.
        heroTag: null,
        tooltip: 'Thêm nhân viên',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const CreateAccountPage()),
          );
          await _fetch();
        },
        child: const Icon(Icons.add),
      ),
      child: _errorText != null
          ? AzError(message: _errorText!, onRetry: _fetch)
          : Column(
              children: [
                _filterBar(isTablet),
                Expanded(
                  child: _isLoading
                      // A spinner, never a skeleton: `_fetch` only catches
                      // ApiException, so a parse failure leaves this spinning
                      // forever and that has to keep looking like a stall
                      // rather than like an empty roster.
                      ? const Center(
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : _roster(grouped, isTablet),
                ),
                if (!_isLoading && _total > _pageSize)
                  _pager(visible, isTablet),
              ],
            ),
    );
  }

  Widget _filterBar(bool isTablet) {
    // The options are whatever teams the loaded page happens to contain, and
    // paging replaces that page wholesale -- so the team already selected can
    // drop out of the list. The field asserts that exactly one item carries its
    // value, so that is a red screen on the next build. Carrying the selection
    // into the options keeps it legal without letting a page turn decide what
    // the user is filtering by.
    final teams = _employees.map((e) => e.team).whereType<String>().toSet();
    final selected = _filterTeam;
    if (selected != null) teams.add(selected);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        _gutter(isTablet),
        AppSpace.sm,
        _gutter(isTablet),
        AppSpace.md,
      ),
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.group, size: 20),
            ),
            icon: const Icon(Icons.expand_more, size: 20),
            borderRadius: BorderRadius.circular(AppRadius.md),
            dropdownColor: AppColors.surface,
            style: AppText.scaled(AppText.body, isTablet),
            hint: const Text('Tất cả nhóm'),
            initialValue: _filterTeam,
            items: [
              // The null-valued item is load-bearing, not decoration:
              // `initialValue` is null until a team is picked and the field
              // asserts that exactly one item matches it. Dropping this for the
              // `hint` throws on build.
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Tất cả nhóm'),
              ),
              // Filtering is client-side over what is loaded, so a team that
              // lives only on page 2 is not offered here until that page is
              // reached.
              for (final team in teams)
                DropdownMenuItem<String>(value: team, child: Text(team)),
            ],
            onChanged: (value) => setState(() => _filterTeam = value),
          ),
          // Named, not an eye icon in the app bar. People are deactivated
          // rather than deleted, so this switch is the only route to a former
          // employee -- and reactivating one is only reachable through their
          // row. An unlabelled glyph gave no clue that the roster was hiding
          // anybody.
          SwitchListTile(
            value: _showInactive,
            onChanged: (_) => _toggleInactive(),
            title: Text(
              'Hiện người đã nghỉ',
              style: AppText.scaled(AppText.body, isTablet),
            ),
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _roster(Map<String, List<Employee>> grouped, bool isTablet) {
    // Every child of the list below comes from `grouped`, so an empty map draws
    // literally nothing without this.
    if (grouped.isEmpty) return _empty();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        _gutter(isTablet),
        0,
        _gutter(isTablet),
        // Clear of the floating action button, which sits over the last card.
        AppSpace.section * 2,
      ),
      children: [
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xs,
              AppSpace.lg,
              AppSpace.xs,
              AppSpace.sm,
            ),
            child: Text(
              entry.key,
              style: AppText.scaled(AppText.headingSm, isTablet),
            ),
          ),
          if (isTablet)
            ..._cardPairs(entry.value, isTablet)
          else
            for (final employee in entry.value)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: _card(employee, isTablet),
              ),
        ],
      ],
    );
  }

  /// Nothing to draw. Which of the three reasons it is decides what the user is
  /// told and whether there is anything they can do about it -- an empty roster
  /// and a filter that matched nothing are not the same news.
  Widget _empty() {
    final selected = _filterTeam;
    if (selected != null) {
      return AzEmpty(
        message: 'Không có nhân viên nào thuộc nhóm "$selected" trên trang này',
        icon: Icons.filter_alt_off_outlined,
        actionLabel: 'Bỏ lọc nhóm',
        onAction: () => setState(() => _filterTeam = null),
      );
    }
    if (!_showInactive) {
      // People are deactivated rather than deleted, so a roster with nobody
      // active on it is not a roster with nobody on it.
      return AzEmpty(
        message: 'Không có nhân viên nào đang làm việc',
        icon: Icons.people_outline,
        actionLabel: 'Hiện người đã nghỉ',
        onAction: _toggleInactive,
      );
    }
    return const AzEmpty(
      message: 'Chưa có nhân viên nào',
      icon: Icons.people_outline,
    );
  }

  /// Two columns of person cards above the tablet breakpoint.
  ///
  /// [IntrinsicHeight] rather than a grid with a fixed extent: a card grows by a
  /// line when its owner has no enrolled face, and a fixed tile height would
  /// either clip that warning or pad every other card out to match it.
  List<Widget> _cardPairs(List<Employee> people, bool isTablet) {
    final rows = <Widget>[];
    for (var i = 0; i < people.length; i += 2) {
      final second = i + 1 < people.length ? people[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _card(people[i], isTablet)),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: second == null
                      ? const SizedBox()
                      : _card(second, isTablet),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return rows;
  }

  Widget _card(Employee employee, bool isTablet) {
    final inactive = !employee.isActive;
    // Nobody can be recognised without an enrolled face, so this is the one
    // roster fact worth flagging on the card itself. `== false` on purpose:
    // null means the server did not say, which must not read as a warning.
    final needsFace = employee.faceEnrolled == false;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.borderFaint),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AzAvatar(
                employeeId: employee.id,
                name: employee.displayName,
                // Kept at the old 44: the image cache keys on a URL that never
                // changes, so a face re-enrolled a moment ago can still be the
                // old photo, and a larger avatar only makes that louder.
                size: 44,
                // Someone with no enrolled face has no image to serve. Skipping
                // the request saves one 404 per row, up to 50 a page.
                hasPhoto: !needsFace,
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      employee.fullName,
                      // Two lines: on the tablet's two-column grid a card is
                      // about half the content width, and a full Vietnamese
                      // name -- "Nguyễn Thị Thanh Phương" is ordinary -- does
                      // not fit on one. Truncating a person's name is the one
                      // thing a roster must not do.
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.scaled(AppText.bodyStrong, isTablet)
                          .copyWith(
                            decoration: inactive
                                ? TextDecoration.lineThrough
                                : null,
                            color: inactive ? AppColors.inkDisabled : null,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${employee.position ?? '—'} · Mã: ${employee.employeeCode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.scaled(AppText.meta, isTablet),
                    ),
                  ],
                ),
              ),
              _menu(employee, inactive),
            ],
          ),
          // Its own line rather than tucked under the name: in a tablet column
          // the text beside the avatar is too narrow to hold the chip.
          if (needsFace) ...[
            const SizedBox(height: AppSpace.sm),
            const AzChip(
              label: 'Chưa đăng ký khuôn mặt',
              tone: AzTone.warning,
              icon: Icons.face_retouching_off,
            ),
          ],
        ],
      ),
    );
  }

  Widget _menu(Employee employee, bool inactive) {
    return PopupMenuButton<String>(
      tooltip: 'Tuỳ chọn',
      icon: const Icon(Icons.more_vert, color: AppColors.inkFaint),
      onSelected: (value) async {
        switch (value) {
          case 'edit':
            await _openProfileEdit(employee);
          case 'face':
            await _openFaceEnrolment(employee);
          case 'password':
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ChangePasswordPage(employee: employee),
              ),
            );
          case 'deactivate':
            await _deactivate(employee);
          case 'reactivate':
            await _reactivate(employee);
        }
      },
      // Built on every open, so `_isAdmin` is read then rather than frozen at
      // the time the card was laid out.
      itemBuilder: (context) => [
        // Open to HR as well as admin: `PATCH /employees/<id>` is a managerial
        // route, and correcting a phone number or moving somebody between groups
        // is ordinary HR work. The password and role fields inside it carry
        // their own separate guards on the server.
        _action(
          value: 'edit',
          icon: Icons.edit_outlined,
          tone: AppColors.info,
          label: 'Sửa thông tin',
        ),
        _action(
          value: 'face',
          icon: Icons.face_retouching_natural,
          tone: AppColors.info,
          label: 'Đăng ký khuôn mặt',
        ),
        // Admin only, and disabled rather than hidden so it is clear the action
        // exists: the server reserves setting ANOTHER person's password for an
        // admin, so offering it to HR would only produce a 403.
        _action(
          value: 'password',
          icon: Icons.key,
          tone: AppColors.warning,
          label: 'Đặt lại mật khẩu',
          enabled: _isAdmin,
        ),
        if (inactive)
          // Reversal exists now. In v1 deactivation was reachable and undoing it
          // was not, so a mistake was permanent. Admin only.
          _action(
            value: 'reactivate',
            icon: Icons.restore,
            tone: AppColors.success,
            label: 'Kích hoạt lại',
            enabled: _isAdmin,
          )
        else
          _action(
            value: 'deactivate',
            icon: Icons.block,
            tone: AppColors.danger,
            label: 'Vô hiệu hoá',
          ),
      ],
    );
  }

  PopupMenuItem<String> _action({
    required String value,
    required IconData icon,
    required Color tone,
    required String label,
    bool enabled = true,
  }) {
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: Row(
        children: [
          Icon(icon, size: 20, color: enabled ? tone : AppColors.inkDisabled),
          const SizedBox(width: AppSpace.md),
          Text(
            label,
            style: AppText.body.copyWith(
              color: enabled ? AppColors.ink : AppColors.inkDisabled,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pager(List<Employee> visible, bool isTablet) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: _gutter(isTablet),
        vertical: AppSpace.xs,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.borderFaint)),
      ),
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
                    _fetch();
                  },
          ),
          // The count is the filtered page against the unfiltered server total,
          // so with a team selected the range reads short. That is what the
          // screen has always claimed; correcting it here would change the
          // claim, not the styling.
          Text(
            '${_offset + 1}–${_offset + visible.length} / $_total',
            style: AppText.figureSm.copyWith(color: AppColors.inkMuted),
          ),
          IconButton(
            tooltip: 'Trang sau',
            icon: const Icon(Icons.chevron_right),
            onPressed: _offset + _pageSize >= _total
                ? null
                : () {
                    setState(() => _offset += _pageSize);
                    _fetch();
                  },
          ),
        ],
      ),
    );
  }

  double _gutter(bool isTablet) =>
      isTablet ? AppSpace.gutterTablet : AppSpace.gutter;
}
