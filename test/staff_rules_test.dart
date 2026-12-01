import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/staff/staff_rules.dart';

/// What the profile of the Nhân sự tab offers, to whom, and what the form of "Sửa"
/// lets through: the rules, with no screen. Each permission mirrors a rule the
/// server enforces in `api/v1/employee_api.py`, and each test names it.

Employee _person(
  int id, {
  String role = 'employee',
  bool active = true,
  String? login = 'someone',
  String? phone = '0901 234 567',
  String? email = 'a@b.vn',
  String? position = 'IT',
  String? team = 'AZ',
  int? group = 3,
  String name = 'Hồ Lê Minh Hoàng',
}) => Employee.fromJson({
  'id': id,
  'employee_code': 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'login_name': login,
  'role': role,
  'status': active ? 'active' : 'inactive',
  'phone': phone,
  'email': email,
  'position': position,
  'team': team,
  'group_id': group,
  'face_enrolled': true,
});

const _admin = StaffCaller(role: Role.admin, id: 1);
const _hr = StaffCaller(role: Role.hr, id: 2);
const _manager = StaffCaller(role: Role.manager, id: 3);
const _employee = StaffCaller(role: Role.employee, id: 4);

void main() {
  group('who may do what to somebody else', () {
    final someone = _person(10);

    test('HR and admin edit, enrol a face and deactivate; nobody else does', () {
      for (final caller in [_admin, _hr]) {
        expect(caller.canEdit(someone), isTrue, reason: '${caller.role}');
        expect(caller.canEnrolFace(someone), isTrue, reason: '${caller.role}');
        expect(caller.canDeactivate(someone), isTrue, reason: '${caller.role}');
      }
      // `MANAGERIAL` is HR and admin. A manager can read everybody but write
      // nothing, and an employee neither.
      for (final caller in [_manager, _employee]) {
        expect(caller.canEdit(someone), isFalse, reason: '${caller.role}');
        expect(caller.canEnrolFace(someone), isFalse, reason: '${caller.role}');
        expect(caller.canDeactivate(someone), isFalse, reason: '${caller.role}');
      }
    });

    test('only an admin may set another person\'s password', () {
      // "only an admin may set another person's password".
      expect(_admin.canResetPassword(someone), isTrue);
      expect(_hr.canResetPassword(someone), isFalse);
      expect(_manager.canResetPassword(someone), isFalse);
    });

    test('a password is not offered for an account that cannot sign in', () {
      // The login name and the password come as a pair; the one route that writes
      // a password cannot write a name, so for a person with none it would fail.
      expect(_admin.canResetPassword(_person(10, login: null)), isFalse);
      expect(_admin.canResetPassword(_person(10, login: '   ')), isFalse);
      // Nor for somebody who has left: they cannot sign in until they are back.
      expect(_admin.canResetPassword(_person(10, active: false)), isFalse);
    });

    test('only an admin may bring somebody back', () {
      final gone = _person(11, active: false);
      expect(_admin.canReactivate(gone), isTrue);
      expect(_hr.canReactivate(gone), isFalse);
      // And there is nothing to bring back for somebody who is still here.
      expect(_admin.canReactivate(someone), isFalse);
    });

    test('a person who has left is not deactivated again or given a face', () {
      final gone = _person(11, active: false);
      expect(_admin.canDeactivate(gone), isFalse);
      expect(_admin.canEnrolFace(gone), isFalse);
      // But their details can still be corrected.
      expect(_admin.canEdit(gone), isTrue);
      expect(_hr.canEdit(gone), isTrue);
    });
  });

  group('the rules about oneself and about admins', () {
    test('nobody deactivates their own account', () {
      // "you cannot deactivate your own account".
      expect(_admin.canDeactivate(_person(1, role: 'admin')), isFalse);
      expect(_hr.canDeactivate(_person(2, role: 'hr')), isFalse);
    });

    test('nobody sets their own password from the profile, an admin included', () {
      // The server would take it (the route lets a caller set their own), but it asks
      // for no old password: one's own is changed on the Settings tab (D123).
      expect(_admin.canResetPassword(_person(1, role: 'admin')), isFalse);
      expect(_hr.canResetPassword(_person(2, role: 'hr')), isFalse);
      // Somebody else's, an admin's included, still: by an admin.
      expect(_admin.canResetPassword(_person(20, role: 'admin')), isTrue);
    });

    test('HR does not deactivate an admin, and an admin does', () {
      // "only an admin may deactivate an admin".
      final boss = _person(20, role: 'admin');
      expect(_hr.canDeactivate(boss), isFalse);
      expect(_admin.canDeactivate(boss), isTrue);
    });

    test('only an admin changes a role, and never their own', () {
      // "only an admin may change a role" and "you cannot change your own role".
      final someone = _person(10);
      expect(_admin.canChangeRole(someone), isTrue);
      expect(_admin.canChangeRole(_person(1, role: 'admin')), isFalse);
      expect(_hr.canChangeRole(someone), isFalse);
      expect(_hr.canChangeRole(_person(2, role: 'hr')), isFalse);
    });

    test('a caller signed out has the least privilege', () {
      const signedOut = StaffCaller(role: Role.employee);
      expect(signedOut.isSelf(_person(1)), isFalse);
      expect(signedOut.canEdit(_person(1)), isFalse);
    });

    test('roles to offer: the admin role only to an admin', () {
      expect(_admin.rolesToOffer, Role.values);
      expect(_hr.rolesToOffer, [Role.employee, Role.manager, Role.hr]);
      expect(_hr.rolesToOffer, isNot(contains(Role.admin)));
    });
  });

  group('whether a person can sign in', () {
    test('a login name says so, and a blank one does not', () {
      expect(staffHasLogin(_person(1, login: 'duongtq')), isTrue);
      expect(staffHasLogin(_person(1, login: null)), isFalse);
      expect(staffHasLogin(_person(1, login: '')), isFalse);
      expect(staffHasLogin(_person(1, login: '  ')), isFalse);
    });
  });

  group('the name', () {
    test('is required and is not made of spaces', () {
      expect(StaffFieldRules.name(''), StaffFieldRules.nameMissing);
      expect(StaffFieldRules.name('    '), StaffFieldRules.nameMissing);
      expect(StaffFieldRules.name('Hồ Lê Minh Hoàng'), isNull);
    });

    test('is no longer than the column that holds it', () {
      expect(StaffFieldRules.name('a' * 100), isNull);
      expect(StaffFieldRules.name('a' * 101), StaffFieldRules.nameTooLong);
      // Counted after the spaces round it are taken off.
      expect(StaffFieldRules.name('  ${'a' * 100}  '), isNull);
    });
  });

  group('the phone number', () {
    test('is required', () {
      expect(StaffFieldRules.phone(''), StaffFieldRules.phoneMissing);
      expect(StaffFieldRules.phone('   '), StaffFieldRules.phoneMissing);
    });

    test('takes the ways people write one', () {
      for (final good in [
        '0901234567',
        '0901 234 567',
        '0901.234.567',
        '0901-234-567',
        '+84 901 234 567',
        '(028) 3822 1234',
        '  0901234567  ',
      ]) {
        expect(StaffFieldRules.phone(good), isNull, reason: good);
      }
    });

    test('refuses what is not a number', () {
      for (final bad in [
        'abc',
        '0901 abc 567',
        '09012',
        '12345',
        '++84901234567',
        '0901234567x',
        '#0901234567',
        '09012345678901234567890',
      ]) {
        expect(
          StaffFieldRules.phone(bad),
          StaffFieldRules.phoneInvalid,
          reason: bad,
        );
      }
    });

    test('is no longer than its 20 characters', () {
      // Twenty is a number (fifteen digits and five spaces); twenty-one is more
      // than the column holds, which the database refuses and the server turns
      // into a 500.
      expect('123  456 789 012 345'.length, 20);
      expect(StaffFieldRules.phone('123  456 789 012 345'), isNull);
      expect('123  456  789 012 345'.length, 21);
      expect(
        StaffFieldRules.phone('123  456  789 012 345'),
        StaffFieldRules.phoneInvalid,
      );
    });

    test('has between 8 and 15 digits', () {
      expect(StaffFieldRules.phone('12345678'), isNull);
      expect(StaffFieldRules.phone('123456789012345'), isNull);
      expect(
        StaffFieldRules.phone('1234567890123456'),
        StaffFieldRules.phoneInvalid,
      );
      expect(StaffFieldRules.phone('1234567'), StaffFieldRules.phoneInvalid);
    });
  });

  group('the phone number of the form of a person (decision D83)', () {
    test('somebody who has one must keep one, and is told it cannot be taken away', () {
      final has = _person(10);
      expect(StaffFieldRules.phoneRequiredFor(has), isTrue);
      expect(
        StaffFieldRules.phoneFor('', person: has),
        StaffFieldRules.phoneCleared,
      );
      expect(
        StaffFieldRules.phoneFor('   ', person: has),
        StaffFieldRules.phoneCleared,
      );
      expect(StaffFieldRules.phoneFor('0912 345 678', person: has), isNull);
      expect(
        StaffFieldRules.phoneFor('09x1', person: has),
        StaffFieldRules.phoneInvalid,
      );
    });

    test('somebody who has none may stay without, and what is typed is judged', () {
      for (final none in [null, '', '   ']) {
        final person = _person(11, phone: none);
        expect(StaffFieldRules.phoneRequiredFor(person), isFalse, reason: '<$none>');
        expect(StaffFieldRules.phoneFor('', person: person), isNull);
        expect(StaffFieldRules.phoneFor('   ', person: person), isNull);
        expect(StaffFieldRules.phoneFor('0912 345 678', person: person), isNull);
        expect(
          StaffFieldRules.phoneFor('09x1', person: person),
          StaffFieldRules.phoneInvalid,
        );
        expect(
          StaffFieldRules.phoneFor('12345', person: person),
          StaffFieldRules.phoneInvalid,
        );
        expect(
          StaffFieldRules.phoneFor('1' * 21, person: person),
          StaffFieldRules.phoneInvalid,
        );
      }
    });

    test('somebody who is being added must give one, as the add screen asks', () {
      expect(StaffFieldRules.phoneRequiredFor(null), isTrue);
      expect(StaffFieldRules.phoneFor(''), StaffFieldRules.phoneMissing);
      expect(StaffFieldRules.phoneFor('   '), StaffFieldRules.phoneMissing);
      expect(StaffFieldRules.phoneFor('0912 345 678'), isNull);
      expect(StaffFieldRules.phoneFor('abc'), StaffFieldRules.phoneInvalid);
    });

    test('a number that was taken away and one that was never given are told apart', () {
      expect(StaffFieldRules.phoneCleared, 'Không được để trống số điện thoại.');
      expect(StaffFieldRules.phoneMissing, 'Nhập số điện thoại.');
      expect(
        StaffFieldRules.phone('', cleared: true),
        StaffFieldRules.phoneCleared,
      );
      expect(StaffFieldRules.phone(''), StaffFieldRules.phoneMissing);
      // Not required, an empty box is nothing to say, whatever `cleared` says.
      expect(StaffFieldRules.phone('', required: false), isNull);
      expect(StaffFieldRules.phone('', required: false, cleared: true), isNull);
    });

    test('an empty box on somebody with no number is not a change; a number typed is', () {
      final none = _person(12, phone: null);
      StaffChanges changes(String phone) => StaffChanges.between(
        none,
        fullName: none.fullName,
        phone: phone,
        email: none.email!,
        position: none.position!,
        groupChosen: false,
        groupId: null,
        role: Role.employee,
        roleEditable: false,
      );

      expect(changes('').isEmpty, isTrue);
      expect(changes('   ').isEmpty, isTrue);
      expect(changes(' 0912 345 678 ').phone, '0912 345 678');
      expect(changes(' 0912 345 678 ').fullName, isNull);
    });
  });

  group('a phone number saved in a shape the check refuses (decision D83)', () {
    // The server takes what it is given, so a record can hold what the add screen would
    // refuse: a bracket before the plus, two numbers, too few digits, a letter in it,
    // more characters than the column holds.
    const odd = [
      '(+84) 901234567',
      '0901 234 567 / 0912 345 678',
      '12345',
      '0901 abc 567',
      '09012345678901234567890',
    ];

    test('is left alone while the box is as it was, and is not judged', () {
      for (final saved in odd) {
        final person = _person(10, phone: saved);
        // The check does refuse it, were it typed in.
        expect(
          StaffFieldRules.phone(saved),
          StaffFieldRules.phoneInvalid,
          reason: 'typed in: <$saved>',
        );
        expect(
          StaffFieldRules.phoneFor(saved, person: person),
          isNull,
          reason: 'as saved: <$saved>',
        );
      }
    });

    test('is left alone with spaces round it, as the form shows it without them', () {
      final person = _person(10, phone: '  (+84) 901234567 ');
      expect(StaffFieldRules.phoneFor('(+84) 901234567', person: person), isNull);
      expect(StaffFieldRules.phoneFor('   (+84) 901234567  ', person: person), isNull);
    });

    test('is judged as soon as the box is changed, like any number typed in', () {
      final person = _person(10, phone: '(+84) 901234567');
      expect(
        StaffFieldRules.phoneFor('09x1', person: person),
        StaffFieldRules.phoneInvalid,
      );
      expect(
        StaffFieldRules.phoneFor('(+84) 90123456', person: person),
        StaffFieldRules.phoneInvalid,
      );
      expect(StaffFieldRules.phoneFor('0912 345 678', person: person), isNull);
      expect(StaffFieldRules.phoneFor('+84 912 345 678', person: person), isNull);
    });

    test('is a number the person has, so it cannot be emptied', () {
      final person = _person(10, phone: '(+84) 901234567');
      expect(StaffFieldRules.phoneRequiredFor(person), isTrue);
      expect(
        StaffFieldRules.phoneFor('', person: person),
        StaffFieldRules.phoneCleared,
      );
      expect(
        StaffFieldRules.phoneFor('   ', person: person),
        StaffFieldRules.phoneCleared,
      );
    });

    test('typed over and put back is as it was', () {
      final person = _person(10, phone: '12345');
      expect(
        StaffFieldRules.phoneFor('1234', person: person),
        StaffFieldRules.phoneInvalid,
      );
      expect(StaffFieldRules.phoneFor('12345', person: person), isNull);
    });

    test('is not in what a saved form asks the server for unless it was changed', () {
      final person = _person(10, phone: '(+84) 901234567');
      StaffChanges changes(String phone, {String? name}) => StaffChanges.between(
        person,
        fullName: name ?? person.fullName,
        phone: phone,
        email: person.email!,
        position: person.position!,
        groupChosen: false,
        groupId: null,
        role: Role.employee,
        roleEditable: false,
      );

      final renamed = changes('(+84) 901234567', name: 'Hồ Minh Hoàng');
      expect(renamed.fullName, 'Hồ Minh Hoàng');
      expect(renamed.phone, isNull);
      expect(changes(' (+84) 901234567 ').isEmpty, isTrue);
      expect(changes('0912 345 678').phone, '0912 345 678');
    });

    test('is always judged for somebody who is being added', () {
      expect(
        StaffFieldRules.phoneFor('(+84) 901234567'),
        StaffFieldRules.phoneInvalid,
      );
      expect(StaffFieldRules.phoneFor(''), StaffFieldRules.phoneMissing);
    });

    test('a number that was never saved is not a number to leave alone', () {
      // Nothing saved, and the box has something that is not a number: that is typed
      // in, and is judged.
      final none = _person(11, phone: null);
      expect(
        StaffFieldRules.phoneFor('(+84) 901234567', person: none),
        StaffFieldRules.phoneInvalid,
      );
      expect(StaffFieldRules.phoneFor('', person: none), isNull);
    });
  });

  group('the email', () {
    test('may be left out', () {
      expect(StaffFieldRules.email(''), isNull);
      expect(StaffFieldRules.email('   '), isNull);
    });

    test('is shaped like an address', () {
      expect(StaffFieldRules.email('hoang@example.com'), isNull);
      expect(StaffFieldRules.email('a.b+c@mail.azvision.ai'), isNull);
      expect(StaffFieldRules.email('  hoang@example.com '), isNull);
      for (final bad in [
        'hoang',
        'hoang@',
        '@example.com',
        'hoang@example',
        'hoang example@mail.com',
        'a@b@c.com',
      ]) {
        expect(
          StaffFieldRules.email(bad),
          StaffFieldRules.emailInvalid,
          reason: bad,
        );
      }
    });

    test('is no longer than its column', () {
      final tooLong = '${'a' * 95}@b.com';
      expect(tooLong.length, greaterThan(StaffFieldRules.emailMax));
      expect(StaffFieldRules.email(tooLong), StaffFieldRules.emailTooLong);
    });
  });

  group('the email of the form of a person (decision D83)', () {
    test('an address left as it was is not judged, whatever shape it is in', () {
      // The server stores what it is given, so an address can be in the person's
      // record that the shape check would refuse. Changing their name or their
      // group is no reason to stop at it.
      final odd = _person(10, email: 'hoang');
      expect(StaffFieldRules.email('hoang'), StaffFieldRules.emailInvalid);
      expect(StaffFieldRules.emailFor('hoang', person: odd), isNull);
      expect(StaffFieldRules.emailFor('  hoang  ', person: odd), isNull);
    });

    test('a long address left as it was is not judged either', () {
      final tooLong = '${'a' * 95}@b.com';
      final person = _person(10, email: tooLong);
      expect(StaffFieldRules.emailFor(tooLong, person: person), isNull);
    });

    test('an address that was typed over is judged like any other', () {
      final odd = _person(10, email: 'hoang');
      expect(
        StaffFieldRules.emailFor('hoang@', person: odd),
        StaffFieldRules.emailInvalid,
      );
      expect(StaffFieldRules.emailFor('hoang@example.com', person: odd), isNull);
      // Taking it away is how a person says they have none.
      expect(StaffFieldRules.emailFor('', person: odd), isNull);
    });

    test('somebody with none is judged by what is typed', () {
      final none = _person(10, email: null);
      expect(StaffFieldRules.emailFor('', person: none), isNull);
      expect(StaffFieldRules.emailFor('hoang', person: none), StaffFieldRules.emailInvalid);
      expect(StaffFieldRules.emailFor('hoang@example.com', person: none), isNull);
    });

    test('somebody who is being added is judged by the shape alone', () {
      expect(StaffFieldRules.emailFor(''), isNull);
      expect(StaffFieldRules.emailFor('hoang'), StaffFieldRules.emailInvalid);
      expect(StaffFieldRules.emailFor('hoang@example.com'), isNull);
    });
  });

  group('what a saved form asks the server to change', () {
    final before = _person(10);

    StaffChanges changes({
      String? fullName,
      String? phone,
      String? email,
      String? position,
      bool groupChosen = false,
      int? groupId,
      Role role = Role.employee,
      bool roleEditable = false,
    }) => StaffChanges.between(
      before,
      fullName: fullName ?? before.fullName,
      phone: phone ?? before.phone!,
      email: email ?? before.email!,
      position: position ?? before.position!,
      groupChosen: groupChosen,
      groupId: groupId,
      role: role,
      roleEditable: roleEditable,
    );

    test('a form nobody touched changes nothing', () {
      expect(changes().isEmpty, isTrue);
    });

    test('spaces round a value are not a change', () {
      expect(changes(fullName: '  Hồ Lê Minh Hoàng ').isEmpty, isTrue);
      expect(changes(phone: ' 0901 234 567').isEmpty, isTrue);
    });

    test('each field that differs is sent, trimmed, and only that field', () {
      final phone = changes(phone: ' 0912 345 678 ');
      expect(phone.phone, '0912 345 678');
      expect(phone.fullName, isNull);
      expect(phone.email, isNull);
      expect(phone.position, isNull);
      expect(phone.groupChanged, isFalse);
      expect(phone.role, isNull);

      expect(changes(fullName: 'Hồ Minh Hoàng').fullName, 'Hồ Minh Hoàng');
      expect(changes(email: 'new@b.vn').email, 'new@b.vn');
      expect(changes(position: 'QA').position, 'QA');
    });

    test('a field made blank is sent blank, which clears it', () {
      expect(changes(email: '').email, '');
      expect(changes(position: '  ').position, '');
      // A person with none who is left with none has not changed.
      final nothing = _person(12, email: null, position: null);
      final same = StaffChanges.between(
        nothing,
        fullName: nothing.fullName,
        phone: nothing.phone!,
        email: '',
        position: '',
        groupChosen: false,
        groupId: null,
        role: Role.employee,
        roleEditable: false,
      );
      expect(same.isEmpty, isTrue);
    });

    test('choosing another group is a change, even the choice of none', () {
      // The person is in group 3.
      final group = changes(groupChosen: true, groupId: 2);
      expect(group.isEmpty, isFalse);
      expect(group.groupChanged, isTrue);
      expect(group.groupId, 2);

      final none = changes(groupChosen: true, groupId: null);
      expect(none.isEmpty, isFalse);
      expect(none.groupChanged, isTrue);
      expect(none.groupId, isNull);
    });

    test('choosing the group the person is in again is not a change (decision D83)', () {
      final same = changes(groupChosen: true, groupId: 3);
      expect(same.groupChanged, isFalse);
      expect(same.isEmpty, isTrue);
      // The default group is a group like another once somebody is in it.
      final inDefault = _person(13, group: 1, team: 'Default');
      final again = StaffChanges.between(
        inDefault,
        fullName: inDefault.fullName,
        phone: inDefault.phone!,
        email: inDefault.email!,
        position: inDefault.position!,
        groupChosen: true,
        groupId: 1,
        role: Role.employee,
        roleEditable: false,
      );
      expect(again.isEmpty, isTrue);
    });

    test('a group that is not chosen is left alone, whatever the box holds', () {
      expect(changes(groupChosen: false, groupId: 2).groupChanged, isFalse);
      expect(changes(groupChosen: false, groupId: null).isEmpty, isTrue);
    });

    test('none chosen again for somebody with no group is not a change', () {
      final nobody = _person(14, group: null, team: null);
      StaffChanges between({required bool chosen}) => StaffChanges.between(
        nobody,
        fullName: nobody.fullName,
        phone: nobody.phone!,
        email: nobody.email!,
        position: nobody.position!,
        groupChosen: chosen,
        groupId: null,
        role: Role.employee,
        roleEditable: false,
      );
      expect(between(chosen: true).isEmpty, isTrue);
      expect(between(chosen: false).isEmpty, isTrue);
    });

    test('none chosen for a row with a team name and no group takes the name off', () {
      // An old row can name a team that no group stands behind. Its box shows the
      // name, and choosing none is the way to take it off.
      final old = _person(15, group: null, team: 'Kinh doanh');
      final taken = StaffChanges.between(
        old,
        fullName: old.fullName,
        phone: old.phone!,
        email: old.email!,
        position: old.position!,
        groupChosen: true,
        groupId: null,
        role: Role.employee,
        roleEditable: false,
      );
      expect(taken.groupChanged, isTrue);
      expect(taken.groupId, isNull);
    });

    test('a role is a change only when the box was offered', () {
      expect(changes(role: Role.hr).role, isNull);
      expect(changes(role: Role.hr, roleEditable: true).role, Role.hr);
      // Offered and left as it was.
      expect(changes(roleEditable: true).role, isNull);
    });
  });

  group('what is said about a request that failed', () {
    test('the server\'s own words, in Vietnamese', () {
      const refused = ApiException(
        'only an admin may set another person\'s password',
        statusCode: 403,
      );
      expect(
        staffErrorText(refused),
        'Chỉ quản trị viên mới được đặt lại mật khẩu của người khác.',
      );
    });

    test('a failure the server did not foresee is told as that', () {
      const broken = ApiException('internal server error', statusCode: 500);
      expect(staffErrorText(broken), 'Máy chủ gặp lỗi.');
      const bad = ApiException('bad gateway', statusCode: 502);
      expect(staffErrorText(bad), 'Máy chủ gặp lỗi.');
    });

    test('a refusal of the request itself keeps its words', () {
      const missing = ApiException('not found', statusCode: 404);
      expect(staffErrorText(missing), 'Không tìm thấy.');
    });
  });
}
