import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/admin_day_view.dart';
import 'package:flutter_application_1/pages/history/admin_history_page.dart';
import 'package:flutter_application_1/pages/history/admin_violations_view.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_strip.dart';
import 'package:flutter_application_1/pages/history/employee_history_page.dart';
import 'package:flutter_application_1/pages/history/month_picker.dart';
import 'package:flutter_application_1/shell/app_shell.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/company_fixture.dart';
import 'support/night_tile.dart';

/// The admin's Lịch sử tab, the "Lịch sử" half (S3), on every window the redesign is
/// checked on, against a server that answers with what the real one sends.
///
/// The month is November 2026 and "today" is Monday the 23rd. The people are the five
/// of `support/company_fixture.dart`: on the 23rd three have arrived and two have
/// not; on the 19th one was late within the allowance, one left early past it, one is
/// on leave, one has no departure and one is absent.

const _phone = Size(390, 844);
const _narrowPhone = Size(360, 800);
const _phoneSideways = Size(844, 390);
const _tabletUpright = Size(834, 1194);
const _tabletSideways = Size(1194, 834);
// 800 x 1340 at 213 dpi, which is 600.9 x 1006.6 logical.
const _a9Upright = Size(600.9, 1006.6);
const _a9Sideways = Size(1006.6, 600.9);

final _now = DateTime(2026, 11, 23, 9, 30);

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }

  await load('Inter', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.ttf',
  ]);
  await load('BalooDa2', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/BalooDa2-$w.ttf',
  ]);
  await load('Outfit', [
    for (final w in [200, 400, 500, 600]) 'assets/fonts/Outfit-$w.ttf',
  ]);
}

Map<String, dynamic> _check(
  int id,
  String loggedAt, {
  String source = 'station',
  String? label,
  String? location,
  double? lat,
  double? lng,
  double? accuracy,
  bool? mocked,
  String? note,
  String? author,
}) => {
  'id': id,
  'logged_at': loggedAt,
  'source': source,
  'device_id': source == 'station' ? 1 : null,
  'device_label': label,
  'device_location': location,
  'has_photo': false,
  'has_frame': false,
  'latitude': lat,
  'longitude': lng,
  'location_accuracy': accuracy,
  'location_mocked': mocked,
  'note': note,
  'created_by_name': author,
};

/// The checks behind some of the days, by `employee id|date`.
final _checks = <String, List<Map<String, dynamic>>>{
  '12|2026-11-19': [
    _check(901, '2026-11-19T08:01:00', label: 'Máy chấm công tầng 3'),
  ],
  '1|2026-11-19': [
    _check(911, '2026-11-19T07:46:12', label: 'Máy chấm công tầng 3'),
    _check(
      912,
      '2026-11-19T16:53:30',
      source: 'mobile',
      lat: 16.054512,
      lng: 108.202301,
      accuracy: 12.0,
      mocked: true,
    ),
  ],
  '2|2026-11-19': [
    _check(921, '2026-11-19T08:09:00', label: 'Máy chấm công tầng 3'),
    _check(
      922,
      '2026-11-19T17:35:00',
      source: 'manual',
      note: 'Quên chấm công ra',
      author: 'Nguyễn Thị Như Ý',
    ),
  ],
  '12|2026-11-23': [
    _check(931, '2026-11-23T07:38:05', label: 'Máy chấm công tầng 3'),
  ],
  '2|2026-11-23': [
    _check(941, '2026-11-23T08:09:10', label: 'Máy chấm công tầng 3'),
    _check(942, '2026-11-23T12:05:00', label: 'Máy chấm công tầng 3'),
  ],
};

/// October: two people, the latest day with anything on it being the 30th.
List<Map<String, dynamic>> _october() => [
  personJson(
    2,
    'Hồ Lê Minh Hoàng',
    'AZ',
    month: 10,
    days: {
      29: finalDay('08:00', '17:30'),
      30: finalDay('08:03', '17:40'),
    },
  ),
  personJson(1, 'Trần Quang Dương', 'AZ', month: 10, days: {
    29: finalDay('07:55', '17:31'),
  }),
];

class _FakeServer {
  _FakeServer({this.people, this.october, this.today = '2026-11-23'});

  /// The people of November, when a test wants others than the five.
  final List<Map<String, dynamic>>? people;

  /// The people of October, when a test wants others than the two.
  final List<Map<String, dynamic>>? october;

  /// The business day on the server's clock, as the page's grid says it. A test moves
  /// it to let a night go by.
  String today;
  final log = <String>[];

  /// `GET /reports/monthly` fails, with the rest answering.
  bool failMonth = false;

  /// `GET /checks` fails, with the rest answering.
  bool failChecks = false;

  /// Nothing answers at all: the request fails before it reaches a server.
  bool unreachable = false;

  int requests(String path) =>
      log.where((line) => line.startsWith('$path?')).length;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('$path?${request.url.query}');
    if (unreachable) throw const SocketException('Connection refused');
    switch (path) {
      // What the "Vi phạm" half asks for when it is opened: the month's violations. The
      // people are named by the month's grid, which is the day list's own answer below.
      case '/timesheets/violations':
        return _json({'ok': true, 'data': <Object>[]});
      // What the employee's own page asks for, for the test of who gets which page.
      case '/timesheets':
        return _json({
          'ok': true,
          'data': <Object>[],
          'total': 0,
          'limit': 500,
          'offset': 0,
        });
      case '/timesheets/allowances':
        return _json({
          'ok': true,
          'data': {
            'late_used': 0,
            'late_total': 3,
            'late_remaining': 3,
            'early_used': 0,
            'early_total': 2,
            'early_remaining': 2,
            'violations': 0,
          },
        });
      case '/reports/monthly':
        if (failMonth) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final month = request.url.queryParameters['month'] ?? '2026-11';
        final year = int.parse(month.substring(0, 4));
        final number = int.parse(month.substring(5));
        final rows = switch (month) {
          '2026-11' => people ?? samplePeople(),
          '2026-10' => october ?? _october(),
          // A month before the company had anybody: everybody, nothing recorded.
          _ => [
            personJson(2, 'Hồ Lê Minh Hoàng', 'AZ', year: year, month: number),
            personJson(1, 'Trần Quang Dương', 'AZ', year: year, month: number),
          ],
        };
        return _json({
          'ok': true,
          'data': companyJson(
            people: rows,
            year: year,
            month: number,
            today: today,
          ),
        });
      case '/checks':
        if (failChecks) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final id = request.url.queryParameters['employee_id'];
        final date = request.url.queryParameters['work_date'] ?? '2026-11-23';
        final list = _checks['$id|$date'] ?? const <Map<String, dynamic>>[];
        return _json({
          'ok': true,
          'data': {
            'work_date': date,
            'status': list.isEmpty ? 'not_started' : 'stepped_out',
            'first_check': list.isEmpty ? null : list.first['logged_at'],
            'last_check': list.length > 1 ? list.last['logged_at'] : null,
            'check_count': list.length,
            'minutes_so_far': 0,
            'checks': list,
          },
        });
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

Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  Size window = _phone,
  bool rail = false,
  bool shown = true,
  DateTime? clock,
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(shown: shown, rail: rail, clock: clock));
  await tester.pumpAndSettle();
}

/// The page. [clock] is what the phone's own clock says, which is not always what
/// the server's business day says.
Widget _app({bool shown = true, bool rail = false, DateTime? clock}) {
  final page = TickerMode(
    enabled: shown,
    child: AdminHistoryPage(clock: () => clock ?? _now),
  );
  return MaterialApp(
    theme: AppTheme.build(),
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

Future<void> _resize(WidgetTester tester, Size window) async {
  tester.view.physicalSize = window * 2;
  await tester.pumpAndSettle();
}

Finder _stripDay(int d) => find.byKey(ValueKey('strip-$d'));

/// Choose a day in the strip. The strip is scrolled to the day it opens on and only the
/// days that show are built, so a day further away than the window is wide has to be
/// brought into view first, by moving the strip towards it.
Future<void> _chooseDay(WidgetTester tester, int d) async {
  for (var i = 0; i < 12 && _stripDay(d).evaluate().isEmpty; i++) {
    final shown = [
      for (var n = 1; n <= 31; n++)
        if (_stripDay(n).evaluate().isNotEmpty) n,
    ];
    // An earlier day is to the left: the finger goes right.
    final earlier = shown.isNotEmpty && d < shown.first;
    await tester.drag(find.byType(DayStrip), Offset(earlier ? 150 : -150, 0));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(_stripDay(d));
  await tester.pumpAndSettle();
  await tester.tap(_stripDay(d));
  await tester.pumpAndSettle();
}

/// The filter button above the day list (2026-12-08: one button in place of the row
/// of chips).
Finder get _filterButton => find.byType(AzFilterButton);

/// The kind the list is filtered by, as the filter button says it; null while it
/// shows everybody ("Tất cả").
String? _filterOn(WidgetTester tester) =>
    tester.widget<AzFilterButton>(_filterButton).label;

/// A row of the filter's list, by the kind it names: its spoken label is
/// "Đi trễ, 1 người".
Finder _filterRow(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      (widget.properties.label ?? '').startsWith('$label, ') &&
      (widget.properties.label ?? '').endsWith(' người') &&
      !(widget.properties.label ?? '').startsWith('Lọc'),
);

/// Choose a kind: the filter button opens the list, a row chooses and closes it.
Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(_filterButton);
  await tester.pumpAndSettle();
  await tester.tap(_filterButton);
  await tester.pumpAndSettle();
  await tester.tap(_filterRow(label));
  await tester.pumpAndSettle();
}

/// The kinds the filter offers, as they read, in order: "Tất cả 5". The list is
/// opened to be read and closed again.
Future<List<String>> _chips(WidgetTester tester) async {
  await tester.ensureVisible(_filterButton);
  await tester.pumpAndSettle();
  await tester.tap(_filterButton);
  await tester.pumpAndSettle();
  final rows = find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        (widget.properties.label ?? '').endsWith(' người') &&
        !(widget.properties.label ?? '').startsWith('Lọc'),
  );
  final read = [
    for (final row in tester.widgetList<Semantics>(rows))
      row.properties.label!
          .substring(0, row.properties.label!.length - ' người'.length)
          .replaceFirst(', ', ' '),
  ];
  Navigator.of(tester.element(rows.first)).pop();
  await tester.pumpAndSettle();
  return read;
}

const _everybody = {
  'Hồ Lê Minh Hoàng',
  'Trần Quang Dương',
  'Châu Đoàn Anh Thư',
  'Võ Ngọc Đức',
  'Nguyễn Ngọc Kỳ Duyên',
};

/// The people in the table, top to bottom.
List<String> _people(WidgetTester tester) {
  final found = <(double, String)>[
    for (final text in tester.widgetList<Text>(
      find.descendant(
        of: find.byType(AzCard).first,
        matching: find.byType(Text),
      ),
    ))
      if (_everybody.contains(text.data))
        (tester.getTopLeft(find.byWidget(text)).dy, text.data!),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, name) in found) name];
}

/// The colour of a time in the table.
Color? _timeColour(WidgetTester tester, String time) {
  final text = find.descendant(
    of: find.byType(AzCard).first,
    matching: find.text(time),
  );
  return tester.widget<Text>(text).style?.color;
}

/// Every piece of text on the page, joined, for "this word is nowhere".
String _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');

Future<void> _openSearch(WidgetTester tester) async {
  // A phone's search is a button that opens the box.
  if (find.byType(AzSearchField).evaluate().isEmpty) {
    await tester.tap(
      find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tìm theo tên'),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _search(WidgetTester tester, String text) async {
  await _openSearch(tester);
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

/// The app goes to the background and comes back, as it does overnight, through the
/// states the system goes through (a widget with an `AppLifecycleListener` asserts
/// that the order is the real one).
Future<void> _backgroundAndBack(WidgetTester tester) async {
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
  await tester.pumpAndSettle();
}

Finder _magnifier() => find.byWidgetPredicate(
  (w) => w is AzIconTile && w.label == 'Tìm theo tên',
);

Employee _employee(String role) => Employee.fromJson({
  'id': 1,
  'employee_code': 'NV001',
  'full_name': 'Người Dùng Thử',
  'role': role,
  'status': 'active',
});

/// Sign in as [role] for the length of the test: the buttons that change a day and the
/// shell both read the role.
Future<void> _signInAs(String role) async {
  await Session.instance.save('test-token', _employee(role));
  addTearDown(Session.instance.clear);
}

/// The scroll view of the page itself, which holds the header and the day.
ScrollableState _pageScrollable(WidgetTester tester) => tester.state<ScrollableState>(
  find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first,
);

/// How far the page itself can scroll: nothing while the header is pinned, and the
/// height of the header and more when the window is too low to pin it and the page
/// scrolls the header and the day together.
double _pageScrollExtent(WidgetTester tester) =>
    _pageScrollable(tester).position.maxScrollExtent;

double _pageScrollOffset(WidgetTester tester) =>
    _pageScrollable(tester).position.pixels;

/// The day's own scrolling area, which there is while the header is pinned and is
/// not when the page scrolls the day with the header.
Finder _daysOwnScroll() => find.byWidgetPredicate(
  (w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
);

/// The keyboard of a phone held sideways, 220 tall, which is more than the header and
/// the search box together leave under them. [tester.view] counts in physical
/// pixels, at a ratio of 2.
void _showKeyboard(WidgetTester tester) {
  tester.view.viewInsets = const FakeViewPadding(bottom: 440.0);
  addTearDown(tester.view.resetViewInsets);
}

/// A status bar 24 tall, which is 48 physical pixels at a ratio of 2.
void _showStatusBar(WidgetTester tester) {
  const bar = FakeViewPadding(top: 48.0);
  tester.view.padding = bar;
  tester.view.viewPadding = bar;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}

/// The style of the status bar that the engine would take from the screen: what the
/// layer tree says in the middle of the status bar, which is where it reads it.
SystemUiOverlayStyle? _styleAtStatusBar(WidgetTester tester) {
  final view = tester.view;
  final layer = tester.binding.renderViews.first.debugLayer!;
  return layer.find<SystemUiOverlayStyle>(
    Offset(view.physicalSize.width / 2, view.padding.top / 2),
  );
}

/// The line a [DecoratedBox] draws under what it wraps, or null when it draws none
/// yet. Two things draw one: the page's header and, where the controls stand above
/// the columns, the controls.
bool _isLineBox(Widget widget) =>
    widget is DecoratedBox &&
    widget.position == DecorationPosition.foreground &&
    widget.decoration is BoxDecoration &&
    (widget.decoration as BoxDecoration).border is Border;

Color _lineUnder(WidgetTester tester, Finder content) {
  final box = tester.widget<DecoratedBox>(
    find.ancestor(of: content, matching: find.byWidgetPredicate(_isLineBox)).last,
  );
  return ((box.decoration as BoxDecoration).border! as Border).bottom.color;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiClient.instance.httpClient = http.Client());

  group('what it asks the server for', () {
    testWidgets('the whole company\'s month, once, and nothing for a change of day', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      expect(server.log, contains('/reports/monthly?month=2026-11&employee_id=all'));
      expect(server.requests('/reports/monthly'), 1);

      await _chooseDay(tester, 19);
      await _chooseDay(tester, 22);
      expect(server.requests('/reports/monthly'), 1);
    });

    testWidgets('the checks of one person and one day, when it is opened', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);

      // The first person of today is chosen, so their day is opened at once.
      expect(server.log, contains('/checks?employee_id=12&work_date=2026-11-23'));
      await tester.tap(find.text('Hồ Lê Minh Hoàng'));
      await tester.pumpAndSettle();
      expect(server.log, contains('/checks?employee_id=2&work_date=2026-11-23'));
    });
  });

  group('today, as it opens', () {
    testWidgets('names the month and the day, and the hours of the day', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 23/11'), findsOneWidget);
      expect(find.text('Giờ làm 08:00 - 17:30'), findsOneWidget);
      // The three heads of the table.
      expect(find.text('Nhân viên'), findsOneWidget);
      expect(find.text('Vào'), findsOneWidget);
      expect(find.text('Ra'), findsOneWidget);
    });

    testWidgets('lists everybody, those who arrived first, then those who have not', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(_people(tester), [
        'Võ Ngọc Đức', // 07:38
        'Châu Đoàn Anh Thư', // 07:49
        'Hồ Lê Minh Hoàng', // 08:09
        'Trần Quang Dương', // not yet
        'Nguyễn Ngọc Kỳ Duyên', // not yet
      ]);
      expect(find.text('Nhóm BIM'), findsNWidgets(2));
      expect(find.text('Nhóm AZ'), findsNWidgets(2));
      expect(find.text('Nhóm Hành chính'), findsOneWidget);
    });

    testWidgets('shows the arrival, and no departure for a day that is not over', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(find.text('07:38'), findsOneWidget);
      expect(find.text('07:49'), findsOneWidget);
      expect(find.text('08:09'), findsOneWidget);
      // Hoàng has two checks, and the second is lunch: not a departure.
      expect(find.text('12:05'), findsNothing);
      expect(find.text('?'), findsNothing);
      // Nobody is late today: the server has judged nothing yet.
      expect(_timeColour(tester, '08:09'), AppPalette.ink);
    });

    testWidgets('has chips for everybody, for those still in and for those not yet in', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(await _chips(tester), [
        'Tất cả 5',
        'Chưa có giờ ra 3',
        'Chưa chấm công 2',
      ]);
      expect(_filterOn(tester), isNull);
    });

    testWidgets('a chip narrows the list, and "Tất cả" brings it back', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tapChip(tester, 'Chưa chấm công');
      expect(_people(tester), ['Trần Quang Dương', 'Nguyễn Ngọc Kỳ Duyên']);

      await _tapChip(tester, 'Chưa có giờ ra');
      expect(_people(tester), [
        'Võ Ngọc Đức',
        'Châu Đoàn Anh Thư',
        'Hồ Lê Minh Hoàng',
      ]);

      await _tapChip(tester, 'Tất cả');
      expect(_people(tester), hasLength(5));
    });
  });

  group('the days', () {
    testWidgets('a strip of the days of the month, today chosen, the days to come faint', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      Color? fill(int d) => tester
          .widget<Material>(
            find.descendant(of: _stripDay(d), matching: find.byType(Material)).first,
          )
          .color;
      expect(fill(23), AppPalette.accent);
      expect(fill(22), AppPalette.surface);
      // The weekday and the number on a day.
      expect(find.descendant(of: _stripDay(23), matching: find.text('T2')), findsOneWidget);
      expect(find.descendant(of: _stripDay(23), matching: find.text('23')), findsOneWidget);
      expect(find.descendant(of: _stripDay(22), matching: find.text('CN')), findsOneWidget);

      // A day to come is faint.
      final future = tester.widget<Text>(
        find.descendant(of: _stripDay(25), matching: find.text('25')),
      );
      expect(future.style?.color, AppPalette.ink5);
    });

    testWidgets('the strip is brought to the chosen day when the page opens', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      final strip = tester.getRect(find.byType(DayStrip));
      final today = tester.getRect(_stripDay(23));
      // In the middle of the row, or near it.
      expect((today.center.dx - strip.center.dx).abs(), lessThan(30));
    });

    testWidgets('a day to come cannot be chosen', (tester) async {
      await _pump(tester, _FakeServer());

      await tester.ensureVisible(_stripDay(25));
      await tester.pumpAndSettle();
      await tester.tap(_stripDay(25));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 2, 23/11'), findsOneWidget);
      expect(find.text('Thứ 4, 25/11'), findsNothing);
    });

    testWidgets('a day that is over has its own chips: late, early, no departure, absent, on leave', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      expect(find.text('Thứ 5, 19/11'), findsOneWidget);
      expect(await _chips(tester), [
        'Tất cả 5',
        'Đi trễ 1',
        'Về sớm 1',
        'Thiếu lượt chấm công 1',
        'Vắng 1',
        'Nghỉ phép 1',
      ]);
      expect(_people(tester), [
        'Trần Quang Dương', // 07:46
        'Võ Ngọc Đức', // 08:01
        'Hồ Lê Minh Hoàng', // 08:09
        'Châu Đoàn Anh Thư', // on leave
        'Nguyễn Ngọc Kỳ Duyên', // absent
      ]);
    });

    testWidgets('a time that made the day late, early or short is amber', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      // Hoàng arrived at 08:09, late within the allowance: amber, and his leave at
      // 17:35 is plain. Dương left at 16:53, early: amber. Đức has no departure: a
      // question mark, amber.
      expect(_timeColour(tester, '08:09'), AppPalette.warn);
      expect(_timeColour(tester, '17:35'), AppPalette.ink);
      expect(_timeColour(tester, '16:53'), AppPalette.warn);
      expect(_timeColour(tester, '07:46'), AppPalette.ink);
      expect(_timeColour(tester, '?'), AppPalette.warn);
    });

    testWidgets('an absence says so, and a day of leave says that instead', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      final inTable = find.descendant(
        of: find.byType(AzCard).first,
        matching: find.text('Vắng'),
      );
      expect(inTable, findsOneWidget);
      expect(tester.widget<Text>(inTable).style?.color, AppPalette.danger);
      final leave = find.descendant(
        of: find.byType(AzCard).first,
        matching: find.text('Nghỉ phép'),
      );
      expect(leave, findsOneWidget);
      expect(tester.widget<Text>(leave).style?.color, AppPalette.leaveInk);
    });

    testWidgets('a chip of a past day narrows the list to the people it counts', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      await _tapChip(tester, 'Đi trễ');
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);

      await _tapChip(tester, 'Về sớm');
      expect(_people(tester), ['Trần Quang Dương']);

      // The last chip of the day is off the edge of a phone until it is brought in.
      await _tapChip(tester, 'Nghỉ phép');
      expect(_people(tester), ['Châu Đoàn Anh Thư']);
    });

    testWidgets('a chip stays chosen from day to day, and gives way on a day that has nobody for it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);
      await _tapChip(tester, 'Về sớm');

      // The 23rd has no early leavers: everybody, with no "Về sớm" chip.
      await _chooseDay(tester, 23);
      expect(_people(tester), hasLength(5));
      expect(_filterOn(tester), isNull);

      // Back on the 19th the choice is still there.
      await _chooseDay(tester, 19);
      expect(_filterOn(tester), 'Về sớm');
      expect(_people(tester), ['Trần Quang Dương']);
    });

    testWidgets('a day nobody worked says it is a day off, or that there is nothing', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _chooseDay(tester, 22);
      expect(find.text('Ngày nghỉ'), findsOneWidget);
      expect(tester.widget<AzFilterButton>(_filterButton).onPressed, isNull);

      await _chooseDay(tester, 20);
      expect(find.text('Không có dữ liệu'), findsOneWidget);
    });

    testWidgets('a Saturday somebody worked lists them, and only them', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await tester.ensureVisible(_stripDay(21));
      await tester.pumpAndSettle();
      await tester.tap(_stripDay(21));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 7, 21/11'), findsOneWidget);
      expect(_people(tester), ['Châu Đoàn Anh Thư']);
      expect(find.text('08:30'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
    });
  });

  group('the month', () {
    testWidgets('is chosen from a picker of twelve months', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsOneWidget);
      for (var month = 1; month <= 12; month++) {
        expect(find.text('Tháng $month'), findsOneWidget, reason: 'tháng $month');
      }
      expect(find.text('2026'), findsOneWidget);

      await tester.tap(find.text('Tháng 10'));
      await tester.pumpAndSettle();

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(server.log, contains('/reports/monthly?month=2026-10&employee_id=all'));
      // A past month opens on the latest day that has anything on it.
      expect(find.text('Thứ 6, 30/10'), findsOneWidget);
      // Dương has a row on the 29th and none on the 30th, so he is not listed.
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);
    });

    testWidgets('a month to come cannot be chosen', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 12'));
      await tester.pumpAndSettle();

      expect(find.text('Chọn tháng'), findsOneWidget);
      expect(server.requests('/reports/monthly'), 1);
    });

    testWidgets('the picker pages through the years, and "Tháng này" brings it back', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Năm trước'),
      );
      await tester.pumpAndSettle();
      expect(find.text('2025'), findsOneWidget);
      await tester.tap(find.text('Tháng 3'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 3/2025'), findsOneWidget);

      await tester.tap(find.text('Tháng 3/2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng này'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 11/2026'), findsOneWidget);
    });

    testWidgets('a month with nobody on any day says there is no data', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 9'));
      await tester.pumpAndSettle();

      expect(find.text('Tháng 9/2026'), findsOneWidget);
      // Opens on the last day, and nobody was listed for it.
      expect(find.text('Không có dữ liệu'), findsOneWidget);
    });
  });

  group('the search', () {
    testWidgets('a phone has a button that opens the box', (tester) async {
      await _pump(tester, _FakeServer());

      expect(find.byType(AzSearchField), findsNothing);
      await _openSearch(tester);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(find.text('Tìm theo tên'), findsOneWidget);
    });

    testWidgets('a tablet with room has the box always', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tìm theo tên'),
        findsNothing,
      );
    });

    testWidgets('the office tablet upright has the phone\'s button, not the box', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright);
      expect(find.byType(AzSearchField), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tìm theo tên'),
        findsOneWidget,
      );
    });

    testWidgets('finds a name typed with no marks', (tester) async {
      await _pump(tester, _FakeServer());
      await _search(tester, 'duc');

      expect(_people(tester), ['Võ Ngọc Đức']);
    });

    testWidgets('finds a name in any case, and says so when nobody is found', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _search(tester, 'HOANG');
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(_people(tester), isEmpty);
      expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);
    });

    testWidgets('works inside a chip, and leaves the numbers on the chips alone', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _search(tester, 'duong');
      await _tapChip(tester, 'Chưa chấm công');

      expect(_people(tester), ['Trần Quang Dương']);
      expect(await _chips(tester), [
        'Tất cả 5',
        'Chưa có giờ ra 3',
        'Chưa chấm công 2',
      ]);
    });

    testWidgets('closing the box forgets what was typed', (tester) async {
      await _pump(tester, _FakeServer());
      await _search(tester, 'duc');
      expect(_people(tester), hasLength(1));

      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tìm theo tên'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AzSearchField), findsNothing);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('a tablet\'s box searches too', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletUpright);
      await tester.enterText(find.byType(TextField), 'duc');
      await tester.pumpAndSettle();
      expect(_people(tester), ['Võ Ngọc Đức']);
    });

    testWidgets('a touch outside the box lets the keyboard go, and the search stays', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _search(tester, 'duc');
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tapAt(
        tester.getCenter(
          find.descendant(
            of: find.byType(AzPageHeader),
            matching: find.text('Lịch sử'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(_people(tester), ['Võ Ngọc Đức']);

      // A person tapped while the keyboard is up opens, and the keyboard goes.
      await tester.showKeyboard(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Võ Ngọc Đức'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('on a phone a tap on a person opens their day in a sheet', () {
    testWidgets('headed by the name, with the date and the group under it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      expect(find.byType(AzSheetFrame), findsOneWidget);
      // Once in the table and once at the head of the sheet.
      expect(find.text('Trần Quang Dương'), findsNWidgets(2));
      expect(find.text('Thứ 5, 19/11/2026 · Nhóm AZ'), findsOneWidget);
    });

    testWidgets('with the two times and each check, as the boards draw it', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Giờ ra'), findsOneWidget);
      expect(find.text('Vào · 07:46:12'), findsOneWidget);
      expect(find.text('Ra · 16:53:30'), findsOneWidget);
      expect(server.log, contains('/checks?employee_id=1&work_date=2026-11-19'));
    });

    testWidgets('says where each check was made, how far off, and that it was mocked', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      expect(find.text('Máy chấm công tầng 3'), findsOneWidget);
      expect(find.text('Điện thoại'), findsOneWidget);
      expect(find.text('16.05451, 108.20230 (± 12m)'), findsOneWidget);
      expect(find.text('Vị trí giả'), findsOneWidget);
    });

    testWidgets('has the status words of the day, which the list does not', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();
      expect(find.text('Về sớm 37 phút'), findsOneWidget);
    });

    testWidgets('a check HR typed in has its note and its author on lines of their own', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Hồ Lê Minh Hoàng'));
      await tester.pumpAndSettle();

      expect(find.text('Nhân sự nhập'), findsOneWidget);
      expect(find.text('Quên chấm công ra'), findsOneWidget);
      expect(find.text('Nhập bởi Nguyễn Thị Như Ý'), findsOneWidget);
      // Never one line joined by a dot, and no place for a check made nowhere.
      expect(_allText(tester), isNot(contains('Nhân sự nhập ·')));
      expect(find.text('Chưa có vị trí'), findsOneWidget);
    });

    testWidgets('an absence has no checks to read, and no tiles', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _chooseDay(tester, 19);

      await tester.tap(find.text('Nguyễn Ngọc Kỳ Duyên'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 5, 19/11/2026 · Nhóm Hành chính'), findsOneWidget);
      expect(find.text('Giờ vào'), findsNothing);
      expect(
        server.log.where((l) => l.contains('employee_id=4')),
        isEmpty,
      );
    });

    testWidgets('a person who has not checked in says so', (tester) async {
      await _pump(tester, _FakeServer());

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      // The sheet's own chip. (The list's row of chips, which said the same, gave
      // way to the filter button on 2026-12-08.)
      expect(find.text('Chưa chấm công'), findsOneWidget);
    });
  });

  group('on a tablet with room the day stands beside the list', () {
    testWidgets('sideways: the first person is chosen, and their day is on the right', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm BIM'), findsOneWidget);
      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Vào · 07:38:05'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(DayDetail)).dx,
        greaterThan(tester.getTopRight(find.byType(AzCard).first).dx),
      );
      expect(find.byType(AzSheetFrame), findsNothing);
    });

    testWidgets('a tap chooses another person, and the line is tinted', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      Finder tinted() => find.byWidgetPredicate(
        (w) => w is Material && w.color == AppPalette.accentTint,
      );
      expect(tinted(), findsOneWidget);

      await tester.tap(find.text('Hồ Lê Minh Hoàng'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(tinted(), findsOneWidget);
      expect(
        find.descendant(of: tinted(), matching: find.text('Hồ Lê Minh Hoàng')),
        findsOneWidget,
      );
      expect(find.byType(AzSheetFrame), findsNothing);
    });

    testWidgets('the person stays chosen from day to day', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();
      await _chooseDay(tester, 19);

      expect(find.text('Thứ 5, 19/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(find.text('Vào · 07:46:12'), findsOneWidget);
    });

    testWidgets('a person who is not on the new day gives way to the first who is', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      // Thư is the only one with a row on the 21st; choose Dương, then that day.
      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_stripDay(21));
      await tester.pumpAndSettle();
      await tester.tap(_stripDay(21));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 7, 21/11/2026 · Nhóm BIM'), findsOneWidget);
    });

    testWidgets('upright: the month, the strip and the chips run across both columns', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletUpright);

      final strip = tester.getRect(find.byType(DayStrip));
      expect(strip.left, 24);
      expect(strip.width, _tabletUpright.width - 48);
      final detail = tester.getRect(find.byType(DayDetail));
      expect(detail.top, greaterThan(strip.bottom));
      expect(detail.width, closeTo(386, 1));
    });

    testWidgets('sideways: the strip is in the list\'s column and the detail starts level with the month', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      // The month's row: the month button and, at its end, the filter button, the
      // label centred in it.
      final month = tester.getRect(find.byType(AzMonthButton));
      final strip = tester.getRect(find.byType(DayStrip));
      final detail = tester.getRect(find.byType(DayDetail));
      expect(strip.right, lessThan(detail.left));
      expect(detail.top, closeTo(month.top, 2));
      expect(detail.width, closeTo(460, 1));
    });

    testWidgets('the office tablet upright has one column and opens a sheet', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright);

      expect(find.byType(DayDetail), findsNothing);
      await tester.tap(find.text('Võ Ngọc Đức'));
      await tester.pumpAndSettle();
      expect(find.byType(AzSheetFrame), findsOneWidget);
    });

    testWidgets('the office tablet sideways has two columns', (tester) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);

      expect(find.byType(DayDetail), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('turning the tablet keeps the day, the chip, the search and the person', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await _chooseDay(tester, 19);
      await _tapChip(tester, 'Đi trễ');
      await tester.enterText(find.byType(TextField), 'hoang');
      await tester.pumpAndSettle();
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);

      await _resize(tester, _tabletUpright);
      expect(find.text('Thứ 5, 19/11'), findsOneWidget);
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);
      expect(_filterOn(tester), 'Đi trễ');
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'hoang');
    });
  });

  group('staying current', () {
    testWidgets('a tab that comes back into view reads the month again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      expect(server.requests('/reports/monthly'), 1);

      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      expect(server.requests('/reports/monthly'), 1);
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(server.requests('/reports/monthly'), 2);
      // What it held is still there, and nothing flashed to a spinner.
      expect(find.text('Thứ 2, 23/11'), findsOneWidget);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('the day the person chose is still the day after a read again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _chooseDay(tester, 19);

      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(server.requests('/reports/monthly'), 2);
      expect(find.text('Thứ 5, 19/11'), findsOneWidget);
    });

    testWidgets('a read again that fails leaves what is on screen', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);

      server.failMonth = true;
      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(server.requests('/reports/monthly'), 2);
      expect(find.text('Thứ 2, 23/11'), findsOneWidget);
      expect(_people(tester), hasLength(5));
      expect(find.text('Thử lại'), findsNothing);
    });

    testWidgets('pulling the list down reads it again', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.fling(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();

      expect(server.requests('/reports/monthly'), 2);
    });
  });

  group('a server that cannot be reached', () {
    testWidgets('is told in Vietnamese, with a way to ask again', (tester) async {
      final server = _FakeServer()..unreachable = true;
      await _pump(tester, server);

      expect(find.text('Không kết nối được tới máy chủ.'), findsOneWidget);
      expect(find.textContaining('http'), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);
      // The month is still there to be changed.
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      server.unreachable = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Không kết nối được tới máy chủ.'), findsNothing);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('a month the server refused is told the same way', (tester) async {
      final server = _FakeServer()..failMonth = true;
      await _pump(tester, server);

      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byType(DayStrip), findsNothing);
    });

    testWidgets('the checks of a day that cannot be read have their own "Thử lại"', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _chooseDay(tester, 19);

      server.unreachable = true;
      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      expect(find.text('Không kết nối được tới máy chủ.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      // The panel still says everything the row says.
      expect(find.text('Về sớm 37 phút'), findsOneWidget);

      server.unreachable = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Vào · 07:46:12'), findsOneWidget);
    });
  });

  group('every window, and a large text size, without a layout error', () {
    for (final (name, window, rail) in [
      ('a phone', _phone, false),
      ('the narrowest phone', _narrowPhone, false),
      ('a phone held sideways', _phoneSideways, false),
      ('a tablet upright', _tabletUpright, false),
      ('a tablet sideways', _tabletSideways, true),
      ('the office tablet upright', _a9Upright, false),
      ('the office tablet sideways', _a9Sideways, true),
    ]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('$name at a text size of $scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pump(tester, _FakeServer(), window: window, rail: rail);
          expect(tester.takeException(), isNull);

          // A day with every kind of line, and a person's day opened.
          await _chooseDay(tester, 19);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Hồ Lê Minh Hoàng'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Hồ Lê Minh Hoàng'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // No name is cut short with an ellipsis.
          for (final person in _everybody) {
            for (final element in find.text(person).evaluate()) {
              expect(
                (element.renderObject! as RenderParagraph).didExceedMaxLines,
                isFalse,
                reason: '"$person" is cut off with an ellipsis',
              );
            }
          }
        });
      }
    }

    testWidgets('a name longer than the line wraps onto a second line, and nothing overflows', (
      tester,
    ) async {
      const long = 'Đặng Nguyễn Khánh Quỳnh Trâm Anh Nguyễn Hoàng Minh';
      final people = samplePeople();
      people[0]['full_name'] = long;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, _FakeServer(people: people), window: _narrowPhone);
      expect(tester.takeException(), isNull);

      final name = find.text(long);
      expect(name, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(name);
      expect(paragraph.didExceedMaxLines, isFalse);
      // More than one line: it is wider than the room the line leaves it.
      expect(tester.getSize(name).height, greaterThan(30));
    });
  });

  group('the words (3.2)', () {
    testWidgets('no dash, no "Muộn", no "miễn trừ", no "check", no placeholder', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      for (final day in [23, 19, 21, 22, 20]) {
        await _chooseDay(tester, day);
        for (final name in _everybody) {
          if (find.text(name).evaluate().isEmpty) continue;
          await tester.tap(find.text(name).first);
          await tester.pumpAndSettle();
          final said = _allText(tester);
          expect(said, isNot(contains('—')), reason: 'day $day, $name');
          expect(said, isNot(contains('–')), reason: 'day $day, $name');
          expect(said, isNot(contains('--:--')), reason: 'day $day, $name');
          final lower = said.toLowerCase();
          for (final word in [
            'muộn',
            'miễn trừ',
            'check',
            'chưa có lượt chấm ra',
            'lượt chấm nào',
            'theo tháng',
            'theo ngày',
          ]) {
            expect(lower, isNot(contains(word)), reason: 'day $day, $name: "$word"');
          }
          // The board's "Thiếu lượt chấm", and not the legend's "Thiếu lượt chấm
          // công" that has the word whole (3.2.3).
          expect(
            lower,
            isNot(matches(RegExp('thiếu lượt chấm(?! công)'))),
            reason: 'day $day, $name',
          );
        }
      }
    });

    testWidgets('the old screen\'s controls are not drawn', (tester) async {
      await _pump(tester, _FakeServer());

      expect(find.byType(DropdownButton<int>), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Chọn nhân viên'), findsNothing);
    });

    testWidgets('and none of the buttons that change a day for somebody who may not change one', (
      tester,
    ) async {
      // Nobody is signed in, so the role is the least there is. The buttons of slice S5
      // are HR's and the admin's (`day_actions_test.dart`).
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      // "Xuất Excel" is not one of them: the export is everybody's (slice S6,
      // `history_export_test.dart`), and on this window it is written out.
      for (final label in [
        'Sửa giờ vào',
        'Sửa giờ ra',
        'Ghi nghỉ phép',
        'Bỏ nghỉ phép',
      ]) {
        expect(find.text(label), findsNothing, reason: label);
      }
    });
  });

  group('the switch', () {
    testWidgets('"Vi phạm" is the other half of it', (tester) async {
      await _pump(tester, _FakeServer());

      expect(find.widgetWithText(InkWell, 'Lịch sử'), findsOneWidget);
      expect(find.widgetWithText(InkWell, 'Vi phạm'), findsOneWidget);
      expect(tester.widget<AzSegmented>(find.byType(AzSegmented)).selected, 0);
    });

    testWidgets('on a tablet with room it stands beside the title', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      final title = tester.getRect(find.text('Lịch sử').first);
      final switcher = tester.getRect(find.byType(AzSegmented));
      expect(switcher.left, greaterThan(title.right));
      expect(switcher.width, 280);
      expect((switcher.center.dy - title.center.dy).abs(), lessThan(8));
    });

    testWidgets('on a phone it is a row of its own under the title', (tester) async {
      await _pump(tester, _FakeServer());

      final title = tester.getRect(find.text('Lịch sử').first);
      final switcher = tester.getRect(find.byType(AzSegmented));
      expect(switcher.top, greaterThan(title.bottom));
      expect(switcher.left, 16);
    });
  });

  group('today is the server\'s business day, not the phone\'s date', () {
    testWidgets('at 01:00 on 1 December the server still counts 30 November, and the page opens there', (
      tester,
    ) async {
      final server = _FakeServer(today: '2026-11-30');
      await _pump(tester, server, clock: DateTime(2026, 12, 1, 1));

      // The phone's month is read first, and the server's day moves the page to
      // the month it is in.
      expect(server.log.where((l) => l.startsWith('/reports/monthly?')), [
        '/reports/monthly?month=2026-12&employee_id=all',
        '/reports/monthly?month=2026-11&employee_id=all',
      ]);
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 30/11'), findsOneWidget);
      // And not the 31st of December, a day that has not come.
      expect(find.text('Không có dữ liệu'), findsNothing);
      expect(_people(tester), hasLength(5));
      final chosen = tester.widget<Material>(
        find.descendant(of: _stripDay(30), matching: find.byType(Material)).first,
      );
      expect(chosen.color, AppPalette.accent);
    });

    testWidgets('a phone whose clock is behind opens the server\'s month too', (
      tester,
    ) async {
      // 23:50 on 30 November on the phone, and the server is already in December.
      final server = _FakeServer(today: '2026-12-01');
      await _pump(tester, server, clock: DateTime(2026, 11, 30, 23, 50));

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 01/12'), findsOneWidget);
    });

    testWidgets('left open over the end of a month, it opens the new month and day when it is back', (
      tester,
    ) async {
      final server = _FakeServer(today: '2026-11-30');
      await _pump(tester, server, clock: DateTime(2026, 11, 30, 18));
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 30/11'), findsOneWidget);

      // A night goes by, and the server's day is now 1 December.
      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 01/12'), findsOneWidget);
      expect(
        server.log,
        contains('/reports/monthly?month=2026-12&employee_id=all'),
      );
    });

    testWidgets('after midnight in the same month, the next day is the one opened', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      expect(find.text('Thứ 2, 23/11'), findsOneWidget);

      server.today = '2026-11-24';
      await _backgroundAndBack(tester);

      expect(find.text('Thứ 3, 24/11'), findsOneWidget);
    });

    testWidgets('a day the person chose stays chosen, and so does its month', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _chooseDay(tester, 19);

      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 5, 19/11'), findsOneWidget);
      expect(server.requests('/reports/monthly'), 2);
    });

    testWidgets('a past month the person chose stays when the app is read again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 10'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 10/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(server.log.where((l) => l.contains('month=2026-12')), isEmpty);
    });

    testWidgets('coming back to the current month hands the choice back to the server\'s day', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 10/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng này'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 01/12'), findsOneWidget);
    });
  });

  group('an app that comes back from the background', () {
    testWidgets('reads the month again, quietly, when this tab is showing', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await _backgroundAndBack(tester);

      expect(server.requests('/reports/monthly'), 2);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('leaves a tab that is behind another alone, and reads it when it is shown', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, shown: false);

      await _backgroundAndBack(tester);
      expect(server.requests('/reports/monthly'), 1);

      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();
      expect(server.requests('/reports/monthly'), 2);
    });

    testWidgets('while "Vi phạm" is the half on screen, the list of days waits until it is back', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      // The tab goes behind another and comes back, and so does the app.
      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();
      await _backgroundAndBack(tester);
      // The half on screen reads the month's grid again at each of those, which is
      // where the server's day is (D54): two readings, one for the tab and one for the
      // app. The list of days is behind it, so it reads nothing: the one reading before
      // them was its own, when the page opened.
      expect(server.requests('/reports/monthly'), 3);

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      // It reads when it is back, once, for the two things that went by.
      expect(server.requests('/reports/monthly'), 4);
      expect(_people(tester), hasLength(5));
    });
  });

  group('the "Vi phạm" half', () {
    testWidgets('is the month\'s violations under the same header, built when it is first asked for', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      expect(find.byType(AdminViolationsView), findsNothing);
      expect(
        server.log.where((l) => l.startsWith('/timesheets/violations?')),
        isEmpty,
      );

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminViolationsView), findsOneWidget);
      expect(tester.widget<AzSegmented>(find.byType(AzSegmented)).selected, 1);
      // The whole company's month, as the server counts it.
      expect(
        server.log,
        contains('/timesheets/violations?employee_id=all&month=2026-11'),
      );
      // The search of the header is of this half too (S4).
      expect(_magnifier(), findsOneWidget);
      expect(tester.takeException(), isNull);

      // And the list of days is where it was left.
      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      expect(_people(tester), hasLength(5));
      expect(_magnifier(), findsOneWidget);
    });

    testWidgets('on a tablet with room the search box is there for it too', (tester) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      expect(find.byType(AzSearchField), findsOneWidget);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminViolationsView), findsOneWidget);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not take the keyboard back when the person goes to the other half and returns', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());

      // The button asks for the keyboard, and gets it.
      await tester.tap(_magnifier());
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
      expect(tester.testTextInput.isVisible, isTrue);

      // The person is done typing. The box belongs to the page, so it stays when the
      // half changes (S4: it searches both), and it must not ask for the keyboard again.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isFalse,
      );
      expect(tester.testTextInput.isVisible, isFalse);
    });
  });

  group('the Lịch sử tab, by role', () {
    for (final (role, company) in [
      ('manager', true),
      ('hr', true),
      ('admin', true),
      ('employee', false),
    ]) {
      testWidgets('$role gets ${company ? "everybody's day" : "their own month"}', (
        tester,
      ) async {
        await _signInAs(role);
        ApiClient.instance.httpClient = MockClient(_FakeServer().handle);
        tester.view.devicePixelRatio = 2.0;
        tester.view.physicalSize = _phone * 2;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(),
            home: const AppShell(initialTab: 1),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byType(AdminHistoryPage),
          company ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(EmployeeHistoryPage),
          company ? findsNothing : findsOneWidget,
        );
      });
    }
  });

  group('the search, when the window turns', () {
    testWidgets('typed in the box of a wide window, it is still in view, with its text, in a narrow one', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await tester.enterText(find.byType(TextField), 'duc');
      await tester.pumpAndSettle();
      expect(_people(tester), ['Võ Ngọc Đức']);

      await _resize(tester, _a9Upright);

      // The list is still narrowed, so the box that narrows it is on screen.
      expect(_people(tester), ['Võ Ngọc Đức']);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'duc',
      );

      // And the button that closes it forgets what was typed.
      await tester.tap(_magnifier());
      await tester.pumpAndSettle();
      expect(find.byType(AzSearchField), findsNothing);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('typed in the box of a narrow window, it is in the box of a wide one', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright);
      await _search(tester, 'duc');
      expect(_people(tester), ['Võ Ngọc Đức']);

      await _resize(tester, _a9Sideways);

      expect(_people(tester), ['Võ Ngọc Đức']);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'duc',
      );

      await _resize(tester, _a9Upright);
      expect(_people(tester), ['Võ Ngọc Đức']);
      expect(find.byType(AzSearchField), findsOneWidget);
    });

    testWidgets('with nothing typed, a narrow window has only its button', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await _resize(tester, _a9Upright);
      // Nothing was typed, so a narrow window has only its button.
      expect(find.byType(AzSearchField), findsNothing);
      expect(_magnifier(), findsOneWidget);
    });
  });

  group('turning the tablet keeps the person who was chosen', () {
    testWidgets('the one tapped, and not the first of the list', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();
      // The first of the list is in group BIM; the one tapped is in group AZ.
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);

      await _resize(tester, _tabletUpright);
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await _resize(tester, _tabletSideways);
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNWidgets(2));
    });

    testWidgets('on the office tablet, between one column and two', (tester) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await tester.tap(find.text('Hồ Lê Minh Hoàng'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(find.byType(DayDetail), findsOneWidget);

      // Held upright it is 601 wide: one column, and the day is not beside it.
      await _resize(tester, _a9Upright);
      expect(find.byType(DayDetail), findsNothing);
      expect(tester.takeException(), isNull);
      expect(_people(tester), hasLength(5));

      // And sideways again, the person tapped is the one on the right.
      await _resize(tester, _a9Sideways);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Thứ 2, 23/11/2026 · Nhóm AZ'), findsOneWidget);
      expect(find.text('Hồ Lê Minh Hoàng'), findsNWidgets(2));
    });
  });

  group('a message about checks that could not be read', () {
    testWidgets('goes when the month is read again and the checks can be', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);

      server.failChecks = true;
      await tester.tap(find.text('Hồ Lê Minh Hoàng'));
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);

      // The tab goes behind another and comes back: the month is read again, and
      // so are the checks, which can be read now.
      server.failChecks = false;
      await tester.pumpWidget(_app(shown: false, rail: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(shown: true, rail: true));
      await tester.pumpAndSettle();

      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Vào · 08:09:10'), findsOneWidget);
    });
  });

  group('a low window, with the keyboard up (D56)', () {
    for (final window in [_phoneSideways, const Size(740, 360)]) {
      testWidgets('${window.width.toInt()} x ${window.height.toInt()}: the header and the day scroll as one, and pulling the list down brings the header back', (
        tester,
      ) async {
        await _pump(tester, _FakeServer(), window: window);
        // With room the header is pinned: the page has nothing to scroll, and the
        // day scrolls by itself under the header.
        expect(_pageScrollExtent(tester), 0);
        expect(_daysOwnScroll(), findsOneWidget);

        await _openSearch(tester);
        expect(tester.takeException(), isNull);
        expect(_pageScrollExtent(tester), 0);

        // The keyboard takes 220 of the height, which leaves less than the header
        // itself.
        _showKeyboard(tester);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // The page is one scroll now, and the day has none of its own to take a drag
        // that belongs to the page.
        expect(_pageScrollExtent(tester), greaterThan(0));
        expect(_daysOwnScroll(), findsNothing);

        // The list can be reached, and the header has gone up with it.
        await tester.ensureVisible(find.text('Võ Ngọc Đức'));
        await tester.pumpAndSettle();
        final name = tester.getRect(find.text('Võ Ngọc Đức'));
        expect(name.top, greaterThanOrEqualTo(0));
        expect(name.bottom, lessThanOrEqualTo(window.height - 220));
        final away = _pageScrollOffset(tester);
        expect(away, greaterThan(0));
        // (A sliver that has scrolled out of sight counts as off stage to a finder.)
        expect(
          tester
              .getRect(find.byType(AzPageHeader, skipOffstage: false))
              .bottom,
          lessThanOrEqualTo(0),
        );

        // A drag that starts on the list moves the page: this is the case where the
        // header, once gone, could not be got back.
        await tester.drag(find.text('Võ Ngọc Đức'), const Offset(0, 120));
        await tester.pumpAndSettle();
        expect(_pageScrollOffset(tester), lessThan(away));

        // Pulled down far enough, the header is back, whole, at the top.
        for (var i = 0; i < 10 && _pageScrollOffset(tester) > 0; i++) {
          await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
          await tester.pumpAndSettle();
        }
        expect(_pageScrollOffset(tester), 0);
        expect(tester.getRect(find.byType(AzPageHeader)).top, 0);

        // The keyboard goes, and the header is pinned again, with what was typed.
        await tester.enterText(find.byType(TextField), 'duc');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_pageScrollExtent(tester), 0);
        expect(_daysOwnScroll(), findsOneWidget);
        expect(_people(tester), ['Võ Ngọc Đức']);
      });
    }

    testWidgets('a person tapped in the day that the page scrolls opens the sheet', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _phoneSideways);
      await _openSearch(tester);
      _showKeyboard(tester);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Võ Ngọc Đức'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Võ Ngọc Đức'));
      await tester.pumpAndSettle();

      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a day opened, the search typed and the person chosen are not lost when the keyboard comes and goes', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _phoneSideways);
      await _chooseDay(tester, 19);
      await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'tran');
      await tester.pumpAndSettle();
      expect(_people(tester), ['Trần Quang Dương']);

      _showKeyboard(tester);
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      // The same day, the same search, and the box with the same text.
      expect(find.text('Thứ 5, 19/11'), findsOneWidget);
      expect(_people(tester), ['Trần Quang Dương']);
      expect(find.byType(AzSearchField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'tran',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header draws no line once it goes with the list', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _phoneSideways);
      final header = find.byType(AzPageHeader);
      expect(_lineUnder(tester, header), Colors.transparent);

      // Pinned, with the day scrolled under it: the line is there.
      await tester.drag(_daysOwnScroll(), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(_lineUnder(tester, header), AppPalette.line);

      // Not pinned: nothing passes under it, so there is no line.
      await _openSearch(tester);
      _showKeyboard(tester);
      await tester.pumpAndSettle();
      expect(_pageScrollExtent(tester), greaterThan(0));
      expect(_lineUnder(tester, header), Colors.transparent);
    });

    testWidgets('a tablet with room never does it: its columns scroll by themselves', (
      tester,
    ) async {
      // The shortest tablet, sideways, and a keyboard that leaves less than 160 under
      // its one-row header.
      await _pump(
        tester,
        _FakeServer(),
        window: const Size(1194, 480),
        rail: true,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 600.0);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_pageScrollExtent(tester), 0);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_daysOwnScroll(), findsWidgets);
    });

    testWidgets('the violations are laid out in the page\'s scroll too, with a height they can draw in', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _phoneSideways);
      // It is opened once and kept behind the day while the day is the half shown.
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();

      await _openSearch(tester);
      _showKeyboard(tester);
      await tester.pumpAndSettle();

      // The day is one column in the page's scroll, and the half behind it is laid out
      // the same way: it is not given a height it cannot be drawn in.
      expect(tester.takeException(), isNull);
      expect(_pageScrollExtent(tester), greaterThan(0));
      // Behind the day, and so out of what a finder sees unless it is told to look.
      expect(
        find.byType(AdminViolationsView, skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('the violations in a low window need no height of their own, and the page scrolls', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _phoneSideways);
      // A status bar, and the shell's bar (76 tall) laid over the bottom of the body.
      const bars = FakeViewPadding(top: 48.0, bottom: 152.0);
      tester.view.padding = bars;
      tester.view.viewPadding = bars;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      // Nothing overflows in the room that is left under the header (390 less the bars
      // and the header): the old screen of violations did, by 54.
      expect(tester.takeException(), isNull);
      expect(find.byType(AdminViolationsView), findsOneWidget);
      expect(find.text('Không có vi phạm'), findsOneWidget);

      // The page goes to the end of the screen if it has one, and back to the header and
      // the way to the other half.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      expect(_pageScrollOffset(tester), 0);
      expect(find.widgetWithText(InkWell, 'Lịch sử'), findsOneWidget);
    });
  });

  group('the mark of 160 dp (D56)', () {
    // The window is [height] tall: is the header pinned, with the day scrolling by itself
    // under it? Below the mark the page is the one scroll view and the day has none.
    Future<bool> pinnedAt(WidgetTester tester, double height) async {
      await _resize(tester, Size(740, height));
      expect(tester.takeException(), isNull);
      final pinned = _pageScrollExtent(tester) == 0;
      expect(_daysOwnScroll().evaluate().length, pinned ? 1 : 0);
      return pinned;
    }

    testWidgets('the header is pinned while it leaves the day 160, and not with a pixel less', (
      tester,
    ) async {
      // A phone held sideways with a status bar, the search box open (the header is
      // 180 tall) and no keyboard: 420 leaves the day more than 160.
      _showStatusBar(tester);
      await _pump(tester, _FakeServer(), window: const Size(740, 420));
      await _openSearch(tester);
      final room = tester.getSize(find.byType(AdminDayView)).height;
      expect(room, greaterThan(160));
      expect(_pageScrollExtent(tester), 0);

      // Every pixel the window gains is a pixel for the day, so the window that
      // leaves it exactly 160 is where the header lets go.
      final mark = 420 - (room - 160);
      expect(await pinnedAt(tester, mark), isTrue);
      expect(await pinnedAt(tester, mark - 1), isFalse);
      // Taller again, and it is pinned again, with the box and the day as they were.
      expect(await pinnedAt(tester, mark + 60), isTrue);
      expect(find.byType(AzSearchField), findsOneWidget);
    });

    testWidgets('what the bar of the shell covers is not part of the 160', (tester) async {
      _showStatusBar(tester);
      await _pump(tester, _FakeServer(), window: const Size(740, 420));
      await _openSearch(tester);
      final room = tester.getSize(find.byType(AdminDayView)).height;

      // The shell lays a bar 48 tall over the bottom of the body and says so in the
      // padding; the day is cut by it, so it has to have its 160 above the bar.
      const bar = FakeViewPadding(top: 48.0, bottom: 96.0);
      tester.view.padding = bar;
      tester.view.viewPadding = bar;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      final mark = 420 - (room - 160) + 48;
      expect(await pinnedAt(tester, mark), isTrue);
      expect(await pinnedAt(tester, mark - 1), isFalse);
    });
  });

  group('the strip fades only where days are cut off', () {
    Finder left() => find.byKey(const ValueKey('strip-fade-left'));
    Finder right() => find.byKey(const ValueKey('strip-fade-right'));

    testWidgets('on both edges in the middle of the month', (tester) async {
      await _pump(tester, _FakeServer());
      expect(left(), findsOneWidget);
      expect(right(), findsOneWidget);
    });

    testWidgets('not on the left at the start of the month, where the first day can be chosen', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await tester.fling(find.byType(DayStrip), const Offset(3000, 0), 4000);
      await tester.pumpAndSettle();
      expect(left(), findsNothing);
      expect(right(), findsOneWidget);

      await tester.tap(_stripDay(1));
      await tester.pumpAndSettle();
      final chosen = tester.widget<Material>(
        find.descendant(of: _stripDay(1), matching: find.byType(Material)).first,
      );
      expect(chosen.color, AppPalette.accent);
      // The first day is a 46 wide tile with nothing drawn over it.
      expect(left(), findsNothing);
    });

    testWidgets('not on the right at the end of the month', (tester) async {
      await _pump(tester, _FakeServer());
      await tester.fling(find.byType(DayStrip), const Offset(-3000, 0), 4000);
      await tester.pumpAndSettle();
      expect(right(), findsNothing);
      expect(left(), findsOneWidget);
    });

    testWidgets('on a tablet too', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletUpright);
      await tester.fling(find.byType(DayStrip), const Offset(3000, 0), 4000);
      await tester.pumpAndSettle();
      expect(left(), findsNothing);
    });

    testWidgets('a strip that is laid out with the last day of its month chosen ends with that day whole and the room after it', (
      tester,
    ) async {
      // The strip alone, as the page makes it the first time: placed at the end of
      // a month before anything has been scrolled. A list that built only what shows
      // took the length of the rest from the days it had built (26 on average of a
      // day and the gap after it) and was 20 short of the real end: the emulator
      // showed the 31st of October cut by the edge, with the fade over it.
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      for (final (month, days) in [(10, 31), (9, 30), (5, 31)]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(),
            home: Scaffold(
              body: DayStrip(
                month: DateTime(2026, month),
                today: DateTime(2026, 11, 25),
                selected: DateTime(2026, month, days),
                onSelect: (_) {},
                edge: 16,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getRect(find.byType(DayStrip)).right -
              tester.getRect(_stripDay(days)).right,
          closeTo(16, 0.5),
          reason: 'month $month: the room after day $days',
        );
        expect(right(), findsNothing, reason: 'month $month: no fade');
      }
    });

    testWidgets('a past month opens on its last day, whole, with the room after it and nothing drawn over it', (
      tester,
    ) async {
      // The page as a person meets it: the strip is moved to the last day of a month
      // (August and September open on theirs, nobody was listed on any day of them),
      // on a phone and on a tablet. The strip alone is held by the test before this.
      for (final window in [_phone, _tabletUpright]) {
        for (var month = 8; month <= 9; month++) {
          // A page that starts over: the month the last round chose is forgotten.
          await tester.pumpWidget(const SizedBox.shrink());
          await _pump(tester, _FakeServer(), window: window);
          await tester.tap(find.text('Tháng 11/2026'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Tháng $month'));
          await tester.pumpAndSettle();

          final days = DateTime(2026, month + 1, 0).day;
          final strip = tester.getRect(find.byType(DayStrip));
          final last = tester.getRect(_stripDay(days));
          // On a phone the row runs to the edges of the screen with 16 inside it, on
          // a tablet it sits in its column and has none.
          expect(
            strip.right - last.right,
            closeTo(window.width < 600 ? 16 : 0, 0.5),
            reason: '${window.width}, month $month: the room after day $days',
          );
          expect(
            right(),
            findsNothing,
            reason: '${window.width}, month $month: no fade',
          );
        }
      }
    });
  });

  group('what scrolls under the controls on a tablet held upright', () {
    List<Map<String, dynamic>> crowd() => [
      ...samplePeople(),
      for (var i = 0; i < 40; i++)
        personJson(100 + i, 'Người thử $i', 'AZ', days: {23: openDay('08:10')}),
    ];

    testWidgets('the header draws no line, and the controls draw one where the list is cut', (
      tester,
    ) async {
      await _pump(
        tester,
        _FakeServer(people: crowd()),
        window: _tabletUpright,
      );
      final header = find.byType(AzPageHeader);
      final controls = find.byType(DayStrip);
      expect(_lineUnder(tester, header), Colors.transparent);
      expect(_lineUnder(tester, controls), Colors.transparent);

      // The first of the day's own scrolling areas is the list: the row of chips above
      // it scrolls sideways and is no use here.
      await tester.drag(_daysOwnScroll().first, const Offset(0, -400));
      await tester.pumpAndSettle();

      // Nothing passes under the header: what scrolls is cut off at the controls.
      expect(_lineUnder(tester, header), Colors.transparent);
      expect(_lineUnder(tester, controls), AppPalette.line);
    });

    testWidgets('the person\'s day scrolling is cut at the controls too', (
      tester,
    ) async {
      // The shortest tablet that has two columns while it is held upright (a window
      // taller than it is wide, and 720 wide for the two columns), and a person who
      // checked in seven times on the 19th, so that the day on the right is taller
      // than the column it stands in.
      final original = _checks['1|2026-11-19']!;
      _checks['1|2026-11-19'] = [
        original.first,
        for (var i = 0; i < 5; i++)
          _check(
            950 + i,
            '2026-11-19T${10 + i}:00:00',
            label: 'Máy chấm công tầng 3',
          ),
        original.last,
      ];
      addTearDown(() => _checks['1|2026-11-19'] = original);
      await _pump(tester, _FakeServer(), window: const Size(721, 722));
      await _chooseDay(tester, 19);
      final controls = find.byType(DayStrip);
      expect(_lineUnder(tester, controls), Colors.transparent);

      // The second scrolling area is the person's day.
      await tester.drag(_daysOwnScroll().last, const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(_lineUnder(tester, find.byType(AzPageHeader)), Colors.transparent);
      expect(_lineUnder(tester, controls), AppPalette.line);
    });

    testWidgets('sideways the controls are in the list, so it is the header that draws the line', (
      tester,
    ) async {
      await _pump(
        tester,
        _FakeServer(people: crowd()),
        window: _tabletSideways,
        rail: true,
      );
      final header = find.byType(AzPageHeader);
      expect(_lineUnder(tester, header), Colors.transparent);

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();

      expect(_lineUnder(tester, header), AppPalette.line);
      expect(
        find.ancestor(
          of: find.byType(DayStrip),
          matching: find.byWidgetPredicate(_isLineBox),
        ),
        findsNothing,
      );
    });
  });

  group('the filter button, in place of the row of chips (2026-12-08)', () {
    /// The people of November with today's cell of [name] laid over by [cell].
    List<Map<String, dynamic>> markedToday(Map<String, Map<String, dynamic>> marks) {
      final people = samplePeople();
      for (final person in people) {
        final mark = marks[person['full_name']];
        if (mark == null) continue;
        final cells = (person['cells'] as List).cast<Map<String, dynamic>>();
        cells[22] = {...cells[22], ...mark};
      }
      return people;
    }

    testWidgets('opens the kinds with their numbers; a choice narrows the list and is '
        'named on the button', (tester) async {
      await _pump(tester, _FakeServer());
      expect(_filterOn(tester), isNull);

      await tester.tap(_filterButton);
      await tester.pumpAndSettle();
      expect(find.text('Lọc theo loại'), findsOneWidget);
      expect(find.byType(AzSheetFrame), findsOneWidget);
      await tester.tap(_filterRow('Chưa có giờ ra'));
      await tester.pumpAndSettle();

      expect(find.text('Lọc theo loại'), findsNothing);
      expect(_people(tester), hasLength(3));
      final button = tester.widget<AzFilterButton>(_filterButton);
      expect(button.label, 'Chưa có giờ ra');
      expect(button.count, 3);

      await _tapChip(tester, 'Tất cả');
      expect(_filterOn(tester), isNull);
      expect(_people(tester), hasLength(5));
    });

    testWidgets('a check outside the office, or without a position: a label on the '
        'person\'s line, and a kind of its own', (tester) async {
      await _pump(
        tester,
        _FakeServer(
          people: markedToday({
            'Hồ Lê Minh Hoàng': {
              'outside': {'first': true, 'last': false, 'others': <String>[]},
              'location_note': 'Chấm công ngoài phạm vi công ty',
            },
            'Võ Ngọc Đức': {
              'no_location': {'first': true, 'last': false, 'others': <String>[]},
              'location_note': 'Chấm công không có vị trí',
            },
          }),
        ),
      );

      // The labels stand under the names, the times keep their place.
      expect(find.text('Ngoài phạm vi'), findsOneWidget);
      expect(find.text('Không có vị trí'), findsOneWidget);
      expect(find.text('Tắt định vị'), findsNothing);
      expect(
        tester.getRect(find.text('Ngoài phạm vi')).top,
        greaterThan(tester.getRect(find.text('Hồ Lê Minh Hoàng')).top),
      );

      expect(await _chips(tester), [
        'Tất cả 5',
        'Chưa có giờ ra 3',
        'Ngoài phạm vi văn phòng 1',
        'Không có vị trí 1',
        'Chưa chấm công 2',
      ]);
      await _tapChip(tester, 'Ngoài phạm vi văn phòng');
      expect(_people(tester), ['Hồ Lê Minh Hoàng']);
      expect(_filterOn(tester), 'Ngoài phạm vi văn phòng');
      expect(tester.widget<AzFilterButton>(_filterButton).count, 1);

      // The other kind keeps only the person whose check had no position.
      await _tapChip(tester, 'Không có vị trí');
      expect(_people(tester), ['Võ Ngọc Đức']);
      expect(_filterOn(tester), 'Không có vị trí');
    });

    testWidgets('a check that may have been faked: yellow labels on the person\'s '
        'line, and the kind "Nghi gian lận"', (tester) async {
      await _pump(
        tester,
        _FakeServer(
          people: markedToday({
            'Hồ Lê Minh Hoàng': {
              'suspect': true,
              'suspect_note':
                  'Ứng dụng chấm công của người này có thể đã bị sửa để gian lận\n'
                  'Người này đã dùng ứng dụng giả vị trí khi chấm công',
            },
            'Võ Ngọc Đức': {
              'outside': {'first': true, 'last': false, 'others': <String>[]},
              'location_note': 'Chấm công ngoài phạm vi công ty',
              'suspect': true,
              'suspect_note':
                  'Thiết bị của người này có thể đã bị chỉnh sửa để gian lận và '
                  'can thiệp vào kết quả chấm công',
            },
          }),
        ),
      );

      AzTagTone tone(String label) =>
          tester.widget<AzTag>(find.widgetWithText(AzTag, label)).tone;
      expect(tone('Ứng dụng không hợp lệ'), AzTagTone.yellow);
      expect(tone('Vị trí giả'), AzTagTone.yellow);
      expect(tone('Thiết bị không hợp lệ'), AzTagTone.yellow);
      // The red label of the same line stays red, and comes first (on the same
      // line, or the yellow one wraps under it).
      expect(tone('Ngoài phạm vi'), AzTagTone.red);
      final red = tester.getRect(find.text('Ngoài phạm vi'));
      final yellow = tester.getRect(find.text('Thiết bị không hợp lệ'));
      expect(
        yellow.top > red.bottom || (yellow.top == red.top && yellow.left > red.right),
        isTrue,
        reason: 'red $red, yellow $yellow',
      );

      expect(await _chips(tester), [
        'Tất cả 5',
        'Chưa có giờ ra 3',
        'Ngoài phạm vi văn phòng 1',
        'Nghi gian lận 2',
        'Chưa chấm công 2',
      ]);
      await _tapChip(tester, 'Nghi gian lận');
      expect(_people(tester), ['Võ Ngọc Đức', 'Hồ Lê Minh Hoàng']);
      expect(_filterOn(tester), 'Nghi gian lận');
      expect(tester.widget<AzFilterButton>(_filterButton).count, 2);
    });

    testWidgets('is round with nothing chosen, and only as wide as its words once a '
        'kind is', (tester) async {
      await _pump(tester, _FakeServer());

      var button = tester.getRect(_filterButton);
      expect(button.width, closeTo(AzFilterChip.phoneHeight, 0.5));
      expect(button.height, closeTo(AzFilterChip.phoneHeight, 0.5));
      expect(button.right, _phone.width - 16);

      await _tapChip(tester, 'Chưa có giờ ra');
      button = tester.getRect(_filterButton);
      final month = tester.getRect(find.byType(AzMonthButton));
      expect(button.right, _phone.width - 16);
      // It hugs its words, well short of all the room the row leaves it: the first
      // build stretched it into a bar from the month to the edge.
      expect(button.left, greaterThan(month.right + 12 + 20));
    });

    testWidgets('on a tablet the kinds open in a dialog', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      await tester.tap(_filterButton);
      await tester.pumpAndSettle();
      expect(find.byType(AzDialogFrame), findsOneWidget);
      expect(find.byType(AzSheetFrame), findsNothing);
      expect(find.text('Lọc theo loại'), findsOneWidget);
    });
  });

  group('the month button', () {
    testWidgets('shares its row with the filter button, the label centred on it, and '
        'the strip 12 under the row', (tester) async {
      await _pump(tester, _FakeServer());

      final button = tester.getRect(find.byType(AzMonthButton));
      final filter = tester.getRect(find.byType(AzFilterButton));
      final label = tester.getRect(find.text('Tháng 11/2026'));
      final strip = tester.getRect(find.byType(DayStrip));
      // The month button takes a touch as tall as the filter button (a chip's 34 on
      // a phone), the label centred in it, level with the filter button.
      expect(button.height, closeTo(AzFilterChip.phoneHeight, 0.5));
      expect(filter.height, closeTo(AzFilterChip.phoneHeight, 0.5));
      expect(button.center.dy, closeTo(filter.center.dy, 0.5));
      expect(label.center.dy, closeTo(button.center.dy, 0.5));
      // The boards' 12 between the month and the strip, under the row.
      expect(strip.top - button.bottom, closeTo(12, 0.5));
    });

    testWidgets('is as wide as its words, and the filter button ends the row', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      final button = tester.getRect(find.byType(AzMonthButton));
      final filter = tester.getRect(find.byType(AzFilterButton));
      expect(button.left, 16);
      expect(filter.right, _phone.width - 16);
      expect(button.right, lessThan(filter.left));
    });

    testWidgets('takes a touch on the label', (tester) async {
      await _pump(tester, _FakeServer());

      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsOneWidget);
    });

    testWidgets('takes a touch in the room under the label', (tester) async {
      await _pump(tester, _FakeServer());

      final button = tester.getRect(find.byType(AzMonthButton));
      final label = tester.getRect(find.text('Tháng 11/2026'));
      // 30 under the top of the label and level with its left edge: nothing is
      // drawn there.
      await tester.tapAt(Offset(label.left + 6, button.top + 30));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsOneWidget);
    });

    testWidgets('takes a touch on its chevron, and leaves the far end of the row to the '
        'filter', (tester) async {
      await _pump(tester, _FakeServer());

      final button = tester.getRect(find.byType(AzMonthButton));
      await tester.tapAt(Offset(button.right - 6, button.top + 10));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsOneWidget);
      Navigator.of(tester.element(find.text('Chọn tháng'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AzFilterButton));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsNothing);
      expect(find.text('Lọc theo loại'), findsOneWidget);
    });

    testWidgets('leaves the top of the strip to the strip', (tester) async {
      await _pump(tester, _FakeServer());

      final strip = tester.getRect(find.byType(DayStrip));
      await tester.tapAt(Offset(tester.getCenter(_stripDay(21)).dx, strip.top + 2));
      await tester.pumpAndSettle();
      expect(find.text('Chọn tháng'), findsNothing);
      expect(find.text('Thứ 7, 21/11'), findsOneWidget);
    });

    testWidgets('is only as tall as its label while there is no strip under it', (
      tester,
    ) async {
      // The month could not be read: the gap under the label is the list's.
      await _pump(tester, _FakeServer()..failMonth = true);

      final button = tester.getRect(find.byType(AzMonthButton));
      final label = tester.getRect(find.text('Tháng 11/2026'));
      expect(button.height, closeTo(label.height, 0.5));
      expect(find.byType(DayStrip), findsNothing);
    });
  });

  group('the status bar', () {
    testWidgets('has dark icons on the light page, read from the middle of the status bar itself', (
      tester,
    ) async {
      _showStatusBar(tester);
      await _pump(tester, _FakeServer());

      final style = _styleAtStatusBar(tester);
      expect(style, isNotNull);
      expect(style!.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.statusBarColor, Colors.transparent);
    });

    testWidgets('has them on the other half too, and on a tablet', (tester) async {
      await _signInAs('admin');
      _showStatusBar(tester);
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(
        _styleAtStatusBar(tester)?.statusBarIconBrightness,
        Brightness.dark,
      );
    });
  });

  group('a time after midnight is a small "+1" beside the time, and never words', () {
    // Thư works the night of Saturday the 21st: in at 18:30, out at 03:58 on the 22nd,
    // which is still the 21st's work.
    List<Map<String, dynamic>> nightShift() => [
      personJson(
        2,
        'Hồ Lê Minh Hoàng',
        'AZ',
        days: {21: finalDay('08:20', '17:10')},
      ),
      personJson(
        6,
        'Châu Đoàn Anh Thư',
        'BIM',
        days: {
          21: {...finalDay('18:30', '03:58'), 'last_check_next_day': true},
        },
      ),
    ];

    void addNightChecks() {
      _checks['6|2026-11-21'] = [
        _check(951, '2026-11-21T18:30:12', label: 'Máy chấm công tầng 3'),
        _check(952, '2026-11-22T03:58:30', label: 'Máy chấm công tầng 3'),
      ];
      addTearDown(() => _checks.remove('6|2026-11-21'));
    }

    testWidgets('on the list the time is the size of the others, the "+1" hangs at its top right, and the column stays level', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(people: nightShift()));
      await _chooseDay(tester, 21);

      final night = find.text('03:58');
      final other = find.text('17:10');
      final mark = find.text('+1');
      expect(night, findsOneWidget);
      expect(mark, findsOneWidget);

      // The time is not made smaller to make room for the mark: it has the size, the
      // width and the height of every other time on the list.
      expect(
        tester.widget<Text>(night).style!.fontSize,
        tester.widget<Text>(other).style!.fontSize,
      );
      expect(tester.getRect(night).width, closeTo(tester.getRect(other).width, 0.5));
      expect(tester.getRect(night).height, closeTo(tester.getRect(other).height, 0.5));
      // Both stop at the same edge of the "Ra" column, and the "Vào" column is as
      // level as it was: the mark takes no room.
      expect(
        tester.getTopRight(night).dx,
        closeTo(tester.getTopRight(other).dx, 0.5),
      );
      expect(
        tester.getTopRight(find.text('18:30')).dx,
        closeTo(tester.getTopRight(find.text('08:20')).dx, 0.5),
      );
      // The mark is a small part of its own: to the right of the last digit, in the
      // upper half of the time, smaller than it, and inside the card that clips it.
      expect(
        tester.getTopLeft(mark).dx,
        greaterThanOrEqualTo(tester.getTopRight(night).dx - 0.5),
      );
      expect(
        tester.getCenter(mark).dy,
        lessThan(tester.getCenter(night).dy),
      );
      expect(
        tester.widget<Text>(mark).style!.fontSize!,
        lessThan(tester.widget<Text>(night).style!.fontSize!),
      );
      expect(
        tester.getRect(mark).right,
        lessThanOrEqualTo(tester.getRect(find.byType(AzCard).first).right),
      );
      // The mark is the value and the line says nothing about another day in words.
      expect(find.textContaining('hôm sau'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 1.3, 1.6]) {
      testWidgets('an arrival after midnight has the mark too, clear of the departure beside it and inside the card, at a text size of $scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // A person whose work on the 21st is the small hours of the 22nd.
        final people = [
          personJson(
            6,
            'Châu Đoàn Anh Thư',
            'BIM',
            days: {
              21: {
                ...finalDay('00:30', '03:45'),
                'first_check_next_day': true,
                'last_check_next_day': true,
              },
            },
          ),
        ];
        await _pump(tester, _FakeServer(people: people), window: _narrowPhone);
        await _chooseDay(tester, 21);

        final marks = find.text('+1');
        expect(marks, findsNWidgets(2));
        final arrival = find.text('00:30');
        final departure = find.text('03:45');
        // Each mark follows its own time, and the first stops short of the second
        // time: the 12 between the columns, and the room the departure leaves.
        expect(
          tester.getTopLeft(marks.first).dx,
          greaterThanOrEqualTo(tester.getTopRight(arrival).dx - 0.5),
        );
        expect(
          tester.getTopLeft(marks.last).dx,
          greaterThanOrEqualTo(tester.getTopRight(departure).dx - 0.5),
        );
        expect(
          tester.getRect(marks.first).right,
          lessThanOrEqualTo(tester.getRect(departure).left),
        );
        // The last one hangs into the line's own padding of 14 and is inside the card
        // with a little to spare, whatever the text size: the mark grows with the text
        // only as far as that room holds it (a mark that scaled with the text was cut
        // off by the card from 1.4 times on).
        expect(
          tester.getRect(marks.last).right,
          lessThanOrEqualTo(tester.getRect(find.byType(AzCard).first).right - 1),
        );

        // And the "Giờ vào" tile of the day has its own.
        await tester.tap(find.text('Châu Đoàn Anh Thư'));
        await tester.pumpAndSettle();
        final tile = find.ancestor(
          of: find.text('Giờ vào'),
          matching: find.byType(AzTimeCell),
        );
        expect(find.descendant(of: tile, matching: find.text('00:30')), findsOneWidget);
        expect(find.descendant(of: tile, matching: find.text('+1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, window, rail, scale) in [
      ('the narrowest phone at the largest text', _narrowPhone, false, 1.3),
      ('a phone', _phone, false, 1.0),
      ('a tablet upright at the largest text', _tabletUpright, false, 1.3),
      ('a tablet sideways', _tabletSideways, true, 1.0),
      ('the office tablet upright', _a9Upright, false, 1.3),
      ('the office tablet sideways at the largest text', _a9Sideways, true, 1.3),
    ]) {
      testWidgets('the "Giờ ra" tile of a person\'s day holds "03:58" and its "+1" whole on $name', (
        tester,
      ) async {
        addNightChecks();
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          _FakeServer(people: nightShift()),
          window: window,
          rail: rail,
        );
        await _chooseDay(tester, 21);
        await tester.ensureVisible(find.text('Châu Đoàn Anh Thư'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Châu Đoàn Anh Thư'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // The tile is whole and not made smaller, with the mark inside it.
        expectNightTile(tester, time: '03:58', arrival: '18:30', scale: scale);
        // The line of the check under the tiles has the mark too, as a part of its
        // text and with no words.
        final line = find.textContaining('Ra · 03:58:30');
        expect(line, findsOneWidget);
        final span = tester.widget<Text>(line).textSpan! as TextSpan;
        expect(span.children!.whereType<WidgetSpan>(), hasLength(1));
        expect(find.textContaining('hôm sau'), findsNothing);
      });
    }
  });

  group('what the page says of a day, and how it colours it', () {
    testWidgets('a day that only some people have off is "Không có dữ liệu", not "Ngày nghỉ"', (
      tester,
    ) async {
      // Saturday the 21st: Hoàng's group works Saturdays, Thư's does not, and
      // nobody has anything recorded.
      final people = [
        personJson(
          2,
          'Hồ Lê Minh Hoàng',
          'AZ',
          days: {
            21: {'day_off': false},
          },
        ),
        personJson(6, 'Châu Đoàn Anh Thư', 'BIM'),
      ];
      await _pump(tester, _FakeServer(people: people));

      await _chooseDay(tester, 21);
      expect(find.text('Không có dữ liệu'), findsOneWidget);
      expect(find.text('Ngày nghỉ'), findsNothing);

      // Sunday is a day off for everybody.
      await _chooseDay(tester, 22);
      expect(find.text('Ngày nghỉ'), findsOneWidget);
    });

    testWidgets('the times of a day of half a day\'s leave are green, as the calendar\'s tile is', (
      tester,
    ) async {
      final people = [
        personJson(
          6,
          'Châu Đoàn Anh Thư',
          'BIM',
          days: {19: finalDay('08:00', '12:00', excused: true, credit: '0.5')},
        ),
        personJson(
          2,
          'Hồ Lê Minh Hoàng',
          'AZ',
          days: {19: finalDay('08:01', '17:35')},
        ),
      ];
      await _pump(tester, _FakeServer(people: people));
      await _chooseDay(tester, 19);

      expect(_timeColour(tester, '08:00'), AppPalette.leaveInk);
      expect(_timeColour(tester, '12:00'), AppPalette.leaveInk);
      // A day without leave is plain.
      expect(_timeColour(tester, '17:35'), AppPalette.ink);
    });

    testWidgets('another month puts the chip back on "Tất cả", even where the same chip has people', (
      tester,
    ) async {
      // October's last day has an absence too, so a "Vắng" that was held over from
      // November would be a chip that is there and narrows the list to him.
      final october = [
        personJson(
          2,
          'Hồ Lê Minh Hoàng',
          'AZ',
          month: 10,
          days: {30: finalDay('08:03', '17:40')},
        ),
        personJson(
          1,
          'Trần Quang Dương',
          'AZ',
          month: 10,
          days: {
            30: finalDay(
              null,
              null,
              status: 'absent',
              attendance: 'violation',
              credit: '0',
            ),
          },
        ),
      ];
      await _pump(tester, _FakeServer(october: october));
      await _chooseDay(tester, 19);
      await _tapChip(tester, 'Vắng');
      expect(_filterOn(tester), 'Vắng');
      expect(_people(tester), ['Nguyễn Ngọc Kỳ Duyên']);

      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng 10'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 6, 30/10'), findsOneWidget);
      // The chip is there, and it is not the one that is chosen: the list is whole.
      expect(await _chips(tester), ['Tất cả 2', 'Vắng 1']);
      expect(_filterOn(tester), isNull);
      expect(_filterOn(tester), isNot('Vắng'));
      expect(_people(tester), ['Hồ Lê Minh Hoàng', 'Trần Quang Dương']);
    });

    testWidgets('a departure that was early is amber in the person\'s day, in the tile and in the line', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _chooseDay(tester, 19);
      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();

      Color? colourOf(Finder finder) => tester.widget<Text>(finder).style?.color;
      final out = find.ancestor(
        of: find.text('Giờ ra'),
        matching: find.byType(AzTimeCell),
      );
      final inside = find.ancestor(
        of: find.text('Giờ vào'),
        matching: find.byType(AzTimeCell),
      );
      expect(
        colourOf(find.descendant(of: out, matching: find.text('16:53'))),
        AppPalette.warn,
      );
      expect(
        colourOf(find.descendant(of: inside, matching: find.text('07:46'))),
        AppPalette.ink,
      );
      // The line of the check that was the departure, and not the arrival's.
      expect(colourOf(find.textContaining('Ra · 16:53:30')), AppPalette.warn);
      expect(colourOf(find.textContaining('Vào · 07:46:12')), AppPalette.ink);
    });
  });

  group('the month picker\'s bounds', () {
    testWidgets('the year arrow stops at 2023, the first year of the system, and every month of it can be chosen', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await tester.tap(find.text('Tháng 11/2026'));
      await tester.pumpAndSettle();

      final back = find.byWidgetPredicate(
        (w) => w is AzIconTile && w.label == 'Năm trước',
      );
      for (var i = 0; i < 3; i++) {
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
      expect(find.text('2023'), findsOneWidget);
      // At the first year the arrow is dimmed and does nothing.
      expect(tester.widget<AzIconTile>(back).onPressed, isNull);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('2023'), findsOneWidget);

      await tester.tap(find.text('Tháng 1'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 1/2023'), findsOneWidget);
    });

    testWidgets('a month before the earliest cannot be chosen, nor one after the latest', (
      tester,
    ) async {
      DateTime? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: MonthPickerPanel(
              current: DateTime(2023, 6),
              earliest: DateTime(2023, 5),
              latest: DateTime(2023, 9),
              onPick: (month) => picked = month,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Tháng 4'));
      expect(picked, isNull);
      await tester.tap(find.text('Tháng 10'));
      expect(picked, isNull);
      await tester.tap(find.text('Tháng 5'));
      expect(picked, DateTime(2023, 5));
      await tester.tap(find.text('Tháng 9'));
      expect(picked, DateTime(2023, 9));
    });
  });
}
