import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/employee_list_page.dart';
import 'package:flutter_application_1/pages/staff/staff_add.dart';
import 'package:flutter_application_1/pages/staff/staff_controls.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/pages/staff/staff_rows.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/utils/route_observer.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The Nhân sự tab, on every window the redesign is checked on, against a server
/// that answers `GET /employees` the way the real one does: privileged rows with
/// `face_enrolled`, `include_inactive`, `limit` and `offset`, and a page that is
/// never longer than the server's own cap.
///
/// The people are the roster of the boards. Two of them have left, one has no
/// face and one has no group, so that every chip and every tag has a person to
/// show.

const _phone = Size(390, 844);
const _tabletUpright = Size(834, 1194);
const _tabletSideways = Size(1194, 834);
// 800 x 1340 at 213 dpi, which is 600.9 x 1006.6 logical.
const _a9Upright = Size(600.9, 1006.6);
const _a9Sideways = Size(1006.6, 600.9);

/// The fonts the page is drawn in, and the ones the old add screen it opens is.
Future<void> _loadFonts() async {
  Future<void> load(String family, List<int> weights) async {
    final loader = FontLoader(family);
    for (final weight in weights) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
    }
    await loader.load();
  }

  await load('Inter', [400, 500, 600, 700]);
  await load('BalooDa2', [400, 500, 600, 700]);
  await load('Outfit', [200, 400, 500, 600]);
}

Map<String, dynamic> _row(
  int id,
  String name, {
  String? code,
  String? position,
  String? team,
  bool active = true,
  bool face = true,
  String role = 'employee',
  String? login,
  String? phone,
  String? email,
}) => {
  'id': id,
  'employee_code': code ?? 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'login_name': login,
  'role': role,
  'status': active ? 'active' : 'inactive',
  'email': email,
  'phone': phone,
  'position': position,
  'team': team,
  'group_id': null,
  'face_enrolled': face,
};

/// In the server's order: by group, then by name, the people with no group last.
List<Map<String, dynamic>> _board() => [
  _row(
    2,
    'Hồ Lê Minh Hoàng',
    position: 'IT',
    team: 'AZ',
    phone: '0901 234 567',
    email: 'hoang@example.com',
  ),
  _row(14, 'Lý Thanh Hằng', position: 'QA', team: 'AZ', active: false),
  _row(
    1,
    'Trần Quang Dương',
    position: 'IT',
    team: 'AZ',
    phone: '0902 000 111',
  ),
  _row(15, 'Bùi Gia Khánh', position: 'BIM', team: 'BIM', active: false),
  _row(6, 'Châu Đoàn Anh Thư', position: 'BIM', team: 'BIM'),
  _row(7, 'Đặng Nguyễn Khánh Quỳnh', position: 'BIM', team: 'BIM'),
  _row(10, 'Nguyễn Chương Hoà', position: 'BIM', team: 'BIM'),
  _row(11, 'nguyễn văn tuấn', position: 'BIM', team: 'BIM', face: false),
  _row(12, 'Võ Ngọc Đức', position: 'BIM', team: 'BIM'),
  _row(4, 'Nguyễn Ngọc Kỳ Duyên', position: 'Kế toán', team: 'Hành chính'),
  _row(
    3,
    'Nguyễn Thị Như Ý',
    position: 'Hành chính đào tạo',
    team: 'Hành chính',
    role: 'hr',
  ),
  _row(99, 'Administrator 1', code: 'ADMIN', role: 'admin'),
];

/// A longer roster, for the tests that scroll: [count] people in three groups.
List<Map<String, dynamic>> _crowd(int count) => [
  for (var i = 0; i < count; i++)
    _row(
      100 + i,
      'Nhân Viên Số ${i + 1}',
      position: 'Kỹ sư',
      team: ['AZ', 'BIM', 'Hành chính'][i * 3 ~/ count],
    ),
];

/// The roster of the test database the screens are shot on: 14 people, everybody
/// active and with a face, in AZ (2), BIM (9) and Hành chính (2), and one with no
/// group. The chips are "Tất cả", the three groups and "Chưa phân nhóm", the last.
List<Map<String, dynamic>> _liveRoster() => [
  for (var i = 0; i < 2; i++)
    _row(1 + i, 'Người AZ ${i + 1}', position: 'IT', team: 'AZ'),
  for (var i = 0; i < 9; i++)
    _row(10 + i, 'Người BIM ${i + 1}', position: 'BIM', team: 'BIM'),
  for (var i = 0; i < 2; i++)
    _row(30 + i, 'Người HC ${i + 1}', position: 'Kế toán', team: 'Hành chính'),
  _row(99, 'Administrator 1', code: 'ADMIN', role: 'admin'),
];

/// A server that answers the routes the page reads, and keeps a log of what it was
/// asked.
class _FakeServer {
  _FakeServer(this.people, {this.cap});

  List<Map<String, dynamic>> people;

  /// The most it sends in one answer, whatever `limit` asks for.
  final int? cap;

  bool fail = false;

  /// Nothing answers at all: the request fails before it reaches a server.
  bool unreachable = false;

  /// Holds every answer until it is completed.
  Completer<void>? hold;

  final log = <String>[];

  List<String> get rosterRequests =>
      log.where((line) => line.startsWith('/employees?')).toList();

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('$path?${request.url.query}');
    await hold?.future;
    if (unreachable) throw const SocketException('Connection refused');
    switch (path) {
      case '/employees':
        if (fail) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final params = request.url.queryParameters;
        final includeInactive = params['include_inactive'] == 'true';
        final wanted = [
          for (final person in people)
            if (includeInactive || person['status'] == 'active') person,
        ];
        var limit = int.parse(params['limit'] ?? '200');
        if (cap != null) limit = math.min(limit, cap!);
        final offset = int.parse(params['offset'] ?? '0');
        return _json({
          'ok': true,
          'data': wanted.skip(offset).take(limit).toList(),
          'total': wanted.length,
          'limit': limit,
          'offset': offset,
        });
      case '/groups':
        return _json({'ok': true, 'data': <Object>[]});
    }
    return _json({'ok': false, 'error': 'not found'}, status: 404);
  }
}

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// The page in a window. With [rail] it has the 88 the navigation rail takes off a
/// tablet held sideways, which the shell does and these tests do not otherwise.
///
/// [shown] says whether the tab is the one on screen. The shell switches the
/// animations of the tabs behind the current one off, with a `TickerMode`, and that
/// is all the page can learn about it; here the same switch is turned from the
/// test.
Widget _app({bool rail = false, ValueListenable<bool>? shown}) {
  final page = ValueListenableBuilder<bool>(
    valueListenable: shown ?? const AlwaysStoppedAnimation<bool>(true),
    builder: (context, on, child) => TickerMode(enabled: on, child: child!),
    child: const EmployeeListPage(),
  );
  return MaterialApp(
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
                Expanded(child: page),
              ],
            )
          : page,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  Size window = _phone,
  bool rail = false,
  bool settle = true,
  ValueListenable<bool>? shown,
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(rail: rail, shown: shown));
  if (settle) await tester.pumpAndSettle();
}

Future<void> _resize(WidgetTester tester, Size window) async {
  tester.view.physicalSize = window * 2;
  await tester.pumpAndSettle();
}

/// A row by its key, built or not on screen. A list builds the rows a little past
/// the edge of the window, and the finders do not count those as on screen: the
/// last group of the roster starts 39 below the window of a 390 x 844 phone. A
/// test that needs the row on screen brings it there first (`_tapRow`).
Finder _rowOf(int id) =>
    find.byKey(ValueKey('staff-row-$id'), skipOffstage: false);

Finder _chip(String label) => find.widgetWithText(AzFilterChip, label);

Finder _group(String text) =>
    find.text(text, findRichText: true, skipOffstage: false);

/// The first chevron of a row, which a row has only when it opens a page.
Finder get _chevrons => find.byWidgetPredicate(
  (widget) => widget is AzIcon && identical(widget.data, AzIcons.chevronRight),
);

Finder _inProfile(String text) =>
    find.descendant(of: find.byType(StaffProfile), matching: find.text(text));

Future<void> _tapRow(WidgetTester tester, int id) async {
  await tester.ensureVisible(_rowOf(id));
  await tester.pumpAndSettle();
  await tester.tap(_rowOf(id));
  await tester.pumpAndSettle();
}

/// A chip is tapped where the row of chips has been scrolled to: the ones at the
/// end of the row are off the screen until they are brought into it.
Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(_chip(label));
  await tester.pumpAndSettle();
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

/// The app goes to the background and comes back, as it does overnight, through the
/// states the system goes through (the same order as the tests of the Lịch sử tab).
/// With [settle] false it only pumps once: a test that has a request on hold cannot
/// settle, the spinner never stops.
Future<void> _backgroundAndBack(
  WidgetTester tester, {
  bool settle = true,
}) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// A phone held sideways: 844 across and 390 high.
const _phoneSideways = Size(844, 390);

/// What the shell gives the page on a phone: the status bar, 24, above it, and the
/// bottom bar, 76, laid over its foot. In physical pixels, at the ratio of 2 these
/// tests use. Set before the page is pumped; the view is reset after the test.
void _shellPadding(WidgetTester tester) {
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 152);
  tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 152);
}

/// How tall the title, the search box and the chips are together.
double _headerHeight(WidgetTester tester) =>
    tester.getSize(find.byKey(const ValueKey('staff-header'))).height;

/// The scroll position of the page itself: the header's, and the rows' too when the
/// window is too low to leave the list its room (D73).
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

/// How far the page itself can scroll: nothing while the header stands over the
/// list, and the header and the rows together when the window is too low.
double _pageScrollExtent(WidgetTester tester) =>
    _pagePosition(tester).maxScrollExtent;

/// The names of the people whose rows are built, in the order they are drawn.
List<int> _builtRows(WidgetTester tester) => [
  for (final row in tester.widgetList<StaffRow>(find.byType(StaffRow)))
    row.employee.id,
];

/// Every piece of text on the page, joined, for "this word is nowhere".
String _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiClient.instance.httpClient = http.Client());

  group('on a phone', () {
    testWidgets('the title, the search box, the chips and the groups', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      expect(find.text('Nhân sự'), findsOneWidget);
      expect(find.text('Tìm theo tên hoặc mã'), findsOneWidget);

      // Everybody still employed is counted; the two who have left are not.
      final chips = {
        for (final chip in tester.widgetList<AzFilterChip>(
          find.byType(AzFilterChip),
        ))
          chip.label: chip.count,
      };
      expect(chips, {
        'Tất cả': 10,
        'AZ': 2,
        'BIM': 5,
        'Hành chính': 2,
        'Chưa phân nhóm': 1,
        'Chưa có khuôn mặt': 1,
        'Đã vô hiệu hoá': 2,
      });
      expect(
        tester.widget<AzFilterChip>(_chip('Tất cả')).selected,
        isTrue,
        reason: 'the page opens on everybody',
      );

      expect(_group('AZ 2'), findsOneWidget);
      expect(_group('BIM 5'), findsOneWidget);
      expect(_group('Hành chính 2'), findsOneWidget);
      expect(_group('Chưa phân nhóm 1'), findsOneWidget);
    });

    testWidgets('a row has the name, "chức vụ · mã", and a chevron', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      expect(
        find.descendant(of: _rowOf(2), matching: find.text('Hồ Lê Minh Hoàng')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _rowOf(2), matching: find.text('IT · NV0002')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _rowOf(2), matching: _chevrons),
        findsOneWidget,
      );
      // 64 at the least, as the board draws it.
      expect(tester.getSize(_rowOf(2)).height, greaterThanOrEqualTo(64));

      // No position: the code alone. The last row is below the fold of a phone, so
      // it is brought into the window first, which takes the first row out of it.
      await tester.ensureVisible(_rowOf(99));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: _rowOf(99), matching: find.text('ADMIN')),
        findsOneWidget,
      );
    });

    testWidgets('a person who has left is not in "Tất cả"', (tester) async {
      await _pump(tester, _FakeServer(_board()));

      expect(find.text('Lý Thanh Hằng'), findsNothing);
      expect(find.text('Bùi Gia Khánh'), findsNothing);
      expect(_rowOf(14), findsNothing);
    });

    testWidgets(
      'the chip "Đã vô hiệu hoá" shows them, with a tag, and nobody else',
      (tester) async {
        await _pump(tester, _FakeServer(_board()));

        await _tapChip(tester, 'Đã vô hiệu hoá');

        expect(_builtRows(tester), [14, 15]);
        expect(find.text('Lý Thanh Hằng'), findsOneWidget);
        expect(find.text('Bùi Gia Khánh'), findsOneWidget);
        // The chip's label, and the tag on each of the two rows.
        expect(find.text('Đã vô hiệu hoá'), findsNWidgets(3));
        expect(
          tester.widget<AzFilterChip>(_chip('Đã vô hiệu hoá')).selected,
          isTrue,
        );
        expect(tester.widget<AzFilterChip>(_chip('Tất cả')).selected, isFalse);
        // They are grouped as everybody is.
        expect(_group('AZ 1'), findsOneWidget);
        expect(_group('BIM 1'), findsOneWidget);
      },
    );

    testWidgets('a person with no face has a tag, and the chip finds them', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      // The chip's label, and the tag on the row.
      expect(find.text('Chưa có khuôn mặt'), findsNWidgets(2));

      await _tapChip(tester, 'Chưa có khuôn mặt');
      expect(_builtRows(tester), [11]);
      expect(_group('BIM 1'), findsOneWidget);
    });

    testWidgets('a group chip keeps that group', (tester) async {
      await _pump(tester, _FakeServer(_board()));

      await _tapChip(tester, 'Hành chính');

      expect(_builtRows(tester), [4, 3]);
      expect(_group('Hành chính 2'), findsOneWidget);
      expect(_group('AZ 2'), findsNothing);
    });

    testWidgets('the search finds a name with or without its tone marks', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      await _type(tester, 'hoang');
      expect(_builtRows(tester), [2]);

      await _type(tester, 'HOÀNG');
      expect(_builtRows(tester), [2]);

      await _type(tester, 'quỳnh');
      expect(_builtRows(tester), [7]);

      await _type(tester, 'duc');
      expect(_builtRows(tester), [12]);
    });

    testWidgets('the search finds a person by code', (tester) async {
      await _pump(tester, _FakeServer(_board()));

      await _type(tester, 'NV0012');
      expect(_builtRows(tester), [12]);

      await _type(tester, 'admin');
      expect(_builtRows(tester), [99]);
    });

    testWidgets(
      'a search that finds nobody says so, and clearing it brings the list back',
      (tester) async {
        await _pump(tester, _FakeServer(_board()));

        await _type(tester, 'khong co ai');
        expect(_builtRows(tester), isEmpty);
        expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);

        await _type(tester, '');
        expect(find.text('Không tìm thấy nhân viên nào'), findsNothing);
        expect(_builtRows(tester).length, greaterThan(5));
      },
    );

    testWidgets('the search looks only in the chip that is chosen', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      await _tapChip(tester, 'AZ');
      await _type(tester, 'duc');
      expect(_builtRows(tester), isEmpty, reason: 'Võ Ngọc Đức is in BIM');

      await _tapChip(tester, 'Tất cả');
      expect(_builtRows(tester), [12]);
    });

    testWidgets(
      'a touch outside the search box lets the keyboard go, and the search stays',
      (tester) async {
        await _pump(tester, _FakeServer(_board()));
        await _type(tester, 'duc');
        expect(tester.testTextInput.isVisible, isTrue);

        // A touch on the box itself, its magnifier, keeps the keyboard.
        await tester.tapAt(
          tester.getCenter(
            find.descendant(
              of: find.byType(StaffSearchBox),
              matching: find.byType(AzIcon),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);

        // The title is outside it.
        await tester.tapAt(
          tester.getCenter(
            find.descendant(
              of: find.byType(AzPageHeader),
              matching: find.text(StaffText.title),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(_builtRows(tester), [12]);

        // So is the list: a drag on it starts with a touch outside the box too.
        await _type(tester, '');
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.drag(find.byType(StaffRow).first, const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the "+" floats over the list, and there is no switch', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      expect(find.byType(StaffAddButton), findsOneWidget);
      expect(tester.getSize(find.byType(StaffAddButton)), const Size(56, 56));
      // 16 from the right edge, as the board has it.
      expect(
        _phone.width - tester.getTopRight(find.byType(StaffAddButton)).dx,
        16,
      );
      expect(
        find.widgetWithText(AzActionButton, 'Thêm nhân viên'),
        findsNothing,
      );
      // The switch "Hiện người đã nghỉ" is gone: the chip does its work.
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Hiện người đã nghỉ'), findsNothing);
      // No profile beside the list: there is no room.
      expect(find.byType(StaffProfile), findsNothing);
    });

    testWidgets(
      'at a larger text size a long name is whole and its tag goes under it',
      (tester) async {
        // The phone of the verifier's finding: 411 across, the system's text at 1.3.
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          _FakeServer([
            _row(
              30,
              'Đặng Nguyễn Khánh Quỳnh',
              position: 'IT',
              team: 'AZ',
              face: false,
            ),
          ]),
          window: const Size(411, 914),
        );

        final name = find.descendant(
          of: _rowOf(30),
          matching: find.text('Đặng Nguyễn Khánh Quỳnh'),
        );
        final caption = find.descendant(
          of: _rowOf(30),
          matching: find.text('IT · NV0030'),
        );
        final tag = find.descendant(
          of: _rowOf(30),
          matching: find.byType(StaffRowTag),
        );
        expect(tag, findsOneWidget);

        // The name is not ended with an ellipsis, and is given the width of the row.
        expect(tester.widget<Text>(name).maxLines, isNull);
        expect(
          tester.widget<Text>(name).overflow,
          isNot(TextOverflow.ellipsis),
        );
        expect(
          tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
          isFalse,
        );
        // The tag is under the line under the name, at its left edge.
        expect(
          tester.getTopLeft(tag).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(caption).dy),
        );
        expect(tester.getTopLeft(tag).dx, tester.getTopLeft(name).dx);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a tap on a row opens the profile as a page', (tester) async {
      await _pump(tester, _FakeServer(_board()));

      await _tapRow(tester, 2);

      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(find.text('Hồ sơ nhân viên'), findsOneWidget);
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      // The tags: code, group, position. The group and the position are in the
      // card "Thông tin" too.
      expect(_inProfile('NV0002'), findsOneWidget);
      expect(_inProfile('AZ'), findsNWidgets(2));
      expect(_inProfile('IT'), findsNWidgets(2));
      // The card "Thông tin", with the values the roster row holds.
      expect(_inProfile('Thông tin'), findsOneWidget);
      expect(_inProfile('Số điện thoại'), findsOneWidget);
      expect(_inProfile('0901 234 567'), findsOneWidget);
      expect(_inProfile('Email'), findsOneWidget);
      expect(_inProfile('hoang@example.com'), findsOneWidget);
      expect(_inProfile('Chức vụ'), findsOneWidget);
      expect(_inProfile('Nhóm'), findsOneWidget);

      // The back arrow of the page.
      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();
      expect(find.byType(StaffProfilePage), findsNothing);
      expect(_rowOf(2), findsOneWidget);
    });

    testWidgets('a profile leaves out a row it has no value for', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      // The administrator has no phone, no email, no position and no group.
      await _tapRow(tester, 99);

      expect(_inProfile('Administrator 1'), findsOneWidget);
      expect(_inProfile('ADMIN'), findsOneWidget);
      expect(_inProfile('Thông tin'), findsNothing);
      expect(_inProfile('Số điện thoại'), findsNothing);
      expect(_inProfile('Email'), findsNothing);
    });

    testWidgets('no word the interface must not say is on the page', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));

      final text = _allText(tester);
      // The long dash and the medium dash, which the interface never shows.
      expect(text, isNot(contains(String.fromCharCode(0x2014))));
      expect(text, isNot(contains(String.fromCharCode(0x2013))));
      expect(text.toLowerCase(), isNot(contains('check')));
      expect(text.toLowerCase(), isNot(contains('miễn trừ')));
      // "Đã vô hiệu hoá" is the word for a person who has left, not "Đã nghỉ".
      expect(text, isNot(contains('Đã nghỉ')));
    });
  });

  group('on a tablet with room for two columns', () {
    testWidgets(
      'sideways: the search box and the button are in the title row',
      (tester) async {
        await _pump(
          tester,
          _FakeServer(_board()),
          window: _tabletSideways,
          rail: true,
        );

        expect(find.byType(AzSearchField), findsOneWidget);
        expect(tester.getSize(find.byType(AzSearchField)).width, 240);
        expect(
          find.widgetWithText(AzActionButton, 'Thêm nhân viên'),
          findsOneWidget,
        );
        expect(find.byType(StaffAddButton), findsNothing);
        expect(find.byType(StaffSearchBox), findsNothing);
        // 24 from the right edge, the board's margin.
        expect(
          _tabletSideways.width -
              tester
                  .getTopRight(
                    find.widgetWithText(AzActionButton, 'Thêm nhân viên'),
                  )
                  .dx,
          24,
        );
      },
    );

    testWidgets(
      'sideways: the list is 578 wide and the profile 460, as board 18 has them',
      (tester) async {
        await _pump(
          tester,
          _FakeServer(_board()),
          window: _tabletSideways,
          rail: true,
        );

        expect(tester.getSize(find.byType(StaffProfile)).width, 460);
        expect(tester.getSize(find.byType(StaffGroupSection).first).width, 578);
        // The list starts 24 after the rail, and the profile 20 after the list.
        expect(
          tester.getTopLeft(find.byType(StaffGroupSection).first).dx,
          AppLayout.railWidth + 24,
        );
        expect(
          tester.getTopLeft(find.byType(StaffProfile)).dx,
          AppLayout.railWidth + 24 + 578 + 20,
        );
      },
    );

    testWidgets(
      'sideways: the chips are over the list, and the profile starts at their height',
      (tester) async {
        await _pump(
          tester,
          _FakeServer(_board()),
          window: _tabletSideways,
          rail: true,
        );

        final chipTop = tester.getTopLeft(_chip('Tất cả')).dy;
        expect(chipTop, 76, reason: 'right under the 76 tall title row');
        expect(tester.getTopLeft(find.byType(StaffProfile)).dy, chipTop);
        // They do not reach across the profile.
        expect(
          tester.getTopRight(_chip('Tất cả')).dx,
          lessThan(tester.getTopLeft(find.byType(StaffProfile)).dx),
        );
        // A tablet's chip is 36 tall.
        expect(tester.getSize(_chip('Tất cả')).height, 36);
      },
    );

    testWidgets(
      'upright: the chips run across the page and the profile is under them',
      (tester) async {
        await _pump(tester, _FakeServer(_board()), window: _tabletUpright);

        expect(tester.getTopLeft(_chip('Tất cả')).dy, 76);
        // 76 for the title row, 36 for the chips, 12 between them and the columns.
        expect(tester.getTopLeft(find.byType(StaffProfile)).dy, 76 + 36 + 12);
        expect(tester.getSize(find.byType(StaffProfile)).width, 386);
        expect(tester.getSize(find.byType(StaffGroupSection).first).width, 380);
        expect(find.byType(StaffAddButton), findsNothing);
        expect(
          find.widgetWithText(AzActionButton, 'Thêm nhân viên'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the first person is open, and the row says so', (
      tester,
    ) async {
      await _pump(
        tester,
        _FakeServer(_board()),
        window: _tabletSideways,
        rail: true,
      );

      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(tester.widget<StaffRow>(_rowOf(2)).selected, isTrue);
      expect(tester.widget<StaffRow>(_rowOf(1)).selected, isFalse);
      // The rows do not open a page, so they carry no chevron.
      expect(_chevrons, findsNothing);
    });

    testWidgets(
      'a tap on a row opens that person beside the list, not a page',
      (tester) async {
        await _pump(
          tester,
          _FakeServer(_board()),
          window: _tabletSideways,
          rail: true,
        );

        await _tapRow(tester, 6);

        expect(find.byType(StaffProfilePage), findsNothing);
        expect(_inProfile('Châu Đoàn Anh Thư'), findsOneWidget);
        expect(_inProfile('Hồ Lê Minh Hoàng'), findsNothing);
        expect(tester.widget<StaffRow>(_rowOf(6)).selected, isTrue);
        expect(tester.widget<StaffRow>(_rowOf(2)).selected, isFalse);
      },
    );

    testWidgets('a person the filter leaves out is not the one that is open', (
      tester,
    ) async {
      await _pump(
        tester,
        _FakeServer(_board()),
        window: _tabletSideways,
        rail: true,
      );

      await _tapRow(tester, 6);
      expect(_inProfile('Châu Đoàn Anh Thư'), findsOneWidget);

      // She is in BIM. In AZ the profile is the first person's, and the choice is
      // kept for when she is in the list again.
      await _tapChip(tester, 'AZ');
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsOneWidget);
      expect(_inProfile('Châu Đoàn Anh Thư'), findsNothing);

      await _tapChip(tester, 'Tất cả');
      expect(_inProfile('Châu Đoàn Anh Thư'), findsOneWidget);
    });

    testWidgets('a search that finds nobody leaves no profile open', (
      tester,
    ) async {
      await _pump(
        tester,
        _FakeServer(_board()),
        window: _tabletSideways,
        rail: true,
      );

      await _type(tester, 'khong co ai');
      expect(find.byType(StaffProfile), findsNothing);
      expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);
    });

    testWidgets('the profile of a person who has left says so', (tester) async {
      await _pump(
        tester,
        _FakeServer(_board()),
        window: _tabletSideways,
        rail: true,
      );

      await _tapChip(tester, 'Đã vô hiệu hoá');

      expect(_inProfile('Lý Thanh Hằng'), findsOneWidget);
      expect(_inProfile('Đã vô hiệu hoá'), findsOneWidget);
    });
  });

  group('on the office tablet held upright, with room for one column', () {
    testWidgets('it is a phone arrangement: a search row, a "+", chevrons', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()), window: _a9Upright);

      expect(find.byType(StaffSearchBox), findsOneWidget);
      expect(find.byType(AzSearchField), findsNothing);
      expect(find.byType(StaffAddButton), findsOneWidget);
      expect(
        find.widgetWithText(AzActionButton, 'Thêm nhân viên'),
        findsNothing,
      );
      expect(find.byType(StaffProfile), findsNothing);
      expect(_chevrons, findsWidgets);
    });

    testWidgets('the sizes are the tablet\'s, with the phone\'s search row', (
      tester,
    ) async {
      // Decision D64. The arrangement is the phone's, but the shared widgets take
      // their size from the window, as they do on the Lịch sử tab of the same
      // tablet: the title row is 76 tall (so the title does not jump between the
      // two tabs), the chip 36, the margin 24. The search is a row of its own, and
      // keeps the 44 of board 14.
      await _pump(tester, _FakeServer(_board()), window: _a9Upright);

      expect(tester.getSize(find.byType(AzPageHeader)).height, 76);
      expect(tester.getSize(_chip('Tất cả')).height, 36);
      expect(tester.getSize(find.byType(StaffSearchBox)).height, 44);
      expect(tester.getTopLeft(find.byType(StaffSearchBox)).dx, 24);
      expect(
        _a9Upright.width - tester.getTopRight(find.byType(StaffAddButton)).dx,
        closeTo(24, 0.01),
      );
    });

    testWidgets('a tap on a row opens the profile as a page', (tester) async {
      await _pump(tester, _FakeServer(_board()), window: _a9Upright);

      await _tapRow(tester, 1);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(_inProfile('Trần Quang Dương'), findsOneWidget);
    });

    testWidgets(
      'turning it keeps the search, the scroll position and the person',
      (tester) async {
        await _pump(tester, _FakeServer(_crowd(60)), window: _a9Upright);

        await _type(tester, 'nhan');
        final list = tester.widget<ListView>(find.byType(ListView));
        await tester.drag(find.byType(ListView), const Offset(0, -700));
        await tester.pumpAndSettle();
        final offset = list.controller!.offset;
        expect(offset, greaterThan(300), reason: 'the list has been scrolled');

        // Held upright it is one column; sideways it has room for two.
        await _resize(tester, _a9Sideways);
        expect(find.byType(StaffProfile), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'nhan',
        );
        expect(
          tester.widget<ListView>(find.byType(ListView)).controller!.offset,
          offset,
        );

        await _resize(tester, _a9Upright);
        expect(find.byType(StaffProfile), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'nhan',
        );
        expect(
          tester.widget<ListView>(find.byType(ListView)).controller!.offset,
          offset,
        );
      },
    );
  });

  group('turning the office tablet while somebody types in the search box', () {
    testWidgets('the field keeps its focus and its keyboard, and takes letters', (
      tester,
    ) async {
      // Held upright the box is under the title (StaffSearchBox); sideways it is
      // in the title row (AzSearchField). They are two widgets, and the field
      // used to be made again when one took the other's place: the keyboard
      // stayed up and took no letters (the emulator, 2026-11-25).
      await _pump(tester, _FakeServer(_board()), window: _a9Upright);
      await tester.showKeyboard(find.byType(TextField));
      tester.testTextInput.enterText('an');
      await tester.pumpAndSettle();
      expect(find.byType(StaffSearchBox), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      final before = tester.state<EditableTextState>(find.byType(EditableText));
      expect(before.widget.focusNode.hasFocus, isTrue);

      await _resize(tester, _a9Sideways);

      expect(find.byType(StaffSearchBox), findsNothing);
      expect(find.byType(AzSearchField), findsOneWidget);
      // The very same field, moved: the state, the focus and the connection.
      final after = tester.state<EditableTextState>(find.byType(EditableText));
      expect(identical(after, before), isTrue);
      expect(after.widget.focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      // And it takes letters.
      tester.testTextInput.enterText('anh');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'anh',
      );

      // And back again.
      await _resize(tester, _a9Upright);
      expect(find.byType(StaffSearchBox), findsOneWidget);
      expect(
        identical(
          tester.state<EditableTextState>(find.byType(EditableText)),
          before,
        ),
        isTrue,
      );
      expect(tester.testTextInput.hasAnyClients, isTrue);
    });
  });

  group('turning the office tablet after a person has been tapped', () {
    testWidgets('keeps open the person who was tapped beside the list', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()), window: _a9Sideways);

      await _tapRow(tester, 6);
      expect(_inProfile('Châu Đoàn Anh Thư'), findsOneWidget);

      // Held upright it is one column, with no profile beside the list.
      await _resize(tester, _a9Upright);
      expect(find.byType(StaffProfile), findsNothing);
      expect(find.byType(StaffProfilePage), findsNothing);

      // Held sideways again, the same person is open and the row says so.
      await _resize(tester, _a9Sideways);
      expect(_inProfile('Châu Đoàn Anh Thư'), findsOneWidget);
      expect(_inProfile('Hồ Lê Minh Hoàng'), findsNothing);
      expect(tester.widget<StaffRow>(_rowOf(6)).selected, isTrue);
      expect(tester.widget<StaffRow>(_rowOf(2)).selected, isFalse);
    });

    testWidgets('keeps open the person whose page was opened', (tester) async {
      await _pump(tester, _FakeServer(_board()), window: _a9Upright);

      await _tapRow(tester, 7);
      expect(find.byType(StaffProfilePage), findsOneWidget);
      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();
      expect(find.byType(StaffProfilePage), findsNothing);

      await _resize(tester, _a9Sideways);
      expect(_inProfile('Đặng Nguyễn Khánh Quỳnh'), findsOneWidget);
      expect(tester.widget<StaffRow>(_rowOf(7)).selected, isTrue);

      // And back: nobody is lost on the way.
      await _resize(tester, _a9Upright);
      await _resize(tester, _a9Sideways);
      expect(_inProfile('Đặng Nguyễn Khánh Quỳnh'), findsOneWidget);
    });
  });

  group('a window too low to leave the list its room', () {
    // Decision D73. The title, the search box and the chips stand over the list
    // while the list is left 160 or more above the bar, and scroll away with it
    // when it is left less, as the admin's Lịch sử tab does (D56).

    testWidgets('they stand where they are on a phone upright', (tester) async {
      _shellPadding(tester);
      final server = _FakeServer(_crowd(60));
      await _pump(tester, server);

      expect(_pageScrollExtent(tester), closeTo(0, 0.01));
      // The list scrolls under them, and they do not move.
      final title = tester.getTopLeft(find.text('Nhân sự'));
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Nhân sự')), title);

      // The page has nothing to scroll, so a finger that starts on the header is
      // nobody's: it takes no drag, stretches nothing and reads nothing again.
      // (The pull that reads the roster again starts on the list, as it did.)
      await tester.fling(find.text('Nhân sự'), const Offset(0, 400), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));
      expect(tester.getTopLeft(find.text('Nhân sự')), title);
    });

    testWidgets(
      'a phone held sideways: the header and the rows are one scroll view, and the header comes back',
      (tester) async {
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_board()), window: _phoneSideways);
        expect(tester.takeException(), isNull);

        // One scroll view: the rows have none of their own (390 high, less the
        // status bar, the header and the bar, leaves them about 116), so a finger
        // on a row is a finger on the page. It scrolls by more than the header is
        // tall: the header, the rows, and the room below the last of them.
        expect(find.byType(ListView), findsNothing);
        expect(_pageScrollExtent(tester), greaterThan(_headerHeight(tester)));

        // The title is looked for off screen too: scrolled clear of the page, its
        // sliver is not painted and the finder does not count it as on stage.
        final heading = find.text('Nhân sự', skipOffstage: false);
        final title = tester.getRect(heading);
        expect(title.top, greaterThanOrEqualTo(24));

        // Pushed up, the page takes the title away.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.getRect(heading).bottom, lessThanOrEqualTo(24));
        expect(_pagePosition(tester).pixels, greaterThan(0));

        // Pulled down, the page brings it back. It could not be had back when the
        // list was a scroll view inside the page: a finger on the list moved the
        // list, and the header was out of reach.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
        await tester.pumpAndSettle();
        expect(_pagePosition(tester).pixels, 0);
        expect(tester.getRect(heading), title);
        expect(find.text('Nhân sự'), findsOneWidget);

        // A finger that starts on the header moves the page too, up and down: on
        // the title first, and then on the chips, which are what is left of the
        // header in view when the page has gone 120 up.
        await tester.drag(find.text('Nhân sự'), const Offset(0, -120));
        await tester.pumpAndSettle();
        expect(_pagePosition(tester).pixels, greaterThan(100));
        expect(_chip('Tất cả'), findsOneWidget);
        await tester.drag(_chip('Tất cả'), const Offset(0, 200));
        await tester.pumpAndSettle();
        expect(_pagePosition(tester).pixels, 0);

        // At the other end, the last row lies clear of the "+" and the bar that
        // are laid over the foot of the page.
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -5000),
        );
        await tester.pumpAndSettle();
        final last = tester.getRect(_rowOf(99));
        expect(last.top, greaterThanOrEqualTo(24));
        expect(
          last.bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(StaffAddButton)).top),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a person can still be opened from the rows of a low window', (
      tester,
    ) async {
      _shellPadding(tester);
      await _pump(tester, _FakeServer(_board()), window: _phoneSideways);

      await _tapRow(tester, 6);

      expect(find.byType(StaffProfilePage), findsOneWidget);
      expect(find.text('Châu Đoàn Anh Thư'), findsWidgets);
    });

    testWidgets('the rows of a low window follow the search and the chip', (
      tester,
    ) async {
      _shellPadding(tester);
      await _pump(tester, _FakeServer(_board()), window: _phoneSideways);
      expect(find.byType(ListView), findsNothing);
      expect(_builtRows(tester), contains(2));

      await _type(tester, 'hoang');
      expect(_builtRows(tester), [2]);

      await _type(tester, '');
      await _tapChip(tester, 'Hành chính');
      expect(_builtRows(tester), [4, 3]);

      await _type(tester, 'zzzz');
      expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);
      expect(_builtRows(tester), isEmpty);
    });

    testWidgets('a low window with nobody on the roster says so', (
      tester,
    ) async {
      _shellPadding(tester);
      await _pump(tester, _FakeServer([]), window: _phoneSideways);

      expect(find.text('Chưa có nhân viên nào'), findsOneWidget);
      expect(find.byType(ListView), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a low window that fails to read the roster offers to try again',
      (tester) async {
        _shellPadding(tester);
        final server = _FakeServer(_board())..fail = true;
        await _pump(tester, server, window: _phoneSideways);

        expect(find.text('Thử lại'), findsOneWidget);
        expect(tester.takeException(), isNull);

        server.fail = false;
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(find.text('Thử lại'), findsNothing);
        expect(_builtRows(tester), contains(2));
      },
    );

    testWidgets('pulling the page down at its top reads the roster again', (
      tester,
    ) async {
      _shellPadding(tester);
      final server = _FakeServer(_board());
      await _pump(tester, server, window: _phoneSideways);
      expect(server.rosterRequests, hasLength(1));

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1500,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('the mark is 160 of the list above the bar', (tester) async {
      _shellPadding(tester);
      await _pump(tester, _FakeServer(_board()));
      // 844 across and under 480 high is a phone held sideways. At 470 the list
      // has room, and the header is measured there, in the window it is judged in.
      await _resize(tester, const Size(844, 470));
      expect(_pageScrollExtent(tester), closeTo(0, 0.01));
      final header = _headerHeight(tester);

      // The window that leaves the list `room` above the bar of 76, under the
      // status bar of 24 and the header.
      Size window(double room) => Size(844, 24 + header + 76 + room);

      // With room the list is a scroll view under the header and the page has
      // nothing to scroll; without it the rows are the page's own.
      await _resize(tester, window(164));
      expect(
        _pageScrollExtent(tester),
        closeTo(0, 0.01),
        reason: '164 is enough',
      );
      expect(find.byType(ListView), findsOneWidget);

      await _resize(tester, window(156));
      expect(
        _pageScrollExtent(tester),
        greaterThan(header),
        reason: '156 is not',
      );
      expect(find.byType(ListView), findsNothing);

      await _resize(tester, window(164));
      expect(_pageScrollExtent(tester), closeTo(0, 0.01));
      expect(find.byType(ListView), findsOneWidget);
    });

    testWidgets(
      'what was typed and the chip chosen are kept when the window crosses the mark',
      (tester) async {
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_board()));
        await _type(tester, 'an');
        await _tapChip(tester, 'BIM');

        void expectKept() {
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'an',
          );
          expect(tester.widget<AzFilterChip>(_chip('BIM')).selected, isTrue);
        }

        await _resize(tester, _phoneSideways);
        expect(tester.takeException(), isNull);
        expect(_pageScrollExtent(tester), greaterThan(0));
        expect(find.byType(ListView), findsNothing);
        expectKept();

        await _resize(tester, _phone);
        expect(tester.takeException(), isNull);
        expect(_pageScrollExtent(tester), closeTo(0, 0.01));
        expect(find.byType(ListView), findsOneWidget);
        expectKept();
      },
    );

    testWidgets(
      'the search box keeps its focus when the window crosses the mark',
      (tester) async {
        // The keyboard opening on a short phone takes the window across the mark
        // while a person is typing: the field must not be made again.
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_board()));
        await tester.showKeyboard(find.byType(TextField));
        tester.testTextInput.enterText('an');
        await tester.pumpAndSettle();
        final before = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(before.widget.focusNode.hasFocus, isTrue);

        await _resize(tester, _phoneSideways);

        final after = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(identical(after, before), isTrue);
        expect(after.widget.focusNode.hasFocus, isTrue);
        expect(tester.testTextInput.hasAnyClients, isTrue);
      },
    );

    for (final (name, window, rail) in [
      ('the office tablet upright', _a9Upright, false),
      ('the office tablet sideways', _a9Sideways, true),
      ('a tablet upright', _tabletUpright, false),
      ('a tablet sideways', _tabletSideways, true),
    ]) {
      testWidgets('$name: they stand where they are', (tester) async {
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_board()), window: window, rail: rail);

        expect(tester.takeException(), isNull);
        expect(_pageScrollExtent(tester), closeTo(0, 0.01));
        expect(find.byType(ListView), findsOneWidget);
      });
    }

    testWidgets('choosing a chip starts the rows from their top', (
      tester,
    ) async {
      // With room, the list's own scroll view.
      _shellPadding(tester);
      await _pump(tester, _FakeServer(_crowd(60)));
      await tester.drag(find.byType(ListView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(find.byType(ListView)).controller!;
      expect(list.offset, greaterThan(0));

      await _tapChip(tester, 'BIM');

      expect(list.offset, 0);
    });

    testWidgets(
      'choosing a chip brings the header and the rows back to the top',
      (tester) async {
        // Without room, the page's: the chips are still in view with the header a
        // little way up.
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_crowd(60)), window: _phoneSideways);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
        await tester.pumpAndSettle();
        expect(_pagePosition(tester).pixels, greaterThan(0));

        await _tapChip(tester, 'BIM');

        expect(_pagePosition(tester).pixels, 0);
      },
    );

    testWidgets(
      'the last row of a list that has room can be scrolled clear of the "+"',
      (tester) async {
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_crowd(60)));
        await tester.drag(find.byType(ListView), const Offset(0, -20000));
        await tester.pumpAndSettle();

        final last = tester.getRect(_rowOf(159));
        expect(
          last.bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(StaffAddButton)).top),
        );
      },
    );

    group('the "+"', () {
      testWidgets(
        'goes while the keyboard is up in a window too low, and comes back',
        (tester) async {
          _shellPadding(tester);
          await _pump(tester, _FakeServer(_board()), window: _phoneSideways);
          expect(find.byType(StaffAddButton), findsOneWidget);

          // 150 dp of keyboard, in physical pixels at the ratio of 2.
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          expect(find.byType(StaffAddButton), findsNothing);

          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(find.byType(StaffAddButton), findsOneWidget);
        },
      );

      testWidgets('stays while the keyboard is up in a window with room', (
        tester,
      ) async {
        _shellPadding(tester);
        await _pump(tester, _FakeServer(_board()));

        // 300 dp of keyboard: 544 of window are left, and the list has room.
        tester.view.viewInsets = const FakeViewPadding(bottom: 600);
        await tester.pumpAndSettle();

        expect(find.byType(StaffAddButton), findsOneWidget);
        expect(find.byType(ListView), findsOneWidget);
      });
    });
  });

  group('the chosen chip is brought into the row of chips', () {
    // Decision D74. The seven chips of the board are about 800 wide together and
    // do not fit in 390: the row scrolls sideways, and the last ones are off its
    // edge. The widths are the font's, so the tests place a chip where they need
    // it with `placeChip` and do not count on where it falls.

    ScrollPosition chipRow(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(AzFilterChipRow),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    /// Scrolls the row, with no animation, until the chip [label] has its left
    /// edge [left] from the left edge of the window. The row cannot be scrolled
    /// past its ends, so the chip is where it was asked only if the row reaches.
    Future<void> placeChip(
      WidgetTester tester,
      String label,
      double left,
    ) async {
      final row = chipRow(tester);
      final wanted = row.pixels + tester.getRect(_chip(label)).left - left;
      row.jumpTo(wanted.clamp(0.0, row.maxScrollExtent).toDouble());
      await tester.pumpAndSettle();
    }

    testWidgets('a chip cut off at the right edge, chosen by its sliver', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));
      await placeChip(tester, 'Chưa phân nhóm', _phone.width - 40);
      final sliver = tester.getRect(_chip('Chưa phân nhóm'));
      expect(sliver.right, greaterThan(_phone.width), reason: 'it is cut off');
      expect(
        sliver.left,
        lessThan(_phone.width - 20),
        reason: 'a sliver shows',
      );

      await tester.tapAt(
        Offset((sliver.left + _phone.width) / 2, sliver.center.dy),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<AzFilterChip>(_chip('Chưa phân nhóm')).selected,
        isTrue,
      );
      // In the middle of the row: whole, and clear of the fade at its right edge.
      final now = tester.getRect(_chip('Chưa phân nhóm'));
      expect(now.center.dx, closeTo(_phone.width / 2, 1));
    });

    testWidgets('a chip cut off at the left edge, chosen by its sliver', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));
      await placeChip(tester, 'Hành chính', -20);
      final sliver = tester.getRect(_chip('Hành chính'));
      expect(sliver.left, lessThan(0), reason: 'it is cut off');
      expect(sliver.right, greaterThan(20), reason: 'a sliver shows');

      await tester.tapAt(Offset(sliver.right / 2, sliver.center.dy));
      await tester.pumpAndSettle();

      expect(tester.widget<AzFilterChip>(_chip('Hành chính')).selected, isTrue);
      final now = tester.getRect(_chip('Hành chính'));
      expect(now.center.dx, closeTo(_phone.width / 2, 1));
    });

    testWidgets('the last chip is brought in as far as the row goes', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(_board()));
      await placeChip(tester, 'Đã vô hiệu hoá', _phone.width - 40);
      final sliver = tester.getRect(_chip('Đã vô hiệu hoá'));
      expect(sliver.right, greaterThan(_phone.width), reason: 'it is cut off');

      await tester.tapAt(
        Offset((sliver.left + _phone.width) / 2, sliver.center.dy),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<AzFilterChip>(_chip('Đã vô hiệu hoá')).selected,
        isTrue,
      );
      // It cannot be put in the middle: nothing follows it but the 16 of padding.
      // The row is at its end, and the chip is whole against the margin.
      final row = chipRow(tester);
      expect(row.pixels, closeTo(row.maxScrollExtent, 0.5));
      final now = tester.getRect(_chip('Đã vô hiệu hoá'));
      expect(now.right, closeTo(_phone.width - 16, 1));
      expect(now.left, greaterThanOrEqualTo(0));
    });

    testWidgets('a chip that is whole is left where it is', (tester) async {
      await _pump(tester, _FakeServer(_board()));
      // The row is moved a little, so that "left where it is" is not the start of
      // the row, which a chip put in the middle would be left at as well.
      await placeChip(tester, 'AZ', 60);
      final before = chipRow(tester).pixels;
      expect(before, greaterThan(0));
      final chip = tester.getRect(_chip('AZ'));
      expect(chip.left, greaterThanOrEqualTo(8));
      expect(chip.right, lessThanOrEqualTo(_phone.width - 32));

      await tester.tap(_chip('AZ'));
      await tester.pumpAndSettle();

      expect(tester.widget<AzFilterChip>(_chip('AZ')).selected, isTrue);
      expect(chipRow(tester).pixels, before);
    });

    testWidgets(
      'a chip whole in the window but under the fade is moved clear of it',
      (tester) async {
        await _pump(tester, _FakeServer(_board()));
        // Its right edge 16 from the edge of the window, which is inside the 32 the
        // fade covers, with chips still beyond it, so that the fade is drawn.
        final row = chipRow(tester);
        final rect = tester.getRect(_chip('Chưa phân nhóm'));
        row.jumpTo(
          (row.pixels + rect.right - (_phone.width - 16))
              .clamp(0.0, row.maxScrollExtent)
              .toDouble(),
        );
        await tester.pumpAndSettle();
        final before = tester.getRect(_chip('Chưa phân nhóm'));
        expect(before.left, greaterThanOrEqualTo(8));
        expect(before.right, closeTo(_phone.width - 16, 1));
        expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);

        await tester.tap(_chip('Chưa phân nhóm'));
        await tester.pumpAndSettle();

        final now = tester.getRect(_chip('Chưa phân nhóm'));
        expect(
          now.right,
          lessThanOrEqualTo(_phone.width - AzFilterChipRow.fadeWidth),
        );
        expect(now.center.dx, closeTo(_phone.width / 2, 1));
      },
    );

    testWidgets(
      'the page is not scrolled to put the chip in the middle of the row',
      (tester) async {
        // A window so low that putting the chip in the middle of the page would
        // take a scroll of the page (the chips are below the middle of what is
        // left of 260): the row's own scroll position moves, the page's does not.
        _shellPadding(tester);
        await _pump(
          tester,
          _FakeServer(_board()),
          window: const Size(390, 260),
        );
        expect(find.byType(ListView), findsNothing);
        expect(_pageScrollExtent(tester), greaterThan(0));
        await placeChip(tester, 'Chưa phân nhóm', _phone.width - 40);
        final sliver = tester.getRect(_chip('Chưa phân nhóm'));
        expect(
          sliver.right,
          greaterThan(_phone.width),
          reason: 'it is cut off',
        );
        expect(_pagePosition(tester).pixels, 0);

        await tester.tapAt(Offset(_phone.width - 20, sliver.center.dy));
        await tester.pumpAndSettle();

        expect(
          tester.widget<AzFilterChip>(_chip('Chưa phân nhóm')).selected,
          isTrue,
        );
        expect(
          tester.getRect(_chip('Chưa phân nhóm')).center.dx,
          closeTo(_phone.width / 2, 1),
        );
        expect(_pagePosition(tester).pixels, 0);
      },
    );

    testWidgets(
      'the last chip of the tablet held sideways is whole, with no fade over it',
      (tester) async {
        // The roster of the test database: 14 people, everybody active and with a
        // face, so that "Chưa phân nhóm" is the last of five chips. In the column
        // of the list of the office tablet the row has no margin at its end.
        await _pump(
          tester,
          _FakeServer(_liveRoster()),
          window: _a9Sideways,
          rail: true,
        );
        final row = chipRow(tester);
        expect(
          row.maxScrollExtent,
          greaterThan(0),
          reason: 'the chips overflow',
        );
        expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);

        await _tapChip(tester, 'Chưa phân nhóm');

        expect(
          tester.widget<AzFilterChip>(_chip('Chưa phân nhóm')).selected,
          isTrue,
        );
        // The row is at its end, and has no fade: the chip is not under one.
        expect(row.pixels, closeTo(row.maxScrollExtent, 0.5));
        expect(find.byKey(AzFilterChipRow.fadeKey), findsNothing);
        final chip = tester.getRect(_chip('Chưa phân nhóm'));
        final strip = tester.getRect(find.byType(AzFilterChipRow));
        expect(chip.right, lessThanOrEqualTo(strip.right + 0.5));
        expect(chip.left, greaterThanOrEqualTo(strip.left));

        // And the fade is back when the row is scrolled away from its end.
        row.jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);
      },
    );

    testWidgets(
      'the row goes back to "Tất cả" when the chip that was chosen is dropped',
      (tester) async {
        final server = _FakeServer(_board());
        await _pump(tester, server);

        await _tapChip(tester, 'Chưa có khuôn mặt');
        // The row has been moved to the chip, and "Tất cả" is out of sight.
        expect(tester.getRect(_chip('Tất cả')).left, lessThan(0));

        server.people = [
          for (final p in _board())
            p['id'] == 11 ? {...p, 'face_enrolled': true} : p,
        ];
        await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(_chip('Chưa có khuôn mặt'), findsNothing);
        expect(tester.widget<AzFilterChip>(_chip('Tất cả')).selected, isTrue);
        final all = tester.getRect(_chip('Tất cả'));
        expect(all.left, greaterThanOrEqualTo(0));
        expect(all.right, lessThanOrEqualTo(_phone.width));
      },
    );
  });

  group('the status bar', () {
    // Decision D76. The screens drawn over the camera (the face screen, the old
    // add screen) ask for light glyphs, and nothing asks for them back: the
    // engine changes the style only when it finds an `AnnotatedRegion` under the
    // bar. A light page that has none is left with a white time on white (seen on
    // the emulator after the face screen). So each page says it for itself.
    final asked = <Map<Object?, Object?>>[];

    /// Listens for what the app asks the platform, and leaves the last style asked
    /// for the one the face screen leaves: light glyphs.
    Future<void> afterTheFaceScreen(WidgetTester tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
            asked.add(Map.of(call.arguments as Map));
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
      // Two different styles in a row, so that the last is asked for whatever the
      // test before this one left behind.
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
      await tester.pump();
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await tester.pump();
      expect(asked.last['statusBarIconBrightness'], 'Brightness.light');
      asked.clear();
    }

    testWidgets('the list asks for dark glyphs, whatever was asked before', (
      tester,
    ) async {
      await afterTheFaceScreen(tester);

      _shellPadding(tester);
      await _pump(tester, _FakeServer(_board()));

      expect(asked, isNotEmpty);
      expect(asked.last['statusBarIconBrightness'], 'Brightness.dark');
    });

    testWidgets('the list asks again when a screen with light glyphs is closed', (
      tester,
    ) async {
      await afterTheFaceScreen(tester);
      _shellPadding(tester);
      await _pump(tester, _FakeServer(_board()));
      expect(asked.last['statusBarIconBrightness'], 'Brightness.dark');

      // Over the page, a screen like the face screen: opaque, with light glyphs.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(asked.last['statusBarIconBrightness'], 'Brightness.light');

      // Closed, it leaves the list to ask for its own.
      navigator.pop();
      await tester.pumpAndSettle();
      expect(asked.last['statusBarIconBrightness'], 'Brightness.dark');
    });

    testWidgets('the profile page asks for dark glyphs too', (tester) async {
      await afterTheFaceScreen(tester);

      _shellPadding(tester);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      ApiClient.instance.httpClient = MockClient(_FakeServer([]).handle);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: const StaffProfilePage(
            employee: Employee(
              id: 9,
              employeeCode: 'NV0009',
              fullName: 'Nguyễn Thị Hoa',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(asked, isNotEmpty);
      expect(asked.last['statusBarIconBrightness'], 'Brightness.dark');
    });
  });

  group('reading the roster', () {
    testWidgets('asks for everybody, those who have left too', (tester) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      expect(server.rosterRequests, hasLength(1));
      final query = Uri.splitQueryString(
        server.rosterRequests.single.split('?').last,
      );
      expect(query['include_inactive'], 'true');
      expect(query['limit'], '1000');
      expect(query['offset'], '0');
    });

    testWidgets('goes on reading while the server has more to send', (
      tester,
    ) async {
      // The server sends 5 at a time; there are 12 people (and 12 rows, with
      // those who have left).
      final server = _FakeServer(_board(), cap: 5);
      await _pump(tester, server);

      expect(server.rosterRequests, hasLength(3));
      expect(
        [
          for (final line in server.rosterRequests)
            Uri.splitQueryString(line.split('?').last)['offset'],
        ],
        ['0', '5', '10'],
      );
      // Everybody arrived: the last person is the one on the last page.
      expect(_rowOf(99), findsOneWidget);
      expect(
        tester.widget<AzFilterChip>(_chip('Tất cả')).count,
        10,
        reason: 'the count is of the whole roster, not of the first page',
      );
    });

    testWidgets('shows a spinner until the roster arrives', (tester) async {
      final server = _FakeServer(_board())..hold = Completer<void>();
      await _pump(tester, server, settle: false);
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(StaffRow), findsNothing);
      // The title, the search box and the "+" are there from the first frame.
      expect(find.text('Nhân sự'), findsOneWidget);
      expect(find.byType(StaffSearchBox), findsOneWidget);
      expect(find.byType(StaffAddButton), findsOneWidget);

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(_rowOf(2), findsOneWidget);
    });

    testWidgets('says it could not, and tries again when asked', (
      tester,
    ) async {
      final server = _FakeServer(_board())..fail = true;
      await _pump(tester, server);

      expect(find.byType(StaffRow), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);

      server.fail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Thử lại'), findsNothing);
      expect(_rowOf(2), findsOneWidget);
    });

    testWidgets('an empty roster says so', (tester) async {
      await _pump(tester, _FakeServer([]));

      expect(find.text('Chưa có nhân viên nào'), findsOneWidget);
      // "Tất cả" is the one chip an empty roster has.
      expect(find.byType(AzFilterChip), findsOneWidget);
      expect(tester.widget<AzFilterChip>(_chip('Tất cả')).count, 0);
    });

    testWidgets('pulling the list down reads it again', (tester) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);
      expect(find.text('Võ Ngọc Đức'), findsOneWidget);

      // Somebody is added, somebody leaves, and the person with no face has been
      // given one while the tab was open.
      server.people = [
        ..._board()
            .where((p) => p['id'] != 12)
            .map((p) => p['id'] == 11 ? {...p, 'face_enrolled': true} : p),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Phạm Mới Vào'), findsOneWidget);
      expect(find.text('Võ Ngọc Đức'), findsNothing);
      // Nobody is without a face now, so there is no chip for it.
      expect(find.text('Chưa có khuôn mặt'), findsNothing);
    });

    testWidgets(
      'the chip that was chosen is dropped when it is no longer there',
      (tester) async {
        final server = _FakeServer(_board());
        await _pump(tester, server);

        await _tapChip(tester, 'Chưa có khuôn mặt');
        expect(_builtRows(tester), [11]);

        server.people = [
          for (final p in _board())
            p['id'] == 11 ? {...p, 'face_enrolled': true} : p,
        ];
        await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        // Back on everybody, and not on a chip that is gone and an empty list.
        expect(_chip('Chưa có khuôn mặt'), findsNothing);
        expect(tester.widget<AzFilterChip>(_chip('Tất cả')).selected, isTrue);
        expect(_builtRows(tester).length, greaterThan(5));
      },
    );

    testWidgets('reads it again when a page that covers the screen is closed', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);
      expect(server.rosterRequests, hasLength(1));

      // The "+" opens the add screen, a page that covers the whole window.
      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddPage), findsOneWidget);
      // Under it the route of the page is switched off, as the shell's is, and it
      // is switched on again only by the frame that follows the close. That is the
      // order this test exists to keep: the observer speaks before the switch.
      expect(
        TickerMode.valuesOf(
          tester.element(find.byType(EmployeeListPage, skipOffstage: false)),
        ).enabled,
        isFalse,
      );
      // Nothing is read again while it is open.
      expect(server.rosterRequests, hasLength(1));

      // Somebody is added meanwhile, and has no face yet.
      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ', face: false),
      ];
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      expect(find.byType(StaffAddPage), findsNothing);
      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Phạm Mới Vào'), findsOneWidget);
      // The tag, and the chip that counts them.
      expect(tester.widget<AzFilterChip>(_chip('Chưa có khuôn mặt')).count, 2);
    });

    testWidgets('waits for the last of two pages that replace each other', (
      tester,
    ) async {
      // Somebody has just been created, from the add screen, and has no face yet.
      final person = _row(
        20,
        'Phạm Mới Vào',
        position: 'IT',
        team: 'AZ',
        face: false,
      );
      final server = _FakeServer([..._board(), person]);
      await _pump(tester, server);

      Finder noFaceTag() =>
          find.descendant(of: _rowOf(20), matching: find.byType(StaffRowTag));
      expect(noFaceTag(), findsOneWidget);
      expect(tester.widget<AzFilterChip>(_chip('Chưa có khuôn mặt')).count, 2);

      await tester.tap(find.byType(StaffAddButton));
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddPage), findsOneWidget);

      // A page that replaces the add screen with `pushReplacement`, as the old add
      // screen did with the face screen. (The add screen of slice S9 turns into the
      // face screen in place, on one route, which the tests of `staff_add_test.dart`
      // keep; a chain of two pages is still a way the list can be covered.) A page of
      // its own stands in for the face screen, which needs a camera.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              const Scaffold(body: Center(child: Text('Đăng ký khuôn mặt'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StaffAddPage), findsNothing);
      expect(find.text('Đăng ký khuôn mặt'), findsOneWidget);
      // The first of the two is gone and the screen is still covered. Nothing is
      // read: it would only say, again, that the person has no face.
      expect(server.rosterRequests, hasLength(1));

      // The face is enrolled on the second screen, and that screen closes.
      server.people = [
        ..._board(),
        {...person, 'face_enrolled': true},
      ];
      navigator.pop();
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(noFaceTag(), findsNothing);
      expect(tester.widget<AzFilterChip>(_chip('Chưa có khuôn mặt')).count, 1);
    });

    // A dialog, a sheet or a page that leaves the list in sight covers nothing: it
    // cannot have changed what the list shows, so closing one reads nothing
    // (decision D99). What the profile changes in a dialog it says itself (D86).

    testWidgets('does not read it again when a dialog over it is closed', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      showDialog<void>(
        context: tester.element(find.byType(EmployeeListPage)),
        builder: (_) => const AlertDialog(title: Text('Hộp thoại')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hộp thoại'), findsOneWidget);
      // A dialog does not cover the page, so nothing under it is switched off.
      expect(
        TickerMode.valuesOf(
          tester.element(find.byType(EmployeeListPage)),
        ).enabled,
        isTrue,
      );
      expect(server.rosterRequests, hasLength(1));

      // The roster has somebody more by now, and the close does not go and look.
      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      Navigator.of(tester.element(find.byType(EmployeeListPage))).pop();
      await tester.pumpAndSettle();

      expect(find.text('Hộp thoại'), findsNothing);
      expect(server.rosterRequests, hasLength(1));
      expect(find.text('Phạm Mới Vào'), findsNothing);
    });

    testWidgets('does not read it again when a sheet over it is closed', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      showModalBottomSheet<void>(
        context: tester.element(find.byType(EmployeeListPage)),
        builder: (_) => const SizedBox(
          height: 160,
          child: Center(child: Text('Tờ phía dưới')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tờ phía dưới'), findsOneWidget);
      expect(
        TickerMode.valuesOf(
          tester.element(find.byType(EmployeeListPage)),
        ).enabled,
        isTrue,
      );
      expect(server.rosterRequests, hasLength(1));

      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      Navigator.of(tester.element(find.byType(EmployeeListPage))).pop();
      await tester.pumpAndSettle();

      expect(find.text('Tờ phía dưới'), findsNothing);
      expect(server.rosterRequests, hasLength(1));
      expect(find.text('Phạm Mới Vào'), findsNothing);
    });

    testWidgets('does not read it again when a page that leaves it in sight is closed', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      // A page of its own that does not hide what is under it.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (context, animation, secondaryAnimation) =>
              const Center(child: Text('Trang trong suốt')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trang trong suốt'), findsOneWidget);
      expect(
        TickerMode.valuesOf(
          tester.element(find.byType(EmployeeListPage)),
        ).enabled,
        isTrue,
      );

      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.text('Trang trong suốt'), findsNothing);
      expect(server.rosterRequests, hasLength(1));
      expect(find.text('Phạm Mới Vào'), findsNothing);
    });

    testWidgets('a tab that is not on screen does not read it again', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      final shown = ValueNotifier<bool>(false);
      addTearDown(shown.dispose);
      await _pump(tester, server, shown: shown);
      expect(server.rosterRequests, hasLength(1));

      // A page opened from another tab covers the screen, and is closed.
      Future<void> coverAndClose() async {
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const Scaffold(body: Center(child: Text('Trang của tab khác'))),
          ),
        );
        await tester.pumpAndSettle();
        navigator.pop();
        await tester.pumpAndSettle();
      }

      await coverAndClose();
      expect(server.rosterRequests, hasLength(1));

      // It reads when it is brought to the front, and from then on the same close
      // with the tab on screen reads it as well, once.
      shown.value = true;
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(2));
      await coverAndClose();
      expect(server.rosterRequests, hasLength(3));
    });

    testWidgets('reads it again when the tab is brought to the front', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      final shown = ValueNotifier<bool>(true);
      addTearDown(shown.dispose);
      await _pump(tester, server, shown: shown);
      expect(server.rosterRequests, hasLength(1));

      // Another tab goes to the front: the shell switches this one's animations off.
      // Nothing is read for that.
      shown.value = false;
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));

      // Somebody is added meanwhile, from this device or from another.
      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      shown.value = true;
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('reads it when the tab is brought to the front under a dialog, and the dialog closing reads nothing more', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      final shown = ValueNotifier<bool>(false);
      addTearDown(shown.dispose);
      await _pump(tester, server, shown: shown);
      expect(server.rosterRequests, hasLength(1));

      // Another tab is in front, and a dialog that is not of this tab is over
      // everything (the shell's: a notice that the session is ending, say).
      showDialog<void>(
        context: tester.element(find.byType(EmployeeListPage)),
        builder: (_) => const AlertDialog(title: Text('Hộp thoại')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hộp thoại'), findsOneWidget);
      expect(server.rosterRequests, hasLength(1));

      // The shell brings this tab to the front under the dialog. It is in sight, and
      // it reads then: a read put off until the dialog closes would never be made,
      // because a dialog that closes reads nothing.
      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      shown.value = true;
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(2));

      Navigator.of(tester.element(find.byType(EmployeeListPage))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Hộp thoại'), findsNothing);
      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('a tab brought to the front before the roster has come reads nothing more', (
      tester,
    ) async {
      final server = _FakeServer(_board())..hold = Completer<void>();
      final shown = ValueNotifier<bool>(false);
      addTearDown(shown.dispose);
      await _pump(tester, server, shown: shown, settle: false);
      await tester.pump();
      // The first reading is asked for and has not come.
      expect(server.rosterRequests, hasLength(1));

      shown.value = true;
      await tester.pump();
      expect(server.rosterRequests, hasLength(1));

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));
      expect(_rowOf(2), findsOneWidget);
    });

    testWidgets(
      'when everybody has left it says there is nobody, as an empty roster does',
      (tester) async {
        final server = _FakeServer([
          _row(14, 'Lý Thanh Hằng', team: 'AZ', active: false),
          _row(15, 'Bùi Gia Khánh', team: 'BIM', active: false),
        ]);
        await _pump(tester, server);

        expect(find.text('Chưa có nhân viên nào'), findsOneWidget);
        expect(find.text('Không tìm thấy nhân viên nào'), findsNothing);
        expect(tester.widget<AzFilterChip>(_chip('Tất cả')).count, 0);

        // The people who left are one chip away.
        await _tapChip(tester, 'Đã vô hiệu hoá');
        expect(_builtRows(tester), [14, 15]);
        expect(find.text('Chưa có nhân viên nào'), findsNothing);

        // Something typed that finds nobody is a search that found nobody.
        await _type(tester, 'zzzz');
        expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);
        expect(find.text('Chưa có nhân viên nào'), findsNothing);
      },
    );

    testWidgets('a refresh that fails leaves the list where it is', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      server.fail = true;
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Thử lại'), findsNothing);
      expect(_rowOf(2), findsOneWidget);
    });
  });

  group('an app that comes back from the background', () {
    // As the Lịch sử pages do (D28): a roster left open overnight is read again
    // when the app returns, if this is the tab on screen (decision D99).

    testWidgets('reads it again when this is the tab on screen', (tester) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);
      expect(server.rosterRequests, hasLength(1));

      // Somebody is added while the app is away.
      server.people = [
        ..._board(),
        _row(20, 'Phạm Mới Vào', position: 'IT', team: 'AZ'),
      ];
      await _backgroundAndBack(tester);

      expect(server.rosterRequests, hasLength(2));
      expect(find.text('Phạm Mới Vào'), findsOneWidget);
    });

    testWidgets('leaves a tab that is not on screen alone, and reads it when it is brought to the front', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      final shown = ValueNotifier<bool>(false);
      addTearDown(shown.dispose);
      await _pump(tester, server, shown: shown);
      expect(server.rosterRequests, hasLength(1));

      await _backgroundAndBack(tester);
      expect(server.rosterRequests, hasLength(1));

      shown.value = true;
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('leaves it alone while a page covers it, and the page closing reads it once', (
      tester,
    ) async {
      final server = _FakeServer(_board());
      await _pump(tester, server);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const Scaffold(body: Center(child: Text('Trang che kín màn'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        TickerMode.valuesOf(
          tester.element(find.byType(EmployeeListPage, skipOffstage: false)),
        ).enabled,
        isFalse,
      );

      await _backgroundAndBack(tester);
      expect(server.rosterRequests, hasLength(1));

      navigator.pop();
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(2));
    });

    testWidgets('leaves it alone before the first roster has come: that one is on its way', (
      tester,
    ) async {
      final server = _FakeServer(_board())..hold = Completer<void>();
      await _pump(tester, server, settle: false);
      await tester.pump();
      // The first reading is asked for and has not come.
      expect(server.rosterRequests, hasLength(1));

      await _backgroundAndBack(tester, settle: false);
      expect(server.rosterRequests, hasLength(1));

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(server.rosterRequests, hasLength(1));
      expect(_rowOf(2), findsOneWidget);
    });
  });
}
