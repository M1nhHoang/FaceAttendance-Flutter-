import 'package:flutter/material.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

/// Edit a profile: your own, or somebody else's if you manage people.
///
/// One form for both, because the fields are the same and two screens would
/// drift apart. What differs is the route underneath and how much of the form is
/// offered:
///
/// * **Yourself** — `PATCH /me`, which takes name, e-mail and phone only.
///   Position, group and role describe where you sit in the organisation, so
///   they are shown as facts rather than inputs. This route exists because
///   `PATCH /employees/<id>` is decorated for HR and admin: before it, an
///   ordinary employee could not change their own e-mail address at all.
/// * **Somebody else** — `PATCH /employees/<id>`, HR or admin, which also
///   carries position and the work group.
///
/// The role is deliberately not editable from here in either mode. Changing one
/// is an admin-only act with its own guards on the server, and burying it in a
/// contact-details form is how it gets changed by accident.
class ProfileEditPage extends StatefulWidget {
  /// Whose profile. Null edits the signed-in account through `/me`.
  final Employee? employee;

  const ProfileEditPage({super.key, this.employee});

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _positionController = TextEditingController();

  WorkGroup? _group;

  /// Set only when the group picker has reported a choice. Without it, saving a
  /// form nobody touched would send `group_id: null` and silently move the
  /// person onto the default policy.
  bool _groupTouched = false;

  Employee? _subject;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorText;

  /// Editing somebody else is the managerial path; editing yourself is not,
  /// even when you happen to be an admin.
  bool get _isOther => widget.employee != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _positionController.dispose();
    super.dispose();
  }

  /// Re-read rather than trusting what was passed in.
  ///
  /// The roster trims its rows for an ordinary caller -- no e-mail, no phone --
  /// so a list entry is not enough to fill this form, and prefilling from one
  /// would blank the two fields it never carried.
  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    try {
      final employee = _isOther
          ? await Api.employees.get(widget.employee!.id)
          : await Api.auth.me();
      if (!mounted) return;
      _fullNameController.text = employee.fullName;
      _emailController.text = employee.email ?? '';
      _phoneController.text = employee.phone ?? '';
      _positionController.text = employee.position ?? '';
      setState(() {
        _subject = employee;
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

  Future<void> _save() async {
    final fullName = _fullNameController.text.trim();
    if (fullName.isEmpty) {
      setState(() => _errorText = 'Nhập họ tên');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      if (_isOther) {
        await Api.employees.update(
          _subject!.id,
          fullName: fullName,
          email: _emailController.text.trim(),
          phone: _phoneController.text.trim(),
          position: _positionController.text.trim(),
          // Only when the picker actually reported a choice. `update` drops a
          // null groupId, so an untouched form leaves the group alone.
          groupId: _groupTouched ? _group?.id : null,
        );
      } else {
        await Api.auth.updateMe(
          fullName: fullName,
          email: _emailController.text.trim(),
          phone: _phoneController.text.trim(),
        );
      }
      if (!mounted) return;
      // Hand back true and let the caller say so. The roster shows names and
      // teams and the settings screen shows the name in its header, so both have
      // to reload anyway -- and a confirmation shown on a screen that is closing
      // itself is one the reader may never see.
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error.message;
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AzPage(
      title: _isOther ? 'Sửa thông tin' : 'Thông tin cá nhân',
      leading: const BackButton(),
      scrollable: true,
      child: _isLoading
          ? const Padding(
              padding: EdgeInsets.all(AppSpace.section),
              child: Center(child: CircularProgressIndicator()),
            )
          : _form(),
    );
  }

  Widget _form() {
    final subject = _subject;
    if (subject == null) {
      return AzError(message: _errorText ?? 'Không tải được', onRetry: _load);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AzSection(
          children: [
            AzField(
              controller: _fullNameController,
              label: 'Họ tên',
              required: true,
              enabled: !_isSaving,
              prefixIcon: Icons.person,
            ),
          ],
        ),
        AzSection(
          title: 'Liên hệ',
          children: [
            AzField(
              controller: _phoneController,
              label: 'Số điện thoại',
              enabled: !_isSaving,
              keyboardType: TextInputType.phone,
              prefixIcon: Icons.phone_outlined,
            ),
            const SizedBox(height: AppSpace.lg),
            AzField(
              controller: _emailController,
              label: 'Email',
              enabled: !_isSaving,
              keyboardType: TextInputType.emailAddress,
              prefixIcon: Icons.email_outlined,
            ),
          ],
        ),
        AzSection(
          title: 'Tổ chức',
          children: _isOther
              ? [
                  AzField(
                    controller: _positionController,
                    label: 'Chức vụ',
                    enabled: !_isSaving,
                    prefixIcon: Icons.work_outline,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  GroupPicker(
                    initialGroupId: subject.groupId,
                    enabled: !_isSaving,
                    onChanged: (group) {
                      _group = group;
                      _groupTouched = true;
                    },
                  ),
                ]
              // Facts, not inputs. These are HR's to set, and showing them as
              // disabled boxes would suggest they are yours to change once you
              // find the right screen.
              : [
                  _readOnlyRow('Mã nhân viên', subject.employeeCode),
                  _readOnlyRow('Chức vụ', subject.position),
                  _readOnlyRow('Nhóm', subject.team),
                ],
        ),
        if (_errorText != null) ...[
          const SizedBox(height: AppSpace.lg),
          AzBanner(message: _errorText!),
        ],
        const SizedBox(height: AppSpace.section),
        AzButton(label: 'Lưu', busy: _isSaving, onPressed: _save),
      ],
    );
  }

  Widget _readOnlyRow(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: AppText.meta)),
          Expanded(
            child: Text(
              value == null || value.isEmpty ? '--' : value,
              style: AppText.body,
            ),
          ),
        ],
      ),
    );
  }
}
