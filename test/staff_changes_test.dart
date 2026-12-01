import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/employee_list_page.dart';
import 'package:flutter_application_1/pages/staff/staff_enrolment.dart';
import 'package:flutter_application_1/pages/staff/staff_form.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/pages/staff/staff_question.dart';
import 'package:flutter_application_1/utils/route_observer.dart';
import 'package:flutter_application_1/widgets/widgets.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

import 'staff_test_support.dart';

/// The list and the profile together (decision D86): somebody is changed from the
/// profile, and the list shows them as the server answered, reads the roster again,
/// once, and both are drawn from the new reading. Beside the list on a tablet, and as
/// a page over it on a phone.
///
/// The server is the shared fake, which changes its people the way the real one does,
/// so that a roster read after a change shows the change. It counts the reads.

/// In the server's order: by group, then by name, the person with no group last.
List<Map<String, dynamic>> _board() => [
  staffRow(
    2,
    'Hồ Lê Minh Hoàng',
    position: 'IT',
    team: 'AZ',
    groupId: 3,
    phone: '0901 234 567',
    email: 'hoang@example.com',
    login: 'hoang',
  ),
  staffRow(
    1,
    'Trần Quang Dương',
    position: 'IT',
    team: 'AZ',
    groupId: 3,
    phone: '0902 000 111',
    login: 'duong',
  ),
  staffRow(
    6,
    'Châu Đoàn Anh Thư',
    position: 'BIM',
    team: 'BIM',
    groupId: 2,
    phone: '0903 000 222',
    login: 'thu',
  ),
  staffRow(
    13,
    'Đinh Quốc Tuấn',
    position: 'BIM',
    team: 'BIM',
    groupId: 2,
    active: false,
    face: false,
    login: 'tuan',
  ),
  staffRow(
    99,
    'Administrator 1',
    code: 'ADMIN',
    role: 'admin',
    login: 'admin',
    phone: '0900 000 000',
  ),
];

Widget _app({bool rail = false, StaffScreenOpener? enrol}) => MaterialApp(
  theme: AppTheme.build(),
  // The app's own, as `main.dart` hands it to the navigator: the page hears a
  // screen opened over it close through this.
  navigatorObservers: [routeObserver],
  home: Scaffold(
    backgroundColor: AppPalette.page,
    body: rail
        ? Row(
            children: [
              const SizedBox(width: AppLayout.railWidth),
              Expanded(child: EmployeeListPage(openEnrolment: enrol)),
            ],
          )
        : EmployeeListPage(openEnrolment: enrol),
  ),
);

/// The camera screen, as far as the profile knows it: a page over whatever opened it,
/// that answers true when it has run to its end. The stand-in is closed by the test,
/// with the Back key, and answers nothing.
Future<bool?> _camera(BuildContext context, Employee employee) =>
    Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const Scaffold(body: Center(child: Text('Camera'))),
      ),
    );

/// The moments of one photograph, which the test steers with them: when the frame is
/// made (the camera put away, the picture encoded), and when the server answers.
class _Photograph {
  final made = Completer<void>();
  final answered = Completer<void>();

  /// How many requests the camera screen sent: none when it was left before the frame
  /// was made.
  int sent = 0;
}

/// The camera screen in the moments that matter for a profile that waits for it: the
/// shutter ("Chụp") is pressed, the frame takes its time to be made, the photograph is
/// sent and the server takes its time to answer, and the person goes back at any of
/// them. It is opened the way the profile opens the real one, with an
/// [EnrolmentProgress], and does what the real one does from the shutter, in its
/// order (`AddUserPage._captureAndSend`): the attempt is started first, before
/// anything is awaited; the frame is made; the screen asks whether it was left meanwhile
/// ([enrolmentScreenLeft], which a screen that is popped still being drawn for the
/// length of its transition can only learn from the route) and sends nothing if it
/// was; and the attempt ends when the server has answered. The test closes the screen
/// with the Back key, and says when [_Photograph.made] and [_Photograph.answered].
///
/// [asksIfLeft] false makes it a screen that sends all the same: the profile is to be
/// told the right thing whatever the screen does, since the attempt began at the
/// shutter.
class _ShutterCamera extends StatelessWidget {
  const _ShutterCamera({
    required this.progress,
    required this.server,
    required this.employeeId,
    required this.photograph,
    this.asksIfLeft = true,
  });

  final EnrolmentProgress progress;
  final StaffFakeServer server;
  final int employeeId;
  final _Photograph photograph;
  final bool asksIfLeft;

  Future<void> _shutter(BuildContext context) async {
    final attempt = progress.start();
    try {
      await photograph.made.future;
      if (!context.mounted) return;
      if (asksIfLeft && enrolmentScreenLeft(context)) return;
      photograph.sent++;
      await photograph.answered.future;
      // The server has the face by the time it answers.
      server.enrol(employeeId);
      attempt.finish(taken: true);
    } finally {
      attempt.finish(taken: false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Camera'),
          TextButton(
            onPressed: () => unawaited(_shutter(context)),
            child: const Text('Chụp'),
          ),
        ],
      ),
    ),
  );
}

StaffScreenOpener _shutterCamera(
  StaffFakeServer server,
  _Photograph photograph, {
  bool asksIfLeft = true,
}) =>
    (context, employee) => openEnrolmentWith(
      context,
      screen: (progress) => _ShutterCamera(
        progress: progress,
        server: server,
        employeeId: employee.id,
        photograph: photograph,
        asksIfLeft: asksIfLeft,
      ),
    );

Finder _rowOf(int id) =>
    find.byKey(ValueKey('staff-row-$id'), skipOffstage: false);

Finder _chip(String label) => find.widgetWithText(AzFilterChip, label);

Finder _inProfile(String text) =>
    find.descendant(of: find.byType(StaffProfile), matching: find.text(text));

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

Finder _inTheQuestion(Finder finder) =>
    find.descendant(of: find.byType(StaffQuestion), matching: finder);

/// Opens the position box of the form and chooses [position] from the list the roster
/// gave it.
Future<void> _choosePosition(WidgetTester tester, String position) async {
  await tester.tap(
    find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Chức vụ'),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(StaffChoicePanel<String>),
      matching: find.text(position),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, int id) async {
  await tester.ensureVisible(_rowOf(id));
  await tester.pumpAndSettle();
  await tester.tap(_rowOf(id));
  await tester.pumpAndSettle();
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(_chip(label));
  await tester.pumpAndSettle();
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

/// Lets what has been started finish without waiting for a snack bar to go.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Waits for the snack bar that is on screen to go (it stays four seconds) and for the
/// one queued behind it to come in.
Future<void> _untilNextSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 4));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

int? _chipCount(WidgetTester tester, String label) =>
    tester.widget<AzFilterChip>(_chip(label)).count;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  late StaffFakeServer server;
  // In the real server's order after a change too: somebody whose group is changed
  // moves to their new group, and the first of the list may be somebody else.
  useStaffServer(
    () => StaffFakeServer(_board(), sorted: true),
    onMade: (made) => server = made,
  );

  Future<void> pump(
    WidgetTester tester, {
    required Size window,
    bool rail = false,
    String role = 'admin',
    StaffScreenOpener? enrol,
  }) async {
    // Administrator 1 is the person signed in, as in the test database.
    await signInAs(role, id: 99);
    setWindow(tester, window);
    await tester.pumpWidget(_app(rail: rail, enrol: enrol));
    await tester.pumpAndSettle();
  }

  group('on a tablet, with the profile beside the list', () {
    testWidgets('the profile is told it can say it changed somebody', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      final profile = tester.widget<StaffProfile>(find.byType(StaffProfile));
      expect(profile.onChanged, isNotNull);
      // The buttons are the signed-in admin's.
      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
    });

    testWidgets('an edit is read once, and the list and the profile show it', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);
      expect(server.rosterRequests, hasLength(1));
      expect(find.text('IT · NV0002'), findsOneWidget);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      // The roster holds BIM and IT: the position box lists those.
      await _choosePosition(tester, 'BIM');
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'position': 'BIM'});
      // The dialog closing and the profile asking for the roster are two reasons to
      // read it, and one read answers both.
      expect(server.rosterRequests, hasLength(2));
      expect(find.text('BIM · NV0002'), findsOneWidget);
      expect(find.text('IT · NV0002'), findsNothing);
      // The profile is the same person, with the new position, in the tag and in the
      // card.
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(_inProfile('BIM'), findsNWidgets(2));
      expect(_inProfile('IT'), findsNothing);
    });

    testWidgets('the profile stays on the person whose group was changed, who was '
        'the first and was never tapped', (tester) async {
      await pump(tester, window: tabletSideways, rail: true);
      // Nobody has been tapped: the column shows the first of the list, which is
      // Hồ Lê Minh Hoàng, the first of AZ.
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Nhóm'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(StaffChoicePanel<int?>),
          matching: find.text('BIM'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'group_id': 2});
      // He is in BIM now, and Trần Quang Dương, who stayed in AZ, is the first of the
      // list; the profile is still the one that was changed.
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(_inProfile('Trần Quang Dương'), findsNothing);
      // The premise: the reading did move him below Trần Quang Dương, who was below
      // him before, so that "the first of the list" is somebody else now.
      expect(
        tester.getTopLeft(_rowOf(2)).dy,
        greaterThan(tester.getTopLeft(_rowOf(1)).dy),
      );
    });

    testWidgets('the form lists the positions of the roster, and no other', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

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
      // Those who are still here: IT twice, BIM once. The one who has left is a BIM
      // too, and the admin has no position.
      expect(labels, ['Chưa có chức vụ', 'BIM', 'IT']);
    });

    testWidgets('a form closed without saving changes nothing in the roster', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await _choosePosition(tester, 'BIM');
      await tester.tap(find.widgetWithText(AzActionButton, 'Huỷ'));
      await tester.pumpAndSettle();
      // Something was chosen and not saved, so it is asked.
      expect(find.byType(StaffQuestion), findsOneWidget);
      await tester.tap(
        _inTheQuestion(find.widgetWithText(AzActionButton, 'Bỏ')),
      );
      await tester.pumpAndSettle();

      expect(server.changes, isEmpty);
      expect(find.text('IT · NV0002'), findsOneWidget);
      expect(_inProfile('IT'), findsNWidgets(2));
    });

    testWidgets('a group chosen moves the person to it, in the list and in the chips', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);
      expect(_chipCount(tester, 'AZ'), 2);
      expect(_chipCount(tester, 'BIM'), 1);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Nhóm'),
      );
      await tester.pumpAndSettle();
      // "BIM" is a chip of the list under the dialogs too: the one in the list of
      // groups is the one meant.
      await tester.tap(
        find.descendant(
          of: find.byType(StaffChoicePanel<int?>),
          matching: find.text('BIM'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      expect(server.bodies.single, {'group_id': 2});
      expect(_chipCount(tester, 'AZ'), 1);
      expect(_chipCount(tester, 'BIM'), 2);
      // And the profile is drawn from the new row: the group is in the card.
      expect(_inProfile('BIM'), findsNWidgets(2));
    });

    testWidgets('deactivating takes the person out of "Tất cả" and into "Đã vô hiệu hoá"', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);
      expect(_chipCount(tester, 'Tất cả'), 4);
      expect(_chipCount(tester, 'Đã vô hiệu hoá'), 1);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      expect(find.byType(StaffQuestion), findsOneWidget);
      await tester.tap(
        _inTheQuestion(find.widgetWithText(AzActionButton, 'Vô hiệu hoá')),
      );
      await _settle(tester);

      expect(server.changes, ['DELETE /employees/2']);
      expect(server.rosterRequests, hasLength(2));
      expect(_chipCount(tester, 'Tất cả'), 3);
      expect(_chipCount(tester, 'Đã vô hiệu hoá'), 2);
      expect(_rowOf(2), findsNothing);
      expect(find.text('Đã vô hiệu hoá Hồ Lê Minh Hoàng'), findsOneWidget);
      // Not in the list any more, so not the one open: the column is about the first
      // of those there (decision D67), and the snack bar says what happened.
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsNothing);
      expect(_inProfile('Trần Quang Dương'), findsOneWidget);
    });

    testWidgets('reactivating the last person who had left brings the chip back to everybody', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);
      await _tapChip(tester, 'Đã vô hiệu hoá');
      await _tapRow(tester, 13);
      expect(_inProfile('Đinh Quốc Tuấn'), findsOneWidget);
      expect(_inProfile('Đã vô hiệu hoá'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsNothing);

      await tester.tap(_button('Kích hoạt lại'));
      await _settle(tester);

      expect(server.changes, ['POST /employees/13/reactivate']);
      expect(server.rosterRequests, hasLength(2));
      // Nobody has left now, so the chip is gone, and the page goes back to
      // everybody, where the person is, still the one open.
      expect(_chip('Đã vô hiệu hoá'), findsNothing);
      expect(_chipCount(tester, 'Tất cả'), 5);
      expect(find.text('Đã kích hoạt lại Đinh Quốc Tuấn'), findsOneWidget);
      expect(_inProfile('Đinh Quốc Tuấn'), findsOneWidget);
      expect(_inProfile('Đã vô hiệu hoá'), findsNothing);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      // He has no face now, which the profile says and the chip counts.
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_chipCount(tester, 'Chưa có khuôn mặt'), 1);
    });

    testWidgets('a face is a change of the photographs: the groups are made again', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);
      expect(find.byKey(const ValueKey('staff-group-0-AZ')), findsOneWidget);

      final profile = tester.widget<StaffProfile>(find.byType(StaffProfile));
      // Not awaited: the read is answered while the test pumps, not before.
      unawaited(profile.onChanged!(photo: true));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(find.byKey(const ValueKey('staff-group-0-AZ')), findsNothing);
      expect(find.byKey(const ValueKey('staff-group-1-AZ')), findsOneWidget);
      // And the rows are the same, in the same place: the list was not started over.
      expect(_rowOf(2), findsOneWidget);
    });

    testWidgets('a change that is not a face leaves the photographs alone', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      final profile = tester.widget<StaffProfile>(find.byType(StaffProfile));
      unawaited(profile.onChanged!());
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(find.byKey(const ValueKey('staff-group-0-AZ')), findsOneWidget);
    });
  });

  group('on a phone, with the profile as a page over the list', () {
    testWidgets('an edit shows on the page at once, and the list when it comes back', (
      tester,
    ) async {
      await pump(tester, window: phoneWindow);
      await _tapRow(tester, 2);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('IT'), findsNWidgets(2));

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      // A page of its own over the profile.
      expect(find.text('Sửa thông tin'), findsOneWidget);
      await _choosePosition(tester, 'BIM');
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await tester.pumpAndSettle();

      // Back on the profile, drawn from the new reading, and the roster read once
      // for the change.
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(find.text('Sửa thông tin'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
      expect(_inProfile('BIM'), findsNWidgets(2));
      expect(_inProfile('IT'), findsNothing);

      // The list is behind it, and reads the roster again as the page closes, as it
      // does for every screen that was opened over it (D69).
      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();
      expect(find.byType(StaffProfilePage), findsNothing);
      expect(server.rosterRequests, hasLength(3));
      expect(find.text('BIM · NV0002'), findsOneWidget);
    });

    testWidgets('deactivating leaves the page on the person, who now says they have left', (
      tester,
    ) async {
      await pump(tester, window: phoneWindow);
      await _tapRow(tester, 2);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(_inProfile('Đã đăng ký'), findsOneWidget);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      // A sheet on a phone, with the person's name in the question.
      expect(_inTheQuestion(find.text('Vô hiệu hoá Hồ Lê Minh Hoàng?')), findsOneWidget);
      await tester.tap(
        _inTheQuestion(find.widgetWithText(AzActionButton, 'Vô hiệu hoá')),
      );
      await _settle(tester);

      expect(server.changes, ['DELETE /employees/2']);
      expect(server.rosterRequests, hasLength(2));
      // The page is still about him: the roster has him, as a person who has left.
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(_inProfile('Đã vô hiệu hoá'), findsOneWidget);
      expect(_button('Kích hoạt lại'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsNothing);
      // Whose face was deleted with the account, so the card is gone.
      expect(_inProfile('Khuôn mặt'), findsNothing);
    });

    testWidgets('reactivating leaves the page on the person, who is back', (
      tester,
    ) async {
      await pump(tester, window: phoneWindow);
      await _tapChip(tester, 'Đã vô hiệu hoá');
      await _tapRow(tester, 13);
      expect(_button('Kích hoạt lại'), findsOneWidget);

      await tester.tap(_button('Kích hoạt lại'));
      await _settle(tester);

      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(_button('Kích hoạt lại'), findsNothing);
      // With no face until one is enrolled, which the page offers.
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_button('Đăng ký'), findsOneWidget);
    });

    testWidgets('a sheet that is pulled, sent away and tapped outside while the server answers still ends on the person who has left', (
      tester,
    ) async {
      final hold = Completer<void>();
      await pump(tester, window: phoneWindow);
      await _tapRow(tester, 2);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      server.hold = hold;
      await tester.tap(
        _inTheQuestion(find.widgetWithText(AzActionButton, 'Vô hiệu hoá')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.drag(find.byType(StaffQuestion), const Offset(0, 500));
      await tester.pump(const Duration(milliseconds: 400));
      await pressSystemBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(const Offset(195, 30));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(find.byType(StaffProfilePage), findsOneWidget);

      hold.complete();
      await _settle(tester);

      // The question went when the server had answered, and the page is on a person
      // who has left, and not on one at work.
      expect(find.byType(StaffQuestion), findsNothing);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(server.changes, ['DELETE /employees/2']);
      expect(_inProfile('Đã vô hiệu hoá'), findsOneWidget);
      expect(_button('Kích hoạt lại'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsNothing);
    });
  });

  group('when the roster cannot be read again after a change (D86)', () {
    /// The notice, which the list says in a snack bar.
    final notice = find.text('Không đọc lại được danh sách.');

    testWidgets('on a tablet the person stays as they were just saved, and a notice says so', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await _choosePosition(tester, 'BIM');
      // From now on the roster cannot be read; saving the person still can.
      server.refusals['GET /employees'] = (status: 500, error: 'internal server error');
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await _settle(tester);

      expect(server.bodies.single, {'position': 'BIM'});
      expect(server.rosterRequests, hasLength(2));
      expect(notice, findsOneWidget);
      // The profile, and the row, say what was saved and not what the roster said.
      expect(find.text('BIM · NV0002'), findsOneWidget);
      expect(find.text('IT · NV0002'), findsNothing);
      expect(_inProfile('BIM'), findsNWidgets(2));
      expect(_inProfile('IT'), findsNothing);
      // And the list is still there: a reading that failed is not an empty roster.
      expect(_chipCount(tester, 'Tất cả'), 4);
    });

    testWidgets('on a phone the page stays on the person as they were just saved', (
      tester,
    ) async {
      await pump(tester, window: phoneWindow);
      await _tapRow(tester, 2);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await _choosePosition(tester, 'BIM');
      server.refusals['GET /employees'] = (status: 500, error: 'internal server error');
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await _settle(tester);

      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(notice, findsOneWidget);
      expect(_inProfile('BIM'), findsNWidgets(2));
      expect(_inProfile('IT'), findsNothing);
    });

    testWidgets('a person who was deactivated stays so, in the list and in the chips', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      server.refusals['GET /employees'] = (status: 500, error: 'internal server error');
      await tester.tap(
        _inTheQuestion(find.widgetWithText(AzActionButton, 'Vô hiệu hoá')),
      );
      await _settle(tester);

      expect(server.changes, ['DELETE /employees/2']);
      // What was done is said first, and the notice waits its turn behind it: a snack
      // bar at a time, four seconds each.
      expect(find.text('Đã vô hiệu hoá Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(notice, findsNothing);
      await _untilNextSnackBar(tester);
      expect(notice, findsOneWidget);
      expect(_chipCount(tester, 'Tất cả'), 3);
      expect(_chipCount(tester, 'Đã vô hiệu hoá'), 2);
      expect(_rowOf(2), findsNothing);
    });

    testWidgets('a person who was brought back stays so', (tester) async {
      await pump(tester, window: tabletSideways, rail: true);
      await _tapChip(tester, 'Đã vô hiệu hoá');
      await _tapRow(tester, 13);

      server.refusals['GET /employees'] = (status: 500, error: 'internal server error');
      await tester.tap(_button('Kích hoạt lại'));
      await _settle(tester);

      expect(find.text('Đã kích hoạt lại Đinh Quốc Tuấn'), findsOneWidget);
      expect(notice, findsNothing);
      await _untilNextSnackBar(tester);
      expect(notice, findsOneWidget);
      expect(_inProfile('Đinh Quốc Tuấn'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(_button('Kích hoạt lại'), findsNothing);
      // He had no face, and the answer to the change does not say: the roster did.
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
    });

    testWidgets('a reading that works says nothing', (tester) async {
      await pump(tester, window: tabletSideways, rail: true);

      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await _choosePosition(tester, 'BIM');
      await tester.tap(find.widgetWithText(AzActionButton, 'Lưu'));
      await _settle(tester);

      expect(notice, findsNothing);
    });

    testWidgets('a pull to read the roster that fails says nothing: nothing was changed', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true);

      server.refusals['GET /employees'] = (status: 500, error: 'internal server error');
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(notice, findsNothing);
      expect(_chipCount(tester, 'Tất cả'), 4);
    });
  });

  group('a face enrolled in a screen that opens and closes (D86)', () {
    /// Person 6 has no face, so that there is one to enrol.
    void withoutFace() => server.person(6)!['face_enrolled'] = false;

    testWidgets('beside the list: back before the screen has said so, and it shows', (
      tester,
    ) async {
      withoutFace();
      await pump(tester, window: tabletSideways, rail: true, enrol: _camera);
      await _tapRow(tester, 6);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_chipCount(tester, 'Chưa có khuôn mặt'), 1);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      // The server has the face by now, and the person goes back before the camera
      // screen has said so: it answers nothing.
      server.enrol(6);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(_inProfile('Đã đăng ký'), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
      expect(_chip('Chưa có khuôn mặt'), findsNothing);
      // The screen closing and the profile telling are two reasons to read the
      // roster, and one read answers both.
      expect(server.rosterRequests, hasLength(2));
      // The photographs are drawn again.
      expect(find.byKey(const ValueKey('staff-group-1-BIM')), findsOneWidget);
    });

    testWidgets('as a page: back before the screen has said so, and the page shows it', (
      tester,
    ) async {
      withoutFace();
      await pump(tester, window: phoneWindow, enrol: _camera);
      await _tapRow(tester, 6);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      server.enrol(6);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Đã đăng ký'), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('beside the list: back while the photograph is on its way, and it shows when the server has answered', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: tabletSideways,
        rail: true,
        enrol: _shutterCamera(server, photograph),
      );
      await _tapRow(tester, 6);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      // The shutter, the frame is made and the photograph sent, and the person goes
      // back before the server has answered. The server has no face yet, so a
      // profile that told the list now would be told there is none.
      await tester.tap(find.text('Chụp'));
      photograph.made.complete();
      await tester.pump();
      expect(photograph.sent, 1);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      // The profile has told nobody: the photographs are not made again.
      expect(find.byKey(const ValueKey('staff-group-0-BIM')), findsOneWidget);
      expect(find.byKey(const ValueKey('staff-group-1-BIM')), findsNothing);
      // The list read the roster when the screen closed, as it does for every page
      // that covered it, and was told what the server held then.
      final before = server.rosterRequests.length;

      // The server takes the photograph, and says so.
      photograph.answered.complete();
      await tester.pumpAndSettle();

      // The profile tells the list now, which reads the roster once more, and both
      // are drawn from it.
      expect(server.rosterRequests, hasLength(before + 1));
      expect(_inProfile('Đã đăng ký'), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
      expect(_chip('Chưa có khuôn mặt'), findsNothing);
      expect(find.byKey(const ValueKey('staff-group-1-BIM')), findsOneWidget);
    });

    testWidgets('as a page: back while the photograph is on its way, and the page shows it when the server has answered', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: phoneWindow,
        enrol: _shutterCamera(server, photograph),
      );
      await _tapRow(tester, 6);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      await tester.tap(find.text('Chụp'));
      photograph.made.complete();
      await tester.pump();
      expect(photograph.sent, 1);
      await pressSystemBack(tester);

      // The page is on the person, and the roster has not been read for the screen:
      // the list is behind the page, and the profile waits for the server.
      expect(find.text('Camera'), findsNothing);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(server.rosterRequests, hasLength(1));

      photograph.answered.complete();
      await tester.pumpAndSettle();

      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Đã đăng ký'), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('the button does not start a second enrolment while the first is waited for', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: phoneWindow,
        enrol: _shutterCamera(server, photograph),
      );
      await _tapRow(tester, 6);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chụp'));
      photograph.made.complete();
      await tester.pump();
      await pressSystemBack(tester);
      expect(find.text('Camera'), findsNothing);

      // The photograph has not been answered: the first enrolment is still waited
      // for, and a tap on the button opens no second camera over it.
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsNothing);

      photograph.answered.complete();
      await tester.pumpAndSettle();
      expect(_inProfile('Đã đăng ký'), findsOneWidget);

      // Once it is over the button works again (the person has a face now, and the
      // button says "Đăng ký lại").
      await tester.tap(_button('Đăng ký lại'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);
    });

    // The order of the real screen: the shutter, then the frame takes its time to be
    // made (the camera is put away, the picture encoded: from a fraction of a second
    // to more than one), then it is sent. A person who goes back in the first part
    // leaves a screen that has a photograph to send and has not sent it. Seen on the
    // emulator on 2026-11-27 (Back 0.4 seconds after the shutter): the server had the
    // face, and the profile said it had none.

    testWidgets('beside the list: back while the frame is made, which is done after the screen has gone: nothing is sent', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: tabletSideways,
        rail: true,
        enrol: _shutterCamera(server, photograph),
      );
      await _tapRow(tester, 6);
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      // The profile has told nobody yet: a photograph was to be sent, and it is not
      // known that none is. The list read the roster when the screen closed.
      expect(find.byKey(const ValueKey('staff-group-0-BIM')), findsOneWidget);
      expect(find.byKey(const ValueKey('staff-group-1-BIM')), findsNothing);
      final before = server.rosterRequests.length;

      photograph.made.complete();
      await tester.pumpAndSettle();

      // The screen was gone when the frame was made, so nothing was sent; and the
      // profile, told when that was known, read the roster once more and says what is
      // true.
      expect(photograph.sent, 0);
      expect(server.log, isNot(contains('POST /employees/6/face')));
      expect(server.rosterRequests, hasLength(before + 1));
      expect(find.byKey(const ValueKey('staff-group-1-BIM')), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_button('Đăng ký'), findsOneWidget);
    });

    testWidgets('as a page: back while the frame is made, which is done while the screen is still drawn: nothing is sent', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: phoneWindow,
        enrol: _shutterCamera(server, photograph),
      );
      await _tapRow(tester, 6);
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      // The Back key. The screen is drawn for the length of the transition that
      // closes it, and `mounted` is true all that time.
      await pressSystemBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Camera'), findsOneWidget);
      expect(server.rosterRequests, hasLength(1));

      // The frame is made now, and the screen knows it was left.
      photograph.made.complete();
      await tester.pump();
      expect(photograph.sent, 0);
      await tester.pumpAndSettle();

      expect(find.text('Camera'), findsNothing);
      expect(server.log, isNot(contains('POST /employees/6/face')));
      // The roster was read once, when the attempt had ended without a photograph, and
      // the page says what is true.
      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_button('Đăng ký'), findsOneWidget);
    });

    testWidgets('as a page: a screen that sends all the same after it was left is waited for, as the attempt began at the shutter', (
      tester,
    ) async {
      withoutFace();
      final photograph = _Photograph();
      await pump(
        tester,
        window: phoneWindow,
        enrol: _shutterCamera(server, photograph, asksIfLeft: false),
      );
      await _tapRow(tester, 6);
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await pressSystemBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 50));

      // The frame is made while the screen is still drawn, and this screen sends it
      // although it was left.
      photograph.made.complete();
      await tester.pump();
      expect(photograph.sent, 1);
      await tester.pumpAndSettle();

      // The profile has been told nothing: a photograph is on its way, and has been
      // since the shutter. (A profile that asked for the roster when the screen
      // closed would have been told the person has no face.)
      expect(find.text('Camera'), findsNothing);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(server.rosterRequests, hasLength(1));

      photograph.answered.complete();
      await tester.pumpAndSettle();

      expect(_inProfile('Đã đăng ký'), findsOneWidget);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('a screen that enrolled nobody changes nothing the person can see', (
      tester,
    ) async {
      withoutFace();
      await pump(tester, window: tabletSideways, rail: true, enrol: _camera);
      await _tapRow(tester, 6);

      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      await pressSystemBack(tester);

      expect(_inProfile('Chưa đăng ký'), findsOneWidget);
      expect(_button('Đăng ký'), findsOneWidget);
      expect(_chipCount(tester, 'Chưa có khuôn mặt'), 1);
    });

    testWidgets('turned from a tablet to a phone while the camera is open, it still shows when it closes', (
      tester,
    ) async {
      withoutFace();
      await pump(tester, window: tabletUpright, enrol: _camera);
      await _tapRow(tester, 6);
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      // The window becomes a phone's: the profile beside the list is not drawn any
      // more, and the one that opened the camera is gone with it.
      setWindow(tester, phoneWindow);
      await tester.pumpAndSettle();
      expect(find.byType(StaffProfile, skipOffstage: false), findsNothing);

      server.enrol(6);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      // Nobody lacks a face now, and the list says so.
      expect(_chip('Chưa có khuôn mặt'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
      await _tapRow(tester, 6);
      expect(_inProfile('Đã đăng ký'), findsOneWidget);
    });

    testWidgets('turned from a phone to a tablet while the camera is open, the profile beside the list shows it', (
      tester,
    ) async {
      withoutFace();
      await pump(tester, window: phoneWindow, enrol: _camera);
      await _tapRow(tester, 6);
      await tester.tap(_button('Đăng ký'));
      await tester.pumpAndSettle();

      setWindow(tester, tabletUpright);
      await tester.pumpAndSettle();

      server.enrol(6);
      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(_chip('Chưa có khuôn mặt'), findsNothing);
      // The page that was opened is closed or open still, as the window leaves it;
      // either way the person is drawn with the face they have.
      expect(_inProfile('Đã đăng ký'), findsWidgets);
      expect(_inProfile('Chưa đăng ký'), findsNothing);
    });
  });

  group('a narrow window and large text', () {
    /// The most the app lets the system's text grow to.
    const scale = 1.3;
    const narrow = Size(360, 740);

    void bigText(WidgetTester tester) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('the profile and its page draw without overflowing', (tester) async {
      bigText(tester);
      await pump(tester, window: narrow);
      await _tapRow(tester, 2);

      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the form of "Sửa" draws without overflowing, and its list too', (
      tester,
    ) async {
      bigText(tester);
      await pump(tester, window: narrow);
      await _tapRow(tester, 2);
      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();

      expect(find.text('Sửa thông tin'), findsOneWidget);
      expect(find.widgetWithText(AzActionButton, 'Lưu'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.byWidgetPredicate((w) => w is AzSelectBox && w.label == 'Nhóm'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StaffChoicePanel<int?>), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the question has its two buttons side by side, whole', (tester) async {
      bigText(tester);
      await pump(tester, window: narrow);
      await _tapRow(tester, 2);
      // At this size and this text the last button of the profile is under the fold.
      await tester.ensureVisible(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Vô hiệu hoá'));
      await tester.pumpAndSettle();

      final cancel = _inTheQuestion(find.widgetWithText(AzActionButton, 'Huỷ'));
      final confirm = _inTheQuestion(
        find.widgetWithText(AzActionButton, 'Vô hiệu hoá'),
      );
      expect(
        tester.getTopLeft(cancel).dy,
        tester.getTopLeft(confirm).dy,
      );
      expect(
        tester.getRect(confirm).right,
        lessThanOrEqualTo(narrow.width),
      );
      // The label of the red button is on one line: the button is as tall as the
      // other, which has a short word.
      expect(
        tester.getSize(confirm).height,
        tester.getSize(cancel).height,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('and the question that asks to discard, the same', (tester) async {
      bigText(tester);
      await pump(tester, window: narrow);
      await _tapRow(tester, 2);
      await tester.tap(_button('Sửa'));
      await tester.pumpAndSettle();
      await _choosePosition(tester, 'BIM');
      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();

      expect(find.byType(StaffQuestion), findsOneWidget);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      expect(
        tester.getTopLeft(_inTheQuestion(find.widgetWithText(AzActionButton, 'Huỷ'))).dy,
        tester.getTopLeft(_inTheQuestion(find.widgetWithText(AzActionButton, 'Bỏ'))).dy,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('what the person signed in is offered in the list', () {
    testWidgets('HR has no password to reset and no way to bring somebody back', (
      tester,
    ) async {
      await pump(tester, window: tabletSideways, rail: true, role: 'hr');

      expect(_button('Sửa'), findsOneWidget);
      expect(_button('Đặt lại mật khẩu'), findsNothing);
      await _tapChip(tester, 'Đã vô hiệu hoá');
      expect(_button('Kích hoạt lại'), findsNothing);
      expect(_button('Vô hiệu hoá'), findsNothing);
    });

    testWidgets('Administrator 1 cannot deactivate themselves', (tester) async {
      await pump(tester, window: tabletSideways, rail: true);

      await _tapChip(tester, 'Chưa phân nhóm');
      expect(_inProfile('Administrator 1'), findsOneWidget);
      expect(_button('Vô hiệu hoá'), findsNothing);
      expect(_button('Sửa'), findsOneWidget);
    });
  });
}
