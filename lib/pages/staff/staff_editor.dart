import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'staff_controls.dart';
import 'staff_form.dart';
import 'staff_question.dart';
import 'staff_rules.dart';
import 'staff_session.dart';

/// Opens the form that edits [employee]'s details and answers the person as the
/// server now has them when it was saved (decisions D11 and D83).
///
/// A page of its own on a phone, with a back arrow and the save button along the
/// foot, as board 16 draws the add screen; a dialog on a tablet, with a close
/// button above and "Huỷ" and "Lưu" below, as boards 19 draw it. Both are the same
/// [StaffEditor] and the same two cards, [StaffInfoCard] and [StaffOrgCard], that
/// the add screen is to use.
///
/// The answer is null when the form was closed, or saved with nothing changed:
/// nothing was sent and nothing needs reading again. [positions] are what the
/// position box lists, the ones the roster holds ([staffPositionsInUse]).
Future<Employee?> showStaffEdit(
  BuildContext context,
  Employee employee, {
  StaffCaller? caller,
  List<String> positions = const [],
}) {
  final who = caller ?? staffCaller();
  if (AppLayout.of(context).usesDialogs) {
    return showAzDialog<Employee>(
      context: context,
      width: 560,
      // A tablet held sideways is 601 dp high and the keyboard takes most of the
      // room under it; with the keyboard up the dialog keeps 8 above and below
      // (and, in [_dialog], a shorter header and footer), so that the box being
      // typed in is whole.
      tightWithKeyboard: true,
      builder: (_) => StaffEditor(
        employee: employee,
        caller: who,
        positions: positions,
        asDialog: true,
      ),
    );
  }
  return Navigator.of(context).push<Employee>(
    MaterialPageRoute<Employee>(
      builder: (_) => StaffEditor(
        employee: employee,
        caller: who,
        positions: positions,
        asDialog: false,
      ),
    ),
  );
}

/// The form of a person's details, filled in from [employee], and what saving it
/// does: ask the server for what is different (`PATCH /employees/<id>`), and close
/// with the person it answers or show why it was not, in the form, and stay.
///
/// Who may change what is the server's rule and is mirrored in [caller]: HR and
/// admin edit the details and the group; only an admin is offered the role, and
/// not for themselves. Nothing here can give a person a login or take it away,
/// because the server has no way to (see the account card of the profile).
///
/// Closing it with something changed and not saved (the close button, "Huỷ", the Back
/// key, a tap outside) asks "Bỏ thay đổi?" first, and closing it with nothing changed
/// does not (decision D89). While it is being sent it cannot be closed at all.
class StaffEditor extends StatefulWidget {
  const StaffEditor({
    super.key,
    required this.employee,
    required this.caller,
    required this.asDialog,
    this.positions = const [],
  });

  final Employee employee;
  final StaffCaller caller;

  /// What the position box lists: the positions of the roster.
  final List<String> positions;

  /// Drawn as the content of a dialog (the frame is its own) or as a page.
  final bool asDialog;

  @override
  State<StaffEditor> createState() => _StaffEditorState();
}

class _StaffEditorState extends State<StaffEditor> {
  late final StaffFormController _form = StaffFormController(
    employee: widget.employee,
    positions: widget.positions,
  );

  bool _saving = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  /// Why the last save did not happen, in the server's words. A complaint about one
  /// box is drawn under that box, and never lands here.
  String? _error;

  bool get _roleEditable => widget.caller.canChangeRole(widget.employee);

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  /// Something was changed in the form and has not been saved.
  bool get _changed =>
      !_form.changes(widget.employee, roleEditable: _roleEditable).isEmpty;

  /// Every way of closing the form, the Back key and a tap outside included, ends
  /// here: the route is told it cannot be popped (see [build]) and says so to
  /// [PopScope], which calls this. Nothing is closed while the form is being sent,
  /// and a form with changes asks first.
  Future<void> _close() async {
    if (_saving || _asking) return;
    if (!_changed) {
      Navigator.of(context).pop();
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
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_form.validate()) {
      if (_error != null) setState(() => _error = null);
      return;
    }

    final changes = _form.changes(
      widget.employee,
      roleEditable: _roleEditable,
    );
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await Api.employees.update(
        widget.employee.id,
        fullName: changes.fullName,
        phone: changes.phone,
        email: changes.email,
        position: changes.position,
        groupId: changes.groupChanged ? changes.groupId : null,
        clearGroup: changes.groupChanged && changes.groupId == null,
        role: changes.role,
      );
      // A person edited from the list can be the one signed in, and the settings
      // tab draws that person from the session.
      if (saved.id == Session.instance.employeeId) {
        await Session.instance.updateEmployee(saved);
      }
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = staffErrorText(error);
      });
    }
  }

  Widget _fields({required bool wide}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        StaffInfoCard(form: _form, wide: wide, enabled: !_saving),
        StaffOrgCard(
          form: _form,
          wide: wide,
          enabled: !_saving,
          roles: _roleEditable ? widget.caller.rolesToOffer : null,
        ),
      ],
    );
  }

  /// The words of a failed save, in the red of a field's own.
  Text get _errorLine => Text(
    _error!,
    style: AppType.dialogSubtitle.copyWith(color: AppPalette.dangerAlert),
  );

  @override
  Widget build(BuildContext context) {
    // The route never pops by itself. The Back key, a tap outside the dialog, the
    // arrow of the page's header and the close button of the dialog's all come to
    // `maybePop`, which this holds back and hands to [_close]: that is where a form
    // being sent stays and a form with changes asks. Closing for good is a plain
    // `pop`, which a [PopScope] does not see.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: widget.asDialog ? _dialog(context) : _page(context),
    );
  }

  Widget _dialog(BuildContext context) {
    return AzDialogFrame(
      title: 'Sửa thông tin',
      subtitle: widget.employee.displayName,
      compactWhenLow: true,
      body: _fields(wide: true),
      actions: [
        if (_error != null) Expanded(child: _errorLine),
        AzActionButton(
          label: 'Huỷ',
          size: AzActionSize.dialog,
          onPressed: _saving ? null : _close,
        ),
        AzActionButton(
          label: 'Lưu',
          kind: AzActionKind.primary,
          size: AzActionSize.dialog,
          busy: _saving,
          onPressed: _save,
        ),
      ],
    );
  }

  Widget _page(BuildContext context) {
    final gutter = AppLayout.of(context).gutter;
    // A window this low (a phone held sideways, with the keyboard up) has no room
    // for a bar along the foot as well as the header: the button goes to the end
    // of what scrolls instead.
    final low = MediaQuery.sizeOf(context).height < 480;

    final button = AzActionButton(
      label: 'Lưu',
      kind: AzActionKind.primary,
      size: AzActionSize.hero,
      expand: true,
      busy: _saving,
      onPressed: _save,
    );

    // Over the whole page, status bar and all, with dark glyphs (decision D76): the
    // screen the page was opened from may have left light ones.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StaffStatusBar.dark,
      child: Scaffold(
        backgroundColor: AppPalette.page,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AzBackHeader(title: 'Sửa thông tin'),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppBreakpoint.maxContentWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          _fields(wide: false),
                          if (low) ...[
                            if (_error != null) _errorLine,
                            button,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!low)
                Container(
                  padding: EdgeInsets.fromLTRB(
                    gutter,
                    12,
                    gutter,
                    // The board's 24 below the button, or the gesture bar's own
                    // height when that is more (decision D19).
                    math.max(24, MediaQuery.viewPaddingOf(context).bottom),
                  ),
                  decoration: const BoxDecoration(
                    color: AppPalette.surface,
                    border: Border(top: BorderSide(color: AppPalette.line)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [if (_error != null) _errorLine, button],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
