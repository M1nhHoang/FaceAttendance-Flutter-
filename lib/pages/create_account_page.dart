import 'package:flutter/material.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';
import 'add_users_page.dart';

/// Add a person. HR or admin.
///
/// Replaces v1's `/register`, which was also the public sign-up route and which
/// created a `station` account when the username happened to be the word
/// "station". There is no self-registration in v2 and a kiosk is a device, so this
/// screen has one job: create an employee, then enrol their face.
class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});

  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final _loginNameController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _positionController = TextEditingController();
  final _emailController = TextEditingController();

  Role _role = Role.employee;

  /// Null means "no explicit group", which the server resolves to the default
  /// group's policy. The team label is derived from this server-side, so there
  /// is no separate text field for it any more.
  WorkGroup? _group;

  bool _isLoading = false;
  String? _errorText;

  @override
  void dispose() {
    _loginNameController.dispose();
    _fullNameController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _positionController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final fullName = _fullNameController.text.trim();
    final phone = _phoneController.text.trim();

    // The server requires these two and issues the payroll code itself. A person
    // with no login name and no password still exists and can be recognised at a
    // kiosk -- they simply cannot sign in, which is the right shape for staff who
    // never use the app. A phone number is not optional in the same way: a
    // kiosk-only employee has no login and often no e-mail, so it is the only
    // way to reach whoever a check belongs to.
    if (fullName.isEmpty || phone.isEmpty) {
      setState(() => _errorText = 'Cần họ tên và số điện thoại');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final employee = await Api.employees.create(
        fullName: fullName,
        loginName: _loginNameController.text.trim(),
        // Not trimmed, unlike every other field: a leading or trailing space is
        // a legitimate password character and the person has to be able to sign
        // in with exactly what they typed.
        password: _passwordController.text,
        role: _role,
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        position: _positionController.text.trim(),
        // No `team`: the server derives the label from the group and ignores a
        // submitted one, so sending both could only ever disagree.
        groupId: _group?.id,
      );

      if (!mounted) return;
      // Straight into enrolment: an employee with no face cannot be recognised,
      // so the account on its own does nothing yet. pushReplacement, so the back
      // arrow on the next screen reaches the roster rather than a filled-in form
      // that would submit a duplicate. `_isLoading` is deliberately left true --
      // this State is disposed before it could matter.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => AddUserPage(employee)),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // 409 is a duplicate employee_code or login_name, and the server names
        // which one -- worth showing verbatim.
        _errorText = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzPage(
      title: 'Thêm nhân viên',
      subtitle: 'Tạo hồ sơ, rồi đăng ký khuôn mặt',
      // Nine inputs. The scroll view is also the whole keyboard-avoidance story:
      // without it the lower fields sit under the keyboard on a short handset.
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // No `Form` and no per-field `validator`: the only rule is the
          // two-field emptiness check inside _create(), which is where it has to
          // stay so that a local complaint and a server complaint arrive in the
          // same place.
          AzSection(
            title: 'Định danh',
            children: [
              // No employee-code field: the server issues the next sequential
              // one. HR typing it was how three v1 accounts ended up sharing
              // the code "001", and there is nothing here for them to look up.
              AzField(
                controller: _fullNameController,
                label: 'Họ tên',
                required: true,
                // Filled person for the human, outlined for the account below:
                // the two fields are meant to be told apart at a glance.
                prefixIcon: Icons.person,
              ),
            ],
          ),
          AzSection(
            title: 'Đăng nhập',
            children: [
              AzField(
                controller: _loginNameController,
                label: 'Tên đăng nhập',
                prefixIcon: Icons.person_outline,
              ),
              const SizedBox(height: AppSpace.lg),
              AzField(
                controller: _passwordController,
                label: 'Mật khẩu',
                obscure: true,
                prefixIcon: Icons.lock_outline,
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                'Bỏ trống nếu người này chỉ chấm công tại máy và không cần '
                'đăng nhập ứng dụng.',
                style: AppText.meta,
              ),
            ],
          ),
          AzSection(
            title: 'Liên hệ',
            children: [
              AzField(
                controller: _phoneController,
                label: 'Số điện thoại',
                required: true,
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.phone_outlined,
              ),
              const SizedBox(height: AppSpace.lg),
              AzField(
                controller: _emailController,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
                prefixIcon: Icons.email_outlined,
              ),
            ],
          ),
          AzSection(
            title: 'Tổ chức',
            children: [
              AzField(
                controller: _positionController,
                label: 'Chức vụ',
                prefixIcon: Icons.work_outline,
              ),
              const SizedBox(height: AppSpace.lg),
              // A closed list, not a text box. The group decides which policy
              // judges this person, so it is not a label to be typed -- and
              // typing it is how v1 ended up with six spellings for three teams.
              GroupPicker(
                enabled: !_isLoading,
                onChanged: (group) => _group = group,
              ),
            ],
          ),
          AzSection(
            title: 'Vai trò',
            children: [_roleField(isTablet)],
          ),
          const SizedBox(height: AppSpace.section),
          if (_errorText != null) ...[
            AzBanner(message: _errorText!),
            const SizedBox(height: AppSpace.lg),
          ],
          // AzButton ellipsises its label rather than wrapping, and the pill
          // style spends 32pt of padding on each side, so a long label is the
          // first thing to break at a large text scale on a narrow handset --
          // and a truncated primary action is the worst place for it. This is
          // also the name the roster gives the same action, so the two screens
          // agree. "Lưu" is dropped, not lost: this is the only submit on the
          // form and the subtitle above already spells out the two steps.
          AzButton(
            label: 'Đăng ký khuôn mặt',
            busy: _isLoading,
            onPressed: _create,
          ),
        ],
      ),
    );
  }

  /// The role is the whole authorisation model now, so it is set here explicitly
  /// rather than inferred from the login name.
  ///
  /// Only an admin may create an admin, and the server enforces it: `create()`
  /// refuses a role above the caller's own with a 403. Until it did, an HR
  /// account could mint an admin and sign in as it, walking around the rule that
  /// only an admin may change a role. Hiding the option here is still only a
  /// courtesy -- the request can be made without the app -- but it is now a
  /// courtesy backed by a control rather than standing in for one.
  ///
  /// The list is rebuilt on every build so the gate reads the live session.
  /// Hoisting it into a constant or an initState field would hand HR the admin
  /// option, because `Session.instance.role` is `Role.employee` until restore
  /// completes and the list would never be rebuilt after it does.
  Widget _roleField(bool isTablet) {
    return DropdownButtonFormField<Role>(
      initialValue: _role,
      isExpanded: true,
      style: AppText.scaled(AppText.body, isTablet),
      icon: const Icon(Icons.expand_more, size: 20),
      iconEnabledColor: AppColors.inkFaint,
      dropdownColor: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.security, size: 20),
      ),
      items: [
        for (final role in Role.values)
          if (role != Role.admin || Session.instance.role.isAdmin)
            DropdownMenuItem(value: role, child: Text(role.label)),
      ],
      onChanged: (value) => setState(() => _role = value ?? Role.employee),
    );
  }
}
