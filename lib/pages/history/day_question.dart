import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';
import 'time_entry.dart';

/// The key of the button that says yes in the question of [showWithdrawLeaveQuestion],
/// which has the same words as the button that opened it.
const Key withdrawLeaveConfirmKey = ValueKey('withdraw-leave-confirm');

/// The key of the button that says yes in the question of [showDiscardChangesQuestion].
const Key discardChangesConfirmKey = ValueKey('discard-changes-confirm');

/// Asks "Bỏ nghỉ phép ngày 19/11?" and, when the answer is yes, takes the leave away by
/// calling [submit], which answers null when it was done and otherwise the words of why
/// not. Answers true when it was done (decision D106).
///
/// A sheet on a phone and a dialog on a tablet, the shape of the question that asks
/// before a deactivation (S8): the question as the title, who it is about ([name]) under
/// it, the two buttons "Huỷ" and "Bỏ nghỉ phép", and nothing else, no line that
/// explains. A failure is told in the question, in the red of a form's errors, and the
/// question stays for another try.
///
/// While the server is answering the question cannot be closed: not by "Huỷ", not by the
/// Back key, not by a tap outside (`PopScope`), and not by pulling the sheet down, which
/// `PopScope` cannot hold back and so the sheet is made without (`enableDrag`). The cost
/// is that the sheet cannot be pulled down to be closed even before anything is sent;
/// "Huỷ", Back and a tap outside close it then. [submit] must not depend on the question
/// still being there: whatever way it was closed, what was asked is done and the page is
/// told (`submitUnexcuse` does that).
Future<bool> showWithdrawLeaveQuestion(
  BuildContext context, {
  required String name,
  required DateTime day,
  required Future<String?> Function() submit,
}) {
  return showDayQuestion(
    context,
    title: 'Bỏ nghỉ phép ngày ${dayMonthText(day)}?',
    subtitle: name,
    cancelLabel: 'Huỷ',
    confirmLabel: 'Bỏ nghỉ phép',
    confirmKey: withdrawLeaveConfirmKey,
    submit: submit,
  );
}

/// Asks "Bỏ thay đổi?" of a form that is closed with something typed in and not saved
/// (decision D112), in the words and the shape of the question the staff form asks (S8,
/// D89): "Huỷ" to go on with the form, "Bỏ" in red to leave it. Answers true for "Bỏ".
Future<bool> showDiscardChangesQuestion(BuildContext context) {
  return showDayQuestion(
    context,
    title: 'Bỏ thay đổi?',
    cancelLabel: 'Huỷ',
    confirmLabel: 'Bỏ',
    confirmKey: discardChangesConfirmKey,
    danger: true,
  );
}

/// A question with two answers, in the room it is asked in: a sheet on a phone (the
/// question as its title, with [subtitle] under it, and the two buttons side by side) and
/// a dialog on a tablet (the same, with the buttons at the right). Nothing else is on
/// it: no line that explains, and no empty body between a header and a footer (a form's
/// dialog has one; a question with a title and two buttons would be a grey strip).
///
/// With a [submit] the yes does it and waits (see [showWithdrawLeaveQuestion]); without
/// one the yes closes the question with true. Answers true when it was answered yes and,
/// with a [submit], when what it does was done.
Future<bool> showDayQuestion(
  BuildContext context, {
  required String title,
  required String cancelLabel,
  required String confirmLabel,
  String? subtitle,
  bool danger = false,
  Key? confirmKey,
  Future<String?> Function()? submit,
}) async {
  Widget question(bool asDialog) => _DayQuestion(
    title: title,
    subtitle: subtitle,
    cancelLabel: cancelLabel,
    confirmLabel: confirmLabel,
    confirmKey: confirmKey,
    danger: danger,
    submit: submit,
    asDialog: asDialog,
  );
  final answered = await showAzSheetOrDialog<bool>(
    context: context,
    dialogWidth: 400,
    // With a request to make the sheet is not pulled down while it is being sent, and
    // whether a sheet can be pulled is settled when it opens: so not at all. Without
    // one there is nothing to hold, and a pull is a "Huỷ".
    enableDrag: submit == null,
    sheet: (_) => question(false),
    dialog: (_) => question(true),
  );
  return answered == true;
}

class _DayQuestion extends StatefulWidget {
  const _DayQuestion({
    required this.title,
    required this.subtitle,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.confirmKey,
    required this.danger,
    required this.submit,
    required this.asDialog,
  });

  final String title;
  final String? subtitle;
  final String cancelLabel;
  final String confirmLabel;
  final Key? confirmKey;
  final bool danger;
  final Future<String?> Function()? submit;
  final bool asDialog;

  @override
  State<_DayQuestion> createState() => _DayQuestionState();
}

class _DayQuestionState extends State<_DayQuestion> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    // A second tap before the button has been drawn as busy must not send a second
    // request.
    if (_busy) return;
    final submit = widget.submit;
    if (submit == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await submit();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final asDialog = widget.asDialog;
    final subtitle = widget.subtitle;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;
    final cancel = AzActionButton(
      label: widget.cancelLabel,
      size: asDialog ? AzActionSize.dialog : AzActionSize.large,
      expand: !asDialog,
      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
    );
    final confirm = AzActionButton(
      key: widget.confirmKey,
      label: widget.confirmLabel,
      kind: widget.danger ? AzActionKind.danger : AzActionKind.primary,
      size: asDialog ? AzActionSize.dialog : AzActionSize.large,
      expand: !asDialog,
      busy: _busy,
      onPressed: _confirm,
    );
    final why = _error == null
        ? null
        : Text(
            _error!,
            style: AppType.dialogSubtitle.copyWith(
              color: AppPalette.dangerAlert,
            ),
          );

    final Widget content;
    if (!asDialog) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: AppType.detailTitle),
              if (hasSubtitle)
                Text(
                  subtitle,
                  style: AppType.body.copyWith(color: AppPalette.ink3),
                ),
            ],
          ),
          if (why != null) why,
          Row(
            spacing: 8,
            children: [
              Expanded(child: cancel),
              Expanded(child: confirm),
            ],
          ),
        ],
      );
    } else {
      // A header and a footer and nothing between them: a body with nothing in it would
      // be a grey strip.
      content = ColoredBox(
        color: AppPalette.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: AppType.dialogTitle),
              if (hasSubtitle) Text(subtitle, style: AppType.dialogSubtitle),
              if (why != null)
                Padding(padding: const EdgeInsets.only(top: 12), child: why),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: 8,
                children: [cancel, confirm],
              ),
            ],
          ),
        ),
      );
    }
    // The Back key and a tap outside go through `maybePop`, which this holds back.
    return PopScope(canPop: !_busy, child: content);
  }
}
