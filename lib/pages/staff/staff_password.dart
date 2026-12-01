import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'staff_account_rules.dart';
import 'staff_question.dart';
import 'staff_rules.dart';

/// The password of somebody: what the reset of a password (slice S10, boards 17 and 20)
/// is made of, and the password half of the card "Cho phép đăng nhập trên ứng dụng" of
/// the add screen (slice S9, decision D10), which asks the same thing in the same way.
///
/// * [StaffPasswordBox] is a box of a password: a lock in front, the eye at the back
///   that shows what was typed, and nothing the keyboard corrects or learns.
/// * [StaffPasswordTools] is the row under it: "Tạo ngẫu nhiên" and "Sao chép".
/// * [showStaffPasswordReset] opens the form of boards 17 and 20, [StaffPasswordReset].
///
/// The rules are in `staff_account_rules.dart` ([StaffAccountRules]).

/// A box a password is typed in, as boards 17 and 20 draw it: 44 tall, a lock in front,
/// and the eye at the back in a 36 square (decision D122).
///
/// What was typed is hidden while [shown] is false, and the eye shows it; the eye is
/// drawn in the accent while it is shown and says "Ẩn mật khẩu" to a screen reader. The
/// keyboard is asked for no corrections and no suggestions in either state: a password
/// is not a word, and one the keyboard learned it would offer back to whoever types
/// next. [shown] belongs to the form, so that "Tạo ngẫu nhiên" can show what it made.
class StaffPasswordBox extends StatelessWidget {
  const StaffPasswordBox({
    super.key,
    required this.label,
    required this.controller,
    required this.shown,
    required this.onShow,
    this.required = false,
    this.enabled = true,
    this.errorText,
    this.focusNode,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final bool shown;

  /// The eye was tapped: show the password if it is hidden, hide it if it is shown.
  final VoidCallback onShow;
  final bool required;
  final bool enabled;
  final String? errorText;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AzTextBox(
      label: label,
      required: required,
      icon: AzIcons.lock,
      controller: controller,
      focusNode: focusNode,
      obscure: !shown,
      enabled: enabled,
      errorText: errorText,
      keyboardType: TextInputType.visiblePassword,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      trailing: AzIconTile(
        icon: AzIcons.eye,
        label: shown ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
        style: AzIconTileStyle.plain,
        color: shown ? AppPalette.accent : AppPalette.ink4,
        onPressed: enabled ? onShow : null,
      ),
    );
  }
}

/// The row of two small buttons under a password, boards 17 and 20: "Tạo ngẫu nhiên"
/// makes a password up ([onGenerate] puts it in the boxes), "Sao chép" puts what
/// [password] holds on the clipboard.
///
/// "Sao chép" has nothing to do while [password] is empty, and is drawn dimmed then. Once
/// it has copied, its icon is a tick for two seconds: the label does not change, so the
/// row does not change its width under the finger (decision D122). The two wrap onto two
/// lines when the row is too narrow for both, as it is in a card on a phone 360 wide at
/// the largest text.
class StaffPasswordTools extends StatelessWidget {
  const StaffPasswordTools({
    super.key,
    required this.password,
    required this.onGenerate,
    this.enabled = true,
  });

  final TextEditingController password;
  final VoidCallback onGenerate;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        AzActionButton(
          label: 'Tạo ngẫu nhiên',
          icon: AzIcons.refresh,
          size: AzActionSize.compact,
          onPressed: enabled ? onGenerate : null,
        ),
        StaffCopyButton(source: password, enabled: enabled),
      ],
    );
  }
}

/// "Sao chép": puts what [source] holds on the clipboard. See [StaffPasswordTools].
class StaffCopyButton extends StatefulWidget {
  const StaffCopyButton({
    super.key,
    required this.source,
    this.enabled = true,
  });

  final TextEditingController source;
  final bool enabled;

  /// How long the tick stays after a copy.
  static const Duration tick = Duration(seconds: 2);

  @override
  State<StaffCopyButton> createState() => _StaffCopyButtonState();
}

class _StaffCopyButtonState extends State<StaffCopyButton> {
  Timer? _back;
  bool _copied = false;

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final text = widget.source.text;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    _back?.cancel();
    _back = Timer(StaffCopyButton.tick, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.source,
      builder: (context, value, _) => AzActionButton(
        label: 'Sao chép',
        icon: _copied ? AzIcons.checkCircle : AzIcons.copy,
        size: AzActionSize.compact,
        onPressed: widget.enabled && value.text.isNotEmpty ? _copy : null,
      ),
    );
  }
}

/// What the reset of [employee]'s password is about, under its title: the name and the
/// login name, as boards 17 and 20 write it ("Hồ Lê Minh Hoàng · hoanghlm"). The dot is
/// the boards' own (rule 3.2.4 keeps the dots a board draws).
String staffPasswordAbout(Employee employee) => [
  employee.displayName,
  if ((employee.loginName ?? '').trim().isNotEmpty) employee.loginName!.trim(),
].join(' · ');

/// What "Cập nhật" sends the password with: `PATCH /employees/<id>` with the password
/// and nothing else. A test hands in another, to fail in a way the API layer itself
/// never does (it turns every failure of a request into an [ApiException]).
typedef StaffSendPassword =
    Future<void> Function(int employeeId, String password);

Future<void> _sendPassword(int employeeId, String password) =>
    Api.employees.update(employeeId, password: password);

/// Opens the form that sets a new password for [employee] (boards 17 and 20) and answers
/// true when it was set.
///
/// A sheet on a phone, a dialog 440 wide on a tablet. It is opened only for somebody the
/// signed-in person may set a password for, which the profile decides ([StaffCaller]
/// `canResetPassword`, decision D80): an admin, for somebody who is here and has a login
/// name. Nothing of the roster changes with a password, so nothing is read again; the
/// notice "Đã đặt lại mật khẩu cho ..." says it was done (decision D123).
///
/// The sheet cannot be pulled down: a pull closes it with a plain `pop`, which the form
/// cannot hold back while it is being sent or ask about when something is typed in it.
/// The Back key, a tap outside, "Huỷ" and the close button all can be. [send] is for a
/// test, see [StaffSendPassword].
Future<bool> showStaffPasswordReset(
  BuildContext context,
  Employee employee, {
  StaffSendPassword? send,
}) async {
  // The app's messenger, which outlives the form and the profile under it.
  final messenger = ScaffoldMessenger.maybeOf(context);
  final bool? done;
  if (AppLayout.of(context).usesDialogs) {
    done = await showAzDialog<bool>(
      context: context,
      width: 440,
      // The office tablet held sideways leaves a dialog little room above its
      // keyboard: 8 above and below it instead of 32 (decision D96), and a header
      // that scrolls with the boxes (decision D124).
      tightWithKeyboard: true,
      builder: (_) =>
          StaffPasswordReset(employee: employee, asDialog: true, send: send),
    );
  } else {
    done = await showAzSheet<bool>(
      context: context,
      enableDrag: false,
      builder: (_) =>
          StaffPasswordReset(employee: employee, asDialog: false, send: send),
    );
  }
  if (done != true) return false;
  messenger?.showSnackBar(
    SnackBar(
      content: Text('Đã đặt lại mật khẩu cho ${employee.displayName}'),
    ),
  );
  return true;
}

/// The form of boards 17 and 20: a new password, the same again, the eye on each, "Tạo
/// ngẫu nhiên", "Sao chép", and "Cập nhật", which sends `PATCH /employees/<id>` with the
/// password and closes with true when the server has it.
///
/// What is checked before anything is sent ([StaffAccountRules]): a password of at least
/// 6 characters and at most 72 bytes, with no space at either end (the sign-in screen
/// trims them off what it sends), and the second box the same as the first. The
/// complaint is short and under the box it is about. A refusal of the server is said in
/// the form, over the button of a sheet and in the footer of a dialog, and the form
/// stays; so is any other failure, and the form is never left spinning.
///
/// Closing it with something typed in it asks "Bỏ thay đổi?" first (decision D89 of the
/// form of "Sửa"), and while it is being sent it cannot be closed at all.
class StaffPasswordReset extends StatefulWidget {
  const StaffPasswordReset({
    super.key,
    required this.employee,
    required this.asDialog,
    this.send,
  });

  final Employee employee;

  /// Drawn as the content of a dialog (the frame is the dialog's) or of a sheet.
  final bool asDialog;

  /// What the password is sent with; null sends `PATCH /employees/<id>`. For a test,
  /// see [StaffSendPassword].
  final StaffSendPassword? send;

  /// What the form says when "Cập nhật" failed in a way that is not an answer of the
  /// server: the words of a fault of the server ([staffErrorText] for a 5xx).
  static const String failed = 'Máy chủ gặp lỗi.';

  @override
  State<StaffPasswordReset> createState() => _StaffPasswordResetState();
}

class _StaffPasswordResetState extends State<StaffPasswordReset> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _again = TextEditingController();
  final FocusNode _againFocus = FocusNode();

  bool _shown = false;
  bool _againShown = false;

  String? _passwordError;
  String? _againError;

  /// Why the last "Cập nhật" did not set it, in the server's words.
  String? _error;

  bool _busy = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    _againFocus.dispose();
    super.dispose();
  }

  bool get _changed => _password.text.isNotEmpty || _again.text.isNotEmpty;

  /// Every way of closing the form ends here (see the [PopScope] in [build]).
  Future<void> _close() async {
    if (_busy || _asking) return;
    if (!_changed) {
      Navigator.of(context).pop(false);
      return;
    }
    // The keyboard first: a question opened over it is hidden by it.
    FocusScope.of(context).unfocus();
    _asking = true;
    final discard = await showStaffQuestion(
      context,
      title: 'Bỏ thay đổi?',
      cancelLabel: 'Huỷ',
      confirmLabel: 'Bỏ',
      danger: true,
    );
    _asking = false;
    if (discard && mounted) Navigator.of(context).pop(false);
  }

  void _generate() {
    final made = staffRandomPassword();
    setState(() {
      _password.text = made;
      _again.text = made;
      // Shown, so that it can be read out to the person or written down.
      _shown = true;
      _againShown = true;
      _passwordError = null;
      _againError = null;
      _error = null;
    });
  }

  void _typedFirst(String _) {
    if (_passwordError == null &&
        _againError != StaffAccountRules.confirmMismatch &&
        _error == null) {
      return;
    }
    setState(() {
      _passwordError = null;
      // "Hai mật khẩu không khớp." is about the two: a change of either answers it.
      if (_againError == StaffAccountRules.confirmMismatch) _againError = null;
      _error = null;
    });
  }

  void _typedAgain(String _) {
    if (_againError == null && _error == null) return;
    setState(() {
      _againError = null;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final password = _password.text;
    final first = StaffAccountRules.password(
      password,
      missing: StaffAccountRules.newPasswordMissing,
    );
    // While the first box has its own complaint, the second is only told it differs,
    // and only when something is in it: an empty form says one thing, not two.
    final second = first == null
        ? StaffAccountRules.confirm(password, _again.text)
        : (_again.text.isNotEmpty && _again.text != password
              ? StaffAccountRules.confirmMismatch
              : null);
    if (first != null || second != null) {
      setState(() {
        _passwordError = first;
        _againError = second;
        _error = null;
      });
      azRevealFirstError(context);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.send ?? _sendPassword)(widget.employee.id, password);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = staffErrorText(error);
      });
    } catch (error, stack) {
      // Not an answer of the API (those are an [ApiException]): a fault, reported so
      // that it is not lost. The form is not left spinning: it says so and can be
      // sent again, which sets the same password once more and does no harm
      // (decision of the main session, 2026-11-27).
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'staff password form',
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = StaffPasswordReset.failed;
      });
    }
  }

  Widget _boxes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        StaffPasswordBox(
          label: 'Mật khẩu mới',
          controller: _password,
          shown: _shown,
          onShow: () => setState(() => _shown = !_shown),
          enabled: !_busy,
          errorText: _passwordError,
          textInputAction: TextInputAction.next,
          onChanged: _typedFirst,
          onSubmitted: (_) => _againFocus.requestFocus(),
        ),
        StaffPasswordBox(
          label: 'Nhập lại mật khẩu mới',
          controller: _again,
          focusNode: _againFocus,
          shown: _againShown,
          onShow: () => setState(() => _againShown = !_againShown),
          enabled: !_busy,
          errorText: _againError,
          textInputAction: TextInputAction.done,
          onChanged: _typedAgain,
          onSubmitted: (_) => _save(),
        ),
        StaffPasswordTools(
          password: _password,
          onGenerate: _generate,
          enabled: !_busy,
        ),
      ],
    );
  }

  Text get _errorLine => Text(
    _error!,
    style: AppType.dialogSubtitle.copyWith(color: AppPalette.dangerAlert),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // The route never pops by itself: the Back key, a tap outside and the buttons
      // that close all come to `maybePop`, which this holds back and hands to
      // [_close]. Closing for good is a plain `pop`, which a PopScope does not see.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: widget.asDialog ? _dialog() : _sheet(),
    );
  }

  Widget _dialog() {
    return AzDialogFrame(
      title: 'Đặt lại mật khẩu',
      subtitle: staffPasswordAbout(widget.employee),
      scrollsHeader: true,
      body: _boxes(),
      actions: [
        if (_error != null) Expanded(child: _errorLine),
        AzActionButton(
          label: 'Huỷ',
          size: AzActionSize.dialog,
          onPressed: _busy ? null : _close,
        ),
        AzActionButton(
          label: 'Cập nhật',
          kind: AzActionKind.primary,
          size: AzActionSize.dialog,
          busy: _busy,
          onPressed: _save,
        ),
      ],
    );
  }

  Widget _sheet() {
    return AzKeepFocusInView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Đặt lại mật khẩu', style: AppType.detailTitle),
              Text(
                staffPasswordAbout(widget.employee),
                style: AppType.subtitle,
              ),
            ],
          ),
          _boxes(),
          if (_error != null) _errorLine,
          AzActionButton(
            label: 'Cập nhật',
            kind: AzActionKind.primary,
            size: AzActionSize.hero,
            expand: true,
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
