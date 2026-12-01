import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'staff_roster.dart';
import 'staff_rules.dart';

/// The boxes of the form that describes a person: what the edit screen of the
/// Nhân sự profile (slice S8) is made of, and what the add screen (slice S9) is to
/// be made of too, so the two ask the same things in the same way (decisions D11
/// and D87).
///
/// Three parts, kept apart so that each screen takes what it needs:
///
/// * [StaffFormController] holds what has been typed and chosen, the errors
///   against it, and how to check it.
/// * [StaffInfoCard] and [StaffOrgCard] draw the two cards of the boards,
///   "Thông tin" and "Tổ chức", from a controller. They hold no state of their own.
/// * [pickStaffChoice] opens the list a select box shows: a sheet on a phone and a
///   dialog on a tablet, as every choice of the redesign is.
///
/// The card of the switch "Cho phép đăng nhập trên ứng dụng" and its two boxes
/// (decision D10) are slice S9's: a person who is only being edited cannot be given
/// or refused a login by the server (see the profile's account card).

/// A box of the form that is typed in, to name which one an error is about. The
/// position, the group and the role are chosen from a list and cannot be wrong.
enum StaffField { fullName, phone, email }

/// What is typed and chosen in the form of a person's details, and the errors
/// against it.
///
/// Given a person it starts from them, and says what is different afterwards
/// ([changes]); given none (the add screen) it starts empty. It is a
/// [ChangeNotifier] for the parts the cards draw from it that are not text boxes:
/// the errors, the position, the group and the role. What is typed lives in the text
/// controllers and does not notify.
///
/// [positions] are the positions to choose from, which the page that opens the form
/// takes from the roster it holds (see [staffPositionsInUse]): the server has no
/// list of positions to ask for. The add screen gives them too.
class StaffFormController extends ChangeNotifier {
  StaffFormController({Employee? employee, List<String> positions = const []})
    : _person = employee,
      _positions = positions,
      fullName = TextEditingController(text: employee?.fullName ?? ''),
      phone = TextEditingController(text: employee?.phone?.trim() ?? ''),
      email = TextEditingController(text: employee?.email?.trim() ?? ''),
      position = employee?.position?.trim() ?? '',
      groupId = employee?.groupId,
      groupName = employee == null ? null : staffTeam(employee),
      role = employee?.role ?? Role.employee;

  /// Who is being edited, or null when somebody is being added.
  final Employee? _person;

  final List<String> _positions;

  final TextEditingController fullName;
  final TextEditingController phone;
  final TextEditingController email;

  /// The position chosen, or the empty string for none.
  String position;

  /// Whether the phone box has to hold a number: always when somebody is being
  /// added, and when somebody is being edited only if they have one now (decision
  /// D83). The star on the box says so.
  bool get phoneRequired => StaffFieldRules.phoneRequiredFor(_person);

  /// What the position box lists: the positions of the roster and, first, the one the
  /// person being edited holds now when the roster does not have it (somebody who
  /// has left, or an admin, is not counted in it), as the web editor does, so that
  /// the box can show what the person has (decision D88).
  List<String> get positionChoices {
    final own = _person?.position?.trim() ?? '';
    return [if (own.isNotEmpty && !_positions.contains(own)) own, ..._positions];
  }

  /// The group chosen, or null for none. The roster row carries the id as well as
  /// the name, and the name is what the box shows until another is chosen.
  int? groupId;
  String? groupName;

  /// Whether a group was chosen in the box. Until it is, the group is not sent:
  /// a form nobody touched must not move a person onto the default policy.
  bool groupChosen = false;

  Role role;

  String? fullNameError;
  String? phoneError;
  String? emailError;

  Future<List<WorkGroup>>? _groups;

  /// The groups a person can be put in, read once: every one the server has, as the
  /// web editor lists them, the default group last (decision D90). A read that failed
  /// is forgotten, so that asking again reads again.
  Future<List<WorkGroup>> groups() => _groups ??= _readGroups();

  Future<List<WorkGroup>> _readGroups() async {
    try {
      final all = await Api.policies.groups();
      // The server lists them by name; the default group goes to the end.
      return [
        for (final group in all)
          if (!group.isDefault) group,
        for (final group in all)
          if (group.isDefault) group,
      ];
    } catch (_) {
      _groups = null;
      rethrow;
    }
  }

  /// Check every box and draw the errors. True when nothing is wrong.
  bool validate() {
    fullNameError = StaffFieldRules.name(fullName.text);
    phoneError = StaffFieldRules.phoneFor(phone.text, person: _person);
    emailError = StaffFieldRules.emailFor(email.text, person: _person);
    notifyListeners();
    return fullNameError == null && phoneError == null && emailError == null;
  }

  /// The person has typed in [field]: the complaint about it was about what it was.
  void clearError(StaffField field) {
    final had = switch (field) {
      StaffField.fullName => fullNameError,
      StaffField.phone => phoneError,
      StaffField.email => emailError,
    };
    if (had == null) return;
    switch (field) {
      case StaffField.fullName:
        fullNameError = null;
      case StaffField.phone:
        phoneError = null;
      case StaffField.email:
        emailError = null;
    }
    notifyListeners();
  }

  void choosePosition(String chosen) {
    position = chosen;
    notifyListeners();
  }

  void chooseGroup(int? id, String? name) {
    groupId = id;
    groupName = name;
    groupChosen = true;
    notifyListeners();
  }

  void chooseRole(Role chosen) {
    role = chosen;
    notifyListeners();
  }

  /// What differs from [before]. [roleEditable] is whether the role box was
  /// offered: a role that could not be chosen is not a change.
  StaffChanges changes(Employee before, {required bool roleEditable}) =>
      StaffChanges.between(
        before,
        fullName: fullName.text,
        phone: phone.text,
        email: email.text,
        position: position,
        groupChosen: groupChosen,
        groupId: groupId,
        role: role,
        roleEditable: roleEditable,
      );

  @override
  void dispose() {
    fullName.dispose();
    phone.dispose();
    email.dispose();
    super.dispose();
  }
}

/// A card of the form: a title and the boxes under it, 12 apart, as boards 16 and
/// 19 draw it (14 above, 16 at the sides and below).
class _FormCard extends StatelessWidget {
  const _FormCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AzCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(title, style: AppType.cardTitle),
          ...children,
        ],
      ),
    );
  }
}

/// Two boxes side by side when there is room ([wide]: the tablet's dialog), one
/// above the other when there is not.
Widget _pair(bool wide, Widget first, Widget second) {
  if (!wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [first, second],
    );
  }
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Expanded(child: first),
      Expanded(child: second),
    ],
  );
}

/// The card "Thông tin": name, phone and email. The name is required, and so is the
/// phone, which the red star says, except for somebody who is being edited and has
/// no number: the star is then left off and the box may stay empty (decision D83).
/// The email is the one a person may not have.
class StaffInfoCard extends StatelessWidget {
  const StaffInfoCard({
    super.key,
    required this.form,
    this.wide = false,
    this.enabled = true,
  });

  final StaffFormController form;

  /// Phone and email side by side: the dialog of a tablet.
  final bool wide;

  /// False while the form is being sent.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => _FormCard(
        title: 'Thông tin',
        children: [
          AzTextBox(
            label: 'Họ tên',
            required: true,
            icon: AzIcons.user,
            controller: form.fullName,
            enabled: enabled,
            errorText: form.fullNameError,
            textInputAction: TextInputAction.next,
            onChanged: (_) => form.clearError(StaffField.fullName),
          ),
          _pair(
            wide,
            AzTextBox(
              label: 'Số điện thoại',
              required: form.phoneRequired,
              icon: AzIcons.phone,
              controller: form.phone,
              enabled: enabled,
              errorText: form.phoneError,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              onChanged: (_) => form.clearError(StaffField.phone),
            ),
            AzTextBox(
              label: 'Email',
              icon: AzIcons.mail,
              controller: form.email,
              enabled: enabled,
              errorText: form.emailError,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              onChanged: (_) => form.clearError(StaffField.email),
            ),
          ),
        ],
      ),
    );
  }
}

/// The card "Tổ chức": position, group and role.
///
/// The three are boxes that open a list, as boards 16 and 19 draw them. The position
/// box says "Chọn chức vụ" while there is none, and lists the positions the roster
/// holds, with "Chưa có chức vụ" above them to take it off; nothing can be typed in
/// it, as in the web editor (decision D88). The group box lists every group the
/// server has, and "Chưa phân nhóm" above them. The role box lists the roles the server
/// knows, when [roles] is given: the role is left out altogether when the person
/// looking may not change it (null), because a box that cannot be used and cannot say
/// why is worse than none.
class StaffOrgCard extends StatelessWidget {
  const StaffOrgCard({
    super.key,
    required this.form,
    this.roles,
    this.wide = false,
    this.enabled = true,
  });

  final StaffFormController form;

  /// The roles to list in the role box, or null for no role box.
  final List<Role>? roles;

  /// Position and group side by side: the dialog of a tablet.
  final bool wide;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => _FormCard(
        title: 'Tổ chức',
        children: [
          _pair(
            wide,
            AzSelectBox(
              label: 'Chức vụ',
              icon: AzIcons.briefcase,
              value: form.position.isEmpty ? null : form.position,
              hint: 'Chọn chức vụ',
              onTap: enabled ? () => _choosePosition(context) : null,
            ),
            AzSelectBox(
              label: 'Nhóm',
              icon: AzIcons.users,
              value: form.groupName ?? StaffRoster.ungroupedLabel,
              onTap: enabled ? () => _chooseGroup(context) : null,
            ),
          ),
          if (roles != null)
            AzSelectBox(
              label: 'Vai trò',
              icon: AzIcons.shield,
              value: form.role.label,
              onTap: enabled ? () => _chooseRole(context) : null,
            ),
        ],
      ),
    );
  }

  Future<void> _choosePosition(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final choice = await pickStaffChoice<String>(
      context,
      title: 'Chức vụ',
      selected: form.position,
      load: () async => [
        const StaffChoice<String>('', 'Chưa có chức vụ'),
        for (final position in form.positionChoices)
          StaffChoice<String>(position, position),
      ],
    );
    if (choice != null) form.choosePosition(choice.value);
  }

  Future<void> _chooseGroup(BuildContext context) async {
    // Closing the keyboard first: a list opened over it is hidden by it.
    FocusScope.of(context).unfocus();
    final choice = await pickStaffChoice<int?>(
      context,
      title: 'Nhóm',
      selected: form.groupId,
      load: () async => [
        const StaffChoice<int?>(null, StaffRoster.ungroupedLabel),
        for (final group in await form.groups())
          StaffChoice<int?>(group.id, group.name),
      ],
    );
    if (choice == null) return;
    form.chooseGroup(choice.value, choice.value == null ? null : choice.label);
  }

  Future<void> _chooseRole(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final choice = await pickStaffChoice<Role>(
      context,
      title: 'Vai trò',
      selected: form.role,
      load: () async => [
        for (final role in roles ?? const <Role>[])
          StaffChoice<Role>(role, role.label),
      ],
    );
    if (choice != null) form.chooseRole(choice.value);
  }
}

/// One thing a select box can be set to: the value it stands for and the words it
/// says.
@immutable
class StaffChoice<T> {
  const StaffChoice(this.value, this.label);

  final T value;
  final String label;
}

/// Opens the list behind a select box and answers with the choice, or null when it
/// is closed with none.
///
/// [load] makes the choices and may take a moment (the groups are read from the
/// server): the list shows a spinner until they are in, and a failure with a way to
/// ask again. [selected] is the value the box is set to now, which the list marks.
/// The answer is a [StaffChoice] and not the value, because "no group" is a value
/// that is null and a closed list must be told apart from it.
Future<StaffChoice<T>?> pickStaffChoice<T>(
  BuildContext context, {
  required String title,
  required Future<List<StaffChoice<T>>> Function() load,
  required T? selected,
}) {
  return showAzSheetOrDialog<StaffChoice<T>>(
    context: context,
    dialogWidth: 360,
    sheet: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(title, style: AppType.detailTitle),
        StaffChoicePanel<T>(
          load: load,
          selected: selected,
          onPick: (choice) => Navigator.of(context).pop(choice),
        ),
      ],
    ),
    dialog: (context) => AzDialogFrame(
      title: title,
      body: StaffChoicePanel<T>(
        load: load,
        selected: selected,
        onPick: (choice) => Navigator.of(context).pop(choice),
      ),
    ),
  );
}

/// The rows of a list of choices, with the chosen one marked, and the states it
/// goes through while the rows are being made.
class StaffChoicePanel<T> extends StatefulWidget {
  const StaffChoicePanel({
    super.key,
    required this.load,
    required this.selected,
    required this.onPick,
  });

  final Future<List<StaffChoice<T>>> Function() load;
  final T? selected;
  final ValueChanged<StaffChoice<T>> onPick;

  @override
  State<StaffChoicePanel<T>> createState() => _StaffChoicePanelState<T>();
}

class _StaffChoicePanelState<T> extends State<StaffChoicePanel<T>> {
  late Future<List<StaffChoice<T>>> _choices = widget.load();

  void _again() {
    // A block, not `=>`: an arrow would hand `setState` the future it just made, and
    // `setState` refuses a callback that returns one (and, refusing, does not redraw:
    // the button seemed to do nothing).
    setState(() {
      _choices = widget.load();
    });
    // The builder listens to the new future only when the next frame is built. A server
    // that fails at once (no network) can answer before then, and an error nobody was
    // listening to is reported as unhandled. The builder still gets it when it listens.
    _choices.ignore();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<StaffChoice<T>>>(
      future: _choices,
      builder: (context, snapshot) {
        // Not done comes first, before an error: asked again, the snapshot of a
        // new future still holds the old error until the new answer is in, and
        // the list would go on showing it with a button that seemed to do nothing.
        final choices = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const _ChoicesWaiting();
        }
        if (snapshot.hasError || choices == null) {
          final error = snapshot.error;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  error is ApiException
                      ? staffErrorText(error)
                      : 'Không đọc được dữ liệu từ máy chủ.',
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: AppPalette.ink3),
                ),
                AzActionButton(
                  label: 'Thử lại',
                  icon: AzIcons.refresh,
                  onPressed: _again,
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, choice) in choices.indexed)
              _ChoiceRow(
                label: choice.label,
                first: index == 0,
                chosen: choice.value == widget.selected,
                onTap: () => widget.onPick(choice),
              ),
          ],
        );
      },
    );
  }
}

/// The spinner of a list whose rows are still being made.
class _ChoicesWaiting extends StatelessWidget {
  const _ChoicesWaiting();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: AppPalette.accent,
          ),
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.first,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool first;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? AppPalette.accentTint : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: chosen ? AppType.bodyStrong : AppType.field,
                  ),
                ),
                if (chosen) ...[
                  const SizedBox(width: 12),
                  const AzIcon(
                    AzIcons.checkCircle,
                    size: 20,
                    color: AppPalette.accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
