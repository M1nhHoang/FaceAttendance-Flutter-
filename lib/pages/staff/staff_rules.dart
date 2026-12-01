import '../../api/api_exception.dart';
import '../../api/models/employee.dart';
import '../../api/models/enums.dart';
import 'staff_roster.dart' show staffTeam;

// Nothing in this file touches Flutter or the session, so that the rules can be
// run on their own (the signed-in person is `staffCaller` in `staff_session.dart`).

/// What to say about a request that failed: the server's own words, in Vietnamese,
/// except an answer that says nothing a person can use. The server answers an
/// error it did not foresee with "internal server error" and a 500, and that is
/// told as what it is.
String staffErrorText(ApiException error) {
  final status = error.statusCode;
  if (status != null && status >= 500) return 'Máy chủ gặp lỗi.';
  return error.message;
}

/// Who is signed in, as far as the buttons of the Nhân sự pages are concerned, and
/// what that person may do to somebody else.
///
/// Every rule here mirrors one the server enforces (`api/v1/employee_api.py`), so
/// that a button is not offered that the server would only refuse. The server
/// decides; these only keep a screen from inviting a refusal. A person whose role
/// changes while the app is open is read afresh each time a profile is built.
///
/// What the server decides, for the record, because it is not the symmetry one
/// would guess:
///
/// * HR and admin may edit a profile, enrol a face and deactivate somebody
///   (`MANAGERIAL`). Only an admin may change a role, reactivate an account or set
///   another person's password. Nobody may change their own role or deactivate
///   their own account, and only an admin may deactivate an admin.
/// * A person with no login name cannot be given a password: the two columns come
///   as a pair (`ck_employees_credential_pair`), and the one route that writes a
///   password cannot write a login name.
class StaffCaller {
  const StaffCaller({required this.role, this.id});

  final Role role;

  /// The caller's own employee id, or null when nobody is signed in.
  final int? id;

  bool get isAdmin => role.isAdmin;

  /// HR or admin: the two roles the write routes of `/employees` are open to.
  bool get canManage => role.canManage;

  bool isSelf(Employee target) => id != null && target.id == id;

  /// `PATCH /employees/<id>`: the details of anybody, a person who has left
  /// included.
  bool canEdit(Employee target) => canManage;

  /// The role box of the edit form. `PATCH` refuses a role from anybody but an
  /// admin, and refuses anyone's own.
  bool canChangeRole(Employee target) => isAdmin && !isSelf(target);

  /// `POST /employees/<id>/face`. A person who has left has no face rows and
  /// cannot be recognised until they are brought back, so there is nothing to
  /// enrol.
  bool canEnrolFace(Employee target) => canManage && target.isActive;

  /// `PATCH /employees/<id>` with a password, which only an admin may send for
  /// somebody else, to an account that can sign in at all.
  ///
  /// Not on one's own profile, an admin's included (decision of the main session,
  /// 2026-11-27; D123): the server would take it, but it asks for no old password, and
  /// a person changes their own on the Settings tab ("Đổi mật khẩu", which does ask).
  /// It also keeps the remembered sign-in from holding a password that no longer works.
  bool canResetPassword(Employee target) =>
      isAdmin && !isSelf(target) && target.isActive && staffHasLogin(target);

  /// `DELETE /employees/<id>`: not one's own account, and an admin's only by an
  /// admin.
  bool canDeactivate(Employee target) =>
      canManage &&
      target.isActive &&
      !isSelf(target) &&
      (target.role != Role.admin || isAdmin);

  /// `POST /employees/<id>/reactivate`: an admin only.
  bool canReactivate(Employee target) => isAdmin && !target.isActive;

  /// The roles the role box offers. Every one of them to an admin, who is the
  /// only one the box is shown to when editing, and, when somebody is being
  /// added, to HR as well except the admin role itself (`POST /employees` refuses
  /// an admin made by anybody else).
  List<Role> get rolesToOffer => [
    for (final role in Role.values)
      if (role != Role.admin || isAdmin) role,
  ];

  @override
  bool operator ==(Object other) =>
      other is StaffCaller && other.role == role && other.id == id;

  @override
  int get hashCode => Object.hash(role, id);
}

/// Whether the person can sign in to the app: they have a login name. The server
/// keeps the name and the password together or not at all, so one says the other.
bool staffHasLogin(Employee employee) =>
    (employee.loginName ?? '').trim().isNotEmpty;

/// The rules a person's details have to meet before they are sent, in the words the
/// screen says them: short, plain, with a full stop (decision rule 3.2.6).
///
/// The server checks almost none of it. `PATCH /employees/<id>` stores what it is
/// given, so a phone number longer than its 20-character column is not refused but
/// fails in the database and comes back as a 500, and a name made of spaces is
/// saved. The limits are the columns' own (`models/employee.py`); the rest keeps
/// out what is plainly not a phone number or an address.
abstract final class StaffFieldRules {
  static const int nameMax = 100;
  static const int phoneMax = 20;
  static const int emailMax = 100;

  static const String nameMissing = 'Nhập họ tên.';
  static const String nameTooLong = 'Họ tên quá dài.';
  static const String phoneMissing = 'Nhập số điện thoại.';
  static const String phoneCleared = 'Không được để trống số điện thoại.';
  static const String phoneInvalid = 'Số điện thoại không hợp lệ.';
  static const String emailInvalid = 'Email không hợp lệ.';
  static const String emailTooLong = 'Email quá dài.';

  /// Digits and the few marks people write between them, from a leading plus or
  /// bracket: "0901 234 567", "+84 901 234 567", "(028) 3822 1234", "0901.234.567".
  static final RegExp _phoneShape = RegExp(r'^[+(]?[0-9][0-9 ().\-]*$');

  /// One address: something, an at sign, something, a dot, something. Not a
  /// check that the mailbox exists, only that what was typed is shaped like one.
  static final RegExp _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// The fewest and the most digits a number can have: the shortest a person
  /// types for a landline with no area code, and the longest an international
  /// number is allowed to be.
  static const int _phoneDigitsMin = 8;
  static const int _phoneDigitsMax = 15;

  static String? name(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return nameMissing;
    if (text.length > nameMax) return nameTooLong;
    return null;
  }

  /// A phone number as the add screen asks for one: it has to be there, and it has to
  /// be shaped like a number. With [required] false an empty box is fine, and a box
  /// with something in it is judged the same way. [cleared] says that the box held a
  /// number when the form opened and has been emptied, which is told as that and not
  /// as a box nobody filled in.
  static String? phone(
    String raw, {
    bool required = true,
    bool cleared = false,
  }) {
    final text = raw.trim();
    if (text.isEmpty) {
      if (!required) return null;
      return cleared ? phoneCleared : phoneMissing;
    }
    if (text.length > phoneMax || !_phoneShape.hasMatch(text)) {
      return phoneInvalid;
    }
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '').length;
    if (digits < _phoneDigitsMin || digits > _phoneDigitsMax) {
      return phoneInvalid;
    }
    return null;
  }

  /// Whether the phone box of the form is a required one for [person]: always for
  /// somebody being added ([person] null), and, for somebody being edited, only if
  /// they have a number now (decision D83). A profile with no number stays editable
  /// without one, since the server never required it of people who were added
  /// before it did; a number that is there cannot be taken away, and one that is
  /// typed in has to be a number.
  static bool phoneRequiredFor(Employee? person) =>
      person == null || _hasNumber(person);

  /// The phone box of the form of [person], judged by [phoneRequiredFor], and only
  /// when it holds something other than what the person has now (decision D83). A
  /// number that was saved in a shape this check does not like (the server took it as
  /// it came: "(+84) 901234567") is no reason to refuse the change of a name or a
  /// group, which are what the person came to make, and it is not sent again. A box
  /// that was changed is judged like the add screen's: what it says when it is empty
  /// depends on whether it held a number to begin with, and one that is typed in has to
  /// be a number. Somebody being added ([person] null) is always judged.
  static String? phoneFor(String raw, {Employee? person}) {
    if (person != null && raw.trim() == (person.phone ?? '').trim()) return null;
    return phone(
      raw,
      required: phoneRequiredFor(person),
      cleared: person != null && _hasNumber(person),
    );
  }

  static bool _hasNumber(Employee person) =>
      (person.phone ?? '').trim().isNotEmpty;

  /// The email is optional: a blank one is fine, and is how a person says they
  /// have none.
  static String? email(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (text.length > emailMax) return emailTooLong;
    if (!_emailShape.hasMatch(text)) return emailInvalid;
    return null;
  }

  /// The email box of the form of [person] (null when somebody is being added): judged
  /// by [email] only when it holds something other than what the person has now. An
  /// address that was saved in a shape this check does not like (the server took it
  /// as it came) is no reason to refuse the change of a name or a group, which are
  /// what the person came to make; one that is typed in is judged like any other.
  static String? emailFor(String raw, {Employee? person}) {
    if (person != null && raw.trim() == (person.email ?? '').trim()) return null;
    return email(raw);
  }
}

/// What a saved edit asks the server to change: only what is different from the
/// person as the roster holds them. `PATCH` takes whatever fields it is sent, so
/// a field that was not touched is left out and cannot be overwritten with a
/// stale value, and a form that changed nothing sends nothing.
class StaffChanges {
  const StaffChanges({
    this.fullName,
    this.phone,
    this.email,
    this.position,
    this.groupChanged = false,
    this.groupId,
    this.role,
  });

  /// The new value, trimmed, or null when it is as it was. An empty string is a
  /// value: it clears the field.
  final String? fullName;
  final String? phone;
  final String? email;
  final String? position;

  /// Whether `group_id` is to be sent: the person chose a group in the box and it is
  /// not the one they already had. The choice of none counts ([groupId] null): it
  /// is `group_id: null`, which also writes the team name from the group again on the
  /// server.
  final bool groupChanged;
  final int? groupId;

  /// The new role, or null when it is as it was.
  final Role? role;

  bool get isEmpty =>
      fullName == null &&
      phone == null &&
      email == null &&
      position == null &&
      !groupChanged &&
      role == null;

  /// The changes from [before] to what the form holds. [groupChosen] is whether a
  /// group was chosen in the box at all.
  factory StaffChanges.between(
    Employee before, {
    required String fullName,
    required String phone,
    required String email,
    required String position,
    required bool groupChosen,
    required int? groupId,
    required Role role,
    required bool roleEditable,
  }) {
    String? differs(String now, String? was) {
      final next = now.trim();
      return next == (was ?? '').trim() ? null : next;
    }

    // The same group chosen again is not a change (decision D83). The same
    // absence of one is not either, unless the row has a team name with no group
    // under it, as an old row can: choosing none then is how it is taken off.
    final sameGroup =
        groupId == before.groupId && (groupId != null || staffTeam(before) == null);

    return StaffChanges(
      fullName: differs(fullName, before.fullName),
      phone: differs(phone, before.phone),
      email: differs(email, before.email),
      position: differs(position, before.position),
      groupChanged: groupChosen && !sameGroup,
      groupId: groupId,
      role: roleEditable && role != before.role ? role : null,
    );
  }
}
