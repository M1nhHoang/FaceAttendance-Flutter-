import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/settings_page.dart';
import 'package:flutter_application_1/pages/staff/staff_controls.dart';
import 'package:flutter_application_1/pages/staff/staff_editor.dart';
import 'package:flutter_application_1/pages/staff/staff_form.dart';
import 'package:flutter_application_1/pages/staff/staff_question.dart';
import 'package:flutter_application_1/pages/staff/staff_rules.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// The form of "Sửa" (decisions D83, D88, D89, D90): a dialog on a tablet and a page
/// on a phone, the same two cards in both, what is checked before anything is sent,
/// what is sent, what is asked when it is closed with changes in it, and what is said
/// when the server refuses.

const _admin = StaffCaller(role: Role.admin, id: 14);
const _hr = StaffCaller(role: Role.hr, id: 3);

/// What the position box lists: the positions the roster holds, as the page that
/// opens the form takes them from it.
const _positions = ['BIM', 'IT', 'Kế toán', 'QA'];

Map<String, dynamic> _hoang() => staffRow(
  2,
  'Hồ Lê Minh Hoàng',
  position: 'IT',
  team: 'AZ',
  groupId: 3,
  phone: '0901 234 567',
  email: 'hoang@example.com',
  login: 'hoanghlm',
);

Map<String, dynamic> _boss() => staffRow(
  14,
  'Administrator 1',
  code: 'ADMIN',
  role: 'admin',
  phone: '0900 000 000',
  email: 'admin@azvision.ai',
);

/// A person who was added before a phone number was asked for: the profile has none.
Map<String, dynamic> _noNumber() => staffRow(
  21,
  'Người Không Số',
  position: 'IT',
  team: 'AZ',
  groupId: 3,
  phone: null,
  email: 'khongso@example.com',
  login: 'khongso',
);

Employee _employee(Map<String, dynamic> row) => Employee.fromJson(row);

/// A button that opens the form and keeps what it answered: the person as the server
/// answered the save, or null.
class _Opener extends StatelessWidget {
  const _Opener({
    required this.employee,
    required this.caller,
    required this.onAnswer,
  });

  final Employee employee;
  final StaffCaller caller;
  final void Function(Employee? saved) onAnswer;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: () async {
          onAnswer(
            await showStaffEdit(
              context,
              employee,
              caller: caller,
              positions: _positions,
            ),
          );
        },
        child: const Text('Mở'),
      ),
    );
  }
}

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AzTextBox && w.label == label),
  matching: find.byType(TextField),
);

Finder _select(String label) =>
    find.byWidgetPredicate((w) => w is AzSelectBox && w.label == label);

String _typed(WidgetTester tester, String label) =>
    tester.widget<TextField>(_box(label)).controller!.text;

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_box(label), text);
  await tester.pump();
}

/// What the list of a select box says, in the panel of its rows and not in the box
/// behind it that says the value it holds.
Finder _row(String text) => find.descendant(
  of: find.byWidgetPredicate((w) => w is StaffChoicePanel),
  matching: find.text(text),
);

/// Opens the position box and chooses [position] from the list.
Future<void> _choosePosition(WidgetTester tester, String position) async {
  await tester.tap(_select('Chức vụ'));
  await tester.pumpAndSettle();
  await tester.tap(_row(position));
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<AzActionButton>(_button(label)).onPressed != null;

/// The value a select box shows, which is null while it shows its hint.
String? _value(WidgetTester tester, String label) =>
    tester.widget<AzSelectBox>(_select(label)).value;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  late StaffFakeServer server;
  useStaffServer(
    () => StaffFakeServer([_hoang(), _boss(), _noNumber()]),
    onMade: (made) => server = made,
  );

  /// Opens the form of [row] in a window of [size]. [answers] gets whether each time
  /// it closed it had saved, and [people] gets the person it answered, or null.
  Future<void> open(
    WidgetTester tester,
    Map<String, dynamic> row, {
    StaffCaller caller = _admin,
    Size size = tabletUpright,
    List<bool>? answers,
    List<Employee?>? people,
  }) async {
    setWindow(tester, size);
    await tester.pumpWidget(
      staffApp(
        _Opener(
          employee: _employee(row),
          caller: caller,
          onAnswer: (saved) {
            answers?.add(saved != null);
            people?.add(saved);
          },
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  group('on a tablet it is a dialog', () {
    testWidgets('with the title, the person, the two cards and the buttons', (
      tester,
    ) async {
      await open(tester, _hoang());

      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(find.text('Sửa thông tin'), findsOneWidget);
      // Under the title: whose profile it is.
      expect(find.text('Hồ Lê Minh Hoàng'), findsWidgets);
      expect(find.text('Thông tin'), findsOneWidget);
      expect(find.text('Tổ chức'), findsOneWidget);
      // The labels are rich text, and the two that are required end in the red star.
      for (final label in [
        'Họ tên *',
        'Số điện thoại *',
        'Email',
        'Chức vụ',
        'Nhóm',
      ]) {
        expect(
          find.text(label, findRichText: true),
          findsOneWidget,
          reason: label,
        );
      }
      expect(_button('Huỷ'), findsOneWidget);
      expect(_button('Lưu'), findsOneWidget);
      // There is no page behind a dialog to go back from.
      expect(find.byType(AzBackHeader), findsNothing);
    });

    testWidgets('it starts from the person', (tester) async {
      await open(tester, _hoang());

      expect(_typed(tester, 'Họ tên'), 'Hồ Lê Minh Hoàng');
      expect(_typed(tester, 'Số điện thoại'), '0901 234 567');
      expect(_typed(tester, 'Email'), 'hoang@example.com');
      // The position and the group are boxes that open a list, and say what the
      // person has.
      expect(_value(tester, 'Chức vụ'), 'IT');
      expect(_value(tester, 'Nhóm'), 'AZ');
    });

    testWidgets('the position is a box that is chosen from and not typed in (D88)', (
      tester,
    ) async {
      await open(tester, _hoang());

      expect(_select('Chức vụ'), findsOneWidget);
      expect(_box('Chức vụ'), findsNothing);
      expect(
        tester.widget<AzSelectBox>(_select('Chức vụ')).hint,
        'Chọn chức vụ',
      );
    });

    testWidgets('a person with no position has the hint where it would be', (
      tester,
    ) async {
      await open(tester, staffRow(20, 'Người Mới', phone: '0901 234 567'));

      expect(_value(tester, 'Chức vụ'), isNull);
      expect(find.text('Chọn chức vụ'), findsOneWidget);
    });

    testWidgets('the phone and the email stand side by side, as in the board', (
      tester,
    ) async {
      await open(tester, _hoang());

      final phone = tester.getTopLeft(_box('Số điện thoại'));
      final email = tester.getTopLeft(_box('Email'));
      expect(email.dy, phone.dy);
      expect(email.dx, greaterThan(phone.dx));
      // The name has the whole width above them.
      expect(
        tester.getSize(_box('Họ tên')).width,
        greaterThan(tester.getSize(_box('Số điện thoại')).width * 1.8),
      );
    });

    testWidgets('a person with no group is in "Chưa phân nhóm"', (tester) async {
      await open(tester, staffRow(20, 'Người Mới', phone: '0901 234 567'));

      expect(_value(tester, 'Nhóm'), 'Chưa phân nhóm');
    });

    testWidgets('the words on it are the interface\'s: no dash, no "check"', (
      tester,
    ) async {
      await open(tester, _hoang());

      final text = allText(tester);
      expect(text, isNot(contains(String.fromCharCode(0x2014))));
      expect(text, isNot(contains(String.fromCharCode(0x2013))));
      expect(text.toLowerCase(), isNot(contains('check')));
    });
  });

  group('who is offered the role', () {
    testWidgets('an admin editing somebody else', (tester) async {
      await open(tester, _hoang(), caller: _admin);

      expect(_select('Vai trò'), findsOneWidget);
      expect(tester.widget<AzSelectBox>(_select('Vai trò')).value, 'Nhân viên');
    });

    testWidgets('not HR: the server refuses a role from anybody but an admin', (
      tester,
    ) async {
      await open(tester, _hoang(), caller: _hr);

      expect(_select('Vai trò'), findsNothing);
    });

    testWidgets('not an admin editing themselves', (tester) async {
      await open(tester, _boss(), caller: _admin);

      expect(_select('Vai trò'), findsNothing);
    });
  });

  group('before anything is sent', () {
    testWidgets('an empty name is refused where it was typed', (tester) async {
      await open(tester, _hoang());

      await _type(tester, 'Họ tên', '   ');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Nhập họ tên.'), findsOneWidget);
      expect(server.changes, isEmpty);
      // The dialog is still there, and so is the button.
      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(_enabled(tester, 'Lưu'), isTrue);
    });

    testWidgets('a phone number taken away, a wrong one and a wrong email', (
      tester,
    ) async {
      await open(tester, _hoang());

      await _type(tester, 'Số điện thoại', '');
      await _type(tester, 'Email', 'hoang@');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      // The person had a number, so an empty box says it cannot be taken away.
      expect(find.text('Không được để trống số điện thoại.'), findsOneWidget);
      expect(find.text('Nhập số điện thoại.'), findsNothing);
      expect(find.text('Email không hợp lệ.'), findsOneWidget);

      await _type(tester, 'Số điện thoại', '09x1');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Không được để trống số điện thoại.'), findsNothing);
      expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);
      expect(server.changes, isEmpty);
    });

    testWidgets('a complaint goes when the box is typed in again', (
      tester,
    ) async {
      await open(tester, _hoang());

      await _type(tester, 'Email', 'hoang@');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Email không hợp lệ.'), findsOneWidget);

      await _type(tester, 'Email', 'hoang@example.com');
      expect(find.text('Email không hợp lệ.'), findsNothing);
    });

    testWidgets('an email may be left out', (tester) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _type(tester, 'Email', '');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(answers, [true]);
      expect(server.bodies.single, {'email': ''});
    });

    group('an address saved in a shape the check refuses (D83)', () {
      Map<String, dynamic> oddAddress() => staffRow(
        22,
        'Người Email Lạ',
        position: 'IT',
        team: 'AZ',
        groupId: 3,
        phone: '0901 234 567',
        email: 'hoang',
        login: 'emaila',
      );

      testWidgets('is left alone when something else is what changed', (
        tester,
      ) async {
        server.people.add(oddAddress());
        final answers = <bool>[];
        await open(tester, oddAddress(), answers: answers);

        await _type(tester, 'Họ tên', 'Người Email Khác');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Email không hợp lệ.'), findsNothing);
        // And it is not sent: it was not touched.
        expect(server.bodies.single, {'full_name': 'Người Email Khác'});
        expect(answers, [true]);
      });

      testWidgets('is judged when it was typed over', (tester) async {
        server.people.add(oddAddress());
        await open(tester, oddAddress());

        await _type(tester, 'Email', 'hoang@');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(find.text('Email không hợp lệ.'), findsOneWidget);
        expect(server.changes, isEmpty);

        await _type(tester, 'Email', 'hoang@example.com');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(server.bodies.single, {'email': 'hoang@example.com'});
      });

      testWidgets('is as it was when it was typed over and put back', (
        tester,
      ) async {
        // Put back as it was, it is as it was: nothing to judge and nothing to send.
        server.people.add(oddAddress());
        final answers = <bool>[];
        await open(tester, oddAddress(), answers: answers);

        await _type(tester, 'Email', 'hoang@');
        await _type(tester, 'Email', 'hoang');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Email không hợp lệ.'), findsNothing);
        expect(server.changes, isEmpty);
        expect(answers, [false]);
      });
    });
  });

  group('the phone number, which only somebody who has one must keep', () {
    // The labels are rich text: the star is a span after the words.
    Finder label(String text) => find.text(text, findRichText: true);

    testWidgets('a person who has one: the star, and it cannot be emptied', (
      tester,
    ) async {
      await open(tester, _hoang());

      expect(label('Số điện thoại *'), findsOneWidget);
      await _type(tester, 'Số điện thoại', '   ');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Không được để trống số điện thoại.'), findsOneWidget);
      expect(server.changes, isEmpty);
      expect(find.byType(AzDialogFrame), findsOneWidget);
    });

    testWidgets('a person who has none: no star, and the box may stay empty', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _noNumber(), answers: answers);

      expect(label('Số điện thoại'), findsOneWidget);
      expect(label('Số điện thoại *'), findsNothing);
      // Only the position is changed; the empty box is no reason to refuse that.
      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Không được để trống số điện thoại.'), findsNothing);
      expect(find.text('Nhập số điện thoại.'), findsNothing);
      expect(answers, [true]);
      // The phone is not in what was sent: it was not touched.
      expect(server.bodies.single, {'position': 'QA'});
    });

    testWidgets('a box of nothing but spaces is as empty as none', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _noNumber(), answers: answers);

      await _type(tester, 'Số điện thoại', '   ');
      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(answers, [true]);
      expect(server.bodies.single, {'position': 'QA'});
    });

    testWidgets('a number typed in for somebody with none has to be a number', (
      tester,
    ) async {
      await open(tester, _noNumber());

      await _type(tester, 'Số điện thoại', 'abc');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);
      expect(server.changes, isEmpty);

      // Too few digits is not a number either, as at the add screen.
      await _type(tester, 'Số điện thoại', '12345');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);
      expect(server.changes, isEmpty);
    });

    testWidgets('and a number that is right is saved, and the person has one from then on', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _noNumber(), answers: answers);

      await _type(tester, 'Số điện thoại', ' 0912 345 678 ');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'phone': '0912 345 678'});
      expect(answers, [true]);
      expect(server.person(21)!['phone'], '0912 345 678');
    });

    testWidgets('typed in and taken away again, it is as it was: nothing is sent', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _noNumber(), answers: answers);

      await _type(tester, 'Số điện thoại', '0912 345 678');
      await _type(tester, 'Số điện thoại', '');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Không được để trống số điện thoại.'), findsNothing);
      expect(server.changes, isEmpty);
      expect(answers, [false]);
    });

    group('a number saved in a shape the check refuses (D83)', () {
      // The server takes what it is given, so a record can hold what the add screen
      // would refuse: a bracket before the plus, two numbers, too few digits.
      Map<String, dynamic> oddNumber([String phone = '(+84) 901234567']) => staffRow(
        23,
        'Người Số Lạ',
        position: 'IT',
        team: 'AZ',
        groupId: 3,
        phone: phone,
        email: 'sola@example.com',
        login: 'sola',
      );

      testWidgets('is left alone when something else is what changed, and is not sent', (
        tester,
      ) async {
        server.people.add(oddNumber());
        final answers = <bool>[];
        await open(tester, oddNumber(), answers: answers);

        // The box still says what the person has, and still says it is one that has
        // to hold a number.
        expect(_typed(tester, 'Số điện thoại'), '(+84) 901234567');
        expect(label('Số điện thoại *'), findsOneWidget);

        await _type(tester, 'Họ tên', 'Người Số Khác');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Số điện thoại không hợp lệ.'), findsNothing);
        expect(server.bodies.single, {'full_name': 'Người Số Khác'});
        expect(answers, [true]);
        // And the server still has the number as it was.
        expect(server.person(23)!['phone'], '(+84) 901234567');
      });

      testWidgets('is left alone when a group or a position is what changed', (
        tester,
      ) async {
        server.people.add(oddNumber('0901 234 567 / 0912 345 678'));
        final answers = <bool>[];
        await open(tester, oddNumber('0901 234 567 / 0912 345 678'), answers: answers);

        await _choosePosition(tester, 'QA');
        await tester.tap(_select('Nhóm'));
        await tester.pumpAndSettle();
        await tester.tap(_row('BIM'));
        await tester.pumpAndSettle();
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Số điện thoại không hợp lệ.'), findsNothing);
        expect(server.bodies.single, {'position': 'QA', 'group_id': 2});
        expect(answers, [true]);
      });

      testWidgets('is judged when it was typed over', (tester) async {
        server.people.add(oddNumber());
        await open(tester, oddNumber());

        await _type(tester, 'Số điện thoại', '09x1');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);
        expect(server.changes, isEmpty);

        // Another number that is not one is refused as well.
        await _type(tester, 'Số điện thoại', '(+84) 90123456');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);
        expect(server.changes, isEmpty);

        await _type(tester, 'Số điện thoại', '+84 912 345 678');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(server.bodies.single, {'phone': '+84 912 345 678'});
      });

      testWidgets('may not be emptied, and the words say that it was taken away', (
        tester,
      ) async {
        server.people.add(oddNumber());
        await open(tester, oddNumber());

        await _type(tester, 'Số điện thoại', '');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Không được để trống số điện thoại.'), findsOneWidget);
        expect(find.text('Nhập số điện thoại.'), findsNothing);
        expect(server.changes, isEmpty);
      });

      testWidgets('typed over and put back is as it was: nothing to judge, nothing to send', (
        tester,
      ) async {
        server.people.add(oddNumber());
        final answers = <bool>[];
        await open(tester, oddNumber(), answers: answers);

        await _type(tester, 'Số điện thoại', '09x1');
        await _type(tester, 'Số điện thoại', '(+84) 901234567');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Số điện thoại không hợp lệ.'), findsNothing);
        expect(server.changes, isEmpty);
        expect(answers, [false]);
      });

      testWidgets('an error that was shown goes when the box is put back', (
        tester,
      ) async {
        server.people.add(oddNumber());
        await open(tester, oddNumber());

        await _type(tester, 'Số điện thoại', '09x1');
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(find.text('Số điện thoại không hợp lệ.'), findsOneWidget);

        // Typing in the box takes its complaint away, as in every other box.
        await _type(tester, 'Số điện thoại', '(+84) 901234567');
        expect(find.text('Số điện thoại không hợp lệ.'), findsNothing);
      });
    });
  });

  group('what is sent', () {
    testWidgets('only what is different, and the form closes with the person', (
      tester,
    ) async {
      final answers = <bool>[];
      final people = <Employee?>[];
      await open(tester, _hoang(), answers: answers, people: people);

      await _type(tester, 'Số điện thoại', ' 0912 345 678 ');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'phone': '0912 345 678'});
      expect(server.changes, ['PATCH /employees/2']);
      expect(answers, [true]);
      expect(find.byType(AzDialogFrame), findsNothing);
      // And the server has it.
      expect(server.person(2)!['phone'], '0912 345 678');
      // What the form answers is the person as the server answered the save.
      expect(people.single!.id, 2);
      expect(people.single!.phone, '0912 345 678');
      expect(people.single!.fullName, 'Hồ Lê Minh Hoàng');
    });

    testWidgets('every field that was changed, and not the group', (
      tester,
    ) async {
      await open(tester, _hoang());

      await _type(tester, 'Họ tên', 'Hồ Minh Hoàng');
      await _type(tester, 'Email', 'new@example.com');
      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      // No `group_id`: nobody chose a group, so the person stays where they are
      // and the team name is not written again.
      expect(server.bodies.single, {
        'full_name': 'Hồ Minh Hoàng',
        'email': 'new@example.com',
        'position': 'QA',
      });
    });

    testWidgets('a form that changed nothing sends nothing and says false', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.changes, isEmpty);
      expect(answers, [false]);
      expect(find.byType(AzDialogFrame), findsNothing);
    });

    testWidgets('the position chosen is the position sent, and "none" clears it', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Chức vụ'));
      await tester.pumpAndSettle();
      // The list has none, and the positions of the roster in order.
      final labels = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byWidgetPredicate((w) => w is StaffChoicePanel),
            matching: find.byType(Text),
          ),
        ))
          text.data,
      ];
      expect(labels, ['Chưa có chức vụ', 'BIM', 'IT', 'Kế toán', 'QA']);

      await tester.tap(_row('Chưa có chức vụ'));
      await tester.pumpAndSettle();
      expect(_value(tester, 'Chức vụ'), isNull);
      expect(find.text('Chọn chức vụ'), findsOneWidget);

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      // An empty position is how the server is told there is none.
      expect(server.bodies.single, {'position': ''});
      expect(server.person(2)!['position'], '');
    });

    testWidgets('the list marks the position the person has', (tester) async {
      await open(tester, _hoang());

      await tester.tap(_select('Chức vụ'));
      await tester.pumpAndSettle();

      final marks = find.byWidgetPredicate(
        (w) => w is AzIcon && identical(w.data, AzIcons.checkCircle),
      );
      expect(marks, findsOneWidget);
      final row = find.ancestor(of: marks, matching: find.byType(InkWell));
      expect(
        find.descendant(of: row.first, matching: find.text('IT')),
        findsOneWidget,
      );
    });

    testWidgets('a position the roster does not hold is still the person\'s own', (
      tester,
    ) async {
      // Somebody who has left, or an admin, is not counted in the roster's
      // positions, and the box still has to say what they have.
      final admin = staffRow(
        30,
        'Giám Đốc',
        position: 'Giám đốc',
        role: 'admin',
        phone: '0900 000 001',
      );
      server.people.add(admin);
      await open(tester, admin);

      expect(_value(tester, 'Chức vụ'), 'Giám đốc');
      await tester.tap(_select('Chức vụ'));
      await tester.pumpAndSettle();
      // First among the positions of the roster, the way the web editor has it.
      final labels = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byWidgetPredicate((w) => w is StaffChoicePanel),
            matching: find.byType(Text),
          ),
        ))
          text.data,
      ];
      expect(labels, ['Chưa có chức vụ', 'Giám đốc', 'BIM', 'IT', 'Kế toán', 'QA']);
    });

    testWidgets('choosing the position the person has again sends nothing', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _choosePosition(tester, 'IT');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.changes, isEmpty);
      expect(answers, [false]);
    });
  });

  group('closing it with something typed and not saved (D89)', () {
    Finder closeButton() => find.byWidgetPredicate(
      (w) => w is AzIconTile && w.label == 'Đóng',
    );

    /// The question that is asked, and its two buttons.
    Finder question() => find.byType(StaffQuestion);
    Finder inQuestion(String label) => find.descendant(
      of: question(),
      matching: find.widgetWithText(AzActionButton, label),
    );

    final ways = <(String, Future<void> Function(WidgetTester))>[
      ('"Huỷ"', (tester) => tester.tap(_button('Huỷ'))),
      ('the close button', (tester) => tester.tap(closeButton())),
      // The barrier of the dialog, outside the box.
      ('a tap outside', (tester) => tester.tapAt(const Offset(5, 5))),
      ('the Back key', (tester) => pressSystemBack(tester)),
    ];

    for (final (name, close) in ways) {
      testWidgets('with nothing changed, $name closes it at once', (tester) async {
        final answers = <bool>[];
        await open(tester, _hoang(), answers: answers);

        await close(tester);
        await tester.pumpAndSettle();

        expect(question(), findsNothing);
        expect(find.byType(AzDialogFrame), findsNothing);
        expect(answers, [false]);
        expect(server.changes, isEmpty);
      });

      testWidgets('with something changed, $name asks "Bỏ thay đổi?" first', (
        tester,
      ) async {
        final answers = <bool>[];
        await open(tester, _hoang(), answers: answers);

        await _type(tester, 'Họ tên', 'Người Khác');
        await close(tester);
        await tester.pumpAndSettle();

        expect(question(), findsOneWidget);
        expect(
          find.descendant(of: question(), matching: find.text('Bỏ thay đổi?')),
          findsOneWidget,
        );
        expect(inQuestion('Huỷ'), findsOneWidget);
        expect(inQuestion('Bỏ'), findsOneWidget);
        // Nothing has closed yet, and nothing has been sent.
        expect(find.byType(AzDialogFrame), findsOneWidget);
        expect(answers, isEmpty);
        expect(server.changes, isEmpty);

        // "Huỷ" of the question keeps the form, with what was typed in it.
        await tester.tap(inQuestion('Huỷ'));
        await tester.pumpAndSettle();
        expect(question(), findsNothing);
        expect(find.byType(AzDialogFrame), findsOneWidget);
        expect(_typed(tester, 'Họ tên'), 'Người Khác');
        expect(answers, isEmpty);

        // "Bỏ" lets it go.
        await close(tester);
        await tester.pumpAndSettle();
        await tester.tap(inQuestion('Bỏ'));
        await tester.pumpAndSettle();
        expect(question(), findsNothing);
        expect(find.byType(AzDialogFrame), findsNothing);
        expect(answers, [false]);
        expect(server.changes, isEmpty);
      });
    }

    testWidgets('a tap outside the question keeps the form, as "Huỷ" does', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _type(tester, 'Họ tên', 'Người Khác');
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(question(), findsNothing);
      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(answers, isEmpty);
    });

    testWidgets('a change made in a list box counts, and so does the role', (
      tester,
    ) async {
      await open(tester, _hoang());

      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsOneWidget);
      await tester.tap(inQuestion('Huỷ'));
      await tester.pumpAndSettle();
      // Put back as it was, and it is nothing to ask about.
      await _choosePosition(tester, 'IT');
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsNothing);
      expect(find.byType(AzDialogFrame), findsNothing);

      await open(tester, _hoang());
      await tester.tap(_select('Vai trò'));
      await tester.pumpAndSettle();
      await tester.tap(_row('Nhân sự'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsOneWidget);
    });

    testWidgets('a group chosen counts, and the same group chosen again does not', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('AZ'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsNothing);
      expect(find.byType(AzDialogFrame), findsNothing);

      await open(tester, _hoang());
      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('BIM'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(question(), findsOneWidget);
    });

    testWidgets('a name typed over and put back is no change', (tester) async {
      await open(tester, _hoang());

      await _type(tester, 'Họ tên', 'Người Khác');
      await _type(tester, 'Họ tên', '  Hồ Lê Minh Hoàng ');
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();

      expect(question(), findsNothing);
      expect(find.byType(AzDialogFrame), findsNothing);
    });

    testWidgets('saving closes it with no question, whatever was changed', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _type(tester, 'Họ tên', 'Người Khác');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(question(), findsNothing);
      expect(answers, [true]);
    });

    testWidgets('a save the server refused leaves the changes to be asked about', (
      tester,
    ) async {
      server.refusals['PATCH'] = (status: 403, error: 'insufficient privileges');
      await open(tester, _hoang());

      await _type(tester, 'Họ tên', 'Người Khác');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();

      expect(question(), findsOneWidget);
    });

    testWidgets('while it is being sent nothing closes it and nothing is asked', (
      tester,
    ) async {
      final hold = Completer<void>();
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _type(tester, 'Họ tên', 'Người Khác');
      server.hold = hold;
      await tester.tap(_button('Lưu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(closeButton(), warnIfMissed: false);
      await tester.pump();
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await pressSystemBack(tester, settle: false);
      await tester.pump();

      expect(question(), findsNothing);
      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(answers, isEmpty);

      hold.complete();
      await tester.pumpAndSettle();
      expect(answers, [true]);
      expect(find.byType(AzDialogFrame), findsNothing);
    });
  });

  group('the group', () {
    testWidgets('the list has every group of the server, the default one last (D90)',
        (tester) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();

      final labels = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byWidgetPredicate((w) => w is StaffChoicePanel),
            matching: find.byType(Text),
          ),
        ))
          text.data,
      ];
      // None first, then the groups in the order the server lists them, then the
      // default one, which the server lists among them and the web puts last.
      expect(labels, ['Chưa phân nhóm', 'BIM', 'AZ', 'Hành chính', 'Default']);
      expect(server.log.where((line) => line == 'GET /groups'), hasLength(1));
    });

    testWidgets('the default group can be chosen, and is what is sent', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('Default'));
      await tester.pumpAndSettle();
      expect(_value(tester, 'Nhóm'), 'Default');

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(server.bodies.single, {'group_id': 1});
      expect(server.person(2)!['team'], 'Default');
    });

    testWidgets('a person who is in the default group sees it marked', (
      tester,
    ) async {
      final inDefault = staffRow(
        31,
        'Người Mặc Định',
        team: 'Default',
        groupId: 1,
        phone: '0901 234 567',
      );
      server.people.add(inDefault);
      await open(tester, inDefault);
      expect(_value(tester, 'Nhóm'), 'Default');

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();

      final marks = find.byWidgetPredicate(
        (w) => w is AzIcon && identical(w.data, AzIcons.checkCircle),
      );
      expect(marks, findsOneWidget);
      final row = find.ancestor(of: marks, matching: find.byType(InkWell));
      expect(
        find.descendant(of: row.first, matching: find.text('Default')),
        findsOneWidget,
      );
    });

    testWidgets('choosing the group the person is in again sends no group_id (D83)', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('AZ'));
      await tester.pumpAndSettle();
      expect(_value(tester, 'Nhóm'), 'AZ');

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.changes, isEmpty);
      expect(answers, [false]);
    });

    testWidgets('and with something else changed, still no group_id', (
      tester,
    ) async {
      await open(tester, _hoang());

      await _type(tester, 'Họ tên', 'Hồ Minh Hoàng');
      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('AZ'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'full_name': 'Hồ Minh Hoàng'});
    });

    testWidgets('none chosen again for a person with no group sends no group_id', (
      tester,
    ) async {
      final nobody = staffRow(20, 'Người Mới', phone: '0901 234 567');
      server.people.add(nobody);
      final answers = <bool>[];
      await open(tester, nobody, answers: answers);

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_row('Chưa phân nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.changes, isEmpty);
      expect(answers, [false]);
    });

    testWidgets('the list marks the group the person is in', (tester) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();

      // One check mark, in the row of the group the person is in.
      final marks = find.byWidgetPredicate(
        (w) => w is AzIcon && identical(w.data, AzIcons.checkCircle),
      );
      expect(marks, findsOneWidget);
      final row = find.ancestor(of: marks, matching: find.byType(InkWell));
      expect(
        find.descendant(of: row.first, matching: find.text('AZ')),
        findsOneWidget,
      );
    });

    testWidgets('choosing one changes the box and is what is sent', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BIM'));
      await tester.pumpAndSettle();

      // The list is gone and the box says the new group.
      expect(find.text('Hành chính'), findsNothing);
      expect(tester.widget<AzSelectBox>(_select('Nhóm')).value, 'BIM');

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'group_id': 2});
      expect(server.person(2)!['team'], 'BIM');
    });

    testWidgets('choosing none sends group_id null, which takes them out', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chưa phân nhóm'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<AzSelectBox>(_select('Nhóm')).value,
        'Chưa phân nhóm',
      );
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single.containsKey('group_id'), isTrue);
      expect(server.bodies.single['group_id'], isNull);
      expect(server.person(2)!['team'], isNull);
    });

    testWidgets('a list that was closed without a choice changes nothing', (
      tester,
    ) async {
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      // The barrier of the list on top, not of the form under it.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(tester.widget<AzSelectBox>(_select('Nhóm')).value, 'AZ');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(server.changes, isEmpty);
    });

    testWidgets('a list that cannot be read says so and can be asked again', (
      tester,
    ) async {
      server.refusals['GET /groups'] = (status: 500, error: 'internal server error');
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Máy chủ gặp lỗi.'), findsOneWidget);
      expect(find.text('BIM'), findsNothing);

      server.refusals.clear();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('BIM'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });

    testWidgets('while it is read again the list shows a spinner and not the old error', (
      tester,
    ) async {
      server.refusals['GET /groups'] = (status: 500, error: 'internal server error');
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ gặp lỗi.'), findsOneWidget);

      // The server answers again, but slowly: the button has been pressed and the
      // person has to see that something is happening.
      server.refusals.clear();
      final hold = Completer<void>();
      server.hold = hold;
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Máy chủ gặp lỗi.'), findsNothing);
      expect(find.text('Thử lại'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('BIM'), findsOneWidget);
    });

    testWidgets('and a second failure shows its error again, with the button', (
      tester,
    ) async {
      server.refusals['GET /groups'] = (status: 500, error: 'internal server error');
      await open(tester, _hoang());

      await tester.tap(_select('Nhóm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Máy chủ gặp lỗi.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(
        server.log.where((line) => line == 'GET /groups'),
        hasLength(2),
      );
    });
  });

  group('the role', () {
    testWidgets('an admin picks from the four the server knows', (tester) async {
      await open(tester, _hoang());

      await tester.tap(_select('Vai trò'));
      await tester.pumpAndSettle();

      expect(find.text('Quản lý'), findsOneWidget);
      expect(find.text('Nhân sự'), findsOneWidget);
      expect(find.text('Quản trị viên'), findsOneWidget);

      await tester.tap(find.text('Nhân sự'));
      await tester.pumpAndSettle();
      expect(tester.widget<AzSelectBox>(_select('Vai trò')).value, 'Nhân sự');

      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(server.bodies.single, {'role': 'hr'});
    });
  });

  group('when the server says no', () {
    testWidgets('its words, in Vietnamese, in the dialog, which stays', (
      tester,
    ) async {
      server.refusals['PATCH'] = (
        status: 403,
        error: 'insufficient privileges',
      );
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Bạn không có quyền thực hiện việc này.'), findsOneWidget);
      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(answers, isEmpty);
      // Nothing is stuck: the person can try again.
      expect(_enabled(tester, 'Lưu'), isTrue);
      expect(_enabled(tester, 'Huỷ'), isTrue);

      server.refusals.clear();
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();
      expect(answers, [true]);
      expect(find.text('Bạn không có quyền thực hiện việc này.'), findsNothing);
    });

    testWidgets('a failure the server did not foresee is told as one', (
      tester,
    ) async {
      server.refusals['PATCH'] = (status: 500, error: 'internal server error');
      await open(tester, _hoang());

      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Máy chủ gặp lỗi.'), findsOneWidget);
      expect(find.text('internal server error'), findsNothing);
    });

    testWidgets('while it is being sent nothing else can be done', (
      tester,
    ) async {
      final hold = Completer<void>();
      final answers = <bool>[];
      await open(tester, _hoang(), answers: answers);

      await _choosePosition(tester, 'QA');
      server.hold = hold;
      await tester.tap(_button('Lưu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.widget<AzActionButton>(_button('Lưu')).busy, isTrue);
      expect(_enabled(tester, 'Huỷ'), isFalse);
      // The boxes that are typed in and the ones that open a list are all shut.
      expect(tester.widget<TextField>(_box('Họ tên')).enabled, isFalse);
      expect(tester.widget<AzSelectBox>(_select('Chức vụ')).onTap, isNull);
      expect(tester.widget<AzSelectBox>(_select('Nhóm')).onTap, isNull);

      // A second tap on the button that is busy sends nothing more.
      await tester.tap(_button('Lưu'), warnIfMissed: false);
      await tester.pump();
      expect(server.changes, ['PATCH /employees/2']);

      hold.complete();
      await tester.pumpAndSettle();
      expect(answers, [true]);
    });
  });

  group('the person signed in edits themselves', () {
    testWidgets('and the settings tab, which reads the session, follows', (
      tester,
    ) async {
      await signInAs('admin', id: 14);
      await open(tester, _boss(), caller: _admin);

      await _type(tester, 'Họ tên', 'Quản Trị Viên 1');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(Session.instance.employee!.fullName, 'Quản Trị Viên 1');
      // And it is still the same person, with the same role.
      expect(Session.instance.employeeId, 14);
      expect(Session.instance.role, Role.admin);
    });

    testWidgets('somebody else is not the session\'s business', (tester) async {
      await signInAs('admin', id: 14);
      await open(tester, _hoang(), caller: _admin);

      await _type(tester, 'Họ tên', 'Hồ Minh Hoàng');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(Session.instance.employee!.fullName, 'Người Dùng');
    });

    test('the session tells whoever listens that the person it holds has changed', () async {
      await signInAs('admin', id: 14);
      var heard = 0;
      void listener() => heard++;
      Session.instance.addListener(listener);
      addTearDown(() => Session.instance.removeListener(listener));

      final renamed = Employee.fromJson({
        'id': 14,
        'employee_code': 'ADMIN',
        'full_name': 'Quản Trị Viên 1',
        'role': 'admin',
        'status': 'active',
      });
      await Session.instance.updateEmployee(renamed);
      expect(heard, 1);

      await Session.instance.save('another-token', renamed);
      expect(heard, 2);

      await Session.instance.clear();
      expect(heard, 3);
    });

    testWidgets('the settings page, built before the edit, says the new name when it is made', (
      tester,
    ) async {
      // The shell keeps its tabs alive and builds them once: the page has to hear it.
      //
      // The rows of the page are `ListTile`s inside a coloured `AzSection`, which Flutter
      // reports (in a debug build, as a line in the console; not an error of the screen)
      // as "ListTile background color or ink splashes may be invisible". The page was
      // like that before S8 and is not what is tested here: that one report is let
      // through, and any other is still a failure.
      final handler = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('ListTile background color')) return;
        handler?.call(details);
      };
      addTearDown(() => FlutterError.onError = handler);
      await signInAs('employee', id: 5);
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(staffApp(const SettingsPage()));
      await tester.pumpAndSettle();
      expect(find.text('Người Dùng'), findsOneWidget);

      await Session.instance.updateEmployee(
        Employee.fromJson({
          'id': 5,
          'employee_code': 'NV5',
          'full_name': 'Tên Mới',
          'role': 'employee',
          'status': 'active',
        }),
      );
      await tester.pump();

      expect(find.text('Tên Mới'), findsOneWidget);
      expect(find.text('Người Dùng'), findsNothing);
    });
  });

  group('on a phone it is a page', () {
    testWidgets('with a back arrow, the title and the save button along the foot', (
      tester,
    ) async {
      await open(tester, _hoang(), size: phoneWindow);

      expect(find.byType(AzDialogFrame), findsNothing);
      expect(find.byType(AzBackHeader), findsOneWidget);
      expect(find.text('Sửa thông tin'), findsOneWidget);
      expect(_button('Lưu'), findsOneWidget);
      // The two cards, the boxes one above the other.
      expect(find.text('Thông tin'), findsOneWidget);
      expect(find.text('Tổ chức'), findsOneWidget);
      final phone = tester.getTopLeft(_box('Số điện thoại'));
      final email = tester.getTopLeft(_box('Email'));
      expect(email.dx, phone.dx);
      expect(email.dy, greaterThan(phone.dy));
      // The button is under the boxes, a bar of its own: 50 tall, the board's.
      expect(
        tester.getTopLeft(_button('Lưu')).dy,
        greaterThan(tester.getBottomLeft(_select('Nhóm')).dy),
      );
      expect(tester.getSize(_button('Lưu')).height, 50);
    });

    testWidgets('it saves and goes back with the person', (tester) async {
      final answers = <bool>[];
      final people = <Employee?>[];
      await open(
        tester,
        _hoang(),
        size: phoneWindow,
        answers: answers,
        people: people,
      );

      // The list of positions is a sheet here, over the page.
      await tester.tap(_select('Chức vụ'));
      await tester.pumpAndSettle();
      expect(find.byType(AzDialogFrame), findsNothing);
      await tester.tap(_row('QA'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'position': 'QA'});
      expect(answers, [true]);
      expect(people.single!.position, 'QA');
      expect(find.byType(AzBackHeader), findsNothing);
    });

    testWidgets('the arrow goes back and changes nothing', (tester) async {
      final answers = <bool>[];
      await open(tester, _hoang(), size: phoneWindow, answers: answers);

      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();

      expect(answers, [false]);
      expect(server.changes, isEmpty);
      expect(find.byType(StaffQuestion), findsNothing);
    });

    group('with something typed and not saved (D89)', () {
      Finder question() => find.byType(StaffQuestion);
      Finder inQuestion(String label) => find.descendant(
        of: question(),
        matching: find.widgetWithText(AzActionButton, label),
      );

      final ways = <(String, Future<void> Function(WidgetTester))>[
        ('the arrow', (tester) => tester.tap(find.byType(AzIconTile))),
        ('the Back key', (tester) => pressSystemBack(tester)),
      ];

      for (final (name, close) in ways) {
        testWidgets('$name asks in a sheet, "Huỷ" stays and "Bỏ" goes', (
          tester,
        ) async {
          final answers = <bool>[];
          await open(tester, _hoang(), size: phoneWindow, answers: answers);

          await _type(tester, 'Họ tên', 'Người Khác');
          await close(tester);
          await tester.pumpAndSettle();

          expect(question(), findsOneWidget);
          expect(find.byType(AzDialogFrame), findsNothing);
          expect(
            find.descendant(of: question(), matching: find.text('Bỏ thay đổi?')),
            findsOneWidget,
          );
          // The two buttons side by side, as the other questions have them.
          expect(
            tester.getTopLeft(inQuestion('Huỷ')).dy,
            tester.getTopLeft(inQuestion('Bỏ')).dy,
          );
          expect(find.byType(AzBackHeader), findsOneWidget);
          expect(answers, isEmpty);

          await tester.tap(inQuestion('Huỷ'));
          await tester.pumpAndSettle();
          expect(question(), findsNothing);
          expect(_typed(tester, 'Họ tên'), 'Người Khác');
          expect(answers, isEmpty);

          await close(tester);
          await tester.pumpAndSettle();
          await tester.tap(inQuestion('Bỏ'));
          await tester.pumpAndSettle();
          expect(find.byType(AzBackHeader), findsNothing);
          expect(answers, [false]);
          expect(server.changes, isEmpty);
        });
      }

      testWidgets('the Back key with nothing changed goes back at once', (
        tester,
      ) async {
        final answers = <bool>[];
        await open(tester, _hoang(), size: phoneWindow, answers: answers);

        await pressSystemBack(tester);

        expect(question(), findsNothing);
        expect(find.byType(AzBackHeader), findsNothing);
        expect(answers, [false]);
      });

      testWidgets('the sheet pulled down is "Huỷ": the page stays with what was typed', (
        tester,
      ) async {
        final answers = <bool>[];
        await open(tester, _hoang(), size: phoneWindow, answers: answers);

        await _type(tester, 'Họ tên', 'Người Khác');
        await tester.tap(find.byType(AzIconTile));
        await tester.pumpAndSettle();
        expect(question(), findsOneWidget);

        await tester.drag(question(), const Offset(0, 600));
        await tester.pumpAndSettle();

        expect(question(), findsNothing);
        expect(find.byType(AzBackHeader), findsOneWidget);
        expect(_typed(tester, 'Họ tên'), 'Người Khác');
        expect(answers, isEmpty);
      });

      testWidgets('while it is being sent the arrow and the Back key do nothing', (
        tester,
      ) async {
        final hold = Completer<void>();
        final answers = <bool>[];
        await open(tester, _hoang(), size: phoneWindow, answers: answers);

        await _type(tester, 'Họ tên', 'Người Khác');
        server.hold = hold;
        await tester.tap(_button('Lưu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byType(AzIconTile), warnIfMissed: false);
        await tester.pump();
        await pressSystemBack(tester, settle: false);
        await tester.pump();

        expect(question(), findsNothing);
        expect(find.byType(AzBackHeader), findsOneWidget);
        expect(answers, isEmpty);

        hold.complete();
        await tester.pumpAndSettle();
        expect(answers, [true]);
        expect(find.byType(AzBackHeader), findsNothing);
      });
    });

    testWidgets('it asks for dark glyphs on the status bar (D76)', (
      tester,
    ) async {
      await open(tester, _hoang(), size: phoneWindow);

      final region = tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .where((r) => r.value == StaffStatusBar.dark);
      expect(region, isNotEmpty);
    });

    testWidgets('an error is under the boxes and above the button', (
      tester,
    ) async {
      server.refusals['PATCH'] = (status: 403, error: 'insufficient privileges');
      await open(tester, _hoang(), size: phoneWindow);

      await _choosePosition(tester, 'QA');
      await tester.tap(_button('Lưu'));
      await tester.pumpAndSettle();

      final error = find.text('Bạn không có quyền thực hiện việc này.');
      expect(error, findsOneWidget);
      expect(
        tester.getBottomLeft(error).dy,
        lessThanOrEqualTo(tester.getTopLeft(_button('Lưu')).dy),
      );
    });

    testWidgets('on a phone held sideways the button goes with the boxes', (
      tester,
    ) async {
      await open(tester, _hoang(), size: phoneSideways);

      // No bar along the foot: the button is the last thing the page scrolls.
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(_button('Lưu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('on the office tablet, held upright', () {
    testWidgets('it is a dialog too, with room for two columns', (tester) async {
      await open(tester, _hoang(), size: officeUpright);

      expect(find.byType(AzDialogFrame), findsOneWidget);
      final phone = tester.getTopLeft(_box('Số điện thoại'));
      final email = tester.getTopLeft(_box('Email'));
      expect(email.dy, phone.dy);
      expect(tester.takeException(), isNull);
    });
  });

  // The office tablet held sideways is 601 dp high, and its keyboard takes more than
  // half of that. The dialog was left a body of 31 dp between its header and its
  // footer, and the box that was being typed in was cut in half (seen on the emulator,
  // 2026-11-26): it keeps 8 above and below, and a shorter header and footer, so that
  // the body has room for a box.
  group('on the office tablet held sideways, with the keyboard up', () {
    /// What the keyboard leaves: the status bar's 24 at the top, the keyboard's own
    /// 322 (the alphabetic one of the emulator's tablet) at the bottom.
    Future<void> keyboardUp(WidgetTester tester, {double height = 322}) async {
      tester.view.padding = const FakeViewPadding(top: 24 * 2);
      tester.view.viewPadding = const FakeViewPadding(top: 24 * 2);
      tester.view.viewInsets = FakeViewPadding(bottom: height * 2);
      await tester.pumpAndSettle();
    }

    Rect body(WidgetTester tester) => tester.getRect(
      find
          .descendant(
            of: find.byType(AzDialogFrame),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );

    for (final label in ['Họ tên', 'Số điện thoại', 'Email']) {
      testWidgets('the box "$label" that is typed in is whole in the body', (
        tester,
      ) async {
        await open(tester, _hoang(), size: officeSideways);
        await keyboardUp(tester);
        // As a person would scroll to it before typing in it.
        await tester.ensureVisible(_box(label));
        await tester.pumpAndSettle();
        await tester.tap(_box(label));
        await tester.pumpAndSettle();
        await tester.enterText(_box(label), 'abc');
        await tester.pumpAndSettle();

        final box = tester.getRect(_box(label));
        final view = body(tester);
        expect(box.top, greaterThanOrEqualTo(view.top - 0.5), reason: '$box in $view');
        expect(box.bottom, lessThanOrEqualTo(view.bottom + 0.5), reason: '$box in $view');
        expect(view.height, greaterThan(100));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('and at the largest text too, in the last of them', (tester) async {
      growText(tester);
      await open(tester, _hoang(), size: officeSideways);
      await keyboardUp(tester);
      await tester.ensureVisible(_box('Email'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Email'));
      await tester.pumpAndSettle();

      final box = tester.getRect(_box('Email'));
      final view = body(tester);
      expect(box.top, greaterThanOrEqualTo(view.top - 0.5), reason: '$box in $view');
      expect(box.bottom, lessThanOrEqualTo(view.bottom + 0.5), reason: '$box in $view');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header and the footer are still there, and so are the buttons', (
      tester,
    ) async {
      await open(tester, _hoang(), size: officeSideways);
      await keyboardUp(tester);

      expect(find.text('Sửa thông tin'), findsOneWidget);
      expect(_button('Huỷ'), findsOneWidget);
      expect(_button('Lưu'), findsOneWidget);
      // The buttons are under the body and inside the dialog, above the keyboard.
      final frame = tester.getRect(find.byType(AzDialogFrame));
      expect(tester.getRect(_button('Lưu')).bottom, lessThanOrEqualTo(frame.bottom));
      expect(frame.bottom, lessThanOrEqualTo(600.9 - 322));
    });

    testWidgets('what was typed stays when the keyboard goes down and the form is '
        'whole again', (tester) async {
      await open(tester, _hoang(), size: officeSideways);
      await keyboardUp(tester);
      await _type(tester, 'Họ tên', 'Người Khác');

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(_typed(tester, 'Họ tên'), 'Người Khác');
      // The name under the title is back, and the dialog is the board's again.
      expect(
        find.descendant(
          of: find.byType(AzDialogFrame),
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.data == 'Hồ Lê Minh Hoàng',
          ),
        ),
        findsOneWidget,
      );
    });
  });

  // Measured with the real fonts, not looked at (see `cutText`). 360 dp is the
  // narrowest phone, and 1.3 the most the system's text is allowed to grow to.
  group('at 360 dp and the largest text, nothing in the form is cut', () {
    final people = <String, Map<String, dynamic>>{
      'a name of four words': _hoang(),
      'the longest name there is': staffRow(
        7,
        'Đặng Nguyễn Khánh Quỳnh',
        position: 'BIM',
        team: 'BIM',
        groupId: 2,
        phone: '0905 000 000',
        email: 'khanhquynh.bim@example.com',
        login: 'khanh quynh',
      ),
      'a long position in a long group': staffRow(
        3,
        'Nguyễn Thị Như Ý',
        position: 'Hành chính đào tạo',
        team: 'Hành chính',
        groupId: 4,
        role: 'hr',
        phone: '0905 111 222',
        email: 'nhuy@example.com',
        login: 'nhuy',
      ),
      'an email that has no space to break at': staffRow(
        8,
        'Hồ Lê Minh Hoàng',
        position: 'IT',
        team: 'AZ',
        groupId: 3,
        phone: '0919566916',
        email: 'holeminhhoanglop97@gmail.com',
        login: 'hoanghlm',
      ),
    };

    for (final entry in people.entries) {
      testWidgets('the page of ${entry.key}, and the lists it opens', (
        tester,
      ) async {
        growText(tester);
        await open(tester, entry.value, size: narrowPhone);

        expect(find.byType(AzBackHeader), findsOneWidget);
        expect(cutText(tester, find.byType(StaffEditor)), isEmpty);

        // Any `StaffChoicePanel`, whatever it lists (text, a group, a role).
        final panel = find.byWidgetPredicate((w) => w is StaffChoicePanel);
        for (final label in ['Chức vụ', 'Nhóm', 'Vai trò']) {
          await tester.ensureVisible(_select(label));
          await tester.pumpAndSettle();
          await tester.tap(_select(label));
          await tester.pumpAndSettle();
          expect(panel, findsOneWidget, reason: label);
          expect(cutText(tester, panel), isEmpty, reason: label);
          await pressSystemBack(tester);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('and the question that asks to discard', (tester) async {
      growText(tester);
      await open(tester, _hoang(), size: narrowPhone);
      await _type(tester, 'Họ tên', 'Người Khác');
      await pressSystemBack(tester);

      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(cutText(tester, find.byType(StaffQuestion)), isEmpty);
    });
  });
}
