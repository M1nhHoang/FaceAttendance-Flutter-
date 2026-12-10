import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'day_facts.dart';
import 'day_question.dart';
import 'time_entry.dart';

/// What the buttons under a day need to know about whose day it is, and what to do when
/// it has been changed (slice S5, decisions D104 to D107).
///
/// The panel of a day (`DayDetail`) draws the buttons only when it is given one of
/// these, so the employee's own page, which has none, shows nothing to change.
class DayActions {
  const DayActions({
    required this.employeeId,
    required this.name,
    required this.onChanged,
    this.clock,
  });

  /// Whose day it is: the id every route means.
  final int employeeId;

  /// Their name, which a form says under its title.
  final String name;

  /// Called when something was changed on the server (a check filed, leave written
  /// or taken away), so that the page reads its month again. It does not depend on the
  /// form that did it still being on screen: a sheet pulled away while the server
  /// was answering must not leave the page showing the day as it was.
  final VoidCallback onChanged;

  /// What "now" is, so a test can pin it. Production code leaves it null.
  final DateTime Function()? clock;

  DateTime now() => (clock ?? DateTime.now)();
}

/// What leave can be done to a day.
enum LeaveAction {
  /// The day has none: "Ghi nghỉ phép".
  write,

  /// The day has some: "Bỏ nghỉ phép".
  withdraw,
}

/// Which buttons a day has for the person who is signed in.
class DayActionSet {
  const DayActionSet({
    this.arrival = false,
    this.departure = false,
    this.afternoon = false,
    this.leave,
  });

  /// "Sửa giờ vào".
  final bool arrival;

  /// "Sửa giờ ra".
  final bool departure;

  /// "Sửa giờ vào ca chiều": a day of shifts, for the check that starts the
  /// afternoon.
  final bool afternoon;

  /// "Ghi nghỉ phép" or "Bỏ nghỉ phép", or null for neither.
  final LeaveAction? leave;

  bool get isEmpty => !arrival && !departure && !afternoon && leave == null;
}

/// Which time a form files: the day's arrival, the afternoon's, or the departure.
enum TimeEdit {
  /// "Sửa giờ vào": a check before the first one. On a day of shifts, the morning's.
  arrival('Sửa giờ vào', 'Giờ vào'),

  /// "Sửa giờ vào ca chiều": the check that starts the afternoon of a day of shifts.
  afternoon('Sửa giờ vào ca chiều', 'Giờ vào ca chiều'),

  /// "Sửa giờ ra": a check after the last one.
  departure('Sửa giờ ra', 'Giờ ra');

  const TimeEdit(this.title, this.label);

  /// The form's title, which is the button's words.
  final String title;

  /// The label of the form's box for the time.
  final String label;
}

/// Who may change what, as the server says it (`api/v1/attendance_api.py`,
/// `timesheet_api.py`), so that a button is only offered where the server would answer
/// yes. The server is the one that decides: a role is only what the interface offers.
///
/// * A check is filed by HR and by an admin, and never for oneself unless one is an
///   admin ("you cannot record your own attendance").
/// * Leave is written and taken away by HR and by an admin, and never for oneself, an
///   admin included ("you cannot excuse your own day").
/// * Leave belongs to a judged day: the route changes the day's row of `timesheets`,
///   and a day that is not over has none ("no timesheet for that employee and date").
/// * A departure is a check after the first one, so a day with nobody there has only
///   "Sửa giờ vào": a check filed on such a day would be its arrival, whatever the
///   button said.
/// * A day with one check keeps "Sửa giờ ra" and has "Sửa giờ vào" only from the middle
///   of the hours on (decision D111). A departure typed in after the one check is always
///   right. An arrival typed in before it is right only when that check is a departure:
///   the check cannot be taken back (the server has no route that deletes one), and a
///   "Sửa giờ vào" earlier than a lone arrival makes that arrival the departure ("Về
///   sớm" for nine hours). Which it is the hour tells (`DayFacts.lonelyCheck`): before
///   the middle of the policy's hours it is an arrival, so only "Sửa giờ ra" is offered;
///   from the middle on it may be the departure of somebody who forgot to check in, and
///   both are (somebody who came in at 14:00 has both).
/// * A day of shifts (2026-12-09) has "Sửa giờ vào ca chiều" too, for the check that
///   starts the afternoon, once the day has a check: the return from lunch somebody
///   forgot. Not on a day off, where the server takes the last check for the
///   departure whatever its time, and nobody owes a shift.
class DayActionRules {
  const DayActionRules({required this.role, required this.myId});

  /// The person who is signed in.
  factory DayActionRules.signedIn() => DayActionRules(
    role: Session.instance.role,
    myId: Session.instance.employeeId,
  );

  final Role role;
  final int? myId;

  bool canEditTimesOf(int employeeId) =>
      role.canManage && (employeeId != myId || role.isAdmin);

  bool canWriteLeaveFor(int employeeId) => role.canManage && employeeId != myId;

  /// The buttons [facts], the day of the person [employeeId], has.
  DayActionSet of(DayFacts facts, int employeeId) {
    final times = canEditTimesOf(employeeId);
    final canLeave = canWriteLeaveFor(employeeId) && facts.isFinal;
    return DayActionSet(
      // Before a lone check that is an arrival, an arrival would only turn it into the
      // departure (D111).
      arrival: times && facts.lonelyCheck != CheckSide.arrival,
      departure: times && facts.arrival != null,
      afternoon:
          times &&
          facts.arrival != null &&
          facts.hasShifts &&
          facts.shiftFacts.length >= 2 &&
          !facts.isDayOff &&
          facts.row?.status != DayStatus.dayOff,
      leave: !canLeave
          ? null
          : (facts.isExcused ? LeaveAction.withdraw : LeaveAction.write),
    );
  }
}

/// "Sửa giờ vào" and "Sửa giờ ra" side by side, and under them "Ghi nghỉ phép" or "Bỏ
/// nghỉ phép", 8 apart, as the end of board 9 draws them. Nothing at all, not even a
/// gap, for somebody who has none of them to offer. A day of shifts has "Sửa giờ vào ca
/// chiều" on a row of its own between the two.
///
/// Every one of them opens something over the page (a sheet on a phone, a dialog on a
/// tablet) and tells there why it could not be done: the two edits and "Ghi nghỉ phép"
/// open a form, and "Bỏ nghỉ phép" asks "Bỏ nghỉ phép ngày 19/11?" before it does
/// anything (decision D106). So the buttons have no line of their own under them.
class DayActionButtons extends StatefulWidget {
  const DayActionButtons({
    super.key,
    required this.facts,
    required this.actions,
  });

  final DayFacts facts;
  final DayActions actions;

  @override
  State<DayActionButtons> createState() => _DayActionButtonsState();
}

class _DayActionButtonsState extends State<DayActionButtons> {
  /// What a button is waiting for before its form can open: the policy of the day,
  /// which the edits ask the server for. Null for none.
  TimeEdit? _working;

  @override
  Widget build(BuildContext context) {
    final set = DayActionRules.signedIn().of(
      widget.facts,
      widget.actions.employeeId,
    );
    if (set.isEmpty) return const SizedBox.shrink();

    // A button that is working keeps its colour and spins; the others wait.
    VoidCallback? press(TimeEdit which, VoidCallback action) =>
        _working == null || _working == which ? action : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (set.arrival || set.departure)
          Row(
            spacing: 8,
            children: [
              if (set.arrival)
                Expanded(
                  child: AzActionButton(
                    label: TimeEdit.arrival.title,
                    icon: AzIcons.logIn,
                    // 10 at each side of the label and not the 16 of `large`: in a
                    // phone's sheet at 360 dp with the largest text size (1.3) each of
                    // the two has 156 dp, of which the icon takes 24, and with 16
                    // "Sửa giờ vào" has 100 dp for the 102.6 its words need and is cut
                    // by "…" (verifier, S4 and S5). With 10 it has 112.
                    size: AzActionSize.pair,
                    expand: true,
                    busy: _working == TimeEdit.arrival,
                    onPressed: press(
                      TimeEdit.arrival,
                      () => _edit(TimeEdit.arrival),
                    ),
                  ),
                ),
              if (set.departure)
                Expanded(
                  child: AzActionButton(
                    label: TimeEdit.departure.title,
                    icon: AzIcons.logOut,
                    size: AzActionSize.pair,
                    expand: true,
                    busy: _working == TimeEdit.departure,
                    onPressed: press(
                      TimeEdit.departure,
                      () => _edit(TimeEdit.departure),
                    ),
                  ),
                ),
            ],
          ),
        // A day of shifts: the afternoon's arrival, a row of its own under the pair.
        // Its words do not fit half of a phone's sheet beside another button.
        if (set.afternoon)
          AzActionButton(
            label: TimeEdit.afternoon.title,
            icon: AzIcons.logIn,
            size: AzActionSize.pair,
            expand: true,
            busy: _working == TimeEdit.afternoon,
            onPressed: press(
              TimeEdit.afternoon,
              () => _edit(TimeEdit.afternoon),
            ),
          ),
        if (set.leave case final leave?)
          AzActionButton(
            label: leave == LeaveAction.write
                ? 'Ghi nghỉ phép'
                : 'Bỏ nghỉ phép',
            icon: AzIcons.badgeCheck,
            kind: AzActionKind.accent,
            size: AzActionSize.large,
            expand: true,
            // Nothing is waited for here: the form or the question opens at once.
            onPressed: _working == null ? () => _leave(leave) : null,
          ),
      ],
    );
  }

  Future<void> _edit(TimeEdit edit) async {
    final actions = widget.actions;
    final facts = widget.facts;
    setState(() => _working = edit);
    // The hour at which the server starts a day, and the hours the day is meant to
    // have, are the policy's. Asked for here and not assumed: a time typed for the small
    // hours must be filed under this day, and a check cannot be taken back.
    final policy = await _policyOf(actions.employeeId, facts.date);
    if (!mounted) return;
    setState(() => _working = null);

    // The hour the box starts with: the start of the day (of the afternoon), or its
    // end. On a day of shifts the shifts are the ones that read the day.
    final shifts = facts.shiftFacts;
    final suggestion = switch (edit) {
      TimeEdit.arrival =>
        shifts.isNotEmpty
            ? shifts.first.span.start
            : (policy?.startTime ?? const ClockTime(8, 0)),
      TimeEdit.afternoon =>
        shifts.length >= 2
            ? shifts[1].span.start
            : (policy?.shifts?.elementAtOrNull(1)?.start ??
                  const ClockTime(13, 0)),
      TimeEdit.departure =>
        shifts.isNotEmpty
            ? shifts.last.span.end
            : (policy?.endTime ?? const ClockTime(17, 30)),
    };
    await showTimeForm(
      context,
      actions: actions,
      facts: facts,
      edit: edit,
      boundaryHour: policy?.dayBoundaryHour ?? defaultDayBoundaryHour,
      leadMinutes:
          policy?.shiftLeadMinutes ?? WorkPolicy.defaultShiftLeadMinutes,
      initial: suggestion.format(),
    );
  }

  Future<void> _leave(LeaveAction action) async {
    final actions = widget.actions;
    final facts = widget.facts;
    if (action == LeaveAction.write) {
      await showLeaveForm(context, actions: actions, facts: facts);
      return;
    }
    // Taking leave away is asked about first: it releases the day's allowance and the
    // days after it are judged again, and the person who pressed the button may have
    // meant the one above it (D106).
    await showWithdrawLeaveQuestion(
      context,
      name: actions.name,
      day: facts.date,
      submit: () => submitUnexcuse(actions, facts.date),
    );
  }
}

/// The error line under a form or under the buttons: 13 in the red of a form's errors.
final TextStyle _errorStyle = AppType.dialogSubtitle.copyWith(
  color: AppPalette.dangerAlert,
);

/// The policy that covers a person on a day, or null when there is none or it cannot be
/// read: the form then falls back on the server's own defaults.
Future<WorkPolicy?> _policyOf(int employeeId, DateTime day) async {
  try {
    return await Api.policies.policyFor(employeeId: employeeId, on: day);
  } on ApiException {
    return null;
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'day actions',
      ),
    );
    return null;
  }
}

// -------------------------------------------------------------------- the server

/// Files a check for the person at [moment], as the arrival or the departure of [day].
/// Null when it was filed, otherwise the words of why not.
///
/// A manual check is an insert: it adds a check and takes none away. Which of the day's
/// checks is then the arrival and which the departure is the first and the last, as for
/// every check, and a past day is judged again by the server at once (`reclosed`), while
/// today is left to the nightly close, so a check typed in for today shows as a day
/// that is still open.
///
/// [note] is the reason that was typed, or empty when none was: a check with no reason
/// is filed with no note (decision D105; the endpoint leaves an empty one out of the
/// request), and the lists say what it is by its machine, "Nhân sự nhập", and by who typed
/// it in.
///
/// "Not filed" is an answer and not an error: a check within 60 seconds of another is
/// absorbed and the server says so (`recorded` false, with a reason).
Future<String?> submitManualCheck(
  DayActions actions,
  DateTime day,
  DateTime moment,
  String note,
) async {
  try {
    final outcome = await Api.attendance.manualCheck(
      employeeId: actions.employeeId,
      loggedAt: moment,
      note: note,
    );
    if (!outcome.recorded) {
      return outcome.reason ?? 'Không ghi được lượt chấm công.';
    }
    actions.onChanged();
    final filed = outcome.workDate;
    if (filed != null && dateOnly(filed) != dateOnly(day)) {
      // Not expected: the time was typed for this day. If the server filed it under
      // another one, saying so is better than closing as if it had worked.
      return 'Lượt chấm công đã ghi vào ngày ${dayMonthText(filed)}.';
    }
    return null;
  } on ApiException catch (error) {
    return error.message;
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'day actions',
      ),
    );
    return _fault;
  }
}

/// Writes leave for [day] of the person, with the reason the route insists on. Null
/// when it was written, otherwise the words of why not.
Future<String?> submitExcuse(
  DayActions actions,
  DateTime day,
  String reason,
) async {
  try {
    await Api.timesheets.excuse(
      employeeId: actions.employeeId,
      workDate: day,
      reason: reason,
    );
    // The allowance the day spent is released and the days after it are judged again
    // when they are next read: nothing to recompute here.
    actions.onChanged();
    return null;
  } on ApiException catch (error) {
    return error.message;
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'day actions',
      ),
    );
    return _fault;
  }
}

/// Takes the leave of [day] away. Null when it was, otherwise the words of why not.
Future<String?> submitUnexcuse(DayActions actions, DateTime day) async {
  try {
    await Api.timesheets.unexcuse(
      employeeId: actions.employeeId,
      workDate: day,
    );
    actions.onChanged();
    return null;
  } on ApiException catch (error) {
    return error.message;
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'day actions',
      ),
    );
    return _fault;
  }
}

/// What is said of a failure that was not an answer of the server: a fault in the code,
/// reported, and told in two words.
const String _fault = 'Không làm được.';

// ------------------------------------------------------------------------- forms

/// The form for the time of an arrival or a departure: a sheet on a phone and a dialog
/// on a tablet, with the one box for the time (four digits, "0830") and one for the reason.
///
/// [initial] is what the box starts with: the hour the policy starts or ends the day,
/// selected, so that typing replaces it. [boundaryHour] is the hour before which the
/// server files a check under the day before. [leadMinutes] is how long before a shift
/// starts a check already starts it, for a day of shifts.
Future<void> showTimeForm(
  BuildContext context, {
  required DayActions actions,
  required DayFacts facts,
  required TimeEdit edit,
  required int boundaryHour,
  required String initial,
  int leadMinutes = WorkPolicy.defaultShiftLeadMinutes,
}) {
  Widget form(bool asDialog) => _TimeForm(
    actions: actions,
    facts: facts,
    edit: edit,
    boundaryHour: boundaryHour,
    leadMinutes: leadMinutes,
    initial: initial,
    asDialog: asDialog,
  );
  return showAzSheetOrDialog<void>(
    context: context,
    // Not pulled down, before or while it sends: a pull is not something a `PopScope`
    // can hold back, and whether a sheet can be pulled is settled when it opens (D106).
    enableDrag: false,
    sheet: (context) => form(false),
    dialog: (context) => form(true),
  );
}

/// The form for the reason of leave: a sheet on a phone and a dialog on a tablet.
Future<void> showLeaveForm(
  BuildContext context, {
  required DayActions actions,
  required DayFacts facts,
}) {
  Widget form(bool asDialog) =>
      _LeaveForm(actions: actions, facts: facts, asDialog: asDialog);
  return showAzSheetOrDialog<void>(
    context: context,
    enableDrag: false,
    sheet: (context) => form(false),
    dialog: (context) => form(true),
  );
}

/// The frame both forms share: what a form of the boards is, as a sheet (the title and
/// who it is about, the boxes, one wide button) or as a dialog (a header with the title
/// and a close button, the boxes, "Huỷ" and the button).
///
/// [about] is who and which day the form is for, a line for each ("Trần Quang Dương",
/// "Thứ 4, 18/11/2026"): two lines and not one joined by "·" (3.2.4).
///
/// Every way of closing it, the close button of the dialog, "Huỷ", the Back key and a tap
/// outside, comes to `maybePop`, which this holds back and hands to [onClose]: that is
/// where a form being sent stays open and a form with something typed in asks "Bỏ thay
/// đổi?" (decisions D106 and D112). The sheet is not pulled down either (`enableDrag` is
/// off where it is opened), which `maybePop` does not see. Closing for good is a plain
/// `pop`, which a [PopScope] does not see.
class _FormFrame extends StatelessWidget {
  const _FormFrame({
    required this.title,
    required this.about,
    required this.asDialog,
    required this.busy,
    required this.boxes,
    required this.onSave,
    required this.onClose,
    this.saveLabel = 'Lưu',
  });

  final String title;
  final List<String> about;
  final bool asDialog;
  final bool busy;
  final Widget boxes;
  final VoidCallback onSave;
  final VoidCallback onClose;

  /// The label of the button that sends the form: "Lưu" for the two forms of a day,
  /// "Gửi" for the export (slice S6, [HistoryFormFrame]).
  final String saveLabel;

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (asDialog) {
      content = _FormDialog(
        title: title,
        about: about,
        body: boxes,
        actions: [
          AzActionButton(
            label: 'Huỷ',
            size: AzActionSize.dialog,
            onPressed: busy ? null : onClose,
          ),
          AzActionButton(
            label: saveLabel,
            kind: AzActionKind.primary,
            size: AzActionSize.dialog,
            busy: busy,
            onPressed: onSave,
          ),
        ],
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppType.dialogTitle),
              for (final line in about)
                Text(
                  line,
                  style: AppType.body.copyWith(color: AppPalette.ink3),
                ),
            ],
          ),
          boxes,
          AzActionButton(
            label: saveLabel,
            kind: AzActionKind.primary,
            size: AzActionSize.hero,
            expand: true,
            busy: busy,
            onPressed: onSave,
          ),
        ],
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onClose();
      },
      child: _KeepFocusInView(child: content),
    );
  }
}

/// What `AzDialogFrame` draws (a white header with the title, who it is about and a close
/// button, the boxes on the page colour, a white footer of buttons), with one difference:
/// the header is the first thing in the part that scrolls, and not a band that stays at the
/// top.
///
/// The office tablet on its side with the keyboard up leaves a dialog about 235 dp. A
/// header of 100 and a footer of 75 that stay put left the boxes 60 dp in the form of a
/// time, and 15 in the form of leave: its box was not on screen at all (seen on
/// `a9-landscape` in the shots of S5, 2026-11-26). With the header in the scroll view the
/// boxes have all that the footer leaves, and the box that has the focus is scrolled to, as
/// any box is. The footer stays, because "Lưu" is how the form is sent. Where the window
/// has room for it all, nothing scrolls and this looks as `AzDialogFrame` does.
class _FormDialog extends StatelessWidget {
  const _FormDialog({
    required this.title,
    required this.about,
    required this.body,
    required this.actions,
  });

  final String title;

  /// Who and which day, a line for each.
  final List<String> about;
  final Widget body;

  /// The footer's buttons, right-aligned with 8 between them.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  decoration: const BoxDecoration(
                    color: AppPalette.surface,
                    border: Border(bottom: BorderSide(color: AppPalette.line)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: AppType.dialogTitle),
                            // The export has nobody and no day to say here, and a
                            // line with no value is left out (3.2.1).
                            if (about.isNotEmpty)
                              Text(
                                about.join('\n'),
                                style: AppType.dialogSubtitle,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AzIconTile(
                        icon: AzIcons.close,
                        label: 'Đóng',
                        style: AzIconTileStyle.filled,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                  child: body,
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: const BoxDecoration(
            color: AppPalette.surface,
            border: Border(top: BorderSide(color: AppPalette.line)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                actions[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Brings [context] into view in the scroll view that holds it, when it is out of sight:
/// what was below is shown at the bottom of what the window leaves. Nothing moves when
/// it is in view already. [animate] false moves at once, for a frame that has just been
/// laid out with less room and is to be drawn with the box back in view.
void _scrollIntoView(BuildContext context, {bool animate = true}) {
  Scrollable.ensureVisible(
    context,
    duration: animate ? const Duration(milliseconds: 150) : Duration.zero,
    curve: Curves.easeOut,
    alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  );
}

/// Brings the box that has the focus into view, with its label above it and the sentence
/// under it.
void _revealFocusedBox({bool animate = true}) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null || !focused.mounted) return;
  BuildContext target = focused;
  focused.visitAncestorElements((element) {
    if (element.widget is AzTextBox) {
      target = element;
      return false;
    }
    return true;
  });
  _scrollIntoView(target, animate: animate);
}

/// Does [_revealFocusedBox], or brings [what] into view, once the frame that shows
/// something new has been laid out: a sentence put under a box is not there before it.
void _revealSoon([GlobalKey? what]) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = what?.currentContext;
    if (what == null) {
      _revealFocusedBox();
    } else if (context != null) {
      _scrollIntoView(context);
    }
  });
}

/// Keeps the box that has the focus in view when the keyboard has come up and the window
/// has been left less room.
///
/// What Flutter does for any box, to show the caret when the keyboard rises, is not
/// enough in a dialog: the dialog follows the keyboard a moment behind (its padding is
/// animated), so the last time the caret is looked for the dialog still has the room it
/// had, and when it has shrunk nothing looks again. The form then opens with its box
/// under the fold: in the shots of S5 the office tablet on its side with its keyboard up
/// showed the header of the dialog and, under it, an empty strip, with no box at all.
///
/// It looks again in two ways. The scroll view of a dialog is below this widget and says
/// each time its metrics change: when the room it has has become less (the dialog follows
/// the keyboard a step for each frame), the box goes back to the foot of what is left at
/// once, and so is in view when the dialog has its final size, however long the frames
/// take. That does not depend on a clock: a timer alone went off before the dialog had
/// begun to shrink when the emulator's frames came late, and the box stayed under the
/// fold for seconds (D118). A quarter of a second after the last change of the window it
/// looks once more, for what has no scroll view below this widget: the sheet of a phone
/// has its own above it, and says nothing here.
class _KeepFocusInView extends StatefulWidget {
  const _KeepFocusInView({required this.child});

  final Widget child;

  @override
  State<_KeepFocusInView> createState() => _KeepFocusInViewState();
}

class _KeepFocusInViewState extends State<_KeepFocusInView>
    with WidgetsBindingObserver {
  Timer? _settle;

  /// The room the scroll view below had when it last said so.
  double? _room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settle?.cancel();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _revealFocusedBox();
    });
  }

  /// Only a room that has become less moves the box. (A hand that scrolls the form does
  /// not send this notification from a `SingleChildScrollView`, which is only drawn
  /// again when it is scrolled; the check keeps it that way for a scroll view that did,
  /// so that nobody who scrolls up to the header is pulled back to the box.)
  bool _onScrollMetrics(ScrollMetricsNotification notification) {
    final room = notification.metrics.viewportDimension;
    final before = _room;
    _room = room;
    if (before != null && room < before - 0.5) {
      _revealFocusedBox(animate: false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onScrollMetrics,
      child: widget.child,
    );
  }
}

class _TimeForm extends StatefulWidget {
  const _TimeForm({
    required this.actions,
    required this.facts,
    required this.edit,
    required this.boundaryHour,
    required this.leadMinutes,
    required this.initial,
    required this.asDialog,
  });

  final DayActions actions;
  final DayFacts facts;
  final TimeEdit edit;
  final int boundaryHour;
  final int leadMinutes;
  final String initial;
  final bool asDialog;

  @override
  State<_TimeForm> createState() => _TimeFormState();
}

class _TimeFormState extends State<_TimeForm> {
  late final TextEditingController _time = TextEditingController(
    text: widget.initial,
  );
  final TextEditingController _reason = TextEditingController();
  final FocusNode _timeFocus = FocusNode();
  final FocusNode _reasonFocus = FocusNode();

  /// The sentence the server's refusal is said in, under the boxes.
  final GlobalKey _errorKey = GlobalKey();

  String? _timeError;
  String? _reasonError;
  String? _error;
  bool _busy = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  String get _title => widget.edit.title;

  /// Something was typed that has not been saved: a time other than the one the box
  /// started with, or a reason.
  bool get _changed =>
      _time.text.trim() != widget.initial || _reason.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    // The time is what is wanted, so it has the keyboard and is selected: typing four
    // digits replaces it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timeFocus.requestFocus();
      _time.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _time.text.length,
      );
    });
  }

  @override
  void dispose() {
    _time.dispose();
    _reason.dispose();
    _timeFocus.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  /// Every way of closing the form ends here. Nothing is closed while it is being sent,
  /// and a form with something typed in asks "Bỏ thay đổi?" first.
  Future<void> _close() async {
    if (_busy || _asking) return;
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    _asking = true;
    final discard = await _askToDiscard(context);
    _asking = false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  /// Why [moment] cannot be filed as what this form is for, or null when it can.
  ///
  /// A day of shifts adds the server's reading of a check's role from its time
  /// (`time_entry.dart`): the morning's arrival is before the morning ends, the
  /// afternoon's is in its window and first there, and a departure is not where the
  /// server would take it for the return from lunch.
  String? _problemWith(DateTime moment) {
    final facts = widget.facts;
    final now = widget.actions.now();
    switch (widget.edit) {
      case TimeEdit.afternoon:
        return shiftArrivalProblem(
          moment: moment,
          now: now,
          facts: facts,
          index: 1,
          leadMinutes: widget.leadMinutes,
        );
      case TimeEdit.arrival:
      case TimeEdit.departure:
        final departure = widget.edit == TimeEdit.departure;
        return timeProblem(
              departure: departure,
              moment: moment,
              now: now,
              workDate: facts.date,
              boundaryHour: widget.boundaryHour,
              first: facts.row?.firstCheck,
              latest: latestCheckOf(facts),
            ) ??
            (departure
                ? shiftDepartureProblem(
                    moment: moment,
                    facts: facts,
                    leadMinutes: widget.leadMinutes,
                  )
                : morningArrivalProblem(moment: moment, facts: facts));
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final parsed = parseClock(_time.text);
    final reasonIssue = reasonProblem(_reason.text, required: false);
    DateTime? moment;
    String? timeIssue;
    if (parsed == null) {
      timeIssue = 'Giờ không hợp lệ.';
    } else {
      moment = clockMoment(
        widget.facts.date,
        parsed.hour,
        parsed.minute,
        boundaryHour: widget.boundaryHour,
      );
      timeIssue = _problemWith(moment);
    }
    if (moment == null || timeIssue != null || reasonIssue != null) {
      setState(() {
        _timeError = timeIssue;
        _reasonError = reasonIssue;
        _error = null;
      });
      // The sentence is under its box, which a low window may have scrolled out of
      // sight: the box with the problem has the focus, and is brought in with it.
      (timeIssue != null || moment == null ? _timeFocus : _reasonFocus)
          .requestFocus();
      _revealSoon();
      return;
    }

    // The reason as it was typed, or nothing (D105): a check HR typed in already says what
    // it is in the lists, with its machine and the name of whoever typed it in, and a
    // note nobody wrote would only repeat that.
    final note = _reason.text.trim();
    setState(() {
      _busy = true;
      _timeError = null;
      _reasonError = null;
      _error = null;
    });
    final error = await submitManualCheck(
      widget.actions,
      widget.facts.date,
      moment,
      note,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
    _revealSoon(_errorKey);
  }

  @override
  Widget build(BuildContext context) {
    return _FormFrame(
      title: _title,
      about: [widget.actions.name, widget.facts.title],
      asDialog: widget.asDialog,
      busy: _busy,
      onSave: _save,
      onClose: _close,
      boxes: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _time,
            builder: (context, value, _) {
              final parsed = parseClock(value.text);
              // A time before the hour a day starts is the morning after the day, and
              // says so with the small "+1" that the lists use.
              final nextDay =
                  parsed != null &&
                  clockIsNextDay(
                    parsed.hour,
                    boundaryHour: widget.boundaryHour,
                  );
              return AzTextBox(
                label: widget.edit.label,
                required: true,
                controller: _time,
                focusNode: _timeFocus,
                keyboardType: TextInputType.number,
                inputFormatters: const [ClockMask()],
                enabled: !_busy,
                errorText: _timeError,
                trailing: nextDay ? const _NextDayMark() : null,
                onChanged: (_) {
                  if (_timeError != null) setState(() => _timeError = null);
                },
                onSubmitted: (_) => _save(),
              );
            },
          ),
          AzTextBox(
            label: 'Lý do',
            controller: _reason,
            focusNode: _reasonFocus,
            enabled: !_busy,
            errorText: _reasonError,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_reasonError != null) setState(() => _reasonError = null);
            },
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) Text(_error!, key: _errorKey, style: _errorStyle),
        ],
      ),
    );
  }
}

/// The small "+1" at the back of the time box: the time typed is on the morning after
/// the day (decision D94: the mark of [AzClock], and never words).
///
/// It is the mark the lists draw after a time, a small "+1" in the face and the colour of
/// the digits with its own digits as high as theirs, drawn after an empty time of the
/// box's own type, so that it stands at the top of the line the typed time is on. The 8
/// are what the box's 4 at its back, with a mark in it, leave of its usual 12.
class _NextDayMark extends StatelessWidget {
  const _NextDayMark();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AzClock('', nextDay: true, style: AppType.field),
    );
  }
}

/// Asks "Bỏ thay đổi?" over a form: the keyboard first, since a question opened over it
/// is hidden by it.
Future<bool> _askToDiscard(BuildContext context) {
  FocusScope.of(context).unfocus();
  return showDiscardChangesQuestion(context);
}

// ------------------------------------------------------- for the other forms of the tab

/// The frame of the two forms of a day, for a form of the tab that lives in another file:
/// the export of slice S6 (`history_export_form.dart`).
///
/// It is [_FormFrame] itself, so the export is the same sheet on a phone and the same
/// dialog on a tablet, with the same ways of closing it (every one of them comes to
/// [onClose], none while [busy]) and the same care for the box that has the focus in a
/// low window (D116 to D118), and not a second copy of them. Only the label of the
/// button differs. [about] may be empty: the dialog then has no line under its title.
class HistoryFormFrame extends StatelessWidget {
  const HistoryFormFrame({
    super.key,
    required this.title,
    required this.asDialog,
    required this.busy,
    required this.body,
    required this.saveLabel,
    required this.onSave,
    required this.onClose,
    this.about = const [],
  });

  final String title;
  final List<String> about;
  final bool asDialog;
  final bool busy;
  final Widget body;
  final String saveLabel;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => _FormFrame(
    title: title,
    about: about,
    asDialog: asDialog,
    busy: busy,
    boxes: body,
    saveLabel: saveLabel,
    onSave: onSave,
    onClose: onClose,
  );
}

/// Brings the box that has the focus, or [what], into view once the frame that shows
/// it has been laid out: what the forms of a day do after a refusal, for a form in a
/// [HistoryFormFrame].
void revealInHistoryForm([GlobalKey? what]) => _revealSoon(what);

/// Asks "Bỏ thay đổi?" over a form in a [HistoryFormFrame], the keyboard first, as the
/// forms of a day do.
Future<bool> askToDiscardHistoryForm(BuildContext context) =>
    _askToDiscard(context);

class _LeaveForm extends StatefulWidget {
  const _LeaveForm({
    required this.actions,
    required this.facts,
    required this.asDialog,
  });

  final DayActions actions;
  final DayFacts facts;
  final bool asDialog;

  @override
  State<_LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<_LeaveForm> {
  final TextEditingController _reason = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// The sentence the server's refusal is said in, under the box.
  final GlobalKey _errorKey = GlobalKey();

  String? _reasonError;
  String? _error;
  bool _busy = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  /// A reason was typed and has not been saved.
  bool get _changed => _reason.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _reason.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Every way of closing the form ends here (see [_TimeFormState._close]).
  Future<void> _close() async {
    if (_busy || _asking) return;
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    _asking = true;
    final discard = await _askToDiscard(context);
    _asking = false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    if (_busy) return;
    final issue = reasonProblem(_reason.text, required: true);
    if (issue != null) {
      setState(() {
        _reasonError = issue;
        _error = null;
      });
      // As in the form of a time: the box has the focus, and is brought in with its
      // sentence.
      _focus.requestFocus();
      _revealSoon();
      return;
    }
    setState(() {
      _busy = true;
      _reasonError = null;
      _error = null;
    });
    final error = await submitExcuse(
      widget.actions,
      widget.facts.date,
      _reason.text.trim(),
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
    _revealSoon(_errorKey);
  }

  @override
  Widget build(BuildContext context) {
    return _FormFrame(
      title: 'Ghi nghỉ phép',
      about: [widget.actions.name, widget.facts.title],
      asDialog: widget.asDialog,
      busy: _busy,
      onSave: _save,
      onClose: _close,
      boxes: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          AzTextBox(
            label: 'Lý do',
            required: true,
            controller: _reason,
            focusNode: _focus,
            enabled: !_busy,
            errorText: _reasonError,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_reasonError != null) setState(() => _reasonError = null);
            },
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) Text(_error!, key: _errorKey, style: _errorStyle),
        ],
      ),
    );
  }
}
