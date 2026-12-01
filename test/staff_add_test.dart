import 'dart:async';
import 'dart:convert';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/employee_list_page.dart';
import 'package:flutter_application_1/pages/staff/staff_account_rules.dart';
import 'package:flutter_application_1/pages/staff/staff_add.dart';
import 'package:flutter_application_1/pages/staff/staff_controls.dart';
import 'package:flutter_application_1/pages/staff/staff_enrolment.dart';
import 'package:flutter_application_1/pages/staff/staff_form.dart';
import 'package:flutter_application_1/pages/staff/staff_password.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/pages/staff/staff_question.dart';
import 'package:flutter_application_1/pages/staff/staff_rows.dart';
import 'package:flutter_application_1/pages/staff/staff_rules.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/utils/camera_queue.dart';
import 'package:flutter_application_1/utils/route_observer.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// Adding somebody (slice S9; boards 16 and 19; decisions D10 and D120 to D126): the
/// first step, a page on a phone and a dialog on a tablet; the card of the switch
/// "Cho phép đăng nhập trên ứng dụng"; what is checked and what is sent; the second step,
/// the camera under the steps with "Để sau"; and the list, which shows the new person at
/// once, with the right tag, and reads the roster once.

const _admin = StaffCaller(role: Role.admin, id: 99);
const _hr = StaffCaller(role: Role.hr, id: 3);

/// What the position box lists, as the list takes it from the roster.
const _positions = ['BIM', 'IT', 'Kế toán', 'QA'];

/// In the server's order: by group, then by name, the person with no group last.
List<Map<String, dynamic>> _board() => [
  staffRow(
    2,
    'Hồ Lê Minh Hoàng',
    position: 'IT',
    team: 'AZ',
    groupId: 3,
    phone: '0901 234 567',
    login: 'hoanghlm',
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
    4,
    'Nguyễn Ngọc Kỳ Duyên',
    position: 'Kế toán',
    team: 'Hành chính',
    groupId: 4,
    phone: '0904 000 333',
    login: 'duyen',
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

/// [count] more people in BIM, put first, for a roster longer than a window shows: the
/// people with no group, the last section, are then out of sight under the fold, and
/// the list has not built them.
List<Map<String, dynamic>> _bim(int count) => [
  for (var i = 1; i <= count; i++)
    staffRow(
      100 + i,
      'Người BIM ${i.toString().padLeft(2, '0')}',
      position: 'BIM',
      team: 'BIM',
      groupId: 2,
    ),
];

/// What the shell gives the page on a phone: the status bar, 24, above it, and the
/// bottom bar, 76, laid over its foot (in physical pixels, at the ratio of 2 of
/// [setWindow], which resets them after the test).
void _shellPadding(WidgetTester tester) {
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 152);
  tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 152);
}

/// The shared fake server, and `POST /employees` as the real one answers it: the person
/// with the next id and code, the team taken from the group, a 409 for a login name that
/// is taken. The person is on the roster from then on, with no face.
class _AddServer extends StaffFakeServer {
  _AddServer(super.people, {super.sorted = false});

  int _nextId = 30;

  /// The body of each `POST /employees`.
  final created = <Map<String, dynamic>>[];

  /// The person is made, and the answer names nobody: `{"ok": true, "data": {}}`.
  bool nameless = false;

  /// Something that is not the API answers (a proxy's page), and nobody is made.
  bool broken = false;

  /// The person is made twice over (as two forms sent at once would), and something
  /// that is not the API answers: the roster has two people the form could have made.
  bool twice = false;

  @override
  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method != 'POST' || path != '/employees') {
      return super.handle(request);
    }
    log.add('POST /employees');
    await hold?.future;
    final refusal = refusals['POST /employees'] ?? refusals['POST'];
    if (refusal != null) {
      return staffJson({
        'ok': false,
        'error': refusal.error,
      }, status: refusal.status);
    }
    if (broken) return http.Response('<html>Bad gateway</html>', 502);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    created.add(body);
    final login = body['login_name'] as String?;
    if (login != null && people.any((p) => p['login_name'] == login)) {
      return staffJson({
        'ok': false,
        'error': "login_name '$login' already exists",
      }, status: 409);
    }
    final id = _nextId++;
    final groupId = body['group_id'] as int?;
    final record = <String, dynamic>{
      'id': id,
      'employee_code': 'NV${id.toString().padLeft(4, '0')}',
      'full_name': body['full_name'],
      'login_name': login,
      'role': body['role'] ?? 'employee',
      'status': 'active',
      'email': body['email'],
      'phone': body['phone'],
      'position': body['position'],
      'team': groupId == null
          ? null
          : groups.firstWhere((g) => g['id'] == groupId)['name'],
      'group_id': groupId,
    };
    people.add({...record, 'face_enrolled': false});
    if (twice) {
      final again = _nextId++;
      people.add({
        ...record,
        'id': again,
        'employee_code': 'NV${again.toString().padLeft(4, '0')}',
        'face_enrolled': false,
      });
      return http.Response('<html>Bad gateway</html>', 502);
    }
    if (nameless) return staffJson({'ok': true, 'data': {}}, status: 201);
    return staffJson({'ok': true, 'data': record}, status: 201);
  }
}

/// The camera screen of the second step, a stand-in: a test has no camera. It says who
/// it is for and has the button that leaves it, with the words it was given. "Chụp"
/// enrols a face on the fake server and closes with true, as the real screen does.
///
/// From the shutter it does what the real one does, in its order
/// (`AddUserPage._captureAndSend`, and `_ShutterCamera` of `staff_changes_test.dart`):
/// the attempt is started first, before anything is awaited; the frame is made, which
/// waits for [made] when it is given; the screen asks whether it was left meanwhile
/// ([enrolmentScreenLeft]) and sends nothing if it was; the photograph is sent, and the
/// server answers when [request] is completed, if it is given; and the attempt ends
/// with the answer. With [request] the screen stays while the photograph is on its way,
/// to be left by the test.
class _Camera extends StatelessWidget {
  const _Camera({
    required this.server,
    required this.employee,
    required this.progress,
    required this.leave,
    this.request,
    this.made,
  });

  final StaffFakeServer server;
  final Employee employee;
  final EnrolmentProgress progress;
  final String leave;
  final Completer<void>? request;
  final Completer<void>? made;

  Future<void> _shoot(BuildContext context) async {
    final attempt = progress.start();
    try {
      await made?.future;
      if (!context.mounted || enrolmentScreenLeft(context)) return;
      final answer = request;
      if (answer != null) await answer.future;
      // The server has the face by the time it answers.
      server.enrol(employee.id);
      attempt.finish(taken: true);
      if (answer == null && context.mounted) Navigator.pop(context, true);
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
          Text('Camera ${employee.fullName}'),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(leave),
          ),
          TextButton(
            onPressed: () => _shoot(context),
            child: const Text('Chụp'),
          ),
        ],
      ),
    ),
  );
}

/// The camera plugin of a test: there is no camera, and asking for the list says so.
class _NoCamera extends CameraPlatform {
  @override
  Future<List<CameraDescription>> availableCameras() async =>
      throw CameraException('NoCamera', 'a test has no camera');
}

StaffFaceScreen _cameraOf(
  StaffFakeServer server, {
  Completer<void>? request,
  Completer<void>? made,
}) =>
    (employee, progress, leave) => _Camera(
      server: server,
      employee: employee,
      progress: progress,
      leave: leave,
      request: request,
      made: made,
    );

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AzTextBox && w.label == label),
  matching: find.byType(TextField),
);

Finder _whole(String label) =>
    find.byWidgetPredicate((w) => w is AzTextBox && w.label == label);

Finder _select(String label) =>
    find.byWidgetPredicate((w) => w is AzSelectBox && w.label == label);

/// A row of the list a select box opens, and not the box behind it.
Finder _row(String text) => find.descendant(
  of: find.byWidgetPredicate((w) => w is StaffChoicePanel),
  matching: find.text(text),
);

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

Finder _next() => _button(StaffAddForm.next);

Finder _loginSwitch() => find.descendant(
  of: find.byType(StaffLoginCard),
  matching: find.byType(AzSwitch),
);

String? _errorOf(WidgetTester tester, String label) =>
    tester.widget<AzTextBox>(_whole(label)).errorText;

String? _value(WidgetTester tester, String label) =>
    tester.widget<AzSelectBox>(_select(label)).value;

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_box(label), text);
  await tester.pump();
}

/// The least the server needs: a name and a phone number.
Future<void> _fillLeast(WidgetTester tester, {String name = 'Phạm Mới Vào'}) async {
  await _type(tester, 'Họ tên', name);
  await _type(tester, 'Số điện thoại', '0905 123 456');
}

Future<void> _tapShown(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _turnOn(WidgetTester tester) => _tapShown(tester, _loginSwitch());

Future<void> _choose(WidgetTester tester, String box, String row) async {
  await _tapShown(tester, _select(box));
  await tester.tap(_row(row));
  await tester.pumpAndSettle();
}

/// A button that opens the two steps and keeps what they came to.
class _Opener extends StatelessWidget {
  const _Opener({
    required this.caller,
    required this.screen,
    required this.answers,
    required this.created,
    this.create,
  });

  final StaffCaller caller;
  final StaffFaceScreen screen;
  final List<StaffAdded?> answers;
  final List<Employee> created;
  final StaffCreatePerson? create;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () async {
        answers.add(
          await showStaffAdd(
            context,
            caller: caller,
            positions: _positions,
            faceScreen: screen,
            onCreated: created.add,
            create: create,
          ),
        );
      },
      child: const Text('Mở'),
    ),
  );
}

Widget _list({required StaffFaceScreen screen, bool rail = false}) =>
    MaterialApp(
      theme: AppTheme.build(),
      navigatorObservers: [routeObserver],
      home: Scaffold(
        backgroundColor: AppPalette.page,
        body: rail
            ? Row(
                children: [
                  const SizedBox(width: AppLayout.railWidth),
                  Expanded(child: EmployeeListPage(addFaceScreen: screen)),
                ],
              )
            : EmployeeListPage(addFaceScreen: screen),
      ),
    );

Finder _rowOf(int id) =>
    find.byKey(ValueKey('staff-row-$id'), skipOffstage: false);

/// The list on a server that lists people as the real one does (by group, then by
/// name), in a window of [size] (with the bars of the shell when [shell]): "Người BIM
/// 10a" is added to BIM, which the server lists between "Người BIM 10" and "Người BIM
/// 11" and the list puts at the end of BIM until the roster is read again; and the
/// screen is left with "Để sau" while that read is held, as it was on the emulator for
/// about a second (bugs 1 and 2 of the verifier, 2026-11-29). [_answer] lets it go.
/// [wrap] puts something around the app: a `TickerMode`, for a tab that is left.
Future<_AddServer> _addWithReadHeld(
  WidgetTester tester, {
  Size size = phoneWindow,
  bool rail = false,
  bool shell = false,
  Widget Function(Widget app)? wrap,
}) async {
  final sorted = _AddServer([..._bim(20), ..._board()], sorted: true);
  ApiClient.instance.httpClient = MockClient(sorted.handle);
  setWindow(tester, size);
  if (shell) _shellPadding(tester);
  final app = _list(screen: _cameraOf(sorted), rail: rail);
  await tester.pumpWidget(wrap == null ? app : wrap(app));
  await tester.pumpAndSettle();
  await tester.tap(rail ? _button(StaffText.add) : find.byType(StaffAddButton));
  await tester.pumpAndSettle();
  await _fillLeast(tester, name: 'Người BIM 10a');
  await _choose(tester, 'Nhóm', 'BIM');
  await _tapShown(tester, _next());
  sorted.hold = Completer<void>();
  await tester.tap(find.text('Để sau'));
  await tester.pumpAndSettle();
  return sorted;
}

/// Lets go of what [server] holds, and lets the frames after it run.
Future<void> _answer(WidgetTester tester, StaffFakeServer server) async {
  final held = server.hold!;
  server.hold = null;
  held.complete();
  await tester.pumpAndSettle();
}

/// The scroll position of the list's own scroll view, covered by a page or not.
ScrollPosition _listPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView, skipOffstage: false),
            matching: find.byType(Scrollable, skipOffstage: false),
          )
          .first,
    )
    .position;

/// The scroll position of the page, which holds the rows in a low window (D73).
ScrollPosition _pagePosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is AzFilterChip && w.label == label);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  late _AddServer server;
  useStaffServer(
    () => _AddServer(_board()),
    onMade: (made) => server = made as _AddServer,
  );

  /// Opens the two steps in a window of [size], as [caller]. What they came to goes to
  /// [answers], the people created to [created]. [create] stands in for the request.
  Future<void> open(
    WidgetTester tester, {
    Size size = phoneWindow,
    StaffCaller caller = _admin,
    List<StaffAdded?>? answers,
    List<Employee>? created,
    Completer<void>? request,
    Completer<void>? made,
    StaffCreatePerson? create,
  }) async {
    setWindow(tester, size);
    await tester.pumpWidget(
      staffApp(
        _Opener(
          caller: caller,
          screen: _cameraOf(server, request: request, made: made),
          answers: answers ?? [],
          created: created ?? [],
          create: create,
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  group('the first step on a phone is a page (board 16)', () {
    testWidgets('the arrow and the title, the steps, the three cards, and the button '
        'along the foot', (tester) async {
      await open(tester);

      expect(find.byType(AzDialogFrame), findsNothing);
      expect(
        find.widgetWithText(AzBackHeader, 'Thêm nhân viên'),
        findsOneWidget,
      );
      expect(
        tester.widget<StaffAddSteps>(find.byType(StaffAddSteps)).current,
        StaffAddStep.info,
      );
      expect(find.byType(StaffInfoCard), findsOneWidget);
      expect(find.byType(StaffLoginCard), findsOneWidget);
      expect(find.byType(StaffOrgCard), findsOneWidget);
      for (final label in ['Họ tên *', 'Số điện thoại *', 'Email']) {
        expect(
          find.text(label, findRichText: true),
          findsOneWidget,
          reason: label,
        );
      }
      expect(find.text(StaffLoginCard.label), findsOneWidget);
      // In the order of the board: the steps, "Thông tin", the switch, "Tổ chức".
      final order = [
        tester.getTopLeft(find.byType(StaffAddSteps)).dy,
        tester.getTopLeft(find.byType(StaffInfoCard)).dy,
        tester.getTopLeft(find.byType(StaffLoginCard)).dy,
        tester.getTopLeft(find.byType(StaffOrgCard)).dy,
      ];
      expect(order, [...order]..sort());
      // 4 under the header of 64, as the board has it.
      expect(tester.getTopLeft(find.byType(StaffAddSteps)).dy, 64 + 4);
      // The button, 50 high, 24 above the foot of the window, across the width less
      // the margins.
      final button = tester.getRect(_next());
      expect(button.height, 50);
      expect(button.bottom, phoneWindow.height - 24);
      expect(button.width, phoneWindow.width - 32);
    });

    testWidgets('it starts empty: the switch off, no position, no group, the role '
        '"Nhân viên"', (tester) async {
      await open(tester);

      for (final label in ['Họ tên', 'Số điện thoại', 'Email']) {
        expect(
          tester.widget<TextField>(_box(label)).controller!.text,
          isEmpty,
          reason: label,
        );
      }
      expect(tester.widget<AzSwitch>(_loginSwitch()).value, isFalse);
      expect(_box('Tên đăng nhập'), findsNothing);
      expect(_box('Mật khẩu'), findsNothing);
      expect(_value(tester, 'Chức vụ'), isNull);
      expect(find.text('Chọn chức vụ'), findsOneWidget);
      expect(_value(tester, 'Nhóm'), 'Chưa phân nhóm');
      expect(_value(tester, 'Vai trò'), 'Nhân viên');
    });

    testWidgets('the steps say the first is the one, and the second is ahead', (
      tester,
    ) async {
      await open(tester);

      Text words(String text) => tester.widget<Text>(
        find.descendant(
          of: find.byType(StaffAddSteps),
          matching: find.text(text),
        ),
      );
      expect(words('Thông tin').style?.color, AppPalette.accentInk);
      expect(words('Thông tin').style?.fontWeight, FontWeight.w600);
      expect(words('Khuôn mặt').style?.color, AppPalette.ink4);
      expect(words('Khuôn mặt').style?.fontWeight, FontWeight.w500);
    });

    testWidgets('the position is chosen from the roster\'s, not typed (D88)', (
      tester,
    ) async {
      await open(tester);

      expect(_box('Chức vụ'), findsNothing);
      await _tapShown(tester, _select('Chức vụ'));
      for (final row in ['Chưa có chức vụ', ..._positions]) {
        expect(_row(row), findsOneWidget, reason: row);
      }
    });

    testWidgets('the groups are every group the server has, the default last (D90)', (
      tester,
    ) async {
      await open(tester);

      await _tapShown(tester, _select('Nhóm'));
      final rows = [
        for (final name in [
          'Chưa phân nhóm',
          'BIM',
          'AZ',
          'Hành chính',
          'Default',
        ])
          tester.getTopLeft(_row(name)).dy,
      ];
      expect(rows, [...rows]..sort());
    });

    testWidgets('an admin is offered every role', (tester) async {
      await open(tester);

      await _tapShown(tester, _select('Vai trò'));
      for (final role in ['Nhân viên', 'Quản lý', 'Nhân sự', 'Quản trị viên']) {
        expect(_row(role), findsOneWidget, reason: role);
      }
    });

    testWidgets('HR is not offered the admin role: the server refuses an admin made by '
        'anybody else (D87)', (tester) async {
      await open(tester, caller: _hr);

      await _tapShown(tester, _select('Vai trò'));
      for (final role in ['Nhân viên', 'Quản lý', 'Nhân sự']) {
        expect(_row(role), findsOneWidget, reason: role);
      }
      expect(_row('Quản trị viên'), findsNothing);
    });

    testWidgets('dark glyphs over the status bar (D76)', (tester) async {
      await open(tester);

      expect(
        find.ancestor(
          of: find.byType(AzBackHeader),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AnnotatedRegion<SystemUiOverlayStyle> &&
                w.value == StaffStatusBar.dark,
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('the switch "Cho phép đăng nhập trên ứng dụng" (D10, D121)', () {
    testWidgets('on, the card has the login name and the password, with the eye and '
        'the two small buttons', (tester) async {
      await open(tester);

      await _turnOn(tester);

      expect(tester.widget<AzSwitch>(_loginSwitch()).value, isTrue);
      expect(find.text('Tên đăng nhập *', findRichText: true), findsOneWidget);
      expect(find.text('Mật khẩu *', findRichText: true), findsOneWidget);
      expect(
        find.descendant(of: _whole('Mật khẩu'), matching: find.byType(AzIconTile)),
        findsOneWidget,
      );
      expect(_button('Tạo ngẫu nhiên'), findsOneWidget);
      expect(_button('Sao chép'), findsOneWidget);

      await _turnOn(tester);
      expect(_box('Tên đăng nhập'), findsNothing);
      expect(_box('Mật khẩu'), findsNothing);
    });

    testWidgets('the password is hidden, and the eye shows it', (tester) async {
      await open(tester);
      await _turnOn(tester);

      expect(tester.widget<TextField>(_box('Mật khẩu')).obscureText, isTrue);
      await _tapShown(
        tester,
        find.descendant(of: _whole('Mật khẩu'), matching: find.byType(AzIconTile)),
      );
      expect(tester.widget<TextField>(_box('Mật khẩu')).obscureText, isFalse);
    });

    testWidgets('the keyboard corrects nothing in the login name and the password', (
      tester,
    ) async {
      await open(tester);
      await _turnOn(tester);

      for (final label in ['Tên đăng nhập', 'Mật khẩu']) {
        final field = tester.widget<TextField>(_box(label));
        expect(field.autocorrect, isFalse, reason: label);
        expect(field.enableSuggestions, isFalse, reason: label);
      }
    });

    testWidgets('"Tạo ngẫu nhiên" makes a password up and shows it', (tester) async {
      await open(tester);
      await _turnOn(tester);

      await _tapShown(tester, _button('Tạo ngẫu nhiên'));

      final made = tester.widget<TextField>(_box('Mật khẩu')).controller!.text;
      expect(made, hasLength(10));
      expect(StaffAccountRules.password(made), isNull);
      expect(tester.widget<TextField>(_box('Mật khẩu')).obscureText, isFalse);
    });

    testWidgets('"Sao chép" copies the password', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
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
      await open(tester);
      await _turnOn(tester);
      expect(
        tester.widget<AzActionButton>(_button('Sao chép')).onPressed,
        isNull,
      );

      await _type(tester, 'Mật khẩu', 'mat-khau-1');
      await _tapShown(tester, _button('Sao chép'));

      expect(copied, 'mat-khau-1');
      await tester.pump(StaffCopyButton.tick);
    });

    testWidgets('the two boxes are asked for only while it is on', (tester) async {
      await open(tester);
      await _fillLeast(tester);
      await _turnOn(tester);

      await _tapShown(tester, _next());

      expect(_errorOf(tester, 'Tên đăng nhập'), 'Nhập tên đăng nhập.');
      expect(_errorOf(tester, 'Mật khẩu'), 'Nhập mật khẩu.');
      expect(server.created, isEmpty);

      await _type(tester, 'Tên đăng nhập', 'a' * 51);
      await _type(tester, 'Mật khẩu', 'abc');
      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Tên đăng nhập'), 'Tên đăng nhập quá dài.');
      expect(_errorOf(tester, 'Mật khẩu'), 'Mật khẩu cần ít nhất 6 ký tự.');

      await _type(tester, 'Mật khẩu', 'a' * 73);
      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Mật khẩu'), 'Mật khẩu quá dài.');
      expect(server.created, isEmpty);
    });

    testWidgets('a password with a space at either end is refused, and not trimmed', (
      tester,
    ) async {
      // The sign-in screen trims what it sends: such a password could not be used.
      await open(tester);
      await _fillLeast(tester);
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', 'moivao');

      for (final padded in [' matkhau1', 'matkhau1 ']) {
        await _type(tester, 'Mật khẩu', padded);
        await _tapShown(tester, _next());
        expect(
          _errorOf(tester, 'Mật khẩu'),
          'Mật khẩu không được bắt đầu hay kết thúc bằng dấu cách.',
          reason: '"$padded"',
        );
        // What was typed is left as it was, for the person to put right.
        expect(
          tester.widget<TextField>(_box('Mật khẩu')).controller!.text,
          padded,
        );
      }
      expect(server.created, isEmpty);

      await _type(tester, 'Mật khẩu', 'mat khau 1');
      await _tapShown(tester, _next());
      expect(server.created.single['password'], 'mat khau 1');
    });

    testWidgets('turned off, what was typed is not sent, and is back when it is '
        'turned on', (tester) async {
      await open(tester);
      await _fillLeast(tester);
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', 'moivao');
      await _type(tester, 'Mật khẩu', 'mat-khau-1');
      await _turnOn(tester);

      await _turnOn(tester);
      expect(
        tester.widget<TextField>(_box('Tên đăng nhập')).controller!.text,
        'moivao',
      );
      await _turnOn(tester);

      await _tapShown(tester, _next());
      expect(server.created.single.containsKey('login_name'), isFalse);
      expect(server.created.single.containsKey('password'), isFalse);
    });

    testWidgets('what the two boxes were told goes when the switch is turned', (
      tester,
    ) async {
      await open(tester);
      await _fillLeast(tester);
      await _turnOn(tester);
      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Tên đăng nhập'), 'Nhập tên đăng nhập.');
      expect(_errorOf(tester, 'Mật khẩu'), 'Nhập mật khẩu.');

      // Off and on again: what they were told was about a card that was asked for.
      await _turnOn(tester);
      await _turnOn(tester);
      expect(_errorOf(tester, 'Tên đăng nhập'), isNull);
      expect(_errorOf(tester, 'Mật khẩu'), isNull);
    });
  });

  group('what is sent (POST /employees)', () {
    testWidgets('the least: the name and the phone, trimmed, as an employee, and no '
        'group, login or email', (tester) async {
      final created = <Employee>[];
      await open(tester, created: created);
      await _type(tester, 'Họ tên', '  Phạm Mới Vào ');
      await _type(tester, 'Số điện thoại', ' 0905 123 456 ');

      await _tapShown(tester, _next());

      expect(server.created.single, {
        'full_name': 'Phạm Mới Vào',
        'phone': '0905 123 456',
        'role': 'employee',
      });
      // The list is told at once, with no face.
      expect(created.single.fullName, 'Phạm Mới Vào');
      expect(created.single.faceEnrolled, isFalse);
    });

    testWidgets('everything: the email, the position, the group, the role, and the '
        'login name with the password as it was typed', (tester) async {
      await open(tester);
      await _fillLeast(tester);
      await _type(tester, 'Email', ' moi@example.com ');
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', ' moivao ');
      await _type(tester, 'Mật khẩu', 'mat khau 1');
      await _choose(tester, 'Chức vụ', 'Kế toán');
      await _choose(tester, 'Nhóm', 'Hành chính');
      await _choose(tester, 'Vai trò', 'Nhân sự');

      await _tapShown(tester, _next());

      expect(server.created.single, {
        'full_name': 'Phạm Mới Vào',
        'phone': '0905 123 456',
        'login_name': 'moivao',
        // As typed: a space inside a password is one of its characters.
        'password': 'mat khau 1',
        'role': 'hr',
        'group_id': 4,
        'email': 'moi@example.com',
        'position': 'Kế toán',
      });
    });

    testWidgets('the boxes are checked before anything is sent', (tester) async {
      await open(tester);

      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Họ tên'), 'Nhập họ tên.');
      expect(_errorOf(tester, 'Số điện thoại'), 'Nhập số điện thoại.');
      expect(_errorOf(tester, 'Email'), isNull);

      await _fillLeast(tester);
      await _type(tester, 'Số điện thoại', '0905 abc');
      await _type(tester, 'Email', 'moi@');
      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Số điện thoại'), 'Số điện thoại không hợp lệ.');
      expect(_errorOf(tester, 'Email'), 'Email không hợp lệ.');
      expect(server.created, isEmpty);
      expect(server.log.where((line) => line.startsWith('POST')), isEmpty);
    });

    testWidgets('with the switch on, every box that is wrong says so at once, those of '
        'the card too', (tester) async {
      await open(tester);
      await _turnOn(tester);

      await _tapShown(tester, _next());

      expect(_errorOf(tester, 'Họ tên'), 'Nhập họ tên.');
      expect(_errorOf(tester, 'Tên đăng nhập'), 'Nhập tên đăng nhập.');
      expect(_errorOf(tester, 'Mật khẩu'), 'Nhập mật khẩu.');
      expect(server.created, isEmpty);
    });

    testWidgets('two taps in one frame send it once', (tester) async {
      await open(tester);
      await _fillLeast(tester);
      await tester.ensureVisible(_next());
      await tester.pumpAndSettle();

      // The second tap comes before the button has been drawn busy.
      await tester.tap(_next());
      await tester.tap(_next());
      await tester.pumpAndSettle();

      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
    });

    testWidgets('a box with an error out of sight is brought into view', (
      tester,
    ) async {
      // A phone held sideways: the button is at the end of what scrolls, and the name
      // and the phone are far above it when it is pressed.
      await open(tester, size: phoneSideways);

      await _tapShown(tester, _next());

      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      final box = tester.getRect(_whole('Họ tên'));
      expect(_errorOf(tester, 'Họ tên'), 'Nhập họ tên.');
      expect(box.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(box.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
    });

    testWidgets('a login name that is taken is said under its box, and the form stays', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', 'hoanghlm');
      await _type(tester, 'Mật khẩu', 'mat-khau-1');

      await _tapShown(tester, _next());

      expect(
        _errorOf(tester, 'Tên đăng nhập'),
        'Tên đăng nhập này đã có người dùng.',
      );
      expect(find.byType(StaffAddForm), findsOneWidget);
      expect(find.byType(StaffAddFaceStep), findsNothing);
      // The words of the server are not said a second time over the button.
      expect(find.textContaining('đã tồn tại'), findsNothing);
      expect(answers, isEmpty);

      // Typing in it again takes the complaint away.
      await _type(tester, 'Tên đăng nhập', 'moivao');
      expect(_errorOf(tester, 'Tên đăng nhập'), isNull);
    });

    testWidgets('a refusal of the server is said over the button, and the form stays', (
      tester,
    ) async {
      server.refusals['POST /employees'] = (
        status: 500,
        error: 'internal server error',
      );
      await open(tester);
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      expect(find.text('Máy chủ gặp lỗi.'), findsOneWidget);
      expect(find.byType(StaffAddForm), findsOneWidget);
      expect(tester.widget<AzActionButton>(_next()).busy, isFalse);
    });

    testWidgets('a tablet: what the form says at its foot has a row of its own, the width of '
        'the dialog, over the buttons, and is whole at the largest text (D129)', (
      tester,
    ) async {
      growText(tester);
      server.broken = true;
      await open(tester, size: officeUpright);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      final words = find.text(StaffAddForm.unsure);
      expect(words, findsOneWidget);
      final line = tester.getRect(words);
      final frame = tester.getRect(find.byType(AzDialogFrame));
      // Over both buttons, not squeezed beside them.
      expect(line.bottom, lessThanOrEqualTo(tester.getRect(_button('Huỷ')).top));
      expect(line.bottom, lessThanOrEqualTo(tester.getRect(_next()).top));
      // From one side of the footer to the other, inside its 24 of padding.
      expect(line.left, closeTo(frame.left + 24, 0.5));
      expect(line.right, closeTo(frame.right - 24, 0.5));
      // Two lines at the most of 13 on 18, at the text 1.3.
      expect(line.height, lessThanOrEqualTo(2 * 18 * biggestText + 0.5));
      expect(cutText(tester, find.byType(AzDialogFrame)), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('while it is being sent nothing closes it and nothing is sent twice', (
      tester,
    ) async {
      await open(tester);
      await _fillLeast(tester);
      final hold = Completer<void>();
      server.hold = hold;

      await tester.tap(_next());
      await tester.pump();
      // Nothing in it can be changed meanwhile: the boxes and the switch are locked.
      expect(tester.widget<TextField>(_box('Họ tên')).enabled, isFalse);
      expect(tester.widget<AzSwitch>(_loginSwitch()).onChanged, isNull);
      await tester.tap(_next(), warnIfMissed: false);
      await tester.pump();
      await pressSystemBack(tester, settle: false);
      await tester.pump();

      expect(find.byType(StaffAddForm), findsOneWidget);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
    });

    testWidgets('a tablet: while it is being sent, a tap outside, the close button, '
        '"Huỷ" and the Back key close nothing', (tester) async {
      await open(tester, size: officeUpright);
      await _fillLeast(tester);
      final hold = Completer<void>();
      server.hold = hold;

      await tester.tap(_next());
      await tester.pump();

      // A tap on the dim around the dialog.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      // The close button of the dialog's header.
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'),
        warnIfMissed: false,
      );
      await tester.pump();
      await tester.tap(_button('Huỷ'), warnIfMissed: false);
      await tester.pump();
      await pressSystemBack(tester, settle: false);
      await tester.pump();

      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));

      hold.complete();
      await tester.pumpAndSettle();
      // Made, so the dialog closes and the camera opens.
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
    });
  });

  group('an answer that does not say whether the person was made', () {
    testWidgets('something other than the API answers: the form says it does not '
        'know, cannot be sent again, and closes without asking', (tester) async {
      server.broken = true;
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      expect(find.text(StaffAddForm.unsure), findsOneWidget);
      expect(find.text('Không rõ đã thêm được chưa.'), findsOneWidget);
      // Not stuck: nothing spins, and nothing can make a second person.
      expect(tester.widget<AzActionButton>(_next()).busy, isFalse);
      expect(tester.widget<AzActionButton>(_next()).onPressed, isNull);
      // The boxes stay locked as well: what they hold cannot be sent again.
      expect(tester.widget<TextField>(_box('Họ tên')).enabled, isFalse);
      await tester.tap(_next(), warnIfMissed: false);
      await tester.pump();
      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));

      // It closes, and does not ask "Bỏ thay đổi?": what it holds may be on the server.
      await pressSystemBack(tester);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(find.byType(StaffAddForm), findsNothing);
      expect(answers, [null]);
    });

    testWidgets('an answer that names nobody is not taken for a person, and is unsure '
        'too', (tester) async {
      server.nameless = true;
      final created = <Employee>[];
      await open(tester, created: created);
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      // No person with the id 0 is told about, and the camera is not opened for one.
      expect(created, isEmpty);
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with the list: the person the server made all the same is found on the '
        'roster read again, and the form goes on to the camera with them', (
      tester,
    ) async {
      server.nameless = true;
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      // The roster was read again to look for them, and there they were.
      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(find.text('Camera Phạm Mới Vào'), findsOneWidget);
      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));

      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      expect(_rowOf(30), findsOneWidget);
      expect(find.text('Đã thêm Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('with the list: a request that ran out of time while the server went on '
        'and made the person: found, and nobody is made twice', (tester) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      final hold = Completer<void>();
      server.hold = hold;
      await tester.tap(_next());
      await tester.pump();

      // The app gives up on the answer after 15 seconds; the server is still at it.
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
      expect(tester.widget<AzActionButton>(_next()).onPressed, isNull);

      // The server finishes: it made the person, and the roster read again has them.
      hold.complete();
      await tester.pumpAndSettle();

      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(server.created, hasLength(1));
      expect(server.log.where((line) => line == 'POST /employees'), hasLength(1));
    });

    testWidgets('with the list: the roster read again does not have them: the form '
        'stays unsure, and the list is as the server has it', (tester) async {
      server.broken = true;
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffAddForm), findsOneWidget);
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
      expect(tester.widget<AzActionButton>(_next()).onPressed, isNull);
    });

    testWidgets('a refusal of the server itself is sure: the form can be sent again', (
      tester,
    ) async {
      server.refusals['POST /employees'] = (
        status: 403,
        error: 'insufficient privileges',
      );
      await open(tester);
      await _fillLeast(tester);

      await _tapShown(tester, _next());
      expect(find.text('Bạn không có quyền thực hiện việc này.'), findsOneWidget);
      expect(find.text(StaffAddForm.unsure), findsNothing);
      expect(tester.widget<AzActionButton>(_next()).onPressed, isNotNull);

      server.refusals.clear();
      await _tapShown(tester, _next());
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(server.created, hasLength(1));
    });

    testWidgets('a fault that is not an answer of the API: the form is unsure, and is '
        'not left spinning (main session, 2026-11-27)', (tester) async {
      final created = <Employee>[];
      await open(
        tester,
        created: created,
        create: ({
          required fullName,
          required phone,
          email,
          position,
          groupId,
          role = Role.employee,
          loginName,
          password,
        }) async {
          // The API layer never throws this: it stands for a fault below the form,
          // which may have come after the person was made.
          throw StateError('a fault below the form');
        },
      );
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      // Reported, as a fault of the code is.
      expect(tester.takeException(), isA<StateError>());
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
      expect(tester.widget<AzActionButton>(_next()).busy, isFalse);
      expect(tester.widget<AzActionButton>(_next()).onPressed, isNull);
      expect(created, isEmpty);
      // It closes, without asking.
      await pressSystemBack(tester);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(find.byType(StaffAddForm), findsNothing);
    });

    testWidgets('with the list: a person sent with a login name is found again by it, '
        'typed with spaces around it', (tester) async {
      server.nameless = true;
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', ' moivao ');
      await _type(tester, 'Mật khẩu', 'mat khau 1');
      await _tapShown(tester, _next());

      expect(server.created.single['login_name'], 'moivao');
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(find.text('Camera Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('with the list: somebody already on the roster with the same name and '
        'phone is not taken for the person sent', (tester) async {
      server.broken = true;
      // There before the form was opened: the server does not stop a second person
      // with the same name and phone.
      server.people.add(staffRow(7, 'Phạm Mới Vào', phone: '0905 123 456'));
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
    });

    testWidgets('with the list: two new people on the roster who could be the person '
        'sent: the form stays unsure', (tester) async {
      server.twice = true;
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      expect(server.rosterRequests, hasLength(2));
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(find.text(StaffAddForm.unsure), findsOneWidget);
    });
  });

  group('the person sent, known again on the roster (StaffAddDraft)', () {
    const draft = StaffAddDraft(
      fullName: 'Phạm Mới Vào',
      phone: '0905 123 456',
      loginName: 'moivao',
    );

    Employee person({String phone = '0905 123 456', String? login = 'moivao'}) =>
        Employee.fromJson(
          staffRow(30, 'Phạm Mới Vào', phone: phone, login: login),
        );

    test('the same name, phone and login name', () {
      expect(draft.isPerson(person()), isTrue);
    });

    test('another phone, or another login name, is somebody else', () {
      expect(draft.isPerson(person(phone: '0905 999 999')), isFalse);
      expect(draft.isPerson(person(login: 'khac')), isFalse);
      expect(draft.isPerson(person(login: null)), isFalse);
    });

    test('sent with no login name, the login name is not looked at', () {
      const plain = StaffAddDraft(fullName: 'Phạm Mới Vào', phone: '0905 123 456');
      expect(plain.isPerson(person(login: null)), isTrue);
      expect(plain.isPerson(person(login: 'moivao')), isTrue);
    });
  });

  group('closing the first step (D89)', () {
    testWidgets('with nothing typed it closes at once and nobody is made', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);

      await pressSystemBack(tester);

      expect(find.byType(StaffAddForm), findsNothing);
      expect(find.byType(StaffQuestion), findsNothing);
      expect(answers, [null]);
    });

    testWidgets('with something typed it asks "Bỏ thay đổi?": "Huỷ" keeps it, "Bỏ" '
        'closes it', (tester) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _type(tester, 'Họ tên', 'Phạm');

      await pressSystemBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Huỷ'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddForm), findsOneWidget);
      expect(tester.widget<TextField>(_box('Họ tên')).controller!.text, 'Phạm');

      // The arrow of the page asks the same.
      await tester.tap(
        find.descendant(
          of: find.byType(AzBackHeader),
          matching: find.byType(AzIconTile),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Bỏ'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StaffAddForm), findsNothing);
      expect(answers, [null]);
      expect(server.created, isEmpty);
    });

    testWidgets('a choice counts as something typed, and so does a password', (
      tester,
    ) async {
      await open(tester);
      await _choose(tester, 'Nhóm', 'AZ');

      await pressSystemBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(StaffQuestion),
          matching: find.widgetWithText(AzActionButton, 'Huỷ'),
        ),
      );
      await tester.pumpAndSettle();
      await _choose(tester, 'Nhóm', 'Chưa phân nhóm');

      // Back to where it started: nothing to lose.
      await pressSystemBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsNothing);
      expect(find.byType(StaffAddForm), findsNothing);
    });

    testWidgets('a password typed and the switch turned off is still something to lose', (
      tester,
    ) async {
      await open(tester);
      await _turnOn(tester);
      await _type(tester, 'Mật khẩu', 'mat-khau-1');
      await _turnOn(tester);

      await pressSystemBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    });

    testWidgets('a role chosen counts too', (tester) async {
      await open(tester);
      await _choose(tester, 'Vai trò', 'Nhân sự');

      await pressSystemBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    });
  });

  group('the second step (D120)', () {
    testWidgets('a phone: the page turns into the camera, under the title and the '
        'steps, with "Để sau"', (tester) async {
      final created = <Employee>[];
      await open(tester, created: created);
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      expect(find.byType(StaffAddForm), findsNothing);
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(find.text('Camera Phạm Mới Vào'), findsOneWidget);
      expect(find.text('Để sau'), findsOneWidget);
      expect(
        tester.widget<StaffAddSteps>(find.byType(StaffAddSteps)).current,
        StaffAddStep.face,
      );
      expect(
        find.widgetWithText(AzBackHeader, 'Thêm nhân viên'),
        findsOneWidget,
      );
      expect(created, hasLength(1));
      // The steps under the header, and the camera under them.
      expect(
        tester.getTopLeft(find.byType(_Camera)).dy,
        greaterThan(tester.getBottomLeft(find.byType(StaffAddSteps)).dy),
      );
    });

    testWidgets('the first step is done: a tick, and the line between them blue', (
      tester,
    ) async {
      await open(tester);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      final steps = find.byType(StaffAddSteps);
      expect(
        find.descendant(of: steps, matching: find.text('1')),
        findsNothing,
      );
      expect(find.descendant(of: steps, matching: find.text('2')), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.descendant(of: steps, matching: find.text('Khuôn mặt')),
            )
            .style
            ?.color,
        AppPalette.accentInk,
      );
    });

    testWidgets('"Để sau" leaves with the person made and no face', (tester) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.person.fullName, 'Phạm Mới Vào');
      expect(answers.single?.face, isFalse);
      expect(server.created, hasLength(1));
    });

    testWidgets('the Back key leaves too, and does not go back to the first step', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await pressSystemBack(tester);

      expect(find.byType(StaffAddForm), findsNothing);
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.face, isFalse);
      expect(server.created, hasLength(1));
    });

    testWidgets('a face enrolled closes it and says so', (tester) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Chụp'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.face, isTrue);
      expect(server.person(30)?['face_enrolled'], isTrue);
    });

    testWidgets('leaving with a photograph on its way answers at once, and the '
        'photograph later', (tester) async {
      final answers = <StaffAdded?>[];
      final request = Completer<void>();
      await open(tester, answers: answers, request: request);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      // The screen is gone and the answer is in, without waiting for the server.
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.person.fullName, 'Phạm Mới Vào');
      expect(answers.single?.face, isFalse);
      final later = answers.single?.later;
      expect(later, isNotNull);
      var face = false;
      unawaited(later!.then((took) => face = took));
      await tester.pump();
      expect(face, isFalse);

      // The server takes the photograph.
      request.complete();
      await tester.pumpAndSettle();
      expect(face, isTrue);
    });

    testWidgets('leaving with nothing sent has nothing to wait for later', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      await open(tester, answers: answers);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(answers.single?.face, isFalse);
      expect(await answers.single!.later, isFalse);
    });

    testWidgets('a tablet: leaving with a photograph on its way answers at once too', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      final request = Completer<void>();
      await open(
        tester,
        size: tabletUpright,
        answers: answers,
        request: request,
      );
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      // Answered without waiting for the server.
      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.face, isFalse);
      final later = answers.single?.later;
      expect(later, isNotNull);

      request.complete();
      await tester.pumpAndSettle();
      expect(await later, isTrue);
    });

    testWidgets('a tablet: Back while the frame is still being made, and the frame done '
        'after the screen is gone: nothing is sent', (tester) async {
      final answers = <StaffAdded?>[];
      final made = Completer<void>();
      await open(tester, size: tabletUpright, answers: answers, made: made);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await pressSystemBack(tester);

      expect(find.byType(StaffAddFaceStep), findsNothing);
      expect(answers.single?.face, isFalse);
      final later = answers.single!.later!;

      made.complete();
      await tester.pumpAndSettle();
      expect(await later, isFalse);
      expect(server.log.where((line) => line == 'POST /employees/30/face'), isEmpty);
      expect(server.person(30)?['face_enrolled'], isFalse);
    });

    testWidgets('the number in a dot keeps its size at the largest text', (
      tester,
    ) async {
      growText(tester);
      await open(tester);

      final number = tester.widget<Text>(
        find.descendant(of: find.byType(StaffAddSteps), matching: find.text('1')),
      );
      expect(number.textScaler, TextScaler.noScaling);
      // The words beside it do grow.
      final words = tester.widget<Text>(
        find.descendant(
          of: find.byType(StaffAddSteps),
          matching: find.text('Thông tin'),
        ),
      );
      expect(words.textScaler, isNull);
    });

    testWidgets('the real camera screen says "Để sau" on its way out, when the camera '
        'cannot be opened as well', (tester) async {
      // A test has no camera: the plugin's list of cameras fails, and the screen says
      // so, with the link that leaves it.
      final plugin = CameraPlatform.instance;
      final queue = CameraQueue.instance;
      addTearDown(() {
        CameraPlatform.instance = plugin;
        CameraQueue.instance = queue;
      });
      CameraPlatform.instance = _NoCamera();
      // Made in the test, so that what is chained on it runs as the test pumps.
      CameraQueue.instance = CameraQueue();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('google_mlkit_face_detector'),
        (call) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('google_mlkit_face_detector'),
          null,
        ),
      );
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(
        staffApp(
          StaffAddFaceStep(
            employee: Employee.fromJson(staffRow(30, 'Phạm Mới Vào')),
            progress: EnrolmentProgress(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không mở được camera'), findsOneWidget);
      expect(find.text('Để sau'), findsOneWidget);
      expect(find.text('Quay lại'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('a tablet: the first step is a dialog 560 wide with the steps in it, '
        '"Huỷ" and the button of the board', (tester) async {
      await open(tester, size: tabletUpright);

      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(tester.getSize(find.byType(AzDialogFrame)).width, 560);
      expect(find.byType(AzBackHeader), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AzDialogFrame),
          matching: find.byType(StaffAddSteps),
        ),
        findsOneWidget,
      );
      expect(_button('Huỷ'), findsOneWidget);
      expect(_next(), findsOneWidget);
      // Board 19: the phone beside the email, the position beside the group, the role
      // under them.
      expect(
        tester.getTopLeft(_box('Email')).dy,
        tester.getTopLeft(_box('Số điện thoại')).dy,
      );
      expect(
        tester.getTopLeft(_select('Nhóm')).dy,
        tester.getTopLeft(_select('Chức vụ')).dy,
      );
      expect(
        tester.getTopLeft(_select('Vai trò')).dy,
        greaterThan(tester.getTopLeft(_select('Nhóm')).dy),
      );
    });

    testWidgets('a tablet: once the person is made the dialog closes and the camera '
        'opens as a page, under the title and the steps', (tester) async {
      final answers = <StaffAdded?>[];
      await open(tester, size: tabletUpright, answers: answers);
      await _fillLeast(tester);

      await _tapShown(tester, _next());

      expect(find.byType(AzDialogFrame), findsNothing);
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      expect(find.text('Để sau'), findsOneWidget);

      await tester.tap(find.text('Chụp'));
      await tester.pumpAndSettle();
      expect(answers.single?.face, isTrue);
    });

    testWidgets('the office tablet is a dialog too, and its "Huỷ" closes it', (
      tester,
    ) async {
      final answers = <StaffAdded?>[];
      await open(tester, size: officeUpright, answers: answers);

      expect(find.byType(AzDialogFrame), findsOneWidget);
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(answers, [null]);
    });

    testWidgets('dark glyphs over the status bar, over the light header (D76)', (
      tester,
    ) async {
      await open(tester);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      expect(
        find.ancestor(
          of: find.byType(AzBackHeader),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AnnotatedRegion<SystemUiOverlayStyle> &&
                w.value == StaffStatusBar.dark,
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('small windows (5.1 points 2, 3 and 10)', () {
    testWidgets('the office tablet on its side with the keyboard up: the box being '
        'typed in is in view', (tester) async {
      await open(tester, size: officeSideways);
      tester.view.padding = const FakeViewPadding(top: 24 * 2);
      tester.view.viewPadding = const FakeViewPadding(top: 24 * 2);
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _turnOn(tester);
      // Refused first, so that the box has its error under it as well.
      await _tapShown(tester, _next());
      expect(_errorOf(tester, 'Mật khẩu'), 'Nhập mật khẩu.');
      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();

      tester.view.viewInsets = const FakeViewPadding(bottom: 322 * 2);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      final scroll = find
          .descendant(
            of: find.byType(AzDialogFrame),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      final viewport = tester.getRect(scroll);
      final box = tester.getRect(_box('Mật khẩu'));
      expect(box.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(box.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      // The whole box, its label and its error too (decision D124).
      final whole = tester.getRect(_whole('Mật khẩu'));
      expect(whole.top, greaterThanOrEqualTo(viewport.top - 0.5));
      expect(whole.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      // The header scrolls with the boxes, and only the footer stays (D124).
      expect(
        find.descendant(of: scroll, matching: find.text(StaffText.add)),
        findsOneWidget,
      );
      // 8 above the keyboard and not 32, to leave the boxes the room (decision D96).
      final frame = tester.getRect(find.byType(AzDialogFrame));
      expect(officeSideways.height - 322 - frame.bottom, closeTo(8, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone, the keyboard changing: the box being typed in is brought '
        'back whole, its label too, and not only the line typed in (D124)', (
      tester,
    ) async {
      await open(tester);
      await _turnOn(tester);
      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 2);
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      // Scrolled until the label is just above what shows, the line typed in still
      // in sight: the keyboard's own way of keeping the line in view leaves it so.
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      position.jumpTo(
        position.pixels +
            tester.getRect(_whole('Mật khẩu')).top -
            viewport.top +
            10,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(_whole('Mật khẩu')).top, lessThan(viewport.top));
      expect(tester.getRect(_box('Mật khẩu')).top, greaterThan(viewport.top));

      // The keyboard changes its height, as it does for another layout of keys.
      tester.view.viewInsets = const FakeViewPadding(bottom: 356 * 2);
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      final after = tester.getRect(find.byType(SingleChildScrollView).first);
      final whole = tester.getRect(_whole('Mật khẩu'));
      expect(whole.top, greaterThanOrEqualTo(after.top - 0.5));
      expect(whole.bottom, lessThanOrEqualTo(after.bottom + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone held sideways: the button is at the end of what scrolls', (
      tester,
    ) async {
      await open(tester, size: phoneSideways);

      // In the scroll view, not in a bar along the foot.
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView).first,
          matching: _next(),
        ),
        findsOneWidget,
      );
      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      await tester.ensureVisible(_next());
      await tester.pumpAndSettle();
      final button = tester.getRect(_next());
      expect(button.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone 360 wide at the largest text: nothing is cut, nothing '
        'overflows', (tester) async {
      growText(tester);
      await open(tester, size: narrowPhone);
      await _turnOn(tester);
      await _tapShown(tester, _next());

      expect(cutText(tester, find.byType(StaffAddForm)), isEmpty);
      expect(tester.takeException(), isNull);
      // The two small buttons are whole inside the card: they go onto two lines when
      // they do not fit side by side (they do not, by about 8 dp, at this size).
      final card = tester.getRect(find.byType(StaffLoginCard));
      for (final label in ['Tạo ngẫu nhiên', 'Sao chép']) {
        final button = tester.getRect(_button(label));
        expect(button.left, greaterThanOrEqualTo(card.left), reason: label);
        expect(button.right, lessThanOrEqualTo(card.right), reason: label);
      }
    });

    testWidgets('the steps of the second screen at the largest text, 360 wide', (
      tester,
    ) async {
      growText(tester);
      await open(tester, size: narrowPhone);
      await _fillLeast(tester);
      await _tapShown(tester, _next());

      expect(cutText(tester, find.byType(StaffAddSteps)), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('turning the office tablet keeps what was typed and the switch', (
      tester,
    ) async {
      await open(tester, size: officeUpright);
      await _type(tester, 'Họ tên', 'Phạm Mới Vào');
      await _turnOn(tester);
      await _type(tester, 'Tên đăng nhập', 'moivao');

      setWindow(tester, officeSideways);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_box('Họ tên')).controller!.text, 'Phạm Mới Vào');
      expect(
        tester.widget<TextField>(_box('Tên đăng nhập')).controller!.text,
        'moivao',
      );

      setWindow(tester, officeUpright);
      await tester.pumpAndSettle();
      expect(tester.widget<AzSwitch>(_loginSwitch()).value, isTrue);
      expect(tester.widget<TextField>(_box('Họ tên')).controller!.text, 'Phạm Mới Vào');
    });
  });

  group('with the list (S7), decision D125', () {
    testWidgets('a phone: the person is in the list at once with the tag "Chưa có '
        'khuôn mặt", and the roster is read once more', (tester) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      // Nothing is read while the page covers the list.
      expect(server.rosterRequests, hasLength(1));

      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(_rowOf(30), findsOneWidget);
      expect(
        find.descendant(of: _rowOf(30), matching: find.byType(StaffRowTag)),
        findsOneWidget,
      );
      expect(tester.widget<AzFilterChip>(_chip('Chưa có khuôn mặt')).count, 1);
      expect(tester.widget<AzFilterChip>(_chip('Tất cả')).count, 5);
      expect(find.text('Đã thêm Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('a phone: a face enrolled leaves no tag, and the roster is read once', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Chụp'));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(_rowOf(30), findsOneWidget);
      expect(
        find.descendant(of: _rowOf(30), matching: find.byType(StaffRowTag)),
        findsNothing,
      );
      expect(_chip('Chưa có khuôn mặt'), findsNothing);
      // Told as a change of a photograph (D86): the photographs are drawn again.
      expect(find.byKey(const ValueKey('staff-group-1-AZ')), findsOneWidget);
    });

    testWidgets('a phone: a photograph that arrives after the camera was left is read '
        'for again', (tester) async {
      final request = Completer<void>();
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server, request: request)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      // Read once when the page closed: the server has no face yet.
      expect(server.rosterRequests, hasLength(2));
      expect(
        find.descendant(of: _rowOf(30), matching: find.byType(StaffRowTag)),
        findsOneWidget,
      );
      // Said at once, without waiting for the photograph.
      expect(find.text('Đã thêm Phạm Mới Vào'), findsOneWidget);

      // The button that adds is free at once: it opens the form again. Closed with
      // nothing typed, that page reads the roster once, as a page that covered it.
      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddForm), findsOneWidget);
      await pressSystemBack(tester);
      expect(find.byType(StaffAddForm), findsNothing);
      expect(server.rosterRequests, hasLength(3));

      // The server takes the photograph: the roster is read for it, and the tag goes.
      request.complete();
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(4));
      expect(
        find.descendant(of: _rowOf(30), matching: find.byType(StaffRowTag)),
        findsNothing,
      );
    });

    testWidgets('a phone: "Để sau" while the frame is still being made, and the frame '
        'done while the page is still drawn closing: nothing is sent, the tag stays', (
      tester,
    ) async {
      final made = Completer<void>();
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server, made: made)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Chụp'));
      await tester.pump();
      await tester.tap(find.text('Để sau'));
      await tester.pump(const Duration(milliseconds: 100));
      // Still drawn, closing: the screen's `mounted` is still true.
      expect(find.byType(StaffAddFaceStep), findsOneWidget);
      made.complete();
      await tester.pumpAndSettle();

      expect(find.text('Đã thêm Phạm Mới Vào'), findsOneWidget);
      expect(server.log.where((line) => line == 'POST /employees/30/face'), isEmpty);
      // Read once, when the page closed; nothing more for a photograph never sent.
      expect(server.rosterRequests, hasLength(2));
      expect(
        find.descendant(of: _rowOf(30), matching: find.byType(StaffRowTag)),
        findsOneWidget,
      );
    });

    testWidgets('a tablet with room: the person added is the one beside the list', (
      tester,
    ) async {
      setWindow(tester, tabletSideways);
      await tester.pumpWidget(_list(screen: _cameraOf(server), rail: true));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(StaffProfile),
          matching: find.text('Hồ Lê Minh Hoàng'),
        ),
        findsOneWidget,
      );

      await tester.tap(_button(StaffText.add));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(StaffProfile),
          matching: find.text('Phạm Mới Vào'),
        ),
        findsOneWidget,
      );
      // The dialog closing read nothing; the camera page closing read once.
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('a tablet: a dialog closed without adding reads nothing (D99)', (
      tester,
    ) async {
      setWindow(tester, tabletSideways);
      await tester.pumpWidget(_list(screen: _cameraOf(server), rail: true));
      await tester.pumpAndSettle();

      await tester.tap(_button(StaffText.add));
      await tester.pumpAndSettle();
      await tester.tap(_button('Huỷ'));
      await tester.pumpAndSettle();

      expect(find.byType(AzDialogFrame), findsNothing);
      expect(server.rosterRequests, hasLength(1));
    });

    testWidgets('a chip or a search that would hide the person goes back to "Tất cả", '
        'with nothing typed', (tester) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      await tester.tap(_chip('BIM'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(StaffSearchBox),
          matching: find.byType(TextField),
        ),
        'thu',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _choose(tester, 'Nhóm', 'AZ');
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(tester.widget<AzFilterChip>(_chip('Tất cả')).selected, isTrue);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byType(StaffSearchBox),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(_rowOf(30), findsOneWidget);
    });

    testWidgets('a chip that has the person stays', (tester) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      await tester.tap(_chip('AZ'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _choose(tester, 'Nhóm', 'AZ');
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(tester.widget<AzFilterChip>(_chip('AZ')).selected, isTrue);
      expect(_rowOf(30), findsOneWidget);
    });

    // Decision of the main session, 2026-11-28 (D125): the person added was under the
    // fold of a phone, in the last section, with only the notice to say so.

    testWidgets('a phone: the list is brought to the person added at the foot of a long '
        'list, and their row is marked until another row is tapped', (tester) async {
      server.people.insertAll(0, _bim(20));
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      // The people with no group are out of sight, and not built.
      expect(find.byKey(const ValueKey('staff-row-99')), findsNothing);

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      final list = tester.getRect(
        find.ancestor(of: _rowOf(30), matching: find.byType(Scrollable)).first,
      );
      final row = tester.getRect(_rowOf(30));
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(row.bottom, lessThanOrEqualTo(list.bottom));
      // Clear of the "+" that floats over the foot of the list.
      expect(
        row.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(StaffAddButton)).top),
      );
      // Marked as S7 marks the person open beside the list, and nobody else is.
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      expect(tester.widget<StaffRow>(_rowOf(99)).selected, isFalse);

      // Another row tapped opens that person; back on the list, no row is marked.
      await _tapShown(tester, _rowOf(99));
      expect(find.byType(StaffProfilePage), findsOneWidget);
      await pressSystemBack(tester);
      expect(find.byType(StaffProfilePage), findsNothing);
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isFalse);
      expect(tester.widget<StaffRow>(_rowOf(99)).selected, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: a person added in the middle of a long list is brought to the '
        'middle of what the list shows above the "+", and not of the whole list', (
      tester,
    ) async {
      // AZ between twenty in BIM and eleven in Hành chính: the list can scroll both
      // ways past the row, so where it stops is where it was put, and not an end.
      server.people.insertAll(0, _bim(20));
      server.people.addAll([
        for (var i = 1; i <= 10; i++)
          staffRow(
            200 + i,
            'Người HC ${i.toString().padLeft(2, '0')}',
            position: 'Kế toán',
            team: 'Hành chính',
            groupId: 4,
          ),
      ]);
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('staff-row-2')), findsNothing);

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _choose(tester, 'Nhóm', 'AZ');
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      final list = tester.getRect(
        find.ancestor(of: _rowOf(30), matching: find.byType(Scrollable)).first,
      );
      final position = tester
          .state<ScrollableState>(
            find.ancestor(of: _rowOf(30), matching: find.byType(Scrollable)).first,
          )
          .position;
      // Not at either end.
      expect(position.pixels, greaterThan(position.minScrollExtent));
      expect(position.pixels, lessThan(position.maxScrollExtent));
      // What the list shows above the "+" is the list less the room it leaves under
      // its last row: 16 above the bar, the "+" 56, and 16 more.
      const covered = 16 + StaffAddButton.size + 16;
      expect(
        tester.getCenter(_rowOf(30)).dy,
        closeTo(list.top + (list.height - covered) / 2, 1),
      );
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: a person the server lists in the middle of their group is '
        'brought into view where the roster read again puts them, and that read is the '
        'only one (verifier S9, phase 2, bug 1)', (tester) async {
      // The real server lists a group by name, and the list puts the person at the
      // end of their group until the roster is read again. On the emulator that read
      // came about a second after the page had closed and the list had been scrolled
      // (2026-11-29); here it is held until well after, and then answered.
      final sorted = _AddServer([..._bim(20), ..._board()], sorted: true);
      ApiClient.instance.httpClient = MockClient(sorted.handle);
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(_list(screen: _cameraOf(sorted)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      // Between "Người BIM 10" and "Người BIM 11" once the server has them in order.
      await _fillLeast(tester, name: 'Người BIM 10a');
      await _choose(tester, 'Nhóm', 'BIM');
      await _tapShown(tester, _next());

      sorted.hold = Completer<void>();
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final held = sorted.hold!;
      sorted.hold = null;
      held.complete();
      await tester.pumpAndSettle();

      final list = tester.getRect(
        find.ancestor(of: _rowOf(30), matching: find.byType(Scrollable)).first,
      );
      final row = tester.getRect(_rowOf(30));
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(
        row.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(StaffAddButton)).top),
      );
      // In the middle of what the list shows above the "+" (16 above the bar, the
      // "+" 56, and 16 more).
      const covered = 16 + StaffAddButton.size + 16;
      expect(
        tester.getCenter(_rowOf(30)).dy,
        closeTo(list.top + (list.height - covered) / 2, 1),
      );
      // Where the server has them: after the tenth of BIM, before the eleventh.
      expect(tester.getTopLeft(_rowOf(110)).dy, lessThan(row.top));
      expect(tester.getTopLeft(_rowOf(111)).dy, greaterThan(row.top));
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      // The first read, and the read of the close: no other.
      expect(sorted.rosterRequests, hasLength(2));
      expect(tester.takeException(), isNull);
    });

    // Decision of the main session, 2026-11-29, after bug 2 of the verifier: what the
    // user does with the list while the roster is read again keeps it where they put
    // it. The row keeps its mark (D125).

    testWidgets('a phone: the list dragged while the roster is read again stays where '
        'the user put it when the read comes', (tester) async {
      final sorted = await _addWithReadHeld(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pumpAndSettle();
      final put = _listPosition(tester).pixels;
      expect(put, greaterThan(0));

      await _answer(tester, sorted);

      expect(_listPosition(tester).pixels, closeTo(put, 0.5));
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      expect(sorted.rosterRequests, hasLength(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone held sideways (D73): the page dragged while the roster is read '
        'again stays where the user put it when the read comes', (tester) async {
      final sorted = await _addWithReadHeld(
        tester,
        size: phoneSideways,
        shell: true,
      );
      expect(find.byType(ListView), findsNothing);
      // From the title, which moves the page too (D73): in a window this low the notice
      // "Đã thêm ..." covers the middle of the page.
      await tester.drag(find.text(StaffText.title), const Offset(0, -150));
      await tester.pumpAndSettle();
      final put = _pagePosition(tester).pixels;
      expect(put, greaterThan(0));

      await _answer(tester, sorted);

      expect(_pagePosition(tester).pixels, closeTo(put, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: a row tapped while the roster is read again opens that '
        'person, and the list under the page is not moved, then or after', (
      tester,
    ) async {
      final sorted = await _addWithReadHeld(tester);
      final before = _listPosition(tester).pixels;
      await tester.tap(_rowOf(2));
      await tester.pumpAndSettle();
      expect(find.byType(StaffProfilePage), findsOneWidget);

      await _answer(tester, sorted);
      expect(_listPosition(tester).pixels, closeTo(before, 0.5));

      // Back on the list, which had its animations off under the page.
      await pressSystemBack(tester);
      expect(find.byType(StaffProfilePage), findsNothing);
      expect(_listPosition(tester).pixels, closeTo(before, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tablet with room: a row tapped while the roster is read again is the '
        'one beside the list, and the list column is not moved', (tester) async {
      final sorted = await _addWithReadHeld(
        tester,
        size: tabletSideways,
        rail: true,
      );
      final before = _listPosition(tester).pixels;
      await tester.tap(_rowOf(2));
      await tester.pumpAndSettle();

      await _answer(tester, sorted);

      expect(
        find.descendant(
          of: find.byType(StaffProfile),
          matching: find.text('Hồ Lê Minh Hoàng'),
        ),
        findsOneWidget,
      );
      expect(_listPosition(tester).pixels, closeTo(before, 0.5));
      expect(tester.widget<StaffRow>(_rowOf(2)).selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: a chip chosen while the roster is read again: the list stays '
        'at the top of that chip when the read comes', (tester) async {
      final sorted = await _addWithReadHeld(tester);
      await tester.tap(_chip('BIM'));
      await tester.pumpAndSettle();
      expect(_listPosition(tester).pixels, 0);

      await _answer(tester, sorted);

      expect(tester.widget<AzFilterChip>(_chip('BIM')).selected, isTrue);
      expect(_listPosition(tester).pixels, closeTo(0, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: a search typed while the roster is read again: the list is '
        'not moved when the read comes', (tester) async {
      final sorted = await _addWithReadHeld(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(StaffSearchBox),
          matching: find.byType(TextField),
        ),
        'Người BIM',
      );
      await tester.pumpAndSettle();
      final before = _listPosition(tester).pixels;

      await _answer(tester, sorted);

      expect(_listPosition(tester).pixels, closeTo(before, 0.5));
      expect(_rowOf(30), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: the tab left while the roster is read again: the list is not '
        'moved, when the read comes or when the tab is back', (tester) async {
      // The shell switches a tab behind another off with a `TickerMode` (D99).
      final shown = ValueNotifier<bool>(true);
      addTearDown(shown.dispose);
      final sorted = await _addWithReadHeld(
        tester,
        wrap: (app) => ValueListenableBuilder<bool>(
          valueListenable: shown,
          builder: (context, on, child) =>
              TickerMode(enabled: on, child: child!),
          child: app,
        ),
      );
      final before = _listPosition(tester).pixels;
      shown.value = false;
      await tester.pump();

      await _answer(tester, sorted);
      shown.value = true;
      await tester.pumpAndSettle();

      expect(_listPosition(tester).pixels, closeTo(before, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone held sideways with the bars of the shell: the rows are the '
        'page\'s own (D73), and the page is brought to the person added, clear of the '
        '"+"', (tester) async {
      server.people.insertAll(0, _bim(20));
      setWindow(tester, phoneSideways);
      _shellPadding(tester);
      await tester.pumpWidget(_list(screen: _cameraOf(server)));
      await tester.pumpAndSettle();
      // Too low for the list to have a scroll view of its own.
      expect(find.byType(ListView), findsNothing);
      expect(find.byKey(const ValueKey('staff-row-99')), findsNothing);

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(find.byType(ListView), findsNothing);
      final page = tester.getRect(find.byType(CustomScrollView));
      final row = tester.getRect(_rowOf(30));
      expect(row.top, greaterThanOrEqualTo(page.top));
      expect(
        row.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(StaffAddButton)).top),
      );
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tablet with room: the person added is beside the list, and the list '
        'column is brought to their row too', (tester) async {
      server.people.insertAll(0, _bim(20));
      setWindow(tester, tabletSideways);
      await tester.pumpWidget(_list(screen: _cameraOf(server), rail: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('staff-row-99')), findsNothing);

      await tester.tap(_button(StaffText.add));
      await tester.pumpAndSettle();
      await _fillLeast(tester);
      await _tapShown(tester, _next());
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(StaffProfile),
          matching: find.text('Phạm Mới Vào'),
        ),
        findsOneWidget,
      );
      final list = tester.getRect(
        find.ancestor(of: _rowOf(30), matching: find.byType(Scrollable)).first,
      );
      final row = tester.getRect(_rowOf(30));
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(row.bottom, lessThanOrEqualTo(list.bottom));
      expect(tester.widget<StaffRow>(_rowOf(30)).selected, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
