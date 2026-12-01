import 'package:flutter/material.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

/// Change your own password, proving the current one first.
///
/// Distinct from the form of the Nhân sự profile that sets somebody's password
/// (`showStaffPasswordReset` in `staff/staff_password.dart`), which is an admin
/// *resetting* somebody who is locked out and therefore cannot be asked for the old
/// password. Here the old one is required, because without it an unlocked handset
/// left on a desk is enough for a passer-by to take the account over permanently.
///
/// v1 had `POST /change_password`, which took a username plus the current
/// password and was open to anyone who could reach the server -- so it was also
/// an oracle for testing passwords against any account. This one changes the
/// caller's own password and nobody else's; the account comes from the token.
class MyPasswordPage extends StatefulWidget {
  const MyPasswordPage({super.key});

  @override
  State<MyPasswordPage> createState() => _MyPasswordPageState();
}

class _MyPasswordPageState extends State<MyPasswordPage> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  String? _errorText;

  /// Mirrors `MIN_PASSWORD_LENGTH` on the server. Checked here as well so the
  /// complaint arrives without a round trip, not instead of the server's.
  static const int _minLength = 6;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Deliberately not trimmed. A leading or trailing space is a legitimate
    // password character, and the person has to be able to sign in with exactly
    // what they typed here.
    final current = _currentController.text;
    final next = _newController.text;

    if (current.isEmpty) {
      setState(() => _errorText = 'Nhập mật khẩu hiện tại');
      return;
    }
    if (next.length < _minLength) {
      setState(() => _errorText = 'Mật khẩu mới cần ít nhất $_minLength ký tự');
      return;
    }
    if (next != _confirmController.text) {
      setState(() => _errorText = 'Hai mật khẩu không khớp');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      await Api.auth.changeMyPassword(
        currentPassword: current,
        newPassword: next,
      );
      if (!mounted) return;
      // The session survives: the server issues no new token because a password
      // change alters none of the claims the current one carries. So this closes
      // back to Settings rather than to the sign-in screen.
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // 403 is the wrong current password -- and deliberately not a 401, which
        // the API layer would treat as an expired session and bounce the user to
        // the login screen over a typo.
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AzPage(
      title: 'Đổi mật khẩu',
      leading: const BackButton(),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AzSection(
            children: [
              AzField(
                controller: _currentController,
                label: 'Mật khẩu hiện tại',
                required: true,
                obscure: true,
                enabled: !_isLoading,
                textInputAction: TextInputAction.next,
                prefixIcon: Icons.lock_clock_outlined,
              ),
            ],
          ),
          AzSection(
            title: 'Mật khẩu mới',
            children: [
              AzField(
                controller: _newController,
                label: 'Mật khẩu mới',
                required: true,
                obscure: true,
                enabled: !_isLoading,
                textInputAction: TextInputAction.next,
                helper: 'Ít nhất $_minLength ký tự',
                prefixIcon: Icons.lock_outline,
              ),
              const SizedBox(height: AppSpace.lg),
              AzField(
                controller: _confirmController,
                label: 'Nhập lại mật khẩu mới',
                required: true,
                obscure: true,
                enabled: !_isLoading,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                prefixIcon: Icons.lock_outline,
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: AppSpace.lg),
            AzBanner(message: _errorText!),
          ],
          const SizedBox(height: AppSpace.section),
          AzButton(label: 'Cập nhật', busy: _isLoading, onPressed: _submit),
        ],
      ),
    );
  }
}
