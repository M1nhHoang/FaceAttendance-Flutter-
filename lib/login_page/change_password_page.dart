import 'package:flutter/material.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

/// Reset one person's password. HR or admin.
///
/// This is a reset, not a change: the profile route takes a new password and does
/// not ask for the old one, so there is no "current password" field to fill in and
/// pretending otherwise would suggest a check that does not happen.
///
/// It is also not self-service. `PATCH /employees/<id>` requires HR or admin, so
/// the v1 change-password screen -- reachable from the login page by anyone who
/// typed a username -- has no v2 equivalent an employee can use alone. The entry
/// point is now the employee list, and [employee] is who is being reset.
class ChangePasswordPage extends StatefulWidget {
  final Employee employee;

  const ChangePasswordPage({super.key, required this.employee});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;

  String? _errorText;
  String? _successText;

  @override
  void dispose() {
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Not trimmed: a leading or trailing space is a legitimate password
    // character, and an empty value would make the endpoint omit the password
    // key entirely -- a 200 for a reset that never happened.
    final password = _newController.text;
    if (password.isEmpty) {
      setState(() => _errorText = 'Nhập mật khẩu mới');
      return;
    }
    if (password != _confirmController.text) {
      setState(() => _errorText = 'Hai mật khẩu không khớp');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    try {
      await Api.employees.update(widget.employee.id, password: password);
      if (!mounted) return;
      setState(() {
        _successText = 'Đã đặt lại mật khẩu';
        _isLoading = false;
      });
      // The confirmation is the screen: it shows for two seconds and then the
      // route closes itself. Anything put here has to finish inside that window.
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // 403 when an HR account tries to set someone else's password and the
        // server reserves that for an admin.
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzPage(
      title: 'Đặt lại mật khẩu',
      // Spelled out rather than left to the app bar: AzPage widens its title
      // spacing to the page gutter when it is given no leading, which on a
      // tablet leaves 40pt of nothing between the arrow and the title.
      leading: const BackButton(),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpace.lg),
          _target(isTablet),
          const SizedBox(height: AppSpace.xl),
          AzSection(
            children: [
              // No Form and no per-field validator. Both rules live in _submit,
              // so a local complaint and a server complaint arrive in the same
              // place and at the same moment -- when 'Cập nhật' is tapped.
              AzField(
                controller: _newController,
                label: 'Mật khẩu mới',
                obscure: true,
                enabled: !_isLoading,
                textInputAction: TextInputAction.next,
                prefixIcon: Icons.lock_outline,
              ),
              const SizedBox(height: AppSpace.lg),
              AzField(
                controller: _confirmController,
                label: 'Nhập lại mật khẩu mới',
                obscure: true,
                enabled: !_isLoading,
                textInputAction: TextInputAction.done,
                prefixIcon: Icons.lock_outline,
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: AppSpace.lg),
            // The server's own sentence, wrapping as far as it needs to. This
            // screen reads no status code, so the text is the only diagnosis
            // available -- truncating it would hide exactly the 403 that
            // explains why an HR account cannot do this.
            AzBanner(message: _errorText!),
          ],
          if (_successText != null) ...[
            const SizedBox(height: AppSpace.lg),
            _successNote(),
          ],
          const SizedBox(height: AppSpace.xxl),
          Center(
            child: AzButton(
              label: 'Cập nhật',
              busy: _isLoading,
              expand: false,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }

  /// Who this affects, stated and not editable: an editable username here was
  /// how v1 let a reset land on the wrong account. Name, face and payroll code
  /// together, because a reset is irreversible and the admin gets one look.
  Widget _target(bool isTablet) {
    final employee = widget.employee;

    return AzSection(
      children: [
        Row(
          children: [
            AzAvatar(
              employeeId: employee.id,
              name: employee.displayName,
              size: 56,
              // The same gate the roster row uses: no enrolled face means there
              // is no image to serve and the request would only 404.
              hasPhoto: employee.faceEnrolled ?? false,
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Deliberately unclipped: a long name wraps onto a second
                  // line rather than ellipsing, because half a name is not
                  // enough to confirm an account by.
                  Text(
                    employee.displayName,
                    style: AppText.scaled(AppText.headingMd, isTablet),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Mã: ${employee.employeeCode}',
                    style: AppText.scaled(AppText.meta, isTablet),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        _loginLine(isTablet),
      ],
    );
  }

  /// A person with no login name legitimately exists -- they are recognised at
  /// a kiosk but cannot sign in -- so a password set for them accomplishes
  /// nothing. This line is the only warning of that, which is why the empty
  /// case is a banner and not a quieter shade of the same sentence.
  Widget _loginLine(bool isTablet) {
    if (widget.employee.loginName == null) {
      return const AzBanner(
        message: 'Chưa có tên đăng nhập',
        tone: AzBannerTone.warning,
      );
    }

    return Row(
      children: [
        const Icon(Icons.person_outline, size: 18, color: AppColors.inkFaint),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
            'Đăng nhập: ${widget.employee.loginName}',
            style: AppText.scaled(AppText.body, isTablet),
          ),
        ),
      ],
    );
  }

  /// AzBanner carries failures only, and borrowing its info tone would paint
  /// the one success this screen has in the colour of a notice. Built here from
  /// the status tokens instead, and paired with its word so the green is never
  /// the only thing saying it worked.
  ///
  /// Everything except the tone is AzBanner's own metrics, because this and the
  /// error banner are two states of one slot: a different type size or padding
  /// would resize the page as the result arrives.
  Widget _successNote() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_circle_outline,
            size: 18,
            color: AppColors.success,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              _successText!,
              style: AppText.meta.copyWith(color: AppColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}
