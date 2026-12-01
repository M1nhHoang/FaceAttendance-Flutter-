import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/staff/staff_account_rules.dart';
import 'package:flutter_application_1/pages/staff/staff_password.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/pages/staff/staff_question.dart';
import 'package:flutter_application_1/pages/staff/staff_rules.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// The form that sets somebody's password (slice S10, boards 17 and 20, decisions D123
/// and D124): a sheet on a phone and a dialog on a tablet, what is checked before
/// anything is sent, what is sent, what the two small buttons do, and what closes it.

const _admin = StaffCaller(role: Role.admin, id: 14);

Map<String, dynamic> _hoang() => staffRow(
  2,
  'Hồ Lê Minh Hoàng',
  position: 'IT',
  team: 'AZ',
  groupId: 3,
  phone: '0901 234 567',
  login: 'hoanghlm',
);

Employee _employee() => Employee.fromJson(_hoang());

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AzTextBox && w.label == label),
  matching: find.byType(TextField),
);

Finder _whole(String label) =>
    find.byWidgetPredicate((w) => w is AzTextBox && w.label == label);

Finder _eye(String label) => find.descendant(
  of: _whole(label),
  matching: find.byType(AzIconTile),
);

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

const _new = 'Mật khẩu mới';
const _again = 'Nhập lại mật khẩu mới';

String _typed(WidgetTester tester, String label) =>
    tester.widget<TextField>(_box(label)).controller!.text;

bool _hidden(WidgetTester tester, String label) =>
    tester.widget<TextField>(_box(label)).obscureText;

/// The words under a box, if it has any.
String? _errorOf(WidgetTester tester, String label) =>
    tester.widget<AzTextBox>(_whole(label)).errorText;

/// What was put on the clipboard, by a test that listens for it.
class _Clipboard {
  String? text;
}

void _listenToClipboard(WidgetTester tester, _Clipboard into) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        into.text = (call.arguments as Map)['text'] as String?;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  late StaffFakeServer server;
  useStaffServer(
    () => StaffFakeServer([_hoang()]),
    onMade: (made) => server = made,
  );

  /// Opens the form in a window of [size]. [answers] gets what it answered each time it
  /// closed. [send] stands in for the request.
  Future<void> open(
    WidgetTester tester, {
    Size size = phoneWindow,
    List<bool>? answers,
    StaffSendPassword? send,
  }) async {
    setWindow(tester, size);
    await tester.pumpWidget(
      staffApp(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                final done = await showStaffPasswordReset(
                  context,
                  _employee(),
                  send: send,
                );
                answers?.add(done);
              },
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(_box(label), text);
    await tester.pump();
  }

  group('on a phone it is a sheet (board 17)', () {
    testWidgets('the title, who it is for, two boxes with their eyes, the two small '
        'buttons and "Cập nhật"', (tester) async {
      await open(tester);

      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(find.text('Đặt lại mật khẩu'), findsOneWidget);
      // The name and the login name, joined by the board's dot.
      expect(find.text('Hồ Lê Minh Hoàng · hoanghlm'), findsOneWidget);
      expect(_box(_new), findsOneWidget);
      expect(_box(_again), findsOneWidget);
      expect(_eye(_new), findsOneWidget);
      expect(_eye(_again), findsOneWidget);
      expect(_button('Tạo ngẫu nhiên'), findsOneWidget);
      expect(_button('Sao chép'), findsOneWidget);
      expect(_button('Cập nhật'), findsOneWidget);
      // The one button of a sheet is its foot: there is no "Huỷ".
      expect(_button('Huỷ'), findsNothing);
      // In the order of the board.
      final order = [
        tester.getTopLeft(find.text('Đặt lại mật khẩu')).dy,
        tester.getTopLeft(_box(_new)).dy,
        tester.getTopLeft(_box(_again)).dy,
        tester.getTopLeft(_button('Tạo ngẫu nhiên')).dy,
        tester.getTopLeft(_button('Cập nhật')).dy,
      ];
      expect(order, [...order]..sort());
      // "Cập nhật" fills the width, 50 high.
      expect(tester.getSize(_button('Cập nhật')).height, 50);
    });

    testWidgets('the boxes are not marked required: the board has no star', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('$_new *', findRichText: true), findsNothing);
      expect(find.text(_new, findRichText: true), findsOneWidget);
    });

    testWidgets('the sheet cannot be pulled down', (tester) async {
      await open(tester);

      await tester.drag(
        find.text('Đặt lại mật khẩu'),
        const Offset(0, 500),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(find.byType(StaffPasswordReset), findsOneWidget);
    });
  });

  group('on a tablet it is a dialog (boards 20)', () {
    testWidgets('440 wide, who it is for under the title, "Huỷ" and "Cập nhật"', (
      tester,
    ) async {
      await open(tester, size: tabletSideways);

      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(tester.getSize(find.byType(AzDialogFrame)).width, 440);
      expect(find.text('Đặt lại mật khẩu'), findsOneWidget);
      expect(find.text('Hồ Lê Minh Hoàng · hoanghlm'), findsOneWidget);
      expect(_button('Huỷ'), findsOneWidget);
      expect(_button('Cập nhật'), findsOneWidget);
      // The footer's buttons are at the right, "Cập nhật" last.
      expect(
        tester.getCenter(_button('Cập nhật')).dx,
        greaterThan(tester.getCenter(_button('Huỷ')).dx),
      );
    });

    testWidgets('on the office tablet it is a dialog too', (tester) async {
      await open(tester, size: officeUpright);

      expect(find.byType(AzDialogFrame), findsOneWidget);
    });
  });

  group('the passwords', () {
    testWidgets('are hidden, and each eye shows its own', (tester) async {
      await open(tester);

      expect(_hidden(tester, _new), isTrue);
      expect(_hidden(tester, _again), isTrue);
      expect(tester.widget<AzIconTile>(_eye(_new)).label, 'Hiện mật khẩu');

      await tester.tap(_eye(_new));
      await tester.pump();

      expect(_hidden(tester, _new), isFalse);
      expect(_hidden(tester, _again), isTrue);
      expect(tester.widget<AzIconTile>(_eye(_new)).label, 'Ẩn mật khẩu');

      await tester.tap(_eye(_new));
      await tester.pump();
      expect(_hidden(tester, _new), isTrue);
    });

    testWidgets('the keyboard corrects nothing and learns nothing in them', (
      tester,
    ) async {
      await open(tester);

      for (final label in [_new, _again]) {
        final field = tester.widget<TextField>(_box(label));
        expect(field.autocorrect, isFalse, reason: label);
        expect(field.enableSuggestions, isFalse, reason: label);
        expect(field.keyboardType, TextInputType.visiblePassword, reason: label);
      }
    });
  });

  group('what is checked before anything is sent', () {
    testWidgets('an empty form says one thing, under the first box', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(_errorOf(tester, _new), StaffAccountRules.newPasswordMissing);
      expect(_errorOf(tester, _again), isNull);
      expect(server.changes, isEmpty);
      expect(find.byType(StaffPasswordReset), findsOneWidget);
    });

    testWidgets('a password shorter than six is refused', (tester) async {
      await open(tester);
      await type(tester, _new, 'abc12');
      await type(tester, _again, 'abc12');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(_errorOf(tester, _new), 'Mật khẩu cần ít nhất 6 ký tự.');
      expect(server.changes, isEmpty);
    });

    testWidgets('a password over 72 bytes is refused (the server answers a 500)', (
      tester,
    ) async {
      await open(tester);
      final long = 'ế' * 25;
      await type(tester, _new, long);
      await type(tester, _again, long);

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(_errorOf(tester, _new), 'Mật khẩu quá dài.');
      expect(server.changes, isEmpty);
    });

    testWidgets('a space at either end is refused, and not trimmed', (tester) async {
      // The sign-in screen trims what it sends: such a password could not be used.
      await open(tester);
      for (final padded in [' matkhau1', 'matkhau1 ']) {
        await type(tester, _new, padded);
        await type(tester, _again, padded);
        await tester.tap(_button('Cập nhật'));
        await tester.pumpAndSettle();
        expect(
          _errorOf(tester, _new),
          'Mật khẩu không được bắt đầu hay kết thúc bằng dấu cách.',
          reason: '"$padded"',
        );
        expect(_typed(tester, _new), padded);
      }
      expect(server.changes, isEmpty);
    });

    testWidgets('the second box has to be typed, and the same', (tester) async {
      await open(tester);
      await type(tester, _new, 'abcdef');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(_errorOf(tester, _new), isNull);
      expect(_errorOf(tester, _again), 'Nhập lại mật khẩu mới.');

      await type(tester, _again, 'abcdeF');
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(_errorOf(tester, _again), 'Hai mật khẩu không khớp.');
      expect(server.changes, isEmpty);
    });

    testWidgets('"Hai mật khẩu không khớp." goes when either box is changed', (
      tester,
    ) async {
      await open(tester);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdeg');
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(_errorOf(tester, _again), StaffAccountRules.confirmMismatch);

      await type(tester, _new, 'abcdeg');
      expect(_errorOf(tester, _again), isNull);

      await type(tester, _again, 'abcdex');
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(_errorOf(tester, _again), StaffAccountRules.confirmMismatch);
      await type(tester, _again, 'abcdeg');
      expect(_errorOf(tester, _again), isNull);
    });
  });

  group('"Tạo ngẫu nhiên" and "Sao chép" (decision D122)', () {
    testWidgets('a password made up goes in both boxes, shown, and meets the rules', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(_button('Tạo ngẫu nhiên'));
      await tester.pump();

      final made = _typed(tester, _new);
      expect(made, hasLength(10));
      expect(_typed(tester, _again), made);
      expect(_hidden(tester, _new), isFalse);
      expect(_hidden(tester, _again), isFalse);
      expect(StaffAccountRules.password(made), isNull);
      // A second one is another.
      await tester.tap(_button('Tạo ngẫu nhiên'));
      await tester.pump();
      expect(_typed(tester, _new), isNot(made));
    });

    testWidgets('"Sao chép" is dimmed with nothing to copy, copies the new password, '
        'and ticks for a moment', (tester) async {
      final clipboard = _Clipboard();
      _listenToClipboard(tester, clipboard);
      await open(tester);

      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).onPressed,
        isNull,
      );

      await type(tester, _new, 'pass word 1');
      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).onPressed,
        isNotNull,
      );

      await tester.tap(_button('Sao chép'));
      await tester.pump();
      expect(clipboard.text, 'pass word 1');
      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).icon,
        AzIcons.checkCircle,
      );

      await tester.pump(StaffCopyButton.tick);
      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).icon,
        AzIcons.copy,
      );
    });
  });

  group('"Cập nhật"', () {
    testWidgets('sends the password as it was typed, closes, and says so', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, answers: answers);
      // A space inside a password is one of its characters.
      await type(tester, _new, 'pass word 1');
      await type(tester, _again, 'pass word 1');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(server.changes, ['PATCH /employees/2']);
      expect(server.bodies.single, {'password': 'pass word 1'});
      expect(find.byType(StaffPasswordReset), findsNothing);
      expect(answers, [true]);
      expect(
        find.text('Đã đặt lại mật khẩu cho Hồ Lê Minh Hoàng'),
        findsOneWidget,
      );
    });

    testWidgets('a refusal of the server is said in the form, and the form stays', (
      tester,
    ) async {
      server.refusals['PATCH'] = (
        status: 403,
        error: "only an admin may set another person's password",
      );
      await open(tester);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdef');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(
        find.text('Chỉ quản trị viên mới được đặt lại mật khẩu của người khác.'),
        findsOneWidget,
      );
      expect(find.byType(StaffPasswordReset), findsOneWidget);
      // What was typed is still there, to send again.
      expect(_typed(tester, _new), 'abcdef');
      expect(
        tester.widget<AzActionButton>(_button('Cập nhật')).busy,
        isFalse,
      );
    });

    testWidgets('no answer in time: it is said, and the form is not left spinning', (
      tester,
    ) async {
      await open(tester);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdef');
      final hold = Completer<void>();
      server.hold = hold;

      await tester.tap(_button('Cập nhật'));
      await tester.pump();
      // The app gives up on the answer after 15 seconds.
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();

      expect(find.text('Máy chủ không trả lời.'), findsOneWidget);
      expect(
        tester.widget<AzActionButton>(_button('Cập nhật')).busy,
        isFalse,
      );
      expect(find.byType(StaffPasswordReset), findsOneWidget);
      // Sending the same password again does no harm, and is allowed.
      hold.complete();
      await tester.pumpAndSettle();
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(find.byType(StaffPasswordReset), findsNothing);
    });

    testWidgets('a fault of the server is told as one', (tester) async {
      server.refusals['PATCH'] = (status: 500, error: 'internal server error');
      await open(tester, size: tabletSideways);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdef');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      // In the footer of the dialog.
      expect(
        find.descendant(
          of: find.byType(AzDialogFrame),
          matching: find.text('Máy chủ gặp lỗi.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('while it is being sent nothing closes it and nothing is sent twice', (
      tester,
    ) async {
      final answers = <bool>[];
      await open(tester, answers: answers);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdef');
      final hold = Completer<void>();
      server.hold = hold;

      await tester.tap(_button('Cập nhật'));
      await tester.pump();
      // Nothing in it can be used meanwhile: the eyes and the two small buttons.
      expect(tester.widget<AzIconTile>(_eye(_new)).onPressed, isNull);
      expect(tester.widget<AzIconTile>(_eye(_again)).onPressed, isNull);
      expect(
        tester.widget<AzActionButton>(_button('Tạo ngẫu nhiên')).onPressed,
        isNull,
      );
      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).onPressed,
        isNull,
      );
      await tester.tap(_button('Cập nhật'), warnIfMissed: false);
      await tester.pump();
      await pressSystemBack(tester, settle: false);
      await tester.pump();
      // Not even asked about: "Bỏ thay đổi?" would close it.
      expect(find.byType(StaffQuestion), findsNothing);
      // A tap outside the sheet, on the dim above it.
      await tester.tapAt(const Offset(195, 40));
      await tester.pump();

      expect(find.byType(StaffPasswordReset), findsOneWidget);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(server.changes, ['PATCH /employees/2']);

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(StaffPasswordReset), findsNothing);
      expect(answers, [true]);
    });

    testWidgets('a failure that is not an answer of the API: "Máy chủ gặp lỗi.", and the '
        'form is not left spinning (main session, 2026-11-27)', (tester) async {
      final answers = <bool>[];
      var sent = 0;
      await open(
        tester,
        answers: answers,
        send: (employeeId, password) async {
          sent++;
          // The API layer never throws this: it stands for a fault below the form.
          if (sent == 1) throw StateError('a fault below the form');
        },
      );
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdef');

      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      // Reported, as a fault of the code is.
      expect(tester.takeException(), isA<StateError>());
      expect(find.text(StaffPasswordReset.failed), findsOneWidget);
      expect(find.byType(StaffPasswordReset), findsOneWidget);
      expect(tester.widget<AzActionButton>(_button('Cập nhật')).busy, isFalse);

      // Sent again, it goes through.
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();
      expect(sent, 2);
      expect(find.byType(StaffPasswordReset), findsNothing);
      expect(answers, [true]);
    });
  });

  group('closing it (decision D89 of the form of "Sửa")', () {
    testWidgets('with nothing typed it closes at once', (tester) async {
      final answers = <bool>[];
      await open(tester, answers: answers);

      await pressSystemBack(tester);

      expect(find.byType(StaffPasswordReset), findsNothing);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(answers, [false]);
    });

    testWidgets('with something typed it asks "Bỏ thay đổi?": "Huỷ" keeps it, "Bỏ" '
        'closes it, and nothing is sent', (tester) async {
      final answers = <bool>[];
      await open(tester, answers: answers);
      await type(tester, _new, 'abc');

      await pressSystemBack(tester);
      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Huỷ'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StaffPasswordReset), findsOneWidget);
      expect(_typed(tester, _new), 'abc');

      await pressSystemBack(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Bỏ'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StaffPasswordReset), findsNothing);
      expect(answers, [false]);
      expect(server.changes, isEmpty);
    });

    testWidgets('something typed in the second box alone counts too', (tester) async {
      await open(tester);
      await type(tester, _again, 'abc');

      await pressSystemBack(tester);
      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(find.byType(StaffPasswordReset), findsOneWidget);
    });

    testWidgets('a tablet: the close button, "Huỷ" and a tap outside ask too', (
      tester,
    ) async {
      await open(tester, size: tabletSideways);
      await type(tester, _new, 'abc');

      for (final close in <Future<void> Function()>[
        () => tester.tap(
          find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'),
        ),
        () => tester.tap(_button('Huỷ')),
        () => tester.tapAt(const Offset(20, 20)),
      ]) {
        await close();
        await tester.pumpAndSettle();
        expect(find.byType(StaffQuestion), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(StaffQuestion),
            matching: find.widgetWithText(AzActionButton, 'Huỷ'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(StaffPasswordReset), findsOneWidget);
      }
    });
  });

  group('small windows', () {
    testWidgets('the office tablet on its side with the keyboard up: the box being '
        'typed in is in view (decision D124)', (tester) async {
      await open(tester, size: officeSideways);
      tester.view.padding = const FakeViewPadding(top: 24 * 2);
      tester.view.viewPadding = const FakeViewPadding(top: 24 * 2);
      await tester.pumpAndSettle();

      await tester.ensureVisible(_box(_again));
      await tester.pumpAndSettle();
      await tester.tap(_box(_again));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 322 * 2);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      final viewport = tester.getRect(
        find
            .descendant(
              of: find.byType(AzDialogFrame),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
      );
      final box = tester.getRect(_box(_again));
      expect(box.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(box.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      // The whole box, its label too, and not only the line being typed in.
      final whole = tester.getRect(_whole(_again));
      expect(whole.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(whole.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      // 8 above the keyboard and not 32, to leave the boxes the room (decision D96).
      final frame = tester.getRect(find.byType(AzDialogFrame));
      expect(officeSideways.height - 322 - frame.bottom, closeTo(8, 0.5));
      expect(tester.takeException(), isNull);
    });

    Rect sheetBody(WidgetTester tester) => tester.getRect(
      find
          .descendant(
            of: find.byType(AzSheetFrame),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );

    testWidgets('a phone on its side, the keyboard changing: the box being typed in is '
        'brought back whole, its label too, and not only the line typed in (D124)', (
      tester,
    ) async {
      await open(tester, size: phoneSideways);
      await tester.ensureVisible(_box(_again));
      await tester.pumpAndSettle();
      await tester.tap(_box(_again));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200 * 2);
      await tester.pumpAndSettle();
      // The sheet has its own scroll view around the form: the form looks again once
      // the window has settled.
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      // Scrolled until the label is just above what shows, the line typed in still
      // in sight: the keyboard's own way of keeping the line in view leaves it so.
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(AzSheetFrame),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final viewport = sheetBody(tester);
      position.jumpTo(
        position.pixels + tester.getRect(_whole(_again)).top - viewport.top + 10,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(_whole(_again)).top, lessThan(viewport.top));
      expect(tester.getRect(_box(_again)).top, greaterThan(viewport.top));

      // The keyboard changes its height, as it does for another layout of keys.
      tester.view.viewInsets = const FakeViewPadding(bottom: 220 * 2);
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      final after = sheetBody(tester);
      final whole = tester.getRect(_whole(_again));
      expect(whole.top, greaterThanOrEqualTo(after.top - 0.5));
      expect(whole.bottom, lessThanOrEqualTo(after.bottom + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone on its side with the keyboard up: the first box that is wrong '
        'is brought into view', (tester) async {
      await open(tester, size: phoneSideways);
      await type(tester, _again, 'abcdef');
      await tester.ensureVisible(_box(_again));
      await tester.pumpAndSettle();
      await tester.tap(_box(_again));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200 * 2);
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      final viewport = sheetBody(tester);
      // While the second box is typed in, the first is above what shows.
      expect(tester.getRect(_whole(_new)).top, lessThan(viewport.top));

      // The keyboard's own button sends the form, the first box empty.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_errorOf(tester, _new), 'Nhập mật khẩu mới.');
      final box = tester.getRect(_whole(_new));
      expect(box.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(box.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
    });

    testWidgets('a phone 360 wide at the largest text: nothing is cut', (
      tester,
    ) async {
      growText(tester);
      await open(tester, size: narrowPhone);
      expect(cutText(tester, find.byType(StaffPasswordReset)), isEmpty);

      // A password made up, shown in both boxes.
      await tester.tap(_button('Tạo ngẫu nhiên'));
      await tester.pump();

      expect(cutText(tester, find.byType(StaffPasswordReset)), isEmpty);
      expect(tester.takeException(), isNull);
      // The two small buttons fit side by side in a sheet 320 wide inside.
      expect(
        tester.getTopLeft(_button('Sao chép')).dy,
        tester.getTopLeft(_button('Tạo ngẫu nhiên')).dy,
      );
    });

    testWidgets('errors under the boxes at the largest text are whole', (
      tester,
    ) async {
      growText(tester);
      await open(tester, size: narrowPhone);
      await type(tester, _new, 'abcdef');
      await type(tester, _again, 'abcdeg');
      await tester.tap(_button('Cập nhật'));
      await tester.pumpAndSettle();

      expect(find.text('Hai mật khẩu không khớp.'), findsOneWidget);
      expect(cutText(tester, find.byType(StaffPasswordReset)), isEmpty);
    });
  });

  group('from the profile (decision D85, replaced)', () {
    testWidgets('an admin\'s "Đặt lại mật khẩu" opens this form for the person', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(
        staffApp(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: StaffProfile(employee: _employee(), caller: _admin),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(_button('Đặt lại mật khẩu'));
      await tester.tap(_button('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffPasswordReset), findsOneWidget);
      expect(find.text('Hồ Lê Minh Hoàng · hoanghlm'), findsOneWidget);
      // The old screen is not opened any more.
      expect(find.byType(AzSheetFrame), findsOneWidget);
    });

    testWidgets('not on one\'s own profile, an admin\'s included (D123)', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(
        staffApp(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: StaffProfile(
              // The admin looking at their own profile: one's own password is changed
              // on the Settings tab, which asks for the old one.
              employee: Employee.fromJson(
                staffRow(14, 'Administrator 1', role: 'admin', login: 'admin'),
              ),
              caller: _admin,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_button('Đặt lại mật khẩu'), findsNothing);
      // The rest of the card is there.
      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('admin'), findsOneWidget);
    });
  });
}
