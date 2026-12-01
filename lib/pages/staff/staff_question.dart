import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';

/// Something a question does when it is answered yes, that takes time and may
/// fail: the request to deactivate somebody.
///
/// It lives outside the sheet or the dialog that asks, and that is the point. The
/// answer of the server is what matters, and the question that started it is only a
/// way to watch: if the question is closed by some way its own guards did not see,
/// the request goes on, and whoever asked ([showStaffQuestion]) waits for it and
/// is told how it ended. Before it, a sheet pulled away while the server was
/// answering took the answer with it, and the person was deactivated on the
/// server while the profile went on showing them at work.
class StaffAttempt extends ChangeNotifier {
  /// [run] does the thing and answers null when it was done, or the words of why it
  /// was not.
  StaffAttempt(this._run);

  final Future<String?> Function() _run;

  bool _busy = false;
  bool _succeeded = false;
  String? _error;
  Future<void>? _inFlight;

  /// The request is on its way.
  bool get busy => _busy;

  /// It was done.
  bool get succeeded => _succeeded;

  /// Why it was not, in words for the person, or null.
  String? get error => _error;

  /// Does it. One at a time: asked again while it is on its way, it is the same
  /// wait, and nothing is sent twice.
  Future<void> run() => _inFlight ??= _go();

  /// Completes when the request that is on its way, if there is one, has ended.
  Future<void> get finished => _inFlight ?? Future<void>.value();

  Future<void> _go() async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final why = await _run();
      _succeeded = why == null;
      _error = why;
    } catch (error, stack) {
      // Not an answer of the server (those are told in words by `_run`): a fault in
      // the code. Reported, so that it is not lost, and said shortly.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'staff question',
        ),
      );
      _succeeded = false;
      _error = 'Không làm được.';
    } finally {
      _busy = false;
      _inFlight = null;
      notifyListeners();
    }
  }
}

/// A question with two answers, in the room it is asked in: a sheet on a phone
/// (the question itself as its title and the two buttons side by side under it) and
/// a dialog on a tablet (the title with, under it, what it is about, and the two
/// buttons at the right). Nothing else is on it: no line of explanation, and no
/// empty body between a header and a footer (the dialog of a form has one; a
/// question with only a title and two buttons would be a grey strip between them).
///
/// With an [attempt] the yes does it and waits: the button spins, the words of a
/// failure appear in the question, and the question closes with true when it was
/// done. While it is on its way the question cannot be closed (not by "Huỷ", not by
/// the Back key, not by a tap outside); the sheet cannot be pulled down either, which
/// the route is asked for in [showStaffQuestion]. Without one the yes closes it with
/// true.
class StaffQuestion extends StatelessWidget {
  const StaffQuestion({
    super.key,
    required this.title,
    required this.asDialog,
    required this.cancelLabel,
    required this.confirmLabel,
    this.sheetTitle,
    this.subtitle,
    this.danger = false,
    this.attempt,
  });

  /// The dialog's title ("Vô hiệu hoá"); the sheet's too unless [sheetTitle] says the
  /// whole question.
  final String title;

  /// The sheet's title: the question as a sentence ("Vô hiệu hoá Hồ Lê Minh Hoàng?").
  final String? sheetTitle;

  /// Under the dialog's title: who or what it is about. The sheet has it in its title.
  final String? subtitle;

  final bool asDialog;
  final String cancelLabel;
  final String confirmLabel;

  /// The yes is a destructive one: the button is red.
  final bool danger;

  final StaffAttempt? attempt;

  @override
  Widget build(BuildContext context) {
    final attempt = this.attempt;
    if (attempt == null) {
      return _content(
        context,
        busy: false,
        error: null,
        onConfirm: () => Navigator.of(context).pop(true),
      );
    }
    return ListenableBuilder(
      listenable: attempt,
      builder: (context, _) => PopScope(
        // The Back key and a tap outside go through `maybePop`, which this holds back.
        canPop: !attempt.busy,
        child: _content(
          context,
          busy: attempt.busy,
          error: attempt.error,
          onConfirm: () => _confirm(context, attempt),
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, StaffAttempt attempt) async {
    // A second tap before the button has been redrawn as busy, or one after it was
    // done, must neither send the request again nor close a second screen.
    if (attempt.busy || attempt.succeeded) return;
    await attempt.run();
    // Whatever closed the question meanwhile, the answer is the attempt's.
    if (attempt.succeeded && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Widget _content(
    BuildContext context, {
    required bool busy,
    required String? error,
    required VoidCallback onConfirm,
  }) {
    final cancel = AzActionButton(
      label: cancelLabel,
      size: asDialog ? AzActionSize.dialog : AzActionSize.large,
      expand: !asDialog,
      onPressed: busy ? null : () => Navigator.of(context).pop(false),
    );
    final confirm = AzActionButton(
      label: confirmLabel,
      kind: danger ? AzActionKind.danger : AzActionKind.primary,
      size: asDialog ? AzActionSize.dialog : AzActionSize.large,
      expand: !asDialog,
      busy: busy,
      onPressed: onConfirm,
    );
    final why = error == null
        ? null
        : Text(
            error,
            style: AppType.dialogSubtitle.copyWith(
              color: AppPalette.dangerAlert,
            ),
          );

    if (!asDialog) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(sheetTitle ?? title, style: AppType.detailTitle),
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
    }

    return ColoredBox(
      color: AppPalette.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppType.dialogTitle),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(subtitle!, style: AppType.dialogSubtitle),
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
}

/// Asks the question and answers true when it was answered yes (and, with an
/// [attempt], when what the yes does was done).
///
/// With an [attempt] the answer is the attempt's, not the question's: whatever way
/// the question was closed, a request that is still on its way is waited for. And
/// the sheet is not pulled down while there is one: `enableDrag` is off for it, since
/// a pull is not something a `PopScope` can hold back.
Future<bool> showStaffQuestion(
  BuildContext context, {
  required String title,
  required String cancelLabel,
  required String confirmLabel,
  String? sheetTitle,
  String? subtitle,
  bool danger = false,
  StaffAttempt? attempt,
}) async {
  final answered = await showAzSheetOrDialog<bool>(
    context: context,
    dialogWidth: 400,
    enableDrag: attempt == null,
    sheet: (_) => StaffQuestion(
      title: title,
      sheetTitle: sheetTitle,
      subtitle: subtitle,
      asDialog: false,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      danger: danger,
      attempt: attempt,
    ),
    dialog: (_) => StaffQuestion(
      title: title,
      sheetTitle: sheetTitle,
      subtitle: subtitle,
      asDialog: true,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      danger: danger,
      attempt: attempt,
    ),
  );
  if (attempt != null) {
    await attempt.finished;
    return attempt.succeeded;
  }
  return answered == true;
}
