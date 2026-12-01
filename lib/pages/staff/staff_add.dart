import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import '../add_users_page.dart';
import 'staff_account_rules.dart';
import 'staff_controls.dart';
import 'staff_enrolment.dart';
import 'staff_form.dart';
import 'staff_password.dart';
import 'staff_question.dart';
import 'staff_rules.dart';
import 'staff_session.dart';

/// Adding somebody to the roster, in two steps (slice S9; boards 16 and 19, decisions
/// D10, D120 to D126).
///
/// 1. "Thông tin": the cards of the form of "Sửa" ([StaffInfoCard], [StaffOrgCard], with
///    the same boxes, rules and lists, decision D11) and, between them, the card of the
///    switch "Cho phép đăng nhập trên ứng dụng" ([StaffLoginCard]). Its button, "Tiếp
///    tục: đăng ký khuôn mặt", creates the person on the server (`POST /employees`).
/// 2. "Khuôn mặt": the camera screen that enrols a face ([AddUserPage], the same as the
///    profile's), under the title and the steps, with "Để sau" in place of "Huỷ".
///
/// A phone has the two as one page that turns from the first into the second. A tablet
/// has the first as a dialog 560 wide and, once the person is created, the second as a
/// page: a camera needs the whole screen.
///
/// The person exists from the end of the first step. Leaving the second, by "Để sau",
/// the arrow or the Back key, leaves them on the roster without a face, which the list
/// says with its tag "Chưa có khuôn mặt" and the profile with its button "Đăng ký"; the
/// first step is not gone back to, since sending it again would make a second person.

/// What adding somebody came to: [person] as the server created them (with no face),
/// and whether the camera screen enrolled a face and closed itself ([face]).
///
/// The answer is given as soon as the second step is left, and not when the server has
/// answered for a photograph that is still on its way: "Để sau" pressed right after the
/// shutter closes the screen at once, the list says who was added at once, and its
/// button that adds is free at once (decision of the main session, 2026-11-27). Such a
/// photograph is [later]: it completes with true when the server took it, so that the
/// list can show the face then, and with false when it did not, or when none was sent
/// (at once when the shutter was not pressed). Null when [face] already says the face
/// was taken.
@immutable
class StaffAdded {
  const StaffAdded(this.person, {required this.face, this.later});

  final Employee person;
  final bool face;
  final Future<bool>? later;
}

/// What was sent to create a person, to know them again on the roster when the
/// answer did not say whether they were created (a timeout, a broken answer).
@immutable
class StaffAddDraft {
  const StaffAddDraft({
    required this.fullName,
    required this.phone,
    this.loginName,
  });

  /// As sent: trimmed.
  final String fullName;
  final String phone;

  /// Null when the person was sent without a login.
  final String? loginName;

  /// Whether [person] is somebody made from this: the same name and phone, and the same
  /// login name when one was sent. The list asks this only of people who were not on
  /// the roster when the form was opened.
  bool isPerson(Employee person) =>
      person.fullName.trim() == fullName &&
      (person.phone ?? '').trim() == phone &&
      (loginName == null || (person.loginName ?? '').trim() == loginName);
}

/// Reads the roster again, so that a person who may have been created shows up in the
/// list, and answers them if they are on it, or null when they are not (or the roster
/// could not be read).
typedef StaffFindCreated = Future<Employee?> Function(StaffAddDraft draft);

/// What the first step sends the person with: `POST /employees`
/// ([EmployeeEndpoints.create], which is one). A test hands in another, to fail in a way
/// the API layer itself never does (it turns every failure of a request into an
/// [ApiException]).
typedef StaffCreatePerson =
    Future<Employee> Function({
      required String fullName,
      required String phone,
      String? email,
      String? position,
      int? groupId,
      Role role,
      String? loginName,
      String? password,
    });

/// The camera screen of the second step, given the person, the [EnrolmentProgress] it
/// reports the photograph it sends to, and what its button that leaves says. A widget
/// test hands in a stand-in: the camera has no plugin there.
typedef StaffFaceScreen =
    Widget Function(
      Employee employee,
      EnrolmentProgress progress,
      String leaveLabel,
    );

Widget _camera(Employee employee, EnrolmentProgress progress, String leave) =>
    AddUserPage(employee, progress: progress, leaveLabel: leave);

/// Adds somebody: the two steps, and what they came to, or null when nobody was created
/// (the first step was closed).
///
/// [onCreated] is told the person as soon as the server has created them, while the
/// second step is still ahead: the list shows them at once. [positions] are what the
/// position box lists, the roster's ([staffPositionsInUse]). [findCreated] is asked
/// when the answer of the server did not say whether the person was created (see
/// [StaffAddForm]). The answer comes as soon as the second step is left; a photograph
/// that is still on its way then is [StaffAdded.later]. [create] is for a test, see
/// [StaffCreatePerson].
Future<StaffAdded?> showStaffAdd(
  BuildContext context, {
  List<String> positions = const [],
  StaffCaller? caller,
  ValueChanged<Employee>? onCreated,
  StaffFindCreated? findCreated,
  StaffFaceScreen? faceScreen,
  StaffCreatePerson? create,
}) async {
  final who = caller ?? staffCaller();
  final screen = faceScreen ?? _camera;
  final navigator = Navigator.of(context);

  if (AppLayout.of(context).usesDialogs) {
    final person = await showAzDialog<Employee>(
      context: context,
      width: 560,
      // The office tablet held sideways leaves a dialog little room above its
      // keyboard: 8 above and below it instead of 32 (decision D96), and a header that
      // scrolls with the boxes (decision D124).
      tightWithKeyboard: true,
      builder: (dialog) => StaffAddForm(
        caller: who,
        positions: positions,
        asDialog: true,
        findCreated: findCreated,
        create: create,
        onCreated: (person) => Navigator.of(dialog).pop(person),
      ),
    );
    if (person == null) return null;
    onCreated?.call(person);
    if (!navigator.mounted) return StaffAdded(person, face: false);
    final progress = EnrolmentProgress();
    final closed = await navigator.push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => StaffAddFaceStep(
          employee: person,
          progress: progress,
          screen: screen,
        ),
      ),
    );
    return _added(person, closed, progress);
  }

  // A phone: one page for both steps. The route answers what the camera screen
  // answered, and the person is known from [onCreated] of the page.
  Employee? created;
  final progress = EnrolmentProgress();
  final closed = await navigator.push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => StaffAddPage(
        caller: who,
        positions: positions,
        progress: progress,
        screen: screen,
        findCreated: findCreated,
        create: create,
        onCreated: (person) {
          created = person;
          onCreated?.call(person);
        },
      ),
    ),
  );
  final person = created;
  if (person == null) return null;
  return _added(person, closed, progress);
}

/// What the second step came to, at once: the screen's own answer, and a photograph
/// it left on its way for later. [EnrolmentProgress.settle] answers at once when the
/// shutter was not pressed, and when it was, once the attempt is over: the server has
/// answered, or it is known that nothing will be sent (the screen was left before the
/// photograph went).
StaffAdded _added(Employee person, bool? closed, EnrolmentProgress progress) {
  if (closed == true) return StaffAdded(person, face: true);
  return StaffAdded(
    person,
    face: false,
    later: progress.settle(closed).then((face) => face == true),
  );
}

/// The two steps on a phone, as one page: the form until the person is created, then
/// the camera. The route answers what the camera screen answered (true when it enrolled
/// a face and closed itself; null when it was left).
class StaffAddPage extends StatefulWidget {
  const StaffAddPage({
    super.key,
    required this.caller,
    required this.progress,
    this.positions = const [],
    this.screen,
    this.onCreated,
    this.findCreated,
    this.create,
  });

  final StaffCaller caller;
  final List<String> positions;

  /// What the camera screen of the second step reports to.
  final EnrolmentProgress progress;
  final StaffFaceScreen? screen;
  final ValueChanged<Employee>? onCreated;
  final StaffFindCreated? findCreated;
  final StaffCreatePerson? create;

  @override
  State<StaffAddPage> createState() => _StaffAddPageState();
}

class _StaffAddPageState extends State<StaffAddPage> {
  Employee? _created;

  @override
  Widget build(BuildContext context) {
    final person = _created;
    if (person == null) {
      return StaffAddForm(
        caller: widget.caller,
        positions: widget.positions,
        asDialog: false,
        findCreated: widget.findCreated,
        create: widget.create,
        onCreated: (person) {
          widget.onCreated?.call(person);
          setState(() => _created = person);
        },
      );
    }
    return StaffAddFaceStep(
      employee: person,
      progress: widget.progress,
      screen: widget.screen,
    );
  }
}

/// The second step: the camera screen that enrols a face, under the title and the
/// steps, with "Để sau" on its button that leaves (decisions D10 and D120).
///
/// The camera screen is the one the profile opens, and is laid out as it always is in
/// what is left under the header: it is a page of its own with its dark ground and its
/// light status bar glyphs, and here the status bar is over the header, which is light,
/// so this page says dark glyphs over it (decision D76). The arrow of the header and the
/// Back key leave, as "Để sau" does: the person has been created.
class StaffAddFaceStep extends StatelessWidget {
  const StaffAddFaceStep({
    super.key,
    required this.employee,
    required this.progress,
    this.screen,
  });

  final Employee employee;
  final EnrolmentProgress progress;
  final StaffFaceScreen? screen;

  /// What the camera screen's button that leaves it says here.
  static const String later = 'Để sau';

  @override
  Widget build(BuildContext context) {
    final gutter = AppLayout.of(context).gutter;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StaffStatusBar.dark,
      child: Scaffold(
        backgroundColor: AppPalette.page,
        body: SafeArea(
          // The camera screen keeps its own room above the gesture bar.
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AzBackHeader(title: StaffText.add),
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 12),
                child: const StaffAddSteps(current: StaffAddStep.face),
              ),
              Expanded(child: (screen ?? _camera)(employee, progress, later)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first step: the form, as a page on a phone (board 16) and as the content of a
/// dialog on a tablet (boards 19).
///
/// "Tiếp tục: đăng ký khuôn mặt" checks every box ([StaffFormController.validate], and
/// [StaffLoginController.validate] while the switch is on), says what is wrong under
/// each box and brings the first of them into view, or sends `POST /employees` and tells
/// [onCreated] the person the server made. A login name the server says is taken is said
/// under its box; anything else it refuses, in the form, and the form stays.
///
/// An answer that does not say whether the person was created leaves the form "unsure"
/// (decision of the main session, 2026-11-27): the request may have reached the server
/// and been done (it ran out of time, the connection broke, something other than the
/// API answered, or the answer could not be read). The form says [unsure], is not stuck
/// (it can be closed, without "Bỏ thay đổi?"), and is not sent again, which could make a
/// second person (its boxes and its button stay locked); [findCreated] reads the roster again so that a person who was created
/// shows up in the list, and when it finds them the form goes on to the second step with
/// them as if the answer had come. A refusal of the server itself (an error it answered
/// with) is sure: nothing was created, and the form can be sent again.
///
/// Closing it with anything typed or chosen asks "Bỏ thay đổi?" first (as the form of
/// "Sửa" does, decision D89), and while it is being sent it cannot be closed at all.
class StaffAddForm extends StatefulWidget {
  const StaffAddForm({
    super.key,
    required this.caller,
    required this.asDialog,
    required this.onCreated,
    this.positions = const [],
    this.findCreated,
    this.create,
  });

  final StaffCaller caller;

  /// Drawn as the content of a dialog (the frame is its own) or as a page.
  final bool asDialog;

  /// Told the person as the server created them, with no face yet.
  final ValueChanged<Employee> onCreated;

  /// What the position box lists.
  final List<String> positions;

  /// Asked when the answer did not say whether the person was created. Null leaves the
  /// form unsure until it is closed.
  final StaffFindCreated? findCreated;

  /// What the person is sent with; null sends `POST /employees`. For a test, see
  /// [StaffCreatePerson].
  final StaffCreatePerson? create;

  /// The button that ends the first step, as the boards write it.
  static const String next = 'Tiếp tục: đăng ký khuôn mặt';

  /// What the form says when it does not know whether the person was created.
  static const String unsure = 'Không rõ đã thêm được chưa.';

  @override
  State<StaffAddForm> createState() => _StaffAddFormState();
}

class _StaffAddFormState extends State<StaffAddForm> {
  late final StaffFormController _form = StaffFormController(
    positions: widget.positions,
  );
  final StaffLoginController _login = StaffLoginController();

  bool _sending = false;

  /// The last answer did not say whether the person was created: the form is not sent
  /// again (see [StaffAddForm]).
  bool _unsure = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  /// Why the server did not create the person, in its words. A complaint about a box is
  /// drawn under that box, and never lands here.
  String? _error;

  /// The boxes and the button can be used: nothing is on its way, and nothing may be on
  /// the server already.
  bool get _open => !_sending && !_unsure;

  @override
  void dispose() {
    _form.dispose();
    _login.dispose();
    super.dispose();
  }

  /// Something was typed or chosen: closing would lose it.
  bool get _hasInput =>
      _form.fullName.text.trim().isNotEmpty ||
      _form.phone.text.trim().isNotEmpty ||
      _form.email.text.trim().isNotEmpty ||
      _form.position.trim().isNotEmpty ||
      _form.groupId != null ||
      _form.role != Role.employee ||
      _login.hasInput;

  /// Every way of closing the form ends here (see the [PopScope] in [build]). A form
  /// that is unsure closes without asking: what it holds may be on the server already,
  /// and "Bỏ thay đổi?" would say otherwise.
  Future<void> _close() async {
    if (_sending || _asking) return;
    if (!_hasInput || _unsure) {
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

  Future<void> _submit() async {
    if (!_open) return;
    FocusScope.of(context).unfocus();
    // Both, so that every box that is wrong says so at once.
    final details = _form.validate();
    final account = _login.validate();
    if (!details || !account) {
      if (_error != null) setState(() => _error = null);
      azRevealFirstError(context);
      return;
    }

    final draft = StaffAddDraft(
      fullName: _form.fullName.text.trim(),
      phone: _form.phone.text.trim(),
      loginName: _login.loginToSend,
    );
    setState(() {
      _sending = true;
      _error = null;
    });
    final StaffCreatePerson create = widget.create ?? Api.employees.create;
    final Employee person;
    try {
      person = await create(
        fullName: draft.fullName,
        phone: draft.phone,
        email: _form.email.text.trim(),
        position: _form.position.trim(),
        groupId: _form.groupId,
        role: _form.role,
        loginName: draft.loginName,
        password: _login.passwordToSend,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (!_refused(error)) {
        await _wasItDone(draft);
        return;
      }
      final taken = _login.on && StaffAccountRules.loginTakenBy(error);
      setState(() {
        _sending = false;
        _error = taken ? null : staffErrorText(error);
      });
      if (taken) {
        _login.refuseLoginName();
        azRevealFirstError(context);
      }
      return;
    } catch (error, stack) {
      // Not an answer of the API: the API layer turns every failure of a request into
      // an [ApiException], so this is a fault in the code, reported so that it is not
      // lost. The request may have been done all the same.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'staff add form',
        ),
      );
      if (!mounted) return;
      await _wasItDone(draft);
      return;
    }
    if (!mounted) return;
    // A person the server made has an id from 1 up. An answer without one (the readers
    // of the API layer make an empty record of a body they cannot read) says that
    // something was done, and not to whom: as unsure as no answer at all.
    if (person.id <= 0) {
      await _wasItDone(draft);
      return;
    }
    // The answer is the person's record, which does not say whether a face is
    // enrolled: somebody who was just made has none.
    widget.onCreated(person.copyWith(faceEnrolled: false));
  }

  /// Whether [error] is the server refusing: it answered with an error of its own, so
  /// it created nobody (`POST /employees` refuses before it writes, and a fault while
  /// writing is rolled back). Anything below that (no answer in time, a broken
  /// connection, an answer that is not the API's) may have come after the person was
  /// made.
  static bool _refused(ApiException error) =>
      !error.isNetwork &&
      !error.rawMessage.startsWith('unexpected response from the server');

  /// The answer did not say whether [draft] was created: the form becomes unsure, the
  /// roster is read again so that the person shows up if they were, and the form goes on
  /// with them when they are found.
  Future<void> _wasItDone(StaffAddDraft draft) async {
    setState(() {
      _sending = false;
      _unsure = true;
      _error = StaffAddForm.unsure;
    });
    final found = await widget.findCreated?.call(draft);
    if (found == null || !mounted) return;
    widget.onCreated(found.copyWith(faceEnrolled: found.faceEnrolled ?? false));
  }

  List<Widget> _cards({required bool wide}) => [
    StaffInfoCard(form: _form, wide: wide, enabled: _open),
    StaffLoginCard(login: _login, enabled: _open),
    StaffOrgCard(
      form: _form,
      wide: wide,
      enabled: _open,
      // Every role the server lets this person give: HR may not make an admin
      // (decision D87).
      roles: widget.caller.rolesToOffer,
    ),
  ];

  /// The words of a refusal, in the red of a box's own.
  Text get _errorLine => Text(
    _error!,
    style: AppType.dialogSubtitle.copyWith(color: AppPalette.dangerAlert),
  );

  @override
  Widget build(BuildContext context) {
    // The route never pops by itself. The Back key, a tap outside the dialog, the arrow
    // of the page and the close button of the dialog all come to `maybePop`, which this
    // holds back and hands to [_close]. Closing for good is a plain `pop`.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: widget.asDialog ? _dialog() : _page(context),
    );
  }

  Widget _dialog() {
    final buttons = [
      AzActionButton(
        label: 'Huỷ',
        size: AzActionSize.dialog,
        onPressed: _sending ? null : _close,
      ),
      AzActionButton(
        label: StaffAddForm.next,
        kind: AzActionKind.primary,
        size: AzActionSize.dialog,
        busy: _sending,
        onPressed: _unsure ? null : _submit,
      ),
    ];
    return AzDialogFrame(
      title: StaffText.add,
      scrollsHeader: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // Board 19 has the steps at the top of the body, 4 clear of the first card
          // on top of the 12 between blocks.
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: StaffAddSteps(current: StaffAddStep.info),
          ),
          ..._cards(wide: true),
        ],
      ),
      // The button that goes on is the widest a dialog has, and the strip it leaves
      // beside it is too narrow for a sentence at the largest text: on the office
      // tablet upright at 1.3, "Không rõ đã thêm được chưa." took three lines there
      // (2026-11-28). So the words of a refusal have a row of their own, the width of
      // the dialog, over the buttons (decision of the main session, point 7 of the
      // verifier's first look; D129).
      actions: [
        if (_error == null)
          ...buttons
        else
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                _errorLine,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: buttons,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _page(BuildContext context) {
    final gutter = AppLayout.of(context).gutter;
    // A window this low (a phone held sideways) has no room for a bar along the foot
    // as well as the header: the button goes to the end of what scrolls instead.
    final low = MediaQuery.sizeOf(context).height < 480;

    final button = AzActionButton(
      label: StaffAddForm.next,
      kind: AzActionKind.primary,
      size: AzActionSize.hero,
      expand: true,
      busy: _sending,
      onPressed: _unsure ? null : _submit,
    );

    // Over the whole page, status bar and all, with dark glyphs (decision D76).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StaffStatusBar.dark,
      child: Scaffold(
        backgroundColor: AppPalette.page,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AzBackHeader(title: StaffText.add),
              Expanded(
                child: AzKeepFocusInView(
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
                            const StaffAddSteps(current: StaffAddStep.info),
                            ..._cards(wide: false),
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

/// The card "Cho phép đăng nhập trên ứng dụng" of the add screen, and what is typed
/// in it (decisions D10 and D121).
///
/// Off, as board 16 draws it, the person is made without a login: they are recognised
/// at a kiosk and cannot sign in to the app. On, the card has "Tên đăng nhập *" and
/// "Mật khẩu *", with the eye and the row "Tạo ngẫu nhiên", "Sao chép" of the form that
/// sets a password (boards 17 and 20). The server takes the two together or neither, so
/// both are asked for while it is on and neither is sent while it is off; what was typed
/// is kept when it is turned off, and back when it is turned on.
class StaffLoginController extends ChangeNotifier {
  final TextEditingController loginName = TextEditingController();
  final TextEditingController password = TextEditingController();

  bool _on = false;

  /// The switch.
  bool get on => _on;

  bool passwordShown = false;

  String? loginError;
  String? passwordError;

  void turn(bool value) {
    if (_on == value) return;
    _on = value;
    // What a box was told is about what it held while it was asked for.
    loginError = null;
    passwordError = null;
    notifyListeners();
  }

  void togglePassword() {
    passwordShown = !passwordShown;
    notifyListeners();
  }

  /// "Tạo ngẫu nhiên": a password is made up and shown, to be read out or copied.
  void generate() {
    password.text = staffRandomPassword();
    passwordShown = true;
    passwordError = null;
    notifyListeners();
  }

  void clearLoginError() {
    if (loginError == null) return;
    loginError = null;
    notifyListeners();
  }

  void clearPasswordError() {
    if (passwordError == null) return;
    passwordError = null;
    notifyListeners();
  }

  /// The server says the login name is taken.
  void refuseLoginName() {
    loginError = StaffAccountRules.loginTaken;
    notifyListeners();
  }

  /// Checks the two boxes while the switch is on, and draws what is wrong. True when
  /// nothing is: always when it is off.
  bool validate() {
    if (_on) {
      loginError = StaffAccountRules.loginName(loginName.text);
      passwordError = StaffAccountRules.password(password.text);
    } else {
      loginError = null;
      passwordError = null;
    }
    notifyListeners();
    return loginError == null && passwordError == null;
  }

  /// Something was typed in either box, on or off: closing the form would lose it.
  bool get hasInput =>
      loginName.text.trim().isNotEmpty || password.text.isNotEmpty;

  /// What is sent: the two while the switch is on, neither while it is off.
  String? get loginToSend => _on ? loginName.text.trim() : null;
  String? get passwordToSend => _on ? password.text : null;

  @override
  void dispose() {
    loginName.dispose();
    password.dispose();
    super.dispose();
  }
}

/// The card of the switch, board 16: the words at the left (15, weight 600) and the
/// switch at the right, 12 above and below; and under them, while it is on, the boxes
/// of [StaffLoginController]. The words wrap onto a second line where the card is too
/// narrow for them, as on a phone 360 wide (they are a label, and are never cut).
class StaffLoginCard extends StatelessWidget {
  const StaffLoginCard({super.key, required this.login, this.enabled = true});

  final StaffLoginController login;

  /// False while the form is being sent.
  final bool enabled;

  static const String label = 'Cho phép đăng nhập trên ứng dụng';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: login,
      builder: (context, _) => AzCard(
        padding: EdgeInsets.fromLTRB(16, 12, 16, login.on ? 16 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  // The board's 15 at weight 600 on the page's line of 20, which is
                  // the large button's style.
                  child: Text(label, style: AppType.buttonLarge),
                ),
                const SizedBox(width: 12),
                AzSwitch(
                  value: login.on,
                  onChanged: enabled ? login.turn : null,
                  semanticLabel: label,
                ),
              ],
            ),
            if (login.on) ...[
              AzTextBox(
                label: 'Tên đăng nhập',
                required: true,
                icon: AzIcons.user,
                controller: login.loginName,
                enabled: enabled,
                errorText: login.loginError,
                // A name to sign in with is not a word: nothing is corrected,
                // capitalised or offered.
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) => login.clearLoginError(),
              ),
              StaffPasswordBox(
                label: 'Mật khẩu',
                required: true,
                controller: login.password,
                shown: login.passwordShown,
                onShow: login.togglePassword,
                enabled: enabled,
                errorText: login.passwordError,
                textInputAction: TextInputAction.done,
                onChanged: (_) => login.clearPasswordError(),
              ),
              StaffPasswordTools(
                password: login.password,
                onGenerate: login.generate,
                enabled: enabled,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Which step of adding somebody a screen is.
enum StaffAddStep { info, face }

/// The steps of adding somebody, boards 16 and 19: "1 Thông tin", a line, "2 Khuôn mặt".
///
/// The step a screen is has a blue dot with its number in white and its words in blue
/// (13, weight 600). A step ahead has a ring and grey words (13, weight 500). The boards
/// draw only the first step; the second screen draws the first as done, a blue dot with
/// a tick and its words in the dark grey, and the line between them blue (decision D126).
class StaffAddSteps extends StatelessWidget {
  const StaffAddSteps({super.key, required this.current});

  final StaffAddStep current;

  static const double dot = 24;

  @override
  Widget build(BuildContext context) {
    final onFace = current == StaffAddStep.face;
    return Semantics(
      container: true,
      label: 'Các bước',
      child: Row(
        children: [
          _StepMark(
            number: 1,
            label: 'Thông tin',
            state: onFace ? _StepState.done : _StepState.current,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                color: onFace ? AppPalette.accent : AppPalette.lineStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _StepMark(
            number: 2,
            label: 'Khuôn mặt',
            state: onFace ? _StepState.current : _StepState.upcoming,
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, current, upcoming }

/// The tick of a step that is done: the tick of [AzIcons.checkCircle], drawn larger to
/// fill a dot of 24.
const AzIconData _tick = AzIconData(['M6.5 12.5l3.5 3.5L17.5 8.5']);

class _StepMark extends StatelessWidget {
  const _StepMark({
    required this.number,
    required this.label,
    required this.state,
  });

  final int number;
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final current = state == _StepState.current;
    final ahead = state == _StepState.upcoming;
    final words = switch (state) {
      _StepState.current => AppType.chip.copyWith(color: AppPalette.accentInk),
      _StepState.upcoming => AppType.chipCount.copyWith(color: AppPalette.ink4),
      _StepState.done => AppType.chipCount.copyWith(color: AppPalette.ink2),
    };

    return MergeSemantics(
      child: Semantics(
        selected: current,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: StaffAddSteps.dot,
              height: StaffAddSteps.dot,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: ahead ? null : AppPalette.accent,
                shape: BoxShape.circle,
                border: ahead
                    ? Border.all(color: AppPalette.lineStrong, width: 1.5)
                    : null,
              ),
              child: state == _StepState.done
                  ? const AzIcon(_tick, size: 18, color: AppPalette.surface)
                  : Text(
                      '$number',
                      // The number keeps its size in a dot that keeps its own: it
                      // is the words beside it that grow with the system's text.
                      textScaler: TextScaler.noScaling,
                      style: AppType.tag.copyWith(
                        fontWeight: FontWeight.w700,
                        color: ahead ? AppPalette.ink4 : AppPalette.surface,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Text(label, style: words),
          ],
        ),
      ),
    );
  }
}
