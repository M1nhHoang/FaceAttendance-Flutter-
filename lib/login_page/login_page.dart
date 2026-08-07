import 'package:flutter/material.dart';

import '../api/api.dart';
import '../config/remembered_login.dart';
import '../main.dart'; // FCMService
import '../pages/server_config_page.dart';
import '../pages/station_setup_page.dart';
import '../shell/app_shell.dart';
import '../widgets/widgets.dart';

/// Sign in.
///
/// Two things the v1 screen had are deliberately absent:
///
/// * **"Đăng ký ngay".** There is no self-registration in v2 -- no `/register`
///   route exists. HR or an admin creates an account with `POST /employees`, so
///   an invitation to sign up would lead nowhere.
/// * **"Server Configuration".** The address is a build-time constant now, so
///   there is nothing here for an employee to get wrong.
///
/// Station provisioning stays, because a unit being turned into a kiosk has
/// nobody to sign in as: it is a device, not an account. Inside the app the
/// same screen is offered only to HR and admin, on the Settings tab.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _remember = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    FCMService.initFCM();
    _restoreRemembered();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// Put back what "Ghi nhớ đăng nhập" was told to keep.
  ///
  /// Reaching this screen at all means one of three things happened: the box was
  /// never ticked, the token expired, or somebody signed out. Only the middle one
  /// should still hold a password, and [RememberedLogin] is what draws that
  /// distinction -- see the note on its [RememberedLogin.forgetPassword].
  Future<void> _restoreRemembered() async {
    final remembered = RememberedLogin.instance;
    final name = await remembered.readName();
    // Only when the box is still ticked. After a sign-out the password has
    // already been deleted, so this would be a keystore round trip that can only
    // return null.
    final password = remembered.enabled
        ? await remembered.readPassword()
        : null;

    if (!mounted || (name == null && password == null)) return;
    setState(() {
      if (name != null) _usernameController.text = name;
      if (password != null) _passwordController.text = password;
      _remember = remembered.enabled;
    });
  }

  Future<void> _login() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      // The token and the signed-in person are stored by the API layer; nothing
      // here has to remember a username to send back on later calls, and nothing
      // decides privilege from one. Everyone lands on the same shell -- what
      // they may do is decided by employee.role, which the server also enforces.
      await Api.auth.login(
        loginName: _usernameController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Credentials the server has just accepted, which is the only kind worth
      // keeping -- and the reason this sits after the call rather than before it.
      if (_remember) {
        await RememberedLogin.instance.save(
          name: _usernameController.text.trim(),
          password: _passwordController.text.trim(),
        );
      } else {
        // Unticking has to take back what ticking gave, rather than merely
        // decline to add anything new.
        await RememberedLogin.instance.forget();
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => const AppShell()),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // The server's own message, which distinguishes a wrong password from a
        // deactivated account from an unreachable host.
        _errorText = error.isNetwork
            ? error.message
            : 'Đăng nhập thất bại: ${error.message}';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// v2 has no self-service reset: `PATCH /employees/<id>` is reserved for an
  /// admin. Saying so beats a link that silently does nothing.
  void _forgotPassword() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quên mật khẩu?'),
        content: const Text(
          'Mật khẩu được cấp lại bởi bộ phận nhân sự hoặc quản trị viên. '
          'Vui lòng liên hệ để được đặt lại mật khẩu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return Scaffold(
      // The photograph runs under the keyboard rather than being pushed up with
      // the form; the scroll view below is what keeps the fields reachable.
      resizeToAvoidBottomInset: false,
      body: AzBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: isTablet ? AppSpace.gutterTablet : AppSpace.gutter,
                  right: isTablet ? AppSpace.gutterTablet : AppSpace.gutter,
                  top: AppSpace.section,
                  // Room for the keyboard when it is up.
                  bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpace.xl,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - AppSpace.section * 2,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isTablet ? 600 : double.infinity,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _brand(isTablet),
                          SizedBox(
                            height: isTablet ? AppSpace.section : AppSpace.xxl,
                          ),
                          _card(isTablet),
                          const SizedBox(height: AppSpace.xl),
                          _kioskLink(),
                          const SizedBox(height: AppSpace.sm),
                          _serverLink(),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _brand(bool isTablet) {
    return Column(
      children: [
        Image.asset(
          'assets/brand/az_vision_logo.png',
          width: isTablet ? 340 : 260,
          fit: BoxFit.contain,
          semanticLabel: 'AZ Vision',
        ),
        const SizedBox(height: AppSpace.lg),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
          child: Text(
            'Một sản phẩm của AZ Vision',
            textAlign: TextAlign.center,
            style: AppText.scaled(AppText.prose, isTablet),
          ),
        ),
      ],
    );
  }

  Widget _card(bool isTablet) {
    return AzGlassCard(
      padding: EdgeInsets.symmetric(
        horizontal: isTablet ? AppSpace.section : AppSpace.xl,
        vertical: AppSpace.section,
      ),
      child: Form(
        key: _formKey,
        // No AutofillGroup, deliberately. The app remembers the credentials
        // itself -- see [RememberedLogin] -- so wiring the platform manager up
        // as well would put a second copy of the password in the device owner's
        // account and raise a "Save password?" prompt for something already
        // saved. The `autofillHints` below stay: they let a manager somebody has
        // set up on their own fill the boxes, which costs nothing and stores
        // nothing.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AzField(
              controller: _usernameController,
              label: 'Tên đăng nhập',
              hint: 'Nhập tên đăng nhập',
              enabled: !_isLoading,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              prefixIcon: Icons.person_outline,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Vui lòng nhập tên đăng nhập'
                  : null,
            ),
            const SizedBox(height: AppSpace.xl),
            AzField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              label: 'Mật khẩu',
              // Worded, not dotted. A row of bullets in the placeholder slot
              // reads as a password already sitting in the box -- the field is
              // obscured, so filled and empty then look identical -- and it is
              // the one field on this form that said nothing about itself.
              hint: 'Nhập mật khẩu',
              obscure: true,
              enabled: !_isLoading,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              prefixIcon: Icons.lock_outline,
              onSubmitted: (_) => _login(),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu' : null,
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                // Checkbox and label share one 44pt target. The theme shrinks
                // the box's own tap area so it lines up with the field above
                // it, which leaves the control itself well under the minimum --
                // the label is what makes it comfortably tappable.
                //
                // Expanded, with no Spacer beside it: a Spacer is an Expanded
                // of its own, so the two split the leftover width evenly and
                // the label was being ellipsised while half the row sat empty.
                Expanded(
                  child: InkWell(
                    onTap: _isLoading
                        ? null
                        : () => setState(() => _remember = !_remember),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.md,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IgnorePointer(
                            child: Checkbox(
                              value: _remember,
                              onChanged: (_) {},
                              // Overridden for this screen only. The themed
                              // checkbox is a hairline outline on transparent,
                              // which is right on a white form and nearly
                              // invisible on the frosted card over a
                              // photograph -- so here it gets a solid face to
                              // sit on and a border dark enough to find.
                              fillColor: WidgetStateProperty.resolveWith(
                                (states) =>
                                    states.contains(WidgetState.selected)
                                    ? AppColors.accent
                                    : AppColors.surface,
                              ),
                              side: const BorderSide(
                                color: AppColors.inkFaint,
                                width: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Flexible(
                            child: Text(
                              'Ghi nhớ đăng nhập',
                              overflow: TextOverflow.ellipsis,
                              style: AppText.scaled(AppText.label, isTablet),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                AzLink(
                  label: 'Quên mật khẩu?',
                  onPressed: _isLoading ? null : _forgotPassword,
                ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: AppSpace.md),
              AzBanner(message: _errorText!),
            ],
            const SizedBox(height: AppSpace.xxl),
            Center(
              child: AzButton(
                label: 'Đăng nhập',
                busy: _isLoading,
                expand: false,
                onPressed: _login,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A kiosk is a device, not an account, so provisioning one cannot sit behind
  /// a sign-in -- there is nobody to sign in as. It stays quiet down here: an
  /// employee never needs it, and inside the app the same screen is offered
  /// only to HR and admin.
  Widget _kioskLink() {
    return AzLink(
      label: 'Chế độ máy chấm công',
      icon: Icons.point_of_sale_outlined,
      // On the photograph, not on a card: the accent blue this link would
      // otherwise take has nothing to sit against there.
      color: AppColors.onBrand,
      onPressed: _isLoading
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const StationSetupPage()),
            ),
    );
  }

  /// Changing the server has to be reachable from here, not only from Settings.
  /// An app pointed at the wrong host fails at this screen -- so a setting kept
  /// behind the sign-in would be locked behind the failure it exists to fix.
  ///
  /// setState on return: the sub-title under this link names the address in force,
  /// and the whole point of the screen is that the address may have just changed.
  Widget _serverLink() {
    return AzLink(
      label: 'Cấu hình máy chủ',
      icon: Icons.dns_outlined,
      color: AppColors.onBrand,
      onPressed: _isLoading
          ? null
          : () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ServerConfigPage(),
                ),
              );
              if (mounted) setState(() {});
            },
    );
  }
}
