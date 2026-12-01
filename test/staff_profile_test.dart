import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/staff/staff_controls.dart';
import 'package:flutter_application_1/pages/staff/staff_directory.dart';
import 'package:flutter_application_1/pages/staff/staff_form.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/pages/staff/staff_question.dart';
import 'package:flutter_application_1/pages/staff/staff_roster.dart';
import 'package:flutter_application_1/pages/staff/staff_rules.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// The profile of the Nhân sự tab (slice S8): which cards it has, which buttons, for
/// whom and about whom, and what each button does. The profile is drawn from one
/// row of the roster and asks the server for nothing to draw itself; what it changes
/// it changes through the server and then says so ([StaffChanged]).

const _admin = StaffCaller(role: Role.admin, id: 14);
const _hr = StaffCaller(role: Role.hr, id: 3);
const _manager = StaffCaller(role: Role.manager, id: 5);

Map<String, dynamic> _hoang({
  bool face = true,
  String? login = 'hoanghlm',
  bool active = true,
  String role = 'employee',
  int id = 2,
}) => staffRow(
  id,
  'Hồ Lê Minh Hoàng',
  position: 'IT',
  team: 'AZ',
  groupId: 3,
  phone: '0901 234 567',
  email: 'hoang@example.com',
  login: login,
  face: face,
  active: active,
  role: role,
);

Map<String, dynamic> _boss() => staffRow(
  14,
  'Administrator 1',
  code: 'ADMIN',
  role: 'admin',
  login: 'admin',
  phone: '0900 000 000',
);

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

Finder _text(String text) => find.text(text);

/// What a profile tells the page that holds the roster: each call, with whether it
/// was about a face, and the person the call carried (as the server answered, or as
/// the profile knows the change made them), or null when it carried none.
class _Told {
  final calls = <bool>[];
  final people = <Employee?>[];

  Future<void> call({bool photo = false, Employee? person}) async {
    calls.add(photo);
    people.add(person);
  }
}

/// What the profile lists in the position box of the form of "Sửa": the roster's.
const _positions = ['BIM', 'IT', 'Kế toán', 'QA'];

/// A page that holds the roster and has nobody to tell.
Future<void> _nobody({bool photo = false, Employee? person}) async {}

/// Lets what has been started finish without waiting for a snack bar to go: it is on
/// screen four seconds, and `pumpAndSettle` would run past that.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  late StaffFakeServer server;
  useStaffServer(
    () => StaffFakeServer([_hoang(), _boss(), _hoang(id: 11, active: false)]),
    onMade: (made) => server = made,
  );

  Future<void> show(
    WidgetTester tester,
    Map<String, dynamic> row, {
    StaffCaller caller = _admin,
    Size size = phoneWindow,
    StaffChanged? onChanged,
    StaffScreenOpener? enrol,
    StaffScreenOpener? password,
  }) async {
    setWindow(tester, size);
    await tester.pumpWidget(
      staffApp(
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: StaffProfile(
            employee: Employee.fromJson(row),
            caller: caller,
            positions: _positions,
            onChanged: onChanged,
            openEnrolment: enrol,
            openPasswordReset: password,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('what an admin sees of somebody who is here', () {
    testWidgets('the four blocks and the button, in the order of the board', (
      tester,
    ) async {
      await show(tester, _hoang());

      for (final title in ['Thông tin', 'Khuôn mặt', 'Tài khoản']) {
        expect(_text(title), findsOneWidget, reason: title);
      }
      final order = [
        tester.getTopLeft(_text('Hồ Lê Minh Hoàng')).dy,
        tester.getTopLeft(_text('Thông tin')).dy,
        tester.getTopLeft(_text('Khuôn mặt')).dy,
        tester.getTopLeft(_text('Tài khoản')).dy,
        tester.getTopLeft(_text('Vô hiệu hoá')).dy,
      ];
      expect(order, [...order]..sort());
      expect(order.toSet(), hasLength(5));
    });

    testWidgets('the card "Thông tin" has the button "Sửa" and the values', (
      tester,
    ) async {
      await show(tester, _hoang());

      expect(_button('Sửa'), findsOneWidget);
      expect(tester.getSize(_button('Sửa')).height, 34);
      for (final value in ['0901 234 567', 'hoang@example.com']) {
        expect(_text(value), findsOneWidget, reason: value);
      }
      // The button is at the right of the title, on its line.
      expect(
        tester.getCenter(_button('Sửa')).dx,
        greaterThan(tester.getCenter(_text('Thông tin')).dx),
      );
    });

    testWidgets('the card "Khuôn mặt": ringed in green, "Đã đăng ký", "Đăng ký lại"', (
      tester,
    ) async {
      await show(tester, _hoang());

      expect(_text('Đã đăng ký'), findsOneWidget);
      expect(_text('Chưa đăng ký'), findsNothing);
      expect(_button('Đăng ký lại'), findsOneWidget);
      expect(_button('Đăng ký'), findsNothing);

      final tile = tester
          .widgetList<AzFaceTile>(find.byType(AzFaceTile))
          .singleWhere((tile) => tile.size == 48);
      expect(tile.ring, AppPalette.okRing);
      expect(tile.radius, 12);
    });

    testWidgets('the card "Tài khoản": the button, the switch, the name and the role', (
      tester,
    ) async {
      await show(tester, _hoang());

      expect(_button('Đặt lại mật khẩu'), findsOneWidget);
      expect(_text('Cho phép đăng nhập trên ứng dụng'), findsOneWidget);
      expect(_text('Tên đăng nhập'), findsOneWidget);
      expect(_text('hoanghlm'), findsOneWidget);
      expect(_text('Vai trò'), findsOneWidget);
      expect(_text('Nhân viên'), findsOneWidget);
    });

    testWidgets('the switch shows that the person can sign in, and cannot be turned', (
      tester,
    ) async {
      await show(tester, _hoang());

      // The server cannot give an existing person a login or take it away (D82):
      // the switch says what is and is dimmed, the control of what cannot change.
      final toggle = tester.widget<AzSwitch>(find.byType(AzSwitch));
      expect(toggle.value, isTrue);
      expect(toggle.onChanged, isNull);

      await tester.tap(find.byType(AzSwitch), warnIfMissed: false);
      await tester.pump();
      expect(tester.widget<AzSwitch>(find.byType(AzSwitch)).value, isTrue);
      expect(server.changes, isEmpty);
    });

    testWidgets('"Vô hiệu hoá" ends the page, a whole line wide, 48 high', (
      tester,
    ) async {
      await show(tester, _hoang());

      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(tester.getSize(_button('Vô hiệu hoá')).height, 48);
      // 390 less the 16 of margin at each side.
      expect(tester.getSize(_button('Vô hiệu hoá')).width, 358);
      expect(_button('Kích hoạt lại'), findsNothing);
    });
  });

  group('what HR sees', () {
    testWidgets('the same, but not the password: only an admin sets it', (
      tester,
    ) async {
      await show(tester, _hoang(), caller: _hr);

      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Đăng ký lại'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(_button('Đặt lại mật khẩu'), findsNothing);
      // The card is there with what is true of the account.
      expect(_text('Tài khoản'), findsOneWidget);
      expect(_text('hoanghlm'), findsOneWidget);
    });

    testWidgets('not the button that deactivates an admin', (tester) async {
      await show(tester, _hoang(role: 'admin', id: 20), caller: _hr);

      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsNothing);
      expect(_button('Kích hoạt lại'), findsNothing);
    });

    testWidgets('and nobody deactivates themselves', (tester) async {
      await show(tester, _hoang(role: 'hr', id: 3), caller: _hr);
      expect(_button('Vô hiệu hoá'), findsNothing);

      await show(tester, _boss(), caller: _admin);
      expect(_button('Vô hiệu hoá'), findsNothing);
      // An admin does deactivate another admin.
      await show(tester, _hoang(role: 'admin', id: 20), caller: _admin);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
    });
  });

  group('somebody who has no face', () {
    testWidgets('is "Chưa đăng ký", with a button that enrols, not one that re-enrols', (
      tester,
    ) async {
      await show(tester, _hoang(face: false));

      expect(_text('Chưa đăng ký'), findsOneWidget);
      expect(_text('Đã đăng ký'), findsNothing);
      expect(_button('Đăng ký'), findsOneWidget);
      expect(_button('Đăng ký lại'), findsNothing);

      final tile = tester
          .widgetList<AzFaceTile>(find.byType(AzFaceTile))
          .singleWhere((tile) => tile.size == 48);
      // No green ring on a face that is not there, and no photograph to draw.
      expect(tile.ring, isNull);
      expect(tile.child, isNull);
    });

    testWidgets('the words are amber, as the tag in the list is', (tester) async {
      await show(tester, _hoang(face: false));

      final words = tester.widget<Text>(_text('Chưa đăng ký'));
      expect(words.style?.color, AppPalette.warn);
    });

    testWidgets('a server that did not say has nothing said about it', (
      tester,
    ) async {
      final row = _hoang()..remove('face_enrolled');
      await show(tester, row);

      expect(_text('Khuôn mặt'), findsNothing);
      expect(_button('Đăng ký'), findsNothing);
      expect(_button('Đăng ký lại'), findsNothing);
    });
  });

  group('somebody who cannot sign in', () {
    testWidgets('has the switch off and no login name to show', (tester) async {
      await show(tester, _hoang(login: null));

      expect(tester.widget<AzSwitch>(find.byType(AzSwitch)).value, isFalse);
      expect(_text('Tên đăng nhập'), findsNothing);
      // The role is still a fact about them.
      expect(_text('Vai trò'), findsOneWidget);
    });

    testWidgets('is not offered a password even by an admin', (tester) async {
      await show(tester, _hoang(login: null));
      expect(_button('Đặt lại mật khẩu'), findsNothing);

      await show(tester, _hoang(login: '   '));
      expect(_button('Đặt lại mật khẩu'), findsNothing);
      expect(tester.widget<AzSwitch>(find.byType(AzSwitch)).value, isFalse);
    });
  });

  group('somebody who has left', () {
    testWidgets('has no card for the face, which was deleted with the account', (
      tester,
    ) async {
      await show(tester, _hoang(active: false, face: false));

      expect(_text('Khuôn mặt'), findsNothing);
      expect(_button('Đăng ký'), findsNothing);
      expect(_text('Chưa đăng ký'), findsNothing);
      // The tag in the card at the top says what the row in the list says.
      expect(_text('Đã vô hiệu hoá'), findsOneWidget);
    });

    testWidgets('have the switch off, whatever login name the account still has (D82)', (
      tester,
    ) async {
      // The row keeps the login name of an account the server no longer lets in.
      await show(tester, _hoang(active: false, face: false));

      expect(tester.widget<AzSwitch>(find.byType(AzSwitch)).value, isFalse);
      expect(tester.widget<AzSwitch>(find.byType(AzSwitch)).onChanged, isNull);
      // The name is still a fact about the account, and is shown.
      expect(_text('hoanghlm'), findsOneWidget);
    });

    testWidgets('an admin may bring them back: "Kích hoạt lại" in place of "Vô hiệu hoá"', (
      tester,
    ) async {
      await show(tester, _hoang(active: false, face: false));

      expect(_button('Kích hoạt lại'), findsOneWidget);
      expect(tester.getSize(_button('Kích hoạt lại')).height, 48);
      expect(_button('Vô hiệu hoá'), findsNothing);
      // Details can be corrected, but there is no password to reset for an account
      // that cannot sign in until they are back.
      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Đặt lại mật khẩu'), findsNothing);
    });

    testWidgets('HR cannot: only an admin reactivates', (tester) async {
      await show(tester, _hoang(active: false, face: false), caller: _hr);

      expect(_button('Kích hoạt lại'), findsNothing);
      expect(_button('Vô hiệu hoá'), findsNothing);
      expect(_button('Sửa'), findsOneWidget);
    });
  });

  group('somebody who is not HR or admin', () {
    testWidgets('sees the facts and has no button at all', (tester) async {
      await show(tester, _hoang(), caller: _manager);

      expect(find.byType(AzActionButton), findsNothing);
      expect(_text('Thông tin'), findsOneWidget);
      expect(_text('0901 234 567'), findsOneWidget);
      expect(_text('Đã đăng ký'), findsOneWidget);
      expect(_text('hoanghlm'), findsOneWidget);
    });

    testWidgets('a card of nothing is not drawn when there is no button to fill it', (
      tester,
    ) async {
      final bare = staffRow(30, 'Người Mới', login: null);
      await show(tester, bare, caller: _manager);
      expect(_text('Thông tin'), findsNothing);

      // With the button the card stays, as the way to give it something.
      await show(tester, bare, caller: _hr);
      expect(_text('Thông tin'), findsOneWidget);
      expect(_button('Sửa'), findsOneWidget);
      expect(_text('Số điện thoại'), findsNothing);
    });
  });

  group('what the buttons do', () {
    testWidgets('"Sửa" opens the form; saved, the profile says it changed somebody, and who', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), size: tabletUpright, onChanged: told.call);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa thông tin'), findsOneWidget);
      expect(told.calls, isEmpty);

      // The position is chosen from the list the profile gave the form: the roster's.
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Chức vụ'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(StaffChoicePanel<String>),
          matching: find.text('QA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'position': 'QA'});
      // Once, not about a face, and with the person as the server answered the save.
      expect(told.calls, [false]);
      expect(told.people.single!.id, 2);
      expect(told.people.single!.position, 'QA');
      expect(find.text('Sửa thông tin'), findsNothing);
    });

    testWidgets('"Sửa" closed without saving tells nobody anything', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), size: tabletUpright, onChanged: told.call);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AzActionButton, 'Huỷ'));
      await tester.pumpAndSettle();

      expect(told.calls, isEmpty);
      expect(server.changes, isEmpty);
    });

    testWidgets('"Sửa" given up with "Bỏ" tells nobody anything either', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), size: tabletUpright, onChanged: told.call);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is AzTextBox && w.label == 'Họ tên',
          ),
          matching: find.byType(TextField),
        ),
        'Tên Khác',
      );
      await tester.tap(find.widgetWithText(AzActionButton, 'Huỷ'));
      await tester.pumpAndSettle();
      expect(find.byType(StaffQuestion), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Bỏ'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sửa thông tin'), findsNothing);
      expect(told.calls, isEmpty);
      expect(server.changes, isEmpty);
    });

    testWidgets('"Đăng ký lại" opens the camera screen, and a face enrolled is told as a photo', (
      tester,
    ) async {
      final told = _Told();
      final opened = <int>[];
      await show(
        tester,
        _hoang(),
        onChanged: told.call,
        enrol: (context, employee) async {
          opened.add(employee.id);
          return true;
        },
      );
      // The photograph is drawn again after an enrolment: the key says which.
      expect(find.byKey(const ValueKey('face-photo-2-0')), findsOneWidget);

      await tester.tap(_button('Đăng ký lại'));
      await tester.pumpAndSettle();

      expect(opened, [2]);
      expect(told.calls, [true]);
      expect(find.byKey(const ValueKey('face-photo-2-0')), findsNothing);
      expect(find.byKey(const ValueKey('face-photo-2-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('identity-photo-2-1')), findsOneWidget);
    });

    testWidgets('the same button enrols a first face, and a screen left without an answer is told all the same (D86)', (
      tester,
    ) async {
      final told = _Told();
      final answers = <bool?>[null, false];
      await show(
        tester,
        _hoang(face: false),
        onChanged: told.call,
        enrol: (context, employee) async => answers.removeAt(0),
      );

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();

      // The camera screen answers true only once it has run to its end, a moment
      // after the server has the face. Somebody who goes back in that moment has
      // enrolled the person all the same, and only reading the roster says what the
      // server holds, so the profile says so whatever the screen answered.
      expect(told.calls, [true, true]);
      expect(told.people, [null, null]);
      // The button is still there for the next try.
      expect(_button('Đăng ký'), findsOneWidget);
    });

    testWidgets('the photographs are made again when the screen closes, however it answered', (
      tester,
    ) async {
      await show(
        tester,
        _hoang(),
        onChanged: _Told().call,
        enrol: (context, employee) async => null,
      );
      expect(find.byKey(const ValueKey('face-photo-2-0')), findsOneWidget);

      await tester.tap(_button('Đăng ký lại'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('face-photo-2-1')), findsOneWidget);
    });

    testWidgets('a profile that is gone by the time the screen closes still tells the list', (
      tester,
    ) async {
      final told = _Told();
      final closed = Completer<bool?>();
      await show(
        tester,
        _hoang(face: false),
        onChanged: told.call,
        enrol: (context, employee) => closed.future,
      );

      await tester.tap(_button('Đăng ký'));
      await tester.pump();

      // The tablet is turned, or the page is closed, while the camera is open: this
      // profile is not on screen any more when the screen answers.
      await tester.pumpWidget(staffApp(const SizedBox()));
      await tester.pump();
      expect(find.byType(StaffProfile), findsNothing);

      closed.complete(null);
      await tester.pump();

      expect(told.calls, [true]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Đặt lại mật khẩu" opens the screen that sets one, for this person', (
      tester,
    ) async {
      final opened = <int>[];
      await show(
        tester,
        _hoang(),
        password: (context, employee) async {
          opened.add(employee.id);
          return true;
        },
      );

      await tester.tap(_button('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();

      expect(opened, [2]);
    });
  });

  group('deactivating', () {
    Finder inTheQuestion(String text) =>
        find.descendant(of: find.byType(StaffQuestion), matching: find.text(text));
    Finder confirmButton() => find.descendant(
      of: find.byType(StaffQuestion),
      matching: find.widgetWithText(AzActionButton, 'Vô hiệu hoá'),
    );
    Finder cancelButton() => find.descendant(
      of: find.byType(StaffQuestion),
      matching: find.widgetWithText(AzActionButton, 'Huỷ'),
    );

    /// Opens the question and sends the request, which the server holds until
    /// [hold] is completed.
    Future<void> sendAndHold(WidgetTester tester, Completer<void> hold) async {
      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      server.hold = hold;
      await tester.tap(confirmButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<AzActionButton>(confirmButton()).busy, isTrue);
    }

    testWidgets('on a phone the question is a sheet, and "Huỷ" leaves things as they were', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), onChanged: told.call);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(inTheQuestion('Vô hiệu hoá Hồ Lê Minh Hoàng?'), findsOneWidget);
      // It asks, and does not explain: no line under the question.
      expect(
        find.descendant(of: find.byType(StaffQuestion), matching: find.byType(Text)),
        findsNWidgets(3),
      );

      await tester.tap(cancelButton());
      await tester.pumpAndSettle();

      expect(find.byType(StaffQuestion), findsNothing);
      expect(server.changes, isEmpty);
      expect(told.calls, isEmpty);
    });

    testWidgets('on a phone the sheet is not pulled down, but the Back key and a tap outside close it until it is answered (D91)', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), onChanged: told.call);

      // Whether a sheet can be pulled down is settled when it opens, and this one
      // has a request to make: so not at all. Pulling it does nothing.
      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(StaffQuestion), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.byType(StaffQuestion), findsOneWidget);

      // The Back key closes it while nothing has been asked.
      await pressSystemBack(tester);
      expect(find.byType(StaffQuestion), findsNothing);

      // So does a tap on the dim above it.
      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(find.byType(StaffQuestion), findsNothing);

      expect(server.changes, isEmpty);
      expect(told.calls, isEmpty);
    });

    testWidgets('"Vô hiệu hoá" in the question does it, tells the list who, and says so', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), onChanged: told.call);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(confirmButton());
      await _settle(tester);

      expect(server.changes, ['DELETE /employees/2']);
      expect(told.calls, [false]);
      // The person as the server has them now: stopped, and their face deleted.
      expect(told.people.single!.id, 2);
      expect(told.people.single!.status, EmployeeStatus.inactive);
      expect(told.people.single!.faceEnrolled, isFalse);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(find.text('Đã vô hiệu hoá Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(server.person(2)!['status'], 'inactive');
    });

    testWidgets('on a tablet it is a dialog with the name under the title and nothing empty in it (D84)', (
      tester,
    ) async {
      await show(tester, _hoang(), size: tabletUpright);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffQuestion), findsOneWidget);
      // Its own small layout, and not the frame of a form: that has a body between
      // its header and its footer, which here would be an empty grey strip.
      expect(find.byType(AzDialogFrame), findsNothing);
      // The title and the red button both say it.
      expect(inTheQuestion('Vô hiệu hoá'), findsNWidgets(2));
      expect(inTheQuestion('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(inTheQuestion('Huỷ'), findsOneWidget);

      // From the name to the buttons there is the one gap the layout leaves, and
      // no strip.
      final name = tester.getBottomLeft(inTheQuestion('Hồ Lê Minh Hoàng'));
      final buttons = tester.getTopLeft(cancelButton());
      expect(buttons.dy - name.dy, closeTo(20, 1));
      // The buttons are at the right, as a dialog's are.
      expect(
        tester.getTopRight(confirmButton()).dx,
        greaterThan(tester.getTopRight(cancelButton()).dx),
      );
    });

    testWidgets('a refusal is read where the question was asked, which stays', (
      tester,
    ) async {
      final told = _Told();
      server.refusals['DELETE'] = (
        status: 403,
        error: 'only an admin may deactivate an admin',
      );
      await show(tester, _hoang(), onChanged: told.call);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();

      // "Vô hiệu hoá", the word of the whole interface, and not "ngừng tài khoản".
      expect(
        inTheQuestion('Chỉ quản trị viên mới được vô hiệu hoá tài khoản quản trị.'),
        findsOneWidget,
      );
      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(told.calls, isEmpty);
    });

    testWidgets('and asked again after a refusal, it is done', (tester) async {
      final told = _Told();
      server.refusals['DELETE'] = (
        status: 403,
        error: 'only an admin may deactivate an admin',
      );
      await show(tester, _hoang(), onChanged: told.call);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(told.calls, isEmpty);

      server.refusals.clear();
      await tester.tap(confirmButton());
      await _settle(tester);

      expect(find.byType(StaffQuestion), findsNothing);
      expect(server.changes, ['DELETE /employees/2', 'DELETE /employees/2']);
      expect(told.calls, [false]);
    });

    testWidgets('the refusal of a server that broke is told as that', (
      tester,
    ) async {
      server.refusals['DELETE'] = (status: 500, error: 'internal server error');
      await show(tester, _hoang());

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();

      expect(inTheQuestion('Máy chủ gặp lỗi.'), findsOneWidget);
      expect(find.byType(StaffQuestion), findsOneWidget);
    });

    testWidgets('while it is being done the question cannot be answered again', (
      tester,
    ) async {
      final hold = Completer<void>();
      final told = _Told();
      await show(tester, _hoang(), onChanged: told.call);

      await sendAndHold(tester, hold);

      expect(tester.widget<AzActionButton>(cancelButton()).onPressed, isNull);
      // A second tap on the button that is busy sends nothing more.
      await tester.tap(confirmButton(), warnIfMissed: false);
      await tester.pump();
      expect(server.changes, ['DELETE /employees/2']);

      hold.complete();
      await _settle(tester);
      expect(server.changes, ['DELETE /employees/2']);
      expect(told.calls, [false]);
    });

    testWidgets('two taps before the button is drawn again ask the server once and close one screen', (
      tester,
    ) async {
      final told = _Told();
      await show(tester, _hoang(), onChanged: told.call);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      // `tap` draws no frame, so both taps land on the button as it was.
      await tester.tap(confirmButton());
      await tester.tap(confirmButton());
      await _settle(tester);

      expect(server.changes, ['DELETE /employees/2']);
      expect(told.calls, [false]);
      // The question was closed once, and nothing under it with it.
      expect(find.byType(StaffQuestion), findsNothing);
      expect(find.byType(StaffProfile), findsOneWidget);
    });

    group('while the server is answering, nothing closes the question (D91)', () {
      testWidgets('on a phone: not a pull down, not the Back key, not a tap outside', (
        tester,
      ) async {
        final hold = Completer<void>();
        final told = _Told();
        await show(tester, _hoang(), onChanged: told.call);

        await sendAndHold(tester, hold);

        // Pulled down, as a finger does.
        await tester.drag(find.byType(StaffQuestion), const Offset(0, 500));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StaffQuestion), findsOneWidget);

        // The Back key.
        await pressSystemBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StaffQuestion), findsOneWidget);

        // A tap on the dim above the sheet.
        await tester.tapAt(const Offset(195, 30));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StaffQuestion), findsOneWidget);
        expect(told.calls, isEmpty);

        hold.complete();
        await _settle(tester);

        // The request ended, the question went, and the profile was told who.
        expect(find.byType(StaffQuestion), findsNothing);
        expect(server.changes, ['DELETE /employees/2']);
        expect(told.calls, [false]);
        expect(told.people.single!.status, EmployeeStatus.inactive);
        expect(find.text('Đã vô hiệu hoá Hồ Lê Minh Hoàng'), findsOneWidget);
      });

      testWidgets('on a tablet: not the Back key, not a tap outside', (
        tester,
      ) async {
        final hold = Completer<void>();
        final told = _Told();
        await show(tester, _hoang(), size: tabletUpright, onChanged: told.call);

        await sendAndHold(tester, hold);

        await pressSystemBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StaffQuestion), findsOneWidget);

        await tester.tapAt(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StaffQuestion), findsOneWidget);

        hold.complete();
        await _settle(tester);
        expect(find.byType(StaffQuestion), findsNothing);
        expect(told.calls, [false]);
        expect(told.people.single!.status, EmployeeStatus.inactive);
      });

      testWidgets('a question closed in a way nothing could hold back still has its answer', (
        tester,
      ) async {
        final hold = Completer<void>();
        final told = _Told();
        await show(tester, _hoang(), onChanged: told.call);

        await sendAndHold(tester, hold);

        // What a pull of the sheet used to do: a plain pop, which a `PopScope` does
        // not see. The request is the question's to wait for and not the sheet's.
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(StaffQuestion), findsNothing);
        expect(told.calls, isEmpty);

        hold.complete();
        await _settle(tester);

        expect(server.changes, ['DELETE /employees/2']);
        expect(told.calls, [false]);
        expect(told.people.single!.status, EmployeeStatus.inactive);
        expect(find.text('Đã vô hiệu hoá Hồ Lê Minh Hoàng'), findsOneWidget);
      });

      testWidgets('and one that was closed and then refused says nothing and tells nobody', (
        tester,
      ) async {
        final hold = Completer<void>();
        final told = _Told();
        server.refusals['DELETE'] = (
          status: 403,
          error: 'only an admin may deactivate an admin',
        );
        await show(tester, _hoang(), onChanged: told.call);

        await sendAndHold(tester, hold);
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        hold.complete();
        await _settle(tester);

        expect(told.calls, isEmpty);
        expect(find.textContaining('Đã vô hiệu hoá'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('bringing somebody back', () {
    testWidgets('"Kích hoạt lại" does it at once, tells the list, and says so', (
      tester,
    ) async {
      final told = _Told();
      await show(
        tester,
        _hoang(id: 11, active: false, face: false),
        onChanged: told.call,
      );

      await tester.tap(_button('Kích hoạt lại'));
      await _settle(tester);

      expect(server.changes, ['POST /employees/11/reactivate']);
      expect(told.calls, [false]);
      // And who: the person as the server answered, back at work.
      expect(told.people.single!.id, 11);
      expect(told.people.single!.isActive, isTrue);
      expect(find.text('Đã kích hoạt lại Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(server.person(11)!['status'], 'active');
    });

    testWidgets('a refusal is said in a snack bar, and nothing is told', (
      tester,
    ) async {
      final told = _Told();
      server.refusals['POST'] = (
        status: 403,
        error: 'insufficient privileges',
      );
      await show(
        tester,
        _hoang(id: 11, active: false, face: false),
        onChanged: told.call,
      );

      await tester.tap(_button('Kích hoạt lại'));
      await _settle(tester);

      expect(find.text('Bạn không có quyền thực hiện việc này.'), findsOneWidget);
      expect(told.calls, isEmpty);
      // And the button is there to try again.
      expect(tester.widget<AzActionButton>(_button('Kích hoạt lại')).busy, isFalse);
      expect(tester.widget<AzActionButton>(_button('Kích hoạt lại')).onPressed, isNotNull);
    });

    testWidgets('a second tap while it is being done sends nothing more', (
      tester,
    ) async {
      final hold = Completer<void>();
      await show(tester, _hoang(id: 11, active: false, face: false));

      server.hold = hold;
      await tester.tap(_button('Kích hoạt lại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<AzActionButton>(_button('Kích hoạt lại')).busy, isTrue);

      await tester.tap(_button('Kích hoạt lại'), warnIfMissed: false);
      await tester.pump();
      expect(server.changes, ['POST /employees/11/reactivate']);

      hold.complete();
      await _settle(tester);
    });
  });

  group('the words on it', () {
    testWidgets('no dash, no "check", no "miễn trừ", no bare "chấm"', (
      tester,
    ) async {
      for (final row in [
        _hoang(),
        _hoang(face: false, login: null),
        _hoang(active: false, face: false),
      ]) {
        await show(tester, row);
        final text = allText(tester).toLowerCase();
        expect(text, isNot(contains(String.fromCharCode(0x2014))));
        expect(text, isNot(contains(String.fromCharCode(0x2013))));
        expect(text, isNot(contains('check')));
        expect(text, isNot(contains('miễn trừ')));
        expect(text, isNot(contains('chấm')));
      }
    });
  });

  group('the page a phone opens', () {
    Future<void> openPage(
      WidgetTester tester,
      Map<String, dynamic> row, {
      StaffDirectory? directory,
      StaffCaller caller = _admin,
      StaffScreenOpener? enrol,
    }) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(
        MaterialApp(
          home: StaffProfilePage(
            employee: Employee.fromJson(row),
            directory: directory,
            caller: caller,
            openEnrolment: enrol,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('has the arrow and "Hồ sơ nhân viên", then the profile', (
      tester,
    ) async {
      await openPage(tester, _hoang());

      expect(find.byType(AzBackHeader), findsOneWidget);
      expect(_text('Hồ sơ nhân viên'), findsOneWidget);
      expect(find.byType(StaffProfile), findsOneWidget);
      expect(_button('Sửa'), findsOneWidget);
    });

    testWidgets('asks for dark glyphs on the status bar (D76)', (tester) async {
      await openPage(tester, _hoang());

      final regions = tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .where((region) => region.value == StaffStatusBar.dark);
      expect(regions, isNotEmpty);
    });

    testWidgets('is drawn from the roster, and follows it when it is read again', (
      tester,
    ) async {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      directory.roster = StaffRoster([Employee.fromJson(_hoang())]);
      await openPage(tester, _hoang(), directory: directory);
      expect(_text('IT'), findsNWidgets(2));
      expect(_text('Đã đăng ký'), findsOneWidget);

      // The list page has read the roster again, and the person is another one:
      // a new position, and no face.
      directory.roster = StaffRoster([
        Employee.fromJson(
          _hoang(face: false)..['position'] = 'Kế toán',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(_text('Kế toán'), findsNWidgets(2));
      expect(_text('IT'), findsNothing);
      expect(_text('Chưa đăng ký'), findsOneWidget);
      expect(_button('Đăng ký'), findsOneWidget);
    });

    testWidgets('keeps the person when a reading does not have them', (
      tester,
    ) async {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      directory.roster = StaffRoster([Employee.fromJson(_hoang())]);
      await openPage(tester, _hoang(), directory: directory);

      directory.roster = StaffRoster([Employee.fromJson(_boss())]);
      await tester.pumpAndSettle();

      expect(_text('Hồ Lê Minh Hoàng'), findsOneWidget);
    });

    testWidgets('what it changes is told to the page that holds the roster, with who', (
      tester,
    ) async {
      final told = _Told();
      final directory = StaffDirectory(onChanged: told.call);
      addTearDown(directory.dispose);
      // The positions of the roster are the ones the form of "Sửa" lists.
      directory.roster = StaffRoster([
        Employee.fromJson(_hoang(face: false)),
        Employee.fromJson(staffRow(40, 'Người QA', position: 'QA')),
      ]);
      await openPage(
        tester,
        _hoang(face: false),
        directory: directory,
        caller: _admin,
      );
      // On a phone "Sửa" is a page of its own, opened over this one.
      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Chức vụ'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(StaffChoicePanel<String>),
          matching: find.text('QA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'position': 'QA'});
      expect(told.calls, [false]);
      expect(told.people.single!.position, 'QA');
      // Back on the profile.
      expect(_text('Hồ sơ nhân viên'), findsOneWidget);
    });

    testWidgets('the form it opens lists the positions of the roster it is drawn from', (
      tester,
    ) async {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      directory.roster = StaffRoster([
        Employee.fromJson(_hoang()),
        Employee.fromJson(staffRow(40, 'Người Kế Toán', position: 'Kế toán')),
        Employee.fromJson(staffRow(41, 'Người Đã Nghỉ', position: 'QA', active: false)),
      ]);
      await openPage(tester, _hoang(), directory: directory);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Chức vụ'),
      );
      await tester.pumpAndSettle();

      final labels = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(StaffChoicePanel<String>),
            matching: find.byType(Text),
          ),
        ))
          text.data,
      ];
      // Nobody who has left holds a position the form offers.
      expect(labels, ['Chưa có chức vụ', 'IT', 'Kế toán']);
    });

    testWidgets('a face enrolled in a screen that closes any way tells the roster, as a photo (D86)', (
      tester,
    ) async {
      final told = _Told();
      final directory = StaffDirectory(onChanged: told.call);
      addTearDown(directory.dispose);

      // A real route over the profile, as the camera screen is, that the test closes
      // by the Back key and that answers nothing.
      Future<bool?> camera(BuildContext context, Employee employee) =>
          Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => const Scaffold(body: Center(child: Text('Camera'))),
            ),
          );

      await openPage(
        tester,
        _hoang(face: false),
        directory: directory,
        enrol: camera,
      );
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);
      expect(told.calls, isEmpty);

      // The server has the face by now, and the person goes back before the screen
      // has said so.
      server.enrol(2);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(find.text('Hồ sơ nhân viên'), findsOneWidget);
      expect(told.calls, [true]);
    });
  });

  group('the roster as a directory', () {
    test('finds a person by id in the latest reading', () {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      expect(directory.person(2), isNull);

      directory.roster = StaffRoster([
        Employee.fromJson(_hoang()),
        Employee.fromJson(_boss()),
      ]);
      expect(directory.person(2)!.fullName, 'Hồ Lê Minh Hoàng');
      expect(directory.person(14)!.employeeCode, 'ADMIN');
      expect(directory.person(99), isNull);
    });

    test('tells those that listen when a new reading arrives, and not twice for one', () {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      var heard = 0;
      directory.addListener(() => heard++);

      final reading = StaffRoster([Employee.fromJson(_hoang())]);
      directory.roster = reading;
      directory.roster = reading;
      expect(heard, 1);
      directory.roster = StaffRoster([Employee.fromJson(_boss())]);
      expect(heard, 2);
    });

    test('has the positions of the latest reading, and none before the first', () {
      final directory = StaffDirectory(onChanged: _nobody);
      addTearDown(directory.dispose);
      expect(directory.positions, isEmpty);

      directory.roster = StaffRoster([
        Employee.fromJson(_hoang()),
        Employee.fromJson(staffRow(40, 'Người Kế Toán', position: 'Kế toán')),
      ]);
      expect(directory.positions, ['IT', 'Kế toán']);
    });

    test('passes a change on to the page, and whether it was a face, and who', () async {
      final told = _Told();
      final directory = StaffDirectory(onChanged: told.call);
      addTearDown(directory.dispose);
      final person = Employee.fromJson(_hoang());

      await directory.changed();
      await directory.changed(photo: true);
      await directory.changed(person: person);

      expect(told.calls, [false, true, false]);
      expect(told.people, [null, null, person]);
    });
  });

  // Measured with the real fonts, not looked at: a paragraph that has a limit on its
  // lines and did not fit in it is cut, and `cutText` finds every one. 360 dp is the
  // narrowest phone, and 1.3 the most the system's text is allowed to grow to.
  group('at 360 dp and the largest text, nothing in the profile is cut', () {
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
      'somebody who has left': _hoang(active: false, face: false),
      'the admin, who has no group': _boss(),
    };

    for (final entry in people.entries) {
      testWidgets('the profile of ${entry.key}', (tester) async {
        growText(tester);
        await show(tester, entry.value, size: narrowPhone);

        expect(cutText(tester, find.byType(StaffProfile)), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('and the question before a deactivation, in its sheet', (
      tester,
    ) async {
      growText(tester);
      await show(tester, _hoang(), size: narrowPhone);
      await tester.ensureVisible(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(cutText(tester, find.byType(StaffQuestion)), isEmpty);
    });
  });
}
