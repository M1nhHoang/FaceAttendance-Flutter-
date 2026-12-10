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
import 'package:flutter_application_1/pages/history/check_photo_viewer.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/employee_history_page.dart';
import 'package:flutter_application_1/pages/history/month_calendar.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/night_tile.dart';

/// The employee's Lịch sử tab, on every window the redesign is checked on, against
/// a server that answers with what the real one sends.
///
/// The month is November 2026 and "today" is Monday the 23rd, which is what the
/// test database looks like. The server's allowances are deliberately NOT what the
/// rows add up to (the rows have one late day and the server says two), because
/// the page has to show what the server counted and a page that added the rows up
/// itself would pass a test where the two agree.

const _phone = Size(390, 844);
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

/// A time of the work day [date] as the server sends it ("2026-11-10T19:44:00"), or of
/// the calendar day after it when [next] is set: a check made after midnight.
String? _at(String date, String? hm, {bool next = false}) {
  if (hm == null) return null;
  final day = DateTime.parse(date);
  final shown = next ? DateTime(day.year, day.month, day.day + 1) : day;
  return '${shown.year}-${shown.month.toString().padLeft(2, '0')}-'
      '${shown.day.toString().padLeft(2, '0')}T$hm:00';
}

Map<String, dynamic> _row(
  String date, {
  String status = 'present',
  String? first = '08:00',
  String? last = '17:30',
  int checks = 2,
  int late = 0,
  int early = 0,
  String latePenalty = 'none',
  String earlyPenalty = 'none',
  String attendance = 'none',
  bool isFinal = true,
  int? excusedBy,
  String? reason,
  bool lastNextDay = false,
}) => {
  'employee_id': 12,
  'work_date': date,
  'status': status,
  'first_check': _at(date, first),
  'last_check': _at(date, last, next: lastNextDay),
  'check_count': checks,
  'worked_minutes': null,
  'late_minutes': late,
  'early_minutes': early,
  'late_penalty': latePenalty,
  'early_penalty': earlyPenalty,
  'attendance_penalty': attendance,
  'first_source': first == null ? null : 'station',
  'last_source': last == null ? null : 'station',
  'is_final': isFinal,
  'excused_by': excusedBy,
  'excuse_reason': reason,
};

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
  bool photo = false,
}) => {
  'id': id,
  'logged_at': loggedAt,
  'source': source,
  'device_id': source == 'station' ? 1 : null,
  'device_label': label,
  'device_location': location,
  'has_photo': photo,
  'has_frame': false,
  'latitude': lat,
  'longitude': lng,
  'location_accuracy': accuracy,
  'location_mocked': mocked,
};

/// What the server holds for November 2026, in the shape it sends.
final _november = <Map<String, dynamic>>[
  _row('2026-11-02', first: '07:53', last: '17:51'),
  _row(
    '2026-11-03',
    first: '08:09',
    last: '18:20',
    late: 9,
    latePenalty: 'quota',
  ),
  _row(
    '2026-11-05',
    status: 'absent',
    first: null,
    last: null,
    checks: 0,
    excusedBy: 1,
    reason: 'Nghỉ phép có đơn đã duyệt',
  ),
  _row(
    '2026-11-11',
    first: '07:42',
    last: '17:34',
    excusedBy: 1,
    reason: 'Nghỉ phép nửa ngày',
  ),
  _row('2026-11-12', status: 'absent', first: null, last: null, checks: 0, attendance: 'violation'),
  _row(
    '2026-11-17',
    first: '07:52',
    last: '17:25',
    early: 5,
    earlyPenalty: 'quota',
  ),
  _row(
    '2026-11-18',
    status: 'missing_check',
    first: '08:01',
    last: null,
    checks: 1,
    attendance: 'violation',
  ),
  _row('2026-11-23', isFinal: false, first: '05:17', last: null, checks: 1),
];

/// The checks behind some of those days.
final _checksByDate = <String, List<Map<String, dynamic>>>{
  '2026-11-17': [
    _check(701, '2026-11-17T07:52:10', label: 'Máy chấm công tầng 3'),
    _check(702, '2026-11-17T17:25:40', label: 'Máy chấm công tầng 3'),
  ],
  '2026-11-03': [
    _check(711, '2026-11-03T08:09:00', label: 'Máy chấm công phòng hành chính'),
    _check(
      712,
      '2026-11-03T18:20:00',
      source: 'mobile',
      lat: 16.054512,
      lng: 108.202301,
      accuracy: 12.0,
      mocked: true,
    ),
  ],
  '2026-11-23': [_check(721, '2026-11-23T05:17:32', source: 'manual')],
  '2026-11-18': [_check(731, '2026-11-18T08:01:00')],
  '2026-11-11': [
    _check(741, '2026-11-11T07:42:00'),
    _check(742, '2026-11-11T17:34:00'),
  ],
};

/// What `GET /reports/monthly` says about the person for the month, apart from the
/// days: the counts of late and early days, the allowances, and how many of those
/// days were violations. Like the allowances below, deliberately not what the
/// rows add up to.
const _defaultSheet = <String, dynamic>{
  'late_count': 2,
  'late_quota': 3,
  'late_violations': 0,
  'early_count': 1,
  'early_quota': 2,
  'early_violations': 0,
};

/// A server that answers the routes the page reads, and keeps a log of what it was
/// asked.
class _FakeServer {
  _FakeServer({
    Map<String, List<Map<String, dynamic>>>? months,
    Map<String, Map<String, dynamic>>? sheetDays,
    Map<String, dynamic>? sheet,
    this.today = '2026-11-23',
  }) : months = months ?? {'2026-11': _november},
       sheetDays = sheetDays ?? const {},
       sheet = {..._defaultSheet, ...?sheet};

  final Map<String, List<Map<String, dynamic>>> months;

  /// The business day on the server's clock, which `GET /reports/monthly` says
  /// beside the days. A test moves it to let a night go by, and sets it to null for
  /// an answer that does not say.
  String? today;
  final Map<String, List<Map<String, dynamic>>> checks = {..._checksByDate};

  /// What the grid says about particular days, by date: `text` (the credit) and
  /// `day_off`. Every other day is unscored, and a day off when it is a weekend.
  final Map<String, Map<String, dynamic>> sheetDays;

  /// The person's row of `GET /reports/monthly`, without its days.
  Map<String, dynamic> sheet;

  /// What `GET /timesheets/allowances` says, whatever the rows are.
  Map<String, dynamic> allowance = {
    'late_used': 2,
    'late_total': 3,
    'late_remaining': 1,
    'early_used': 1,
    'early_total': 2,
    'early_remaining': 1,
    'violations': 4,
  };

  bool failTimesheets = false;

  /// `GET /reports/monthly` fails, with the rest answering.
  bool failSheet = false;

  /// Nothing answers at all: the request fails before it reaches a server.
  bool unreachable = false;
  final log = <String>[];

  int requests(String path) =>
      log.where((line) => line.startsWith('$path?')).length;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('$path?${request.url.query}');
    if (unreachable) throw const SocketException('Connection refused');
    switch (path) {
      case '/timesheets':
        if (failTimesheets) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final rows = months[request.url.queryParameters['month']] ?? const [];
        return _json({
          'ok': true,
          'data': rows,
          'total': rows.length,
          'limit': 500,
          'offset': 0,
        });
      case '/timesheets/allowances':
        return _json({'ok': true, 'data': allowance});
      case '/reports/monthly':
        if (failSheet) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final month = request.url.queryParameters['month'] ?? '2026-11';
        final year = int.parse(month.substring(0, 4));
        final number = int.parse(month.substring(5));
        return _json({
          'ok': true,
          'data': {
            'today': ?today,
            'rows': [
              {
                ...sheet,
                'cells': [
                  for (var d = 1; d <= DateTime(year, number + 1, 0).day; d++)
                    () {
                      final date = DateTime(year, number, d);
                      final iso =
                          '$year-${number.toString().padLeft(2, '0')}-'
                          '${d.toString().padLeft(2, '0')}';
                      return <String, dynamic>{
                        'date': iso,
                        'text': '',
                        'day_off': date.weekday >= DateTime.saturday,
                        ...?sheetDays[iso],
                      };
                    }(),
                ],
              },
            ],
          },
        });
      case '/timesheets/violations':
        return _json({'ok': true, 'data': <Object>[]});
      case '/checks':
        final date = request.url.queryParameters['work_date'] ?? '2026-11-23';
        final list = checks[date] ?? const [];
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
  bool shown = true,
  bool rail = false,
  DateTime Function()? clock,
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(shown: shown, rail: rail, clock: clock));
  await tester.pumpAndSettle();
}

/// The page in a window. With [rail] it has the 88 the navigation rail takes off a
/// tablet held sideways, which the shell does and these tests do not otherwise.
/// [clock] is what the phone's own clock says, which is not always what the server's
/// business day says.
Widget _app({bool shown = true, bool rail = false, DateTime Function()? clock}) {
  final page = TickerMode(
    enabled: shown,
    child: EmployeeHistoryPage(clock: clock ?? () => _now),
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

Finder _day(int d) => find.byKey(ValueKey('day-$d'));

Future<void> _tapDay(WidgetTester tester, int d) async {
  await tester.ensureVisible(_day(d));
  await tester.pumpAndSettle();
  await tester.tap(_day(d));
  await tester.pumpAndSettle();
}

Color? _fill(WidgetTester tester, int d) {
  final material = find.descendant(
    of: _day(d),
    matching: find.byType(Material),
  );
  if (material.evaluate().isEmpty) return null;
  return tester.widget<Material>(material.first).color;
}

Finder _inDay(int d, String text) =>
    find.descendant(of: _day(d), matching: find.text(text));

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

  group('the month', () {
    testWidgets('shows the three numbers the server counted', (tester) async {
      await _pump(tester, _FakeServer());

      // The rows hold one late day, one early day and three violations. The
      // server says 2 of 3 and 1 of 2 late and early days, and 4 violations, and
      // those are the numbers on the page.
      expect(find.text('2/3'), findsOneWidget);
      expect(find.text('Đi trễ đã dùng'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('Về sớm đã dùng'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AllowanceStats),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
      expect(find.text('Vi phạm'), findsWidgets);
      expect(find.text('Muộn đã dùng'), findsNothing);
    });

    testWidgets('asks for the signed-in employee\'s own month, and nobody else\'s', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      expect(server.log, contains('/timesheets?month=2026-11&limit=500&offset=0'));
      expect(server.log, contains('/timesheets/allowances?month=2026-11'));
      // The admin page's own grid, for the counts and the credit of each day.
      expect(server.log, contains('/reports/monthly?month=2026-11'));
      // The scope is the caller, which the server reads from the token: there is
      // no `employee_id` for the page to get wrong.
      expect(server.log.where((l) => l.contains('employee_id')), isEmpty);
    });

    testWidgets('a tile for every day with a row, in the colour of its kind', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(_fill(tester, 2), DayKind.ok.colors.fill);
      expect(_fill(tester, 3), DayKind.warn.colors.fill);
      expect(_fill(tester, 5), DayKind.leave.colors.fill);
      expect(_fill(tester, 11), DayKind.leave.colors.fill);
      expect(_fill(tester, 12), DayKind.bad.colors.fill);
      expect(_fill(tester, 17), DayKind.warn.colors.fill);
      expect(_fill(tester, 18), DayKind.miss.colors.fill);
      expect(_fill(tester, 23), DayKind.now.colors.fill);
    });

    testWidgets('days with nothing in them are bare numbers', (tester) async {
      await _pump(tester, _FakeServer());

      // Weekends, days to come, and a working day nobody has closed.
      for (final d in [1, 7, 8, 14, 15, 22, 24, 30]) {
        expect(_fill(tester, d), isNull, reason: 'the $d has no tile');
        expect(find.descendant(of: _day(d), matching: find.text('$d')), findsOneWidget);
      }
    });

    testWidgets('the words on the tiles', (tester) async {
      await _pump(tester, _FakeServer());

      expect(_inDay(2, '07:53'), findsOneWidget);
      expect(_inDay(2, '17:51'), findsOneWidget);
      expect(_inDay(3, '08:09'), findsOneWidget);
      // One check: a question mark where the departure should be.
      expect(_inDay(18, '08:01'), findsOneWidget);
      expect(_inDay(18, '?'), findsOneWidget);
      // Today, not over: an ellipsis.
      expect(_inDay(23, '05:17'), findsOneWidget);
      expect(_inDay(23, '…'), findsOneWidget);
      // An absence says so, with leave or without.
      expect(_inDay(12, 'Vắng'), findsOneWidget);
      expect(_inDay(5, 'Vắng'), findsOneWidget);
      // Half a day of leave still shows what happened.
      expect(_inDay(11, '07:42'), findsOneWidget);
      expect(_inDay(11, '17:34'), findsOneWidget);
    });

    testWidgets('Monday is the first column and the 1st falls on Sunday', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      final monday = tester.getTopLeft(find.text('T2')).dx;
      final sunday = tester.getTopLeft(find.text('CN')).dx;
      // 1 November 2026 is a Sunday, so the 1st is in the last column and the 2nd
      // starts the second row under Monday.
      expect(tester.getCenter(_day(1)).dx, greaterThan(tester.getCenter(_day(2)).dx));
      expect(
        tester.getCenter(_day(2)).dx,
        closeTo(tester.getCenter(find.text('T2')).dx, 1),
      );
      expect(tester.getCenter(_day(2)).dy, greaterThan(tester.getCenter(_day(1)).dy));
      expect(monday, lessThan(sunday));
    });

    testWidgets('opens on today, which has a row that is not over', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
    });

    testWidgets('a month with nothing in it opens on no day at all', (
      tester,
    ) async {
      final server = _FakeServer(months: {'2026-11': _november, '2026-10': const []});
      await _pump(tester, server);

      await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'));
      await tester.pumpAndSettle();

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(find.byType(DayDetail), findsNothing);
      // The numbers are still the server's.
      expect(find.text('2/3'), findsOneWidget);
    });
  });

  group('the day', () {
    testWidgets('a tap fetches the checks and says machine and position on two lines', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _tapDay(tester, 17);

      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      expect(server.log, contains('/checks?work_date=2026-11-17'));
      // Two checks, two rows, each with its machine and its position on lines of
      // their own.
      expect(find.text('Máy chấm công tầng 3'), findsNWidgets(2));
      expect(find.text('Chưa có vị trí'), findsNWidgets(2));
      expect(find.text('Vào 07:52'), findsOneWidget);
      expect(find.text('Ra 17:25'), findsOneWidget);
      // Never one line joined with a dot (3.2.4).
      expect(_allText(tester), isNot(contains('Máy chấm công tầng 3 ·')));
      expect(_allText(tester), isNot(contains('· Chưa có vị trí')));
    });

    testWidgets('a phone check with a position says where, how far off, and that it was mocked', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      await _tapDay(tester, 3);

      expect(find.text('Máy chấm công phòng hành chính'), findsOneWidget);
      expect(find.text('Điện thoại'), findsOneWidget);
      expect(find.text('16.05451, 108.20230 (±\u00A012m)'), findsOneWidget);
      expect(find.text('Vị trí giả'), findsOneWidget);
      expect(find.text('Đi trễ 9 phút'), findsOneWidget);
    });

    testWidgets('a kiosk check says where the kiosk stands, as the web page does', (
      tester,
    ) async {
      final server = _FakeServer();
      server.checks['2026-11-17'] = [
        _check(
          701,
          '2026-11-17T07:52:10',
          label: 'Máy chấm công phòng hành chính',
          location: 'Tầng 1, sảnh chính',
        ),
        // A kiosk nobody gave a placement.
        _check(702, '2026-11-17T17:25:40', label: 'Máy chấm công tầng 3'),
      ];
      await _pump(tester, server);
      await _tapDay(tester, 17);

      Color? colourOf(String text) =>
          tester.widget<Text>(find.text(text)).style?.color;

      // The placement is the second line, in the ordinary grey: it is a position.
      expect(find.text('Tầng 1, sảnh chính'), findsOneWidget);
      expect(colourOf('Tầng 1, sảnh chính'), isNot(AppPalette.warn));
      // The other kiosk has none, and says so in amber, as the boards draw it.
      expect(find.text('Chưa có vị trí'), findsOneWidget);
      expect(colourOf('Chưa có vị trí'), AppPalette.warn);
      // Two lines each, never one with a dot between (3.2.4).
      expect(_allText(tester), isNot(contains('· Tầng 1')));
    });

    testWidgets('a manual check is named for what it is, and has no place line', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      // Today opens first and its one check is a manual one.
      expect(find.text('Nhân sự nhập'), findsOneWidget);
      expect(find.text('Vào 05:17'), findsOneWidget);
      // It was made nowhere, so the line is left out and not filled in (D35): the
      // page prints no place for such a check either.
      expect(find.text('Chưa có vị trí'), findsNothing);
      expect(find.text('Vị trí giả'), findsNothing);
    });

    testWidgets('a check with no place that is not a manual one still says so', (
      tester,
    ) async {
      final server = _FakeServer();
      server.checks['2026-11-18'] = [
        _check(731, '2026-11-18T08:01:00', label: 'Máy chấm công tầng 3'),
      ];
      await _pump(tester, server);
      await _tapDay(tester, 18);

      expect(find.text('Chưa có vị trí'), findsOneWidget);
    });

    testWidgets('a day on leave says so and says nothing about lateness', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tapDay(tester, 11);
      expect(find.text('Nghỉ phép nửa buổi'), findsOneWidget);
      // The panel, not the page: the boxes above the calendar say "Đi trễ đã
      // dùng" and "Về sớm đã dùng" about the whole month.
      final panel = find.byType(DayDetail);
      expect(
        find.descendant(of: panel, matching: find.textContaining('trễ')),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.textContaining('sớm')),
        findsNothing,
      );

      await _tapDay(tester, 5);
      expect(find.text('Nghỉ phép'), findsOneWidget);
      expect(find.text('Thứ 5, 05/11/2026'), findsOneWidget);
      // No checks to fetch for an absence.
      expect(find.text('Vắng'), findsWidgets);
    });

    testWidgets('an absence fetches no checks', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);
      final before = server.requests('/checks');

      await _tapDay(tester, 12);

      expect(server.requests('/checks'), before);
      expect(find.text('Vắng'), findsWidgets);
    });

    testWidgets('tapping a day with nothing in it changes nothing', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await tester.ensureVisible(_day(7));
      await tester.tap(_day(7), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
      expect(find.text('Thứ 7, 07/11/2026'), findsNothing);
    });

    testWidgets('the selected tile has a ring, and only one does', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      bool ringed(int d) {
        final box = find.descendant(
          of: _day(d),
          matching: find.byType(DecoratedBox),
        );
        return tester.widgetList<DecoratedBox>(box).any((b) {
          final decoration = b.decoration;
          return decoration is BoxDecoration && decoration.boxShadow != null;
        });
      }

      expect(ringed(23), isTrue);
      expect(ringed(17), isFalse);

      await _tapDay(tester, 17);
      expect(ringed(17), isTrue);
      expect(ringed(23), isFalse);
    });

    testWidgets('a failed fetch of the checks says so and can be tried again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      server.checks.remove('2026-11-17');
      ApiClient.instance.httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/checks')) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        return server.handle(request);
      });
      await _tapDay(tester, 17);

      expect(find.text('Thử lại'), findsOneWidget);
      // The row's own facts are still there.
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      expect(find.text('Về sớm 5 phút'), findsOneWidget);

      server.checks['2026-11-17'] = _checksByDate['2026-11-17']!;
      ApiClient.instance.httpClient = MockClient(server.handle);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Máy chấm công tầng 3'), findsNWidgets(2));
    });
  });

  group('a day that ends after midnight', () {
    // A night shift: in at 19:44 on the 10th and out at 03:58 on the 11th, which is
    // still the 10th's work.
    final night = _row('2026-11-10', first: '19:44', last: '03:58', lastNextDay: true);

    _FakeServer server() {
      final server = _FakeServer(
        months: {
          '2026-11': [..._november, night],
        },
      );
      server.checks['2026-11-10'] = [
        _check(751, '2026-11-10T19:44:20', label: 'Máy chấm công tầng 3'),
        _check(752, '2026-11-11T03:58:10', label: 'Máy chấm công tầng 3'),
      ];
      return server;
    }

    List<InlineSpan> piecesOf(WidgetTester tester, Finder line) =>
        (tester.widget<Text>(line).textSpan! as TextSpan).children!;

    for (final scale in [1.0, 1.3]) {
      testWidgets('a phone has the small "+1" after the time of the check that was after midnight, and no words, at a text size of $scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, server());
        await _tapDay(tester, 10);

        // The phone's panel has no tiles: the two checks are what it shows.
        expect(find.text('Giờ ra'), findsNothing);
        final out = find.textContaining('Ra 03:58');
        expect(out, findsOneWidget);
        expect(piecesOf(tester, out).whereType<WidgetSpan>(), hasLength(1));
        // The mark ends the line, after the time, and is smaller than it: 0.65 of its
        // size, scaled with the text once (the line scales a span itself).
        final mark = find.descendant(of: out, matching: find.text('+1'));
        expect(mark, findsOneWidget);
        expect(tester.getTopRight(mark).dx, closeTo(tester.getTopRight(out).dx, 1.5));
        final size = tester.widget<Text>(out).style!.fontSize!;
        expect(tester.widget<Text>(mark).style!.fontSize!, lessThan(size));
        expect(tester.getRect(mark).height, closeTo(size * AzClock.markScale * scale, 0.5));
        // The arrival is on the day itself and has none.
        expect(piecesOf(tester, find.textContaining('Vào 19:44')), isEmpty);
        expect(find.textContaining('hôm sau'), findsNothing);
      });
    }

    for (final (name, window, rail, scale, padding) in [
      ('a tablet sideways, in the panel on the right', _tabletSideways, true, 1.0, 12.0),
      ('a tablet upright at the largest text, under the calendar', _tabletUpright, false, 1.3, 14.0),
      ('the office tablet upright at the largest text', _a9Upright, false, 1.3, 14.0),
      ('the office tablet sideways at the largest text', _a9Sideways, true, 1.3, 12.0),
    ]) {
      testWidgets('the "Giờ ra" tile holds "03:58" and its "+1" whole on $name', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, server(), window: window, rail: rail);
        await _tapDay(tester, 10);
        expect(tester.takeException(), isNull);

        expectNightTile(
          tester,
          time: '03:58',
          arrival: '19:44',
          scale: scale,
          padding: padding,
        );
      });
    }
  });

  group('the arrows', () {
    testWidgets('the previous month is asked for, and the next one is dimmed on the current month', (
      tester,
    ) async {
      final server = _FakeServer(months: {'2026-11': _november, '2026-10': const []});
      await _pump(tester, server);

      AzIconTile arrow(String label) => tester.widget<AzIconTile>(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == label),
      );
      expect(arrow('Tháng sau').onPressed, isNull);
      expect(arrow('Tháng trước').onPressed, isNotNull);

      await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'));
      await tester.pumpAndSettle();

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(server.log, contains('/timesheets?month=2026-10&limit=500&offset=0'));
      expect(server.log, contains('/timesheets/allowances?month=2026-10'));
      expect(arrow('Tháng sau').onPressed, isNotNull);

      await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng sau'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
    });

    testWidgets('two quick taps move two months, and the stale answer is dropped', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [_row('2026-10-05')],
          '2026-09': [_row('2026-09-07')],
        },
      );
      await _pump(tester, server);

      final back = find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước');
      await tester.tap(back);
      await tester.tap(back);
      await tester.pumpAndSettle();

      expect(find.text('Tháng 9/2026'), findsOneWidget);
      // September's one row is on the screen, and October's is not.
      expect(find.text('Thứ 2, 07/09/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 05/10/2026'), findsNothing);
    });

    testWidgets('the month before this one starts on the right weekday', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(months: {'2026-11': _november, '2026-10': const []}));
      await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'));
      await tester.pumpAndSettle();

      // 1 October 2026 is a Thursday: the fourth column.
      expect(
        tester.getCenter(_day(1)).dx,
        closeTo(tester.getCenter(find.text('T5')).dx, 1),
      );
      expect(_day(31), findsOneWidget);
    });
  });

  group('when the server fails', () {
    testWidgets('the month says what went wrong and offers to try again', (
      tester,
    ) async {
      final server = _FakeServer()..failTimesheets = true;
      await _pump(tester, server);

      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byType(MonthCalendar), findsNothing);
      // The arrows are still there to leave by.
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      server.failTimesheets = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Thử lại'), findsNothing);
      expect(find.byType(MonthCalendar), findsOneWidget);
      expect(find.text('2/3'), findsOneWidget);
    });
  });

  group('the arrangement', () {
    testWidgets('a phone: the day is under the calendar', (tester) async {
      await _pump(tester, _FakeServer());

      final calendar = tester.getRect(find.byType(MonthCalendar));
      final detail = tester.getRect(find.byType(DayDetail));
      expect(detail.top, greaterThanOrEqualTo(calendar.bottom));
      expect(detail.left, closeTo(calendar.left, 1));
      expect(detail.width, closeTo(calendar.width, 1));

      // The title and the switch are on rows of their own.
      expect(
        tester.getTopLeft(find.byType(AzSegmented)).dy,
        greaterThan(tester.getBottomLeft(find.text('Lịch sử').first).dy),
      );
      // Phone tiles are the board's 50 tall.
      expect(tester.getSize(_day(2)).height, 50);
    });

    testWidgets('a tablet held sideways: the calendar on the left, the day on the right', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways);

      final calendar = tester.getRect(find.byType(MonthCalendar));
      final detail = tester.getRect(find.byType(DayDetail));
      expect(detail.left, greaterThanOrEqualTo(calendar.right));
      // The board's panel is 420 wide.
      expect(detail.width, closeTo(420, 1));
      expect(detail.top, lessThan(calendar.bottom));

      // The switch is beside the title, 280 wide, on the same row.
      final title = tester.getCenter(find.text('Lịch sử').first).dy;
      expect(tester.getCenter(find.byType(AzSegmented)).dy, closeTo(title, 2));
      expect(tester.getSize(find.byType(AzSegmented)).width, 280);

      // The 70 tall tiles of the board, and the two times side by side.
      expect(tester.getSize(_day(2)).height, 70);
      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Giờ ra'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Giờ vào')).dy,
        closeTo(tester.getTopLeft(find.text('Giờ ra')).dy, 1),
      );
    });

    testWidgets('a tablet held upright: the day under the calendar, its two times side by side', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletUpright);
      await _tapDay(tester, 17);

      final calendar = tester.getRect(find.byType(MonthCalendar));
      final detail = tester.getRect(find.byType(DayDetail));
      expect(detail.top, greaterThanOrEqualTo(calendar.bottom));

      // The 76 tall tiles of the board.
      expect(tester.getSize(_day(2)).height, 76);

      final entry = tester.getTopLeft(find.text('Giờ vào'));
      final exit = tester.getTopLeft(find.text('Giờ ra'));
      expect(entry.dy, closeTo(exit.dy, 1));
      expect(exit.dx, greaterThan(entry.dx));
      expect(find.text('07:52'), findsWidgets);
      expect(find.text('17:25'), findsWidgets);

      // Each tile carries the machine and the position of its own check.
      expect(find.text('Máy chấm công tầng 3'), findsNWidgets(2));
      expect(find.text('Chưa có vị trí'), findsNWidgets(2));
    });

    // Two empty tiles under the status words say nothing (3.2.1, decision D32).
    for (final entry in {
      'upright': _tabletUpright,
      'sideways': _tabletSideways,
    }.entries) {
      testWidgets('a tablet held ${entry.key}: a day with no time has no time tiles', (
        tester,
      ) async {
        // Today with nothing recorded (no row, no checks), and an absence.
        final server = _FakeServer(
          months: {
            '2026-11': [
              for (final row in _november)
                if (row['work_date'] != '2026-11-23') row,
            ],
          },
        );
        await _pump(tester, server, window: entry.value);

        await _tapDay(tester, 12);
        expect(find.text('Thứ 5, 12/11/2026'), findsOneWidget);
        expect(find.text('Giờ vào'), findsNothing);
        expect(find.text('Giờ ra'), findsNothing);

        await _tapDay(tester, 5);
        expect(find.text('Nghỉ phép'), findsOneWidget);
        expect(find.text('Giờ vào'), findsNothing);

        await _tapDay(tester, 23);
        expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
        expect(find.text('Chưa chấm công'), findsOneWidget);
        expect(find.text('Giờ vào'), findsNothing);
        expect(find.text('Giờ ra'), findsNothing);

        // A day with an arrival and no departure keeps both tiles.
        await _tapDay(tester, 18);
        expect(find.text('Giờ vào'), findsOneWidget);
        expect(find.text('Giờ ra'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the HR tablet upright is a tablet that keeps the switch under the title', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright);
      await _tapDay(tester, 3);

      expect(tester.takeException(), isNull);
      // No room for the switch beside the title: it has a row of its own.
      expect(
        tester.getTopLeft(find.byType(AzSegmented)).dy,
        greaterThan(tester.getBottomLeft(find.text('Lịch sử').first).dy),
      );
      // But it has the tablet's tiles, and the day under the calendar.
      expect(tester.getSize(_day(2)).height, 76);
      expect(
        tester.getRect(find.byType(DayDetail)).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(MonthCalendar)).bottom),
      );
    });

    testWidgets('the HR tablet sideways has the day beside the calendar', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways);

      expect(tester.takeException(), isNull);
      final calendar = tester.getRect(find.byType(MonthCalendar));
      final detail = tester.getRect(find.byType(DayDetail));
      expect(detail.left, greaterThanOrEqualTo(calendar.right));
      expect(calendar.width, greaterThanOrEqualTo(400));
      // The times still fit a tile that is only about 50 wide.
      expect(tester.takeException(), isNull);
    });

    testWidgets('the HR tablet sideways beside its rail still shows every time', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);

      expect(tester.takeException(), isNull);
      final calendar = tester.getRect(find.byType(MonthCalendar));
      // 1006.6 less the rail, the margins, the gap and the 420 panel.
      expect(calendar.width, closeTo(430.6, 1));
      // A tile is about 52 wide there, and still holds a time.
      expect(tester.getSize(_day(2)).width, lessThan(60));
      expect(_inDay(2, '07:53'), findsOneWidget);
      expect(_inDay(2, '17:51'), findsOneWidget);
      final tile = tester.getRect(_day(2));
      final time = tester.getRect(find.descendant(of: _day(2), matching: find.text('07:53')));
      expect(time.left, greaterThanOrEqualTo(tile.left));
      expect(time.right, lessThanOrEqualTo(tile.right));
    });

    testWidgets('a phone turned sideways is still a phone', (tester) async {
      await _pump(tester, _FakeServer(), window: _phoneSideways);

      expect(tester.takeException(), isNull);
      expect(tester.getSize(_day(2)).height, 50);
      // The calendar scrolls; the day is under it.
      await tester.ensureVisible(find.byType(DayDetail));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
    });
  });

  group('no overflow, on any window, with the longest words the data has', () {
    final windows = {
      'phone': _phone,
      'phone sideways': _phoneSideways,
      'tablet upright': _tabletUpright,
      'tablet sideways': _tabletSideways,
      'HR tablet upright': _a9Upright,
      'HR tablet sideways': _a9Sideways,
    };

    for (final entry in windows.entries) {
      testWidgets(entry.key, (tester) async {
        await _pump(tester, _FakeServer(), window: entry.value);

        // A day with two checks, a long machine name, a position with its
        // accuracy and the mocked label, and a chip.
        await _tapDay(tester, 3);
        expect(tester.takeException(), isNull);
        // A missing check, an excused absence, today.
        for (final d in [18, 5, 11, 23]) {
          await _tapDay(tester, d);
          expect(tester.takeException(), isNull, reason: 'day $d');
        }
      });
    }
  });

  group('a large system text size', () {
    testWidgets('makes a time smaller to fit its tile, and never cuts it off', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // 360 wide is the narrowest phone in use: a tile is about 40 across.
      await _pump(tester, _FakeServer(), window: const Size(360, 800));
      expect(tester.takeException(), isNull);

      for (final (day, time) in [(3, '08:09'), (17, '17:25'), (2, '07:53')]) {
        final tile = tester.getRect(_day(day));
        final text = tester.getRect(_inDay(day, time));
        expect(
          text.left,
          greaterThanOrEqualTo(tile.left - 0.01),
          reason: 'the time of day $day starts inside its tile',
        );
        expect(
          text.right,
          lessThanOrEqualTo(tile.right + 0.01),
          reason: 'the time of day $day ends inside its tile',
        );
      }
    });

    testWidgets('keeps a time that was made smaller clear of the edge of its tile', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, _FakeServer(), window: const Size(360, 800));
      expect(tester.takeException(), isNull);

      for (final (day, time) in [(3, '08:09'), (17, '17:25'), (2, '07:53')]) {
        final tile = tester.getRect(_day(day));
        final text = tester.getRect(_inDay(day, time));
        // The phone tile's own 1 and the 3 of margin the time has. A time that is
        // scaled to the room it has ends exactly that far from each edge, and the
        // S1 verifier saw it touch the border when there was only the 1.
        expect(
          text.left - tile.left,
          greaterThanOrEqualTo(3.99),
          reason: 'the time of day $day is clear of the left edge of its tile',
        );
        expect(
          tile.right - text.right,
          greaterThanOrEqualTo(3.99),
          reason: 'the time of day $day is clear of the right edge of its tile',
        );
      }
    });

    testWidgets('at the normal text size a time is where the board puts it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _phone);

      for (final (day, time) in [(3, '08:09'), (17, '17:25'), (2, '07:53')]) {
        final tile = tester.getRect(_day(day));
        final text = tester.getRect(_inDay(day, time));
        // Centred in the tile, and not made smaller: 10 on 13 at the board's size.
        expect(text.center.dx, closeTo(tile.center.dx, 0.5));
        expect(
          tester.renderObject<RenderParagraph>(_inDay(day, time)).text.style?.fontSize,
          10,
        );
        expect(text.width, lessThan(tile.width - 8));
      }
    });
  });

  group('the header is pinned above a calendar that scrolls (D30)', () {
    // Shorter than the page, so that the calendar has to scroll.
    const short = Size(390, 600);

    // The header's line is a bottom border, painted over the header.
    Finder headerLine() => find.byWidgetPredicate((w) {
      if (w is! DecoratedBox || w.position != DecorationPosition.foreground) {
        return false;
      }
      final decoration = w.decoration;
      return decoration is BoxDecoration && decoration.border is Border;
    });

    Color lineColour(WidgetTester tester) {
      final box = tester.widget<DecoratedBox>(headerLine().first);
      return ((box.decoration as BoxDecoration).border as Border).bottom.color;
    }

    testWidgets('has no line until the calendar has gone under it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: short);
      expect(lineColour(tester), Colors.transparent);

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(lineColour(tester), AppPalette.line);

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(lineColour(tester), Colors.transparent);
    });

    testWidgets('the other half of the switch has none, the calendar gets it back', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: short);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(lineColour(tester), AppPalette.line);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
      expect(lineColour(tester), Colors.transparent);

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      expect(lineColour(tester), AppPalette.line);
    });

    testWidgets('the month bar is still 12 below the switch, and the line takes no room', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      final gap =
          tester.getTopLeft(find.byType(AzMonthBar)).dy -
          tester.getBottomLeft(find.byType(AzSegmented)).dy;
      expect(gap, 12);

      // The same with the line drawn.
      await _resize(tester, Size(_phone.width, 600));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(lineColour(tester), AppPalette.line);
      expect(
        tester.getBottomLeft(find.byType(AzSegmented)).dy +
            12 -
            tester.getTopLeft(find.byType(SingleChildScrollView).first).dy,
        0,
      );
    });

    testWidgets('a day brought up from under the bar ends clear of the edge', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: short);
      await _tapDay(tester, 17);

      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      final panel = tester.getRect(find.byType(DayDetail));
      expect(panel.bottom, lessThanOrEqualTo(viewport.bottom - 12 + 0.5));
      // It was brought up as far as it had to be and no further.
      expect(panel.bottom, greaterThan(viewport.bottom - 40));
    });
  });

  group('the other half of the switch', () {
    testWidgets('"Vi phạm" shows the violations of the month under the same header', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      // The chips of the new list, and none of the old screen's: no menu of
      // "Tất cả vi phạm", no header of its own.
      for (final label in ['Tất cả', 'Đi trễ', 'Về sớm', 'Vắng', 'Thiếu lượt chấm công']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Tất cả vi phạm'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Lịch sử'), findsWidgets);
      // The two violating days of the month, from the rows the calendar was drawn
      // from: nothing was asked of the server for them.
      expect(find.text('Thứ 5, 12/11'), findsOneWidget);
      expect(find.text('Thứ 4, 18/11'), findsOneWidget);
      expect(server.requests('/timesheets'), 1);
      expect(server.requests('/timesheets/violations'), 0);
    });

    testWidgets('going back to "Lịch sử" finds the month where it was left', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _tapDay(tester, 17);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      // Nothing was loaded again for it.
      expect(server.requests('/timesheets'), 1);
    });
  });

  group('staying current', () {
    testWidgets('a tab that comes back into view reads the month again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      expect(server.requests('/timesheets'), 1);

      // The shell switches the animations of a tab it hides off, and on again
      // when it is shown. That is the page's cue.
      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      expect(server.requests('/timesheets'), 1);
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(server.requests('/timesheets'), 2);
      // And what it held is still there, the chosen day included.
      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
    });

    testWidgets('a check made while the tab was away shows when it returns', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': [_november.first],
        },
      );
      await _pump(tester, server);
      // Nothing today yet, so the panel is on the latest day there is.
      expect(find.text('Thứ 2, 02/11/2026'), findsOneWidget);
      expect(_inDay(23, '05:17'), findsNothing);

      await tester.pumpWidget(_app(shown: false));
      server.months['2026-11'] = [_november.first, _november.last];
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      // Today has its row now, and nobody chose another day: it is open.
      expect(_inDay(23, '05:17'), findsOneWidget);
      expect(find.text('Thứ 2, 23/11/2026'), findsOneWidget);
      expect(find.text('Vào 05:17'), findsOneWidget);
    });

    testWidgets('a day the person chose is not taken from them by a refresh', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': [_november.first],
        },
      );
      await _pump(tester, server);
      await _tapDay(tester, 2);

      await tester.pumpWidget(_app(shown: false));
      server.months['2026-11'] = [_november.first, _november.last];
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(_inDay(23, '05:17'), findsOneWidget);
      expect(find.text('Thứ 2, 02/11/2026'), findsOneWidget);
      expect(find.text('Thứ 2, 23/11/2026'), findsNothing);
    });

    testWidgets('a refresh that fails leaves the month on screen', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.pumpWidget(_app(shown: false));
      server.failTimesheets = true;
      await tester.pumpWidget(_app(shown: true));
      await tester.pumpAndSettle();

      expect(find.byType(MonthCalendar), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });
  });

  group('the picture of a check, large (D108)', () {
    /// The 17th, whose first check kept a picture.
    _FakeServer withPicture() {
      final server = _FakeServer();
      server.checks['2026-11-17'] = [
        _check(701, '2026-11-17T07:52:10', label: 'Máy chấm công tầng 3', photo: true),
        _check(702, '2026-11-17T17:25:40', label: 'Máy chấm công tầng 3'),
      ];
      return server;
    }

    Finder tile() => find
        .ancestor(
          of: find.byType(AuthImage),
          matching: find.byType(GestureDetector),
        )
        .first;

    Finder close() =>
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng');

    testWidgets('the person\'s own day opens it when the tile of a check with a picture is tapped', (
      tester,
    ) async {
      await _pump(tester, withPicture());
      await _tapDay(tester, 17);

      await tester.ensureVisible(tile());
      await tester.pumpAndSettle();
      await tester.tap(tile());
      await tester.pumpAndSettle();

      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      expect(
        find.textContaining('Vào · 07:52', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('closing it reads nothing again: not the month, not the checks, and the day stays chosen', (
      tester,
    ) async {
      final server = withPicture();
      await _pump(tester, server);
      await _tapDay(tester, 17);
      await tester.ensureVisible(tile());
      await tester.pumpAndSettle();
      final month = server.requests('/timesheets');
      final sheet = server.requests('/reports/monthly');
      final checks = server.requests('/checks');

      await tester.tap(tile());
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      await tester.tap(close());
      await tester.pumpAndSettle();

      expect(find.byType(CheckPhotoViewer), findsNothing);
      expect(server.requests('/timesheets'), month);
      expect(server.requests('/reports/monthly'), sheet);
      expect(server.requests('/checks'), checks);
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
    });
  });

  group('turning the tablet', () {
    testWidgets('keeps the chosen day and its checks', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _a9Upright);
      await _tapDay(tester, 17);
      final asked = server.requests('/checks');

      await _resize(tester, _a9Sideways);
      expect(tester.takeException(), isNull);
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      expect(find.text('Máy chấm công tầng 3'), findsNWidgets(2));
      // Beside the calendar now, and nothing was asked of the server for it.
      expect(
        tester.getRect(find.byType(DayDetail)).left,
        greaterThanOrEqualTo(tester.getRect(find.byType(MonthCalendar)).right),
      );
      expect(server.requests('/checks'), asked);

      await _resize(tester, _a9Upright);
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      expect(
        tester.getRect(find.byType(DayDetail)).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(MonthCalendar)).bottom),
      );
      expect(server.requests('/timesheets'), 1);
    });
  });

  group('what the admin page\'s grid gives the page', () {
    // The number of one of the three boxes: a day's number can be the same text.
    Color? colourOf(WidgetTester tester, String text) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AllowanceStats),
            matching: find.text(text),
          ),
        )
        .style
        ?.color;

    testWidgets('the late and early boxes count days and are coloured as the page colours them', (
      tester,
    ) async {
      // Three late days against three allowed: all spent, amber. Two early days
      // against two, both violations: red, though the allowance is no more than
      // reached.
      final server = _FakeServer(
        sheet: {
          'late_count': 3,
          'late_quota': 3,
          'late_violations': 0,
          'early_count': 2,
          'early_quota': 2,
          'early_violations': 2,
        },
      );
      server.allowance = {...server.allowance, 'late_used': 3, 'early_used': 0};
      await _pump(tester, server);

      expect(find.text('3/3'), findsOneWidget);
      expect(colourOf(tester, '3/3'), AppPalette.warn);
      // The early days did not spend an allowance (the server's own count says 0),
      // and the page counts them anyway: 2 of 2.
      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('0/2'), findsNothing);
      expect(colourOf(tester, '2/2'), AppPalette.danger);
      // The violations stay the server's count, red once there is one.
      expect(colourOf(tester, '4'), AppPalette.danger);
    });

    testWidgets('below the allowance is plain, and past it is red', (tester) async {
      final server = _FakeServer(
        sheet: {'late_count': 14, 'late_violations': 11, 'early_count': 0},
      );
      await _pump(tester, server);

      expect(find.text('14/3'), findsOneWidget);
      expect(colourOf(tester, '14/3'), AppPalette.danger);
      expect(find.text('0/2'), findsOneWidget);
      expect(colourOf(tester, '0/2'), AppPalette.ink);
    });

    testWidgets('a month no policy covers shows the count alone', (tester) async {
      final server = _FakeServer(
        sheet: {
          'late_count': 5,
          'late_quota': null,
          'early_count': 0,
          'early_quota': null,
        },
      );
      await _pump(tester, server);

      final boxes = find.byType(AllowanceStats);
      expect(
        find.descendant(of: boxes, matching: find.text('5')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: boxes, matching: find.text('0')),
        findsOneWidget,
      );
      expect(find.textContaining('null'), findsNothing);
    });

    testWidgets('a day the server scored as half a day is labelled so', (tester) async {
      final server = _FakeServer(
        sheetDays: {
          '2026-11-02': {'text': '0.5'},
        },
      );
      await _pump(tester, server);
      await _tapDay(tester, 2);

      expect(find.text('Nửa ngày công'), findsOneWidget);
      // An ordinary day in the same month does not carry it.
      await _tapDay(tester, 3);
      expect(find.text('Nửa ngày công'), findsNothing);
    });

    testWidgets('the page asks for the grid with the other two, and a failure of it is a failed month', (
      tester,
    ) async {
      final server = _FakeServer();
      server.failSheet = true;
      await _pump(tester, server);

      // The boxes and the credits are the grid's: without it the month is a
      // half-answer, and a half-answer is not shown.
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byType(MonthCalendar), findsNothing);
    });

    testWidgets('today as a day off with nothing recorded keeps its outline and opens nothing', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': [
            for (final row in _november)
              if (row['work_date'] != '2026-11-23') row,
          ],
        },
        sheetDays: {
          '2026-11-23': {'day_off': true},
        },
      );
      await _pump(tester, server);

      // It opens on the latest day with a row, not on today.
      expect(find.text('Thứ 4, 18/11/2026'), findsOneWidget);
      await tester.ensureVisible(_day(23));
      await tester.tap(_day(23), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Thứ 2, 23/11/2026'), findsNothing);
      expect(find.text('Chưa chấm công'), findsNothing);
      // The tile is still today's: outlined in blue, with its number.
      final material = tester.widget<Material>(
        find.descendant(of: _day(23), matching: find.byType(Material)).first,
      );
      expect(
        (material.shape as RoundedRectangleBorder).side.color,
        AppPalette.accentLine,
      );
      expect(_inDay(23, '23'), findsOneWidget);
    });

    testWidgets('a day with nothing in it has its number where the board puts it', (
      tester,
    ) async {
      // Board 7: 4 above the number; boards 13: 6 above and 8 beside it held
      // sideways, 8 above and 10 beside it held upright. Nothing is drawn round the
      // number, so no padding goes to a border.
      Offset where(WidgetTester tester, int d) =>
          tester.getTopLeft(_inDay(d, '$d')) - tester.getTopLeft(_day(d));

      await _pump(tester, _FakeServer());
      expect(where(tester, 7).dy, 4);

      await _resize(tester, _tabletSideways);
      expect(where(tester, 7), const Offset(8, 6));

      await _resize(tester, _tabletUpright);
      expect(where(tester, 7), const Offset(10, 8));
    });
  });

  group('the page does not scroll the person away from where they are', () {
    const short = Size(390, 600);

    // October has a day with checks, so changing to it opens that day and reads its
    // checks: the moment the page used to scroll down to the panel.
    _FakeServer withOctober() {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [_row('2026-10-30')],
        },
      );
      server.checks['2026-10-30'] = [
        _check(801, '2026-10-30T08:00:00', label: 'Máy chấm công tầng 3'),
        _check(802, '2026-10-30T17:30:00', label: 'Máy chấm công tầng 3'),
      ];
      return server;
    }

    double monthBarTop(WidgetTester tester) =>
        tester.getTopLeft(find.byType(AzMonthBar)).dy;

    testWidgets('a tap on a day brings its panel into view', (tester) async {
      await _pump(tester, withOctober(), window: short);
      final top = monthBarTop(tester);
      await _tapDay(tester, 17);

      // The panel is under the calendar and off the bottom of a short window; the
      // page moved to show it.
      expect(monthBarTop(tester), lessThan(top));
    });

    testWidgets('a panel taller than the window is shown from its top', (
      tester,
    ) async {
      // A phone held sideways and shorter than usual: the room under the header
      // is less than three checks take, so the panel cannot be shown whole.
      final server = _FakeServer();
      server.checks['2026-11-17'] = [
        _check(901, '2026-11-17T07:52:10', label: 'Máy chấm công tầng 3'),
        _check(902, '2026-11-17T12:30:00', label: 'Máy chấm công tầng 3'),
        _check(903, '2026-11-17T17:25:40', label: 'Máy chấm công tầng 3'),
      ];
      await _pump(tester, server, window: const Size(914, 300));
      await _tapDay(tester, 17);

      final room = tester
          .getTopLeft(find.byType(SingleChildScrollView).first)
          .dy;
      final date = tester.getTopLeft(find.text('Thứ 3, 17/11/2026')).dy;
      expect(date, greaterThanOrEqualTo(room), reason: 'the date is under the header');
      expect(date, lessThan(300));
    });

    testWidgets('changing the month afterwards does not', (tester) async {
      await _pump(tester, withOctober(), window: short);
      await _tapDay(tester, 17);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 900),
      );
      await tester.pumpAndSettle();
      final top = monthBarTop(tester);

      await tester.tap(find.byType(AzIconTile).first);
      await tester.pumpAndSettle();

      expect(find.text('Thứ 6, 30/10/2026'), findsOneWidget);
      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(monthBarTop(tester), top);
    });

    testWidgets('nor does coming back to the tab', (tester) async {
      final server = withOctober();
      await _pump(tester, server, window: short);
      await _tapDay(tester, 17);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 900),
      );
      await tester.pumpAndSettle();
      final top = monthBarTop(tester);
      final asked = server.requests('/checks');

      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      // The checks were read again (D28) and the page stayed where it was.
      expect(server.requests('/checks'), greaterThan(asked));
      expect(monthBarTop(tester), top);
    });

    testWidgets('nor does "Thử lại"', (tester) async {
      final server = withOctober();
      await _pump(tester, server, window: short);
      await _tapDay(tester, 17);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 900),
      );
      await tester.pumpAndSettle();
      final top = monthBarTop(tester);

      // The month before fails to load, and the person tries again.
      server.failTimesheets = true;
      await tester.tap(find.byType(AzIconTile).first);
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);
      server.failTimesheets = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 6, 30/10/2026'), findsOneWidget);
      expect(monthBarTop(tester), top);
    });
  });

  group('the spinner', () {
    testWidgets('stands where the month will be on the first read, and not on a '
        'read again (D28)', (tester) async {
      final server = _FakeServer();
      ApiClient.instance.httpClient = MockClient(server.handle);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // The tab goes behind another and comes back: the month is read again, and
      // what is on screen stays on screen while it is.
      await tester.pumpWidget(_app(shown: false));
      await tester.pumpAndSettle();
      final asked = server.requests('/timesheets');
      await tester.pumpWidget(_app());
      // The frame that starts the read is the one to look at: the answer of the
      // fake server arrives before the next frame, so a spinner that stood in
      // that frame would be gone by the one after it.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(server.requests('/timesheets'), greaterThan(asked));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('an app that comes back from the background', () {
    testWidgets('reads the month again when this tab is showing', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);
      final asked = server.requests('/timesheets');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(server.requests('/timesheets'), asked + 1);
      expect(server.requests('/reports/monthly'), asked + 1);
      // Quietly: the month never left the screen.
      expect(find.byType(MonthCalendar), findsOneWidget);
    });

    testWidgets('leaves a tab that is behind another alone', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server, shown: false);
      final asked = server.requests('/timesheets');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(server.requests('/timesheets'), asked);
    });

    testWidgets('a day that has gone by is no longer called today', (tester) async {
      var now = DateTime(2026, 11, 23, 23, 0);
      final server = _FakeServer();
      ApiClient.instance.httpClient = MockClient(server.handle);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            backgroundColor: AppPalette.page,
            body: EmployeeHistoryPage(clock: () => now),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).days[22].isToday,
        isTrue,
      );

      // Past midnight, with the app in the background. Coming back, the 24th is today:
      // for the server too, which is the one that says so.
      now = DateTime(2026, 11, 24, 7, 0);
      server.today = '2026-11-24';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      final facts = tester
          .widgetList<MonthCalendar>(find.byType(MonthCalendar))
          .single
          .days;
      expect(facts[23].today, DateTime(2026, 11, 24));
      expect(facts[23].isToday, isTrue);
      expect(facts[22].isToday, isFalse);
    });
  });

  group('today is the server\'s business day, not the phone\'s date', () {
    Finder previous() => find.byWidgetPredicate(
      (w) => w is AzIconTile && w.label == 'Tháng trước',
    );
    Finder next() => find.byWidgetPredicate(
      (w) => w is AzIconTile && w.label == 'Tháng sau',
    );

    Future<void> background(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    testWidgets('at 01:00 on 1 December the server still counts 30 November, and the page opens there', (
      tester,
    ) async {
      final server = _FakeServer(today: '2026-11-30');
      await _pump(tester, server, clock: () => DateTime(2026, 12, 1, 1));

      // The phone's month is read first, and the server's day moves the page to the
      // month it is in.
      expect(server.log.where((l) => l.startsWith('/timesheets?')), [
        '/timesheets?month=2026-12&limit=500&offset=0',
        '/timesheets?month=2026-11&limit=500&offset=0',
      ]);
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      // The 30th is today, and there is no month after it to go to.
      expect(_fill(tester, 30), DayKind.now.colors.fill);
      expect(tester.widget<AzIconTile>(next()).onPressed, isNull);
    });

    testWidgets('a phone whose clock is behind opens the server\'s month too', (
      tester,
    ) async {
      // 23:50 on 30 November on the phone, and the server is already in December.
      final server = _FakeServer(today: '2026-12-01');
      await _pump(tester, server, clock: () => DateTime(2026, 11, 30, 23, 50));

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      final days = tester.widget<MonthCalendar>(find.byType(MonthCalendar)).days;
      expect(days[0].isToday, isTrue);
      expect(tester.widget<AzIconTile>(next()).onPressed, isNull);
    });

    testWidgets('left open over the end of a month, it opens the new month when it is back', (
      tester,
    ) async {
      final server = _FakeServer(today: '2026-11-30');
      await _pump(tester, server, clock: () => DateTime(2026, 11, 30, 18));
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await background(tester);

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(server.log, contains('/timesheets?month=2026-12&limit=500&offset=0'));
      final days = tester.widget<MonthCalendar>(find.byType(MonthCalendar)).days;
      expect(days[0].isToday, isTrue);
      // Nothing is recorded for the new month, and today is the day it opens on.
      expect(find.text('Thứ 3, 01/12/2026'), findsOneWidget);
    });

    testWidgets('a day the person tapped stays, and so does its month', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _tapDay(tester, 17);
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await background(tester);

      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 17/11/2026'), findsOneWidget);
      expect(server.log.where((l) => l.contains('month=2026-12')), isEmpty);
    });

    testWidgets('a month the person stepped to stays', (tester) async {
      final server = _FakeServer(
        months: {'2026-11': _november, '2026-10': const []},
      );
      await _pump(tester, server);
      await tester.tap(previous());
      await tester.pumpAndSettle();
      expect(find.text('Tháng 10/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await background(tester);

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(server.log.where((l) => l.contains('month=2026-12')), isEmpty);
    });

    testWidgets('stepping back to the current month hands the choice back to the server\'s day', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {'2026-11': _november, '2026-10': const []},
      );
      await _pump(tester, server);
      await tester.tap(previous());
      await tester.pumpAndSettle();
      await tester.tap(next());
      await tester.pumpAndSettle();
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await background(tester);

      expect(find.text('Tháng 12/2026'), findsOneWidget);
    });

    testWidgets('an answer that does not say what day it is leaves it to the phone\'s clock', (
      tester,
    ) async {
      var now = DateTime(2026, 11, 23, 23, 0);
      final server = _FakeServer(today: null);
      await _pump(tester, server, clock: () => now);
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).days[22].isToday,
        isTrue,
      );

      now = DateTime(2026, 11, 24, 7, 0);
      await background(tester);

      final days = tester.widget<MonthCalendar>(find.byType(MonthCalendar)).days;
      expect(days[23].isToday, isTrue);
      expect(days[22].isToday, isFalse);
    });
  });

  group('long status words under a narrow phone', () {
    // 70 minutes late and 480 early are "1 giờ 10 phút" and "8 giờ 0 phút", the two
    // longest words a day says.
    _FakeServer server() => _FakeServer(
      months: {
        '2026-11': [
          ..._november,
          _row(
            '2026-11-19',
            first: '09:10',
            last: '09:30',
            late: 70,
            latePenalty: 'violation',
            early: 480,
            earlyPenalty: 'violation',
          ),
        ],
      },
    );

    for (final scale in [1.0, 1.3]) {
      testWidgets('at a text size of $scale none is cut short', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, server(), window: const Size(360, 800));
        await _tapDay(tester, 19);

        expect(tester.takeException(), isNull);
        for (final label in ['Đi trễ 1 giờ 10 phút', 'Về sớm 8 giờ 0 phút']) {
          expect(find.text(label), findsOneWidget);
          expect(
            tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines,
            isFalse,
            reason: '"$label" is cut off with an ellipsis',
          );
        }
        // The date is still above them, whole.
        expect(find.text('Thứ 5, 19/11/2026'), findsOneWidget);
      });
    }

    testWidgets('words that wrap onto their own lines line up on the left', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, server(), window: const Size(360, 800));
      await _tapDay(tester, 19);

      final late = tester.getTopLeft(find.text('Đi trễ 1 giờ 10 phút'));
      final early = tester.getTopLeft(find.text('Về sớm 8 giờ 0 phút'));
      expect(early.dy, greaterThan(late.dy), reason: 'the two words are on two lines');
      expect(early.dx, late.dx, reason: 'the shorter line is not pushed to the right');
    });
  });

  group('a server that cannot be reached', () {
    testWidgets('is told in Vietnamese, without its address, and tried again', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [_row('2026-10-30')],
        },
      );
      await _pump(tester, server);
      server.unreachable = true;
      await tester.tap(find.byType(AzIconTile).first);
      await tester.pumpAndSettle();

      expect(find.text('Không kết nối được tới máy chủ.'), findsOneWidget);
      expect(find.textContaining('http'), findsNothing);
      expect(find.textContaining('cannot reach'), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);

      server.unreachable = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Không kết nối được tới máy chủ.'), findsNothing);
      expect(find.text('Tháng 10/2026'), findsOneWidget);
    });
  });

  group('the status bar', () {
    testWidgets('has dark icons on the light page, read from the middle of the status bar itself', (
      tester,
    ) async {
      // A status bar 24 tall: 48 physical pixels at a ratio of 2.
      const bar = FakeViewPadding(top: 48.0);
      tester.view.padding = bar;
      tester.view.viewPadding = bar;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await _pump(tester, _FakeServer());

      // Where the engine reads it: the layer tree in the middle of the status bar.
      final layer = tester.binding.renderViews.first.debugLayer!;
      final style = layer.find<SystemUiOverlayStyle>(
        Offset(tester.view.physicalSize.width / 2, tester.view.padding.top / 2),
      );
      expect(style, isNotNull);
      expect(style!.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.statusBarColor, Colors.transparent);
    });
  });

  group('the words (3.2)', () {
    testWidgets('no dash, no "Muộn", no "miễn trừ", no "check" anywhere on screen', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletUpright);
      for (final d in [3, 5, 11, 12, 17, 18, 23]) {
        await _tapDay(tester, d);
        final said = _allText(tester);
        expect(said, isNot(contains('—')), reason: 'day $d');
        expect(said, isNot(contains('–')), reason: 'day $d');
        expect(said.toLowerCase(), isNot(contains('muộn')), reason: 'day $d');
        expect(said.toLowerCase(), isNot(contains('miễn trừ')), reason: 'day $d');
        expect(said.toLowerCase(), isNot(contains('check')), reason: 'day $d');
      }
    });
  });
}
