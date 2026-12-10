import 'dart:async';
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
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/employee_history_page.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/night_tile.dart';

/// The "Vi phạm" half of an employee's Lịch sử tab (S2), on every window the
/// redesign is checked on, against a server that answers with what the real one
/// sends.
///
/// The month is November 2026 and "today" is Monday the 23rd. The list is drawn from
/// the rows the calendar was drawn from, so the server is the same one the calendar
/// tests use: a month of rows, the allowances, the page's grid, and the checks.

const _phone = Size(390, 844);
const _narrowPhone = Size(360, 800);
const _tabletUpright = Size(834, 1194);
const _tabletSideways = Size(1194, 834);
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
  bool firstNextDay = false,
  bool lastNextDay = false,
}) => {
  'employee_id': 12,
  'work_date': date,
  'status': status,
  'first_check': _at(date, first, next: firstNextDay),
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
  'excuse_reason': null,
};

Map<String, dynamic> _check(int id, String loggedAt, {String? label}) => {
  'id': id,
  'logged_at': loggedAt,
  'source': 'station',
  'device_id': 1,
  'device_label': label,
  'device_location': null,
  'has_photo': false,
  'has_frame': false,
  'latitude': null,
  'longitude': null,
  'location_accuracy': null,
  'location_mocked': null,
};

/// November 2026: four violations (the 3rd, 6th, 12th and 18th) among days that are
/// not.
final _november = <Map<String, dynamic>>[
  // Left 37 minutes early, past the allowance.
  _row('2026-11-03', first: '07:46', last: '16:53', early: 37, earlyPenalty: 'violation'),
  // Late, but within the allowance: on the calendar, not in this list.
  _row('2026-11-04', first: '08:09', last: '17:30', late: 9, latePenalty: 'quota'),
  // An excused absence: not a violation any more.
  _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
  // A day with no check at all.
  _row('2026-11-06', status: 'absent', first: null, last: null, checks: 0, attendance: 'violation'),
  // Late and early, both past the grace window.
  _row(
    '2026-11-12',
    first: '08:44',
    last: '17:25',
    late: 44,
    latePenalty: 'violation',
    early: 5,
    earlyPenalty: 'violation',
  ),
  // One check and no departure.
  _row(
    '2026-11-18',
    status: 'missing_check',
    first: '07:49',
    last: null,
    checks: 1,
    attendance: 'violation',
  ),
  _row('2026-11-17'),
  _row('2026-11-23', isFinal: false, first: '05:17', last: null, checks: 1),
];

final _checksByDate = <String, List<Map<String, dynamic>>>{
  '2026-11-03': [
    _check(801, '2026-11-03T07:46:10', label: 'Máy chấm công tầng 3'),
    _check(802, '2026-11-03T16:53:20', label: 'Máy chấm công tầng 3'),
  ],
  '2026-11-12': [
    _check(811, '2026-11-12T08:44:00', label: 'Máy chấm công tầng 3'),
    _check(812, '2026-11-12T17:25:00', label: 'Máy chấm công tầng 3'),
  ],
  '2026-11-18': [_check(821, '2026-11-18T07:49:00', label: 'Máy chấm công tầng 3')],
};

class _FakeServer {
  _FakeServer({Map<String, List<Map<String, dynamic>>>? months})
    : months = months ?? {'2026-11': _november};

  final Map<String, List<Map<String, dynamic>>> months;
  final log = <String>[];

  /// The server does not answer at all.
  bool unreachable = false;

  /// `GET /checks` fails, with the rest answering.
  bool failChecks = false;

  /// The answer to `GET /checks` for a day is held until its gate is opened, so that
  /// a test can have an answer arrive after the one asked for later.
  final Map<String, Completer<void>> _gates = {};

  /// Hold the checks of [date] ("2026-11-12") until the gate that is returned is
  /// completed.
  Completer<void> hold(String date) => _gates[date] = Completer<void>();

  int requests(String path) =>
      log.where((line) => line.startsWith('$path?')).length;

  /// How often the checks of a day were asked for.
  int checksOf(String date) =>
      log.where((l) => l.startsWith('/checks?') && l.contains(date)).length;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('$path?${request.url.query}');
    if (unreachable) throw const SocketException('Connection refused');
    switch (path) {
      case '/timesheets':
        final rows = months[request.url.queryParameters['month']] ?? const [];
        return _json({
          'ok': true,
          'data': rows,
          'total': rows.length,
          'limit': 500,
          'offset': 0,
        });
      case '/timesheets/allowances':
        return _json({
          'ok': true,
          'data': {
            'late_used': 1,
            'late_total': 3,
            'late_remaining': 2,
            'early_used': 0,
            'early_total': 2,
            'early_remaining': 2,
            'violations': 4,
          },
        });
      case '/reports/monthly':
        final month = request.url.queryParameters['month'] ?? '2026-11';
        final year = int.parse(month.substring(0, 4));
        final number = int.parse(month.substring(5));
        return _json({
          'ok': true,
          'data': {
            'rows': [
              {
                'late_count': 1,
                'late_quota': 3,
                'late_violations': 1,
                'early_count': 2,
                'early_quota': 2,
                'early_violations': 2,
                'cells': [
                  for (var d = 1; d <= DateTime(year, number + 1, 0).day; d++)
                    {
                      'date':
                          '$year-${number.toString().padLeft(2, '0')}-'
                          '${d.toString().padLeft(2, '0')}',
                      'text': '',
                      'day_off': DateTime(year, number, d).weekday >= DateTime.saturday,
                    },
                ],
              },
            ],
          },
        });
      case '/checks':
        final date = request.url.queryParameters['work_date'] ?? '2026-11-23';
        await _gates[date]?.future;
        if (failChecks) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final list = _checksByDate[date] ?? const <Map<String, dynamic>>[];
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
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(rail: rail));
  await tester.pumpAndSettle();
}

/// The page, in the tab frame the shell gives it: with [shown] false it is the tab
/// that is behind another.
Widget _app({bool shown = true, bool rail = false}) {
  final page = TickerMode(
    enabled: shown,
    child: EmployeeHistoryPage(clock: () => _now),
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

/// The page, with the "Vi phạm" half of the switch chosen.
Future<void> _openViolations(
  WidgetTester tester,
  _FakeServer server, {
  Size window = _phone,
  bool rail = false,
}) async {
  await _pump(tester, server, window: window, rail: rail);
  await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
  await tester.pumpAndSettle();
}

/// Every piece of text on the page, joined, for "this word is nowhere".
String _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');

/// The lines of the list, top to bottom, by the date each one starts with.
List<String> _dates(WidgetTester tester) {
  final found = <(double, String)>[
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (RegExp(r'^(Thứ \d|Chủ Nhật), \d\d/\d\d$').hasMatch(text.data ?? ''))
        (tester.getTopLeft(find.byWidget(text)).dy, text.data!),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, date) in found) date];
}

Finder _chip(String label) => find.widgetWithText(AzFilterChip, label);

/// The scrolling areas of a page that scroll up and down: the list, and the day beside
/// it. (The row of chips scrolls sideways.)
Finder _verticalScrolls() => find.byWidgetPredicate(
  (w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
);

/// A [DecoratedBox] that draws a line under what it wraps once something has gone
/// under it. Two things draw one: the page's header and, where the controls stand
/// above the columns, the controls.
bool _isLineBox(Widget widget) =>
    widget is DecoratedBox &&
    widget.position == DecorationPosition.foreground &&
    widget.decoration is BoxDecoration &&
    (widget.decoration as BoxDecoration).border is Border;

/// The colour of the line under [content]: transparent until something is under it.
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

  group('the list', () {
    testWidgets('has the days the server judged a violation, oldest first', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      expect(_dates(tester), [
        'Thứ 3, 03/11',
        'Thứ 6, 06/11',
        'Thứ 5, 12/11',
        'Thứ 4, 18/11',
      ]);
    });

    testWidgets('says what each day held, and what made it a violation', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      // Arrival and departure, with the app's own arrow between them and not a
      // glyph (the app's font has none).
      for (final time in ['07:46', '16:53', '08:44', '17:25']) {
        expect(find.text(time), findsOneWidget, reason: time);
      }
      expect(
        find.byWidgetPredicate(
          (w) => w is AzIcon && w.data == AzIcons.arrowRight,
        ),
        findsNWidgets(2),
      );
      expect(find.textContaining('→'), findsNothing);
      // No checks at all, and one check with no departure (decisions D4 and D5).
      expect(find.text('Không có lượt chấm công'), findsOneWidget);
      expect(find.text('07:49'), findsOneWidget);
      // The words of the page: late, early, absent, no departure.
      expect(find.text('Về sớm 37 phút'), findsOneWidget);
      expect(find.text('Đi trễ 44 phút'), findsOneWidget);
      expect(find.text('Về sớm 5 phút'), findsOneWidget);
      expect(find.text('Vắng'), findsWidgets);
      expect(find.text('Thiếu giờ ra'), findsWidgets);
    });

    testWidgets('a screen reader hears each line as one sentence, the arrow said as "đến" (D143)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _openViolations(tester, _FakeServer());

      expect(
        find.bySemanticsLabel('Thứ 3, 03/11, 07:46 đến 16:53, Về sớm 37 phút'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Thứ 5, 12/11, 08:44 đến 17:25, Đi trễ 44 phút, Về sớm 5 phút',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Thứ 4, 18/11, 07:49, Thiếu giờ ra'),
        findsOneWidget,
      );
      // The arrow is drawn and never read as a character.
      expect(find.bySemanticsLabel(RegExp('→')), findsNothing);
      handle.dispose();
    });

    testWidgets('does not list a late day within the allowance, an excused one or today', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      final dates = _dates(tester);
      expect(dates, isNot(contains('Thứ 4, 04/11')));
      expect(dates, isNot(contains('Thứ 5, 05/11')));
      expect(dates, isNot(contains('Thứ 3, 17/11')));
      expect(dates, isNot(contains('Thứ 2, 23/11')));
    });

    testWidgets('comes from the rows the calendar was drawn from: nothing more is asked', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server);

      expect(server.requests('/timesheets'), 1);
      expect(server.requests('/timesheets/violations'), 0);
      expect(server.requests('/timesheets/allowances'), 1);
      expect(server.requests('/reports/monthly'), 1);
    });

    testWidgets('a month with none says so, in one short line', (tester) async {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [_row('2026-10-30')],
        },
      );
      await _openViolations(tester, server);
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(find.text('Không có vi phạm'), findsOneWidget);
      expect(_dates(tester), isEmpty);
    });

    testWidgets('the month arrows move the list, and the calendar half with it', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [
            _row(
              '2026-10-14',
              first: '08:30',
              last: '17:30',
              late: 30,
              latePenalty: 'violation',
            ),
          ],
        },
      );
      await _openViolations(tester, server);
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'),
      );
      await tester.pumpAndSettle();

      expect(_dates(tester), ['Thứ 4, 14/10']);
      expect(find.text('Đi trễ 30 phút'), findsOneWidget);
      // The other half of the switch is on the same month.
      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      expect(find.text('Tháng 10/2026'), findsOneWidget);
    });

    testWidgets('the arrow to the month to come is dimmed on the current month', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      final next = tester.widget<AzIconTile>(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng sau'),
      );
      expect(next.onPressed, isNull);
    });

    testWidgets('a server that cannot be reached is told in Vietnamese, with a way to ask again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server);
      server.unreachable = true;
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không kết nối được tới máy chủ.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);

      server.unreachable = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Không kết nối được tới máy chủ.'), findsNothing);
    });
  });

  group('the chips', () {
    testWidgets('are the five of the boards, with no number on them', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      for (final label in ['Tất cả', 'Đi trễ', 'Về sớm', 'Vắng', 'Thiếu lượt chấm công']) {
        expect(_chip(label), findsOneWidget, reason: label);
        expect(tester.widget<AzFilterChip>(_chip(label)).count, isNull);
      }
      expect(tester.widget<AzFilterChip>(_chip('Tất cả')).selected, isTrue);
    });

    testWidgets('narrow the list to one kind of violation', (tester) async {
      await _openViolations(tester, _FakeServer());

      await tester.tap(_chip('Về sớm'));
      await tester.pumpAndSettle();
      expect(_dates(tester), ['Thứ 3, 03/11', 'Thứ 5, 12/11']);

      await tester.tap(_chip('Đi trễ'));
      await tester.pumpAndSettle();
      expect(_dates(tester), ['Thứ 5, 12/11']);

      await tester.tap(_chip('Vắng'));
      await tester.pumpAndSettle();
      expect(_dates(tester), ['Thứ 6, 06/11']);

      await tester.tap(_chip('Thiếu lượt chấm công'));
      await tester.pumpAndSettle();
      expect(_dates(tester), ['Thứ 4, 18/11']);

      await tester.tap(_chip('Tất cả'));
      await tester.pumpAndSettle();
      expect(_dates(tester), hasLength(4));
    });

    testWidgets('a kind nobody broke leaves an empty list and the chips', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': [
            _row('2026-11-03', first: '07:46', last: '16:53', early: 37, earlyPenalty: 'violation'),
          ],
        },
      );
      await _openViolations(tester, server);

      await tester.tap(_chip('Vắng'));
      await tester.pumpAndSettle();
      expect(find.text('Không có vi phạm'), findsOneWidget);
      expect(_chip('Tất cả'), findsOneWidget);
    });
  });

  group('on a phone a tap on a line opens the day in a sheet', () {
    testWidgets('with the date, the status words, the two times and each check', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server);

      await tester.tap(find.text('Thứ 3, 03/11'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Giờ ra'), findsOneWidget);
      expect(find.text('Vào · 07:46:10'), findsOneWidget);
      expect(find.text('Ra · 16:53:20'), findsOneWidget);
      expect(find.text('Máy chấm công tầng 3'), findsNWidgets(2));
      // The checks are fetched for this employee and this day, and nobody else's.
      expect(
        server.log,
        contains('/checks?work_date=2026-11-03'),
      );
      expect(server.log.where((l) => l.contains('employee_id')), isEmpty);
    });

    testWidgets('is a sheet and not a card: the panel has no border of its own', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());
      await tester.tap(find.text('Thứ 3, 03/11'));
      await tester.pumpAndSettle();

      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(
        find.descendant(of: find.byType(DayDetail), matching: find.byType(AzCard)),
        findsNothing,
      );
    });

    testWidgets('an absence has no checks to fetch and says so with its words', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server);

      await tester.tap(find.text('Thứ 6, 06/11'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 6, 06/11/2026'), findsOneWidget);
      expect(find.text('Vắng'), findsWidgets);
      // The calendar half asked for today's checks when the page opened; nothing was
      // asked for the 6th, which has none.
      expect(server.log.where((l) => l.contains('work_date=2026-11-06')), isEmpty);
      // No arrival, so no two empty tiles under the words (decision D32).
      expect(find.text('Giờ vào'), findsNothing);
    });

    testWidgets('a day with two violations has both words in the sheet too', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());
      await tester.tap(find.text('Thứ 5, 12/11'));
      await tester.pumpAndSettle();

      // Once in the list and once in the sheet.
      expect(find.text('Đi trễ 44 phút'), findsNWidgets(2));
      expect(find.text('Về sớm 5 phút'), findsNWidgets(2));
    });
  });

  group('on a tablet with room the day stands beside the list', () {
    testWidgets('sideways: the first line is chosen, its day is on the right', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server, window: _tabletSideways, rail: true);

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
      expect(find.text('Vào · 07:46:10'), findsOneWidget);
      // The detail is on the right of the list.
      expect(
        tester.getTopLeft(find.byType(DayDetail)).dx,
        greaterThan(tester.getTopRight(find.text('Thứ 3, 03/11')).dx),
      );
      // It is a card, as the boards draw it.
      expect(
        find.descendant(of: find.byType(DayDetail), matching: find.byType(AzCard)),
        findsOneWidget,
      );
      expect(find.byType(AzSheetFrame), findsNothing);
    });

    testWidgets('a tap chooses another line and moves the day, with no sheet', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server, window: _tabletSideways, rail: true);

      await tester.tap(find.text('Thứ 5, 12/11'));
      await tester.pumpAndSettle();

      expect(find.text('Thứ 5, 12/11/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 03/11/2026'), findsNothing);
      expect(find.text('Vào · 08:44:00'), findsOneWidget);
      expect(find.byType(AzSheetFrame), findsNothing);
      expect(server.log, contains('/checks?work_date=2026-11-12'));
    });

    testWidgets('the chosen line is tinted, and only that one', (tester) async {
      await _openViolations(tester, _FakeServer(), window: _tabletSideways, rail: true);

      Finder tinted() => find.byWidgetPredicate(
        (w) => w is Material && w.color == AppPalette.accentTint,
      );
      expect(tinted(), findsOneWidget);
      await tester.tap(find.text('Thứ 6, 06/11'));
      await tester.pumpAndSettle();
      expect(tinted(), findsOneWidget);
      expect(
        find.descendant(of: tinted(), matching: find.text('Thứ 6, 06/11')),
        findsOneWidget,
      );
    });

    testWidgets('a chip that leaves the chosen line out chooses the first that is left', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer(), window: _tabletSideways, rail: true);

      await tester.tap(find.text('Thứ 6, 06/11'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 6, 06/11/2026'), findsOneWidget);

      await tester.tap(_chip('Về sớm'));
      await tester.pumpAndSettle();
      // The 6th is not a day left early: the column is about the first day that is.
      expect(find.text('Thứ 6, 06/11/2026'), findsNothing);
      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
    });

    testWidgets('upright: the month and the chips run across both columns', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer(), window: _tabletUpright);

      final bar = tester.getRect(find.byType(AzMonthBar));
      expect(bar.left, 24);
      expect(bar.width, _tabletUpright.width - 48);
      // The columns start under them: the detail is below the month bar.
      expect(
        tester.getTopLeft(find.byType(DayDetail)).dy,
        greaterThan(bar.bottom),
      );
      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
    });

    testWidgets('sideways: the month and the chips are the top of the list\'s column', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer(), window: _tabletSideways, rail: true);

      final bar = tester.getRect(find.byType(AzMonthBar));
      final detail = tester.getRect(find.byType(DayDetail));
      // The month bar is in the left column and the detail starts level with it.
      expect(bar.right, lessThan(detail.left));
      expect(detail.top, closeTo(bar.top, 1));
    });

    testWidgets('the office tablet upright has one column and opens a sheet', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer(), window: _a9Upright);

      expect(find.byType(DayDetail), findsNothing);
      await tester.tap(find.text('Thứ 3, 03/11'));
      await tester.pumpAndSettle();
      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
    });

    testWidgets('the office tablet sideways has two columns', (tester) async {
      await _openViolations(tester, _FakeServer(), window: _a9Sideways, rail: true);

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Thứ 3, 03/11/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('every window, and a large text size, without a layout error', () {
    for (final (name, window, rail) in [
      ('a phone', _phone, false),
      ('the narrowest phone', _narrowPhone, false),
      ('a phone held sideways', const Size(844, 390), false),
      ('a tablet upright', _tabletUpright, false),
      ('a tablet sideways', _tabletSideways, true),
      ('the office tablet upright', _a9Upright, false),
      ('the office tablet sideways', _a9Sideways, true),
    ]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('$name at a text size of $scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _openViolations(tester, _FakeServer(), window: window, rail: rail);
          expect(tester.takeException(), isNull);

          // The line with two tags, and the one with the longest.
          await tester.ensureVisible(find.text('Thứ 5, 12/11'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Thứ 5, 12/11'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final tag in ['Đi trễ 44 phút', 'Về sớm 5 phút']) {
            for (final element in find.text(tag).evaluate()) {
              expect(
                (element.renderObject! as RenderParagraph).didExceedMaxLines,
                isFalse,
                reason: '"$tag" is cut off with an ellipsis',
              );
            }
          }
        });
      }
    }
  });

  group('a long label', () {
    // 490 minutes early is "8 giờ 10 phút": the longest words a line says.
    _FakeServer longDay() => _FakeServer(
      months: {
        '2026-11': [
          ..._november,
          _row(
            '2026-11-10',
            first: '08:00',
            last: '09:20',
            early: 490,
            earlyPenalty: 'violation',
          ),
        ],
      },
    );

    for (final scale in [1.0, 1.3]) {
      testWidgets('"Về sớm 8 giờ 10 phút" stays whole on the narrowest phone at a text size of $scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _openViolations(tester, longDay(), window: _narrowPhone);
        expect(tester.takeException(), isNull);

        final tag = find.text('Về sớm 8 giờ 10 phút');
        await tester.ensureVisible(tag);
        await tester.pumpAndSettle();
        expect(tag, findsOneWidget);
        expect(
          (tester.renderObject(tag) as RenderParagraph).didExceedMaxLines,
          isFalse,
        );
        // Whole, and inside the card it is in.
        final card = tester.getRect(
          find.ancestor(of: tag, matching: find.byType(AzCard)).first,
        );
        expect(tester.getRect(tag).right, lessThanOrEqualTo(card.right));
        expect(tester.getRect(tag).left, greaterThanOrEqualTo(card.left));
        // The date beside it is whole too.
        expect(find.text('Thứ 3, 10/11'), findsOneWidget);
      });
    }
  });

  group('a departure after midnight', () {
    // A night shift: in at 19:44 on the 10th and out at 03:58 on the 11th, which is
    // still the 10th's work. The late minutes make it a violation, and so a line of
    // this list.
    final night = _row(
      '2026-11-10',
      first: '19:44',
      last: '03:58',
      lastNextDay: true,
      late: 44,
      latePenalty: 'violation',
    );

    _FakeServer server() => _FakeServer(
      months: {
        '2026-11': [..._november, night],
      },
    );

    void addNightChecks() {
      _checksByDate['2026-11-10'] = [
        _check(831, '2026-11-10T19:44:20', label: 'Máy chấm công tầng 3'),
        _check(832, '2026-11-11T03:58:10', label: 'Máy chấm công tầng 3'),
      ];
      addTearDown(() => _checksByDate.remove('2026-11-10'));
    }

    testWidgets('the line has both times, the app\'s arrow between them and the small "+1" after the second', (
      tester,
    ) async {
      await _openViolations(tester, server());
      expect(_dates(tester), [
        'Thứ 3, 03/11',
        'Thứ 6, 06/11',
        'Thứ 3, 10/11',
        'Thứ 5, 12/11',
        'Thứ 4, 18/11',
      ]);

      final row = find
          .ancestor(of: find.text('Thứ 3, 10/11'), matching: find.byType(InkWell))
          .first;
      Finder inRow(Finder finder) => find.descendant(of: row, matching: finder);
      final arrival = inRow(find.text('19:44'));
      final out = inRow(find.text('03:58'));
      final mark = inRow(find.text('+1'));
      final arrow = inRow(
        find.byWidgetPredicate((w) => w is AzIcon && w.data == AzIcons.arrowRight),
      );
      for (final finder in [arrival, out, mark, arrow]) {
        expect(finder, findsOneWidget);
      }

      // Left to right: the arrival, the arrow, the departure, and its mark.
      expect(tester.getTopRight(arrival).dx, lessThan(tester.getTopLeft(arrow).dx));
      expect(tester.getTopRight(arrow).dx, lessThan(tester.getTopLeft(out).dx));
      expect(tester.getTopLeft(mark).dx, closeTo(tester.getTopRight(out).dx + 1, 0.5));
      // The two times are of one size, and the mark is smaller and nearer the top.
      expect(
        tester.widget<Text>(out).style!.fontSize,
        tester.widget<Text>(arrival).style!.fontSize,
      );
      expect(
        tester.widget<Text>(mark).style!.fontSize!,
        lessThan(tester.widget<Text>(out).style!.fontSize!),
      );
      expect(tester.getCenter(mark).dy, lessThan(tester.getCenter(out).dy));
      // The arrow is level with the digits: its middle is the middle of the time.
      expect(tester.getCenter(arrow).dy, closeTo(tester.getCenter(out).dy, 1));
      // No glyph and no words: the arrow is drawn, and the mark says it all.
      expect(find.textContaining('→'), findsNothing);
      expect(find.textContaining('hôm sau'), findsNothing);
    });

    testWidgets('the arrow and the mark make no line taller than a line without them', (
      tester,
    ) async {
      await _openViolations(tester, server());

      double heightOf(String date) => tester
          .getSize(
            find.ancestor(of: find.text(date), matching: find.byType(InkWell)).first,
          )
          .height;

      // The board's line: 10 above, the date at 20 and the times at 16 under it, 10
      // below, which is 56, and a line of 1 above every line but the first. The 3rd
      // has the arrow and is the first line; the 6th has words and no arrow; the 10th
      // has the arrow and the mark.
      expect(heightOf('Thứ 3, 03/11'), 56);
      expect(heightOf('Thứ 6, 06/11'), 57);
      expect(heightOf('Thứ 3, 10/11'), 57);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('the longest tag and a line of times with two marks are both whole on the narrowest phone, at a text size of $scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Somebody who came at 00:30 and left at 08:10, both on the calendar day after
        // their work day, and who is 8 hours and 10 minutes late: the longest tag a line
        // says and the longest line of times (two marks), beside each other in a line
        // that is 300 wide.
        final both = _row(
          '2026-11-10',
          first: '00:30',
          firstNextDay: true,
          last: '08:10',
          lastNextDay: true,
          late: 490,
          latePenalty: 'violation',
        );
        await _openViolations(
          tester,
          _FakeServer(
            months: {
              '2026-11': [..._november, both],
            },
          ),
          window: _narrowPhone,
        );
        // A line of times that did not fit its room would be reported here.
        expect(tester.takeException(), isNull);

        final row = find
            .ancestor(of: find.text('Thứ 3, 10/11'), matching: find.byType(InkWell))
            .first;
        Finder inRow(Finder finder) => find.descendant(of: row, matching: finder);
        final tag = inRow(find.text('Đi trễ 8 giờ 10 phút'));
        final marks = inRow(find.text('+1'));
        final out = inRow(find.text('08:10'));
        expect(tag, findsOneWidget);
        expect(marks, findsNWidgets(2));
        expect(out, findsOneWidget);
        // The tag is whole, and the line of times, with both marks, keeps the 10 that
        // are between it and the tag: made smaller where it has to be, and not laid
        // over the tag.
        expect((tester.renderObject(tag) as RenderParagraph).didExceedMaxLines, isFalse);
        expect(
          tester.getRect(marks.last).right,
          lessThanOrEqualTo(tester.getRect(tag).left - 10 + 0.5),
        );
        // Where it fits, as at the usual text size, the times have the size of every
        // other time and are not made smaller.
        if (scale == 1.0) {
          expect(
            tester.getRect(out).width,
            closeTo(tester.getRect(inRow(find.text('00:30'))).width, 0.01),
          );
        }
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
      testWidgets('the "Giờ ra" tile of the day holds "03:58" and its "+1" whole on $name', (
        tester,
      ) async {
        addNightChecks();
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _openViolations(tester, server(), window: window, rail: rail);
        await tester.ensureVisible(find.text('Thứ 3, 10/11'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thứ 3, 10/11'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expectNightTile(tester, time: '03:58', arrival: '19:44', scale: scale);
        // The line of the departure under the tiles has the mark too, as a part of its
        // text and with no words.
        final line = find.textContaining('Ra · 03:58:10');
        expect(line, findsOneWidget);
        final span = tester.widget<Text>(line).textSpan! as TextSpan;
        expect(span.children!.whereType<WidgetSpan>(), hasLength(1));
        // The arrival's line has no mark.
        final first = tester.widget<Text>(find.textContaining('Vào · 19:44:20')).textSpan!;
        expect((first as TextSpan).children!.whereType<WidgetSpan>(), isEmpty);
      });
    }
  });

  group('a message about checks that could not be read', () {
    testWidgets('goes when the month is read again and the checks can be', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server, window: _tabletSideways, rail: true);

      server.failChecks = true;
      await tester.tap(find.text('Thứ 5, 12/11'));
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
      expect(find.text('Vào · 08:44:00'), findsOneWidget);
    });
  });

  group('the half that is behind the other', () {
    testWidgets('asks for no checks when the month changes under it, and reads the day when it is shown', (
      tester,
    ) async {
      final server = _FakeServer(
        months: {
          '2026-11': _november,
          '2026-10': [
            _row(
              '2026-10-14',
              first: '08:30',
              last: '17:30',
              late: 30,
              latePenalty: 'violation',
            ),
            // The last day with a row has nothing to fetch, so that the calendar
            // half asks for no checks of its own on the way.
            _row(
              '2026-10-20',
              status: 'absent',
              first: null,
              last: null,
              checks: 0,
              excusedBy: 1,
            ),
          ],
        },
      );
      await _openViolations(tester, server, window: _tabletSideways, rail: true);
      expect(server.checksOf('2026-11-03'), 1);

      // Back to the calendar, and a month back.
      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tháng 10/2026'), findsOneWidget);
      // The other half has a new month and its first line is the 14th, but nobody
      // can see that day, and switching between the halves costs nothing (D50).
      expect(server.checksOf('2026-10-14'), 0);

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 4, 14/10/2026'), findsOneWidget);
      expect(server.checksOf('2026-10-14'), 1);
    });

    testWidgets('switching to it and back asks for nothing when nothing changed', (
      tester,
    ) async {
      final server = _FakeServer();
      await _openViolations(tester, server, window: _tabletSideways, rail: true);
      final asked = server.requests('/checks');

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(server.requests('/checks'), asked);
      expect(server.requests('/timesheets'), 1);
    });
  });

  group('an answer that comes late', () {
    testWidgets('is not painted over the day that has been chosen since', (
      tester,
    ) async {
      final server = _FakeServer();
      final gate = server.hold('2026-11-12');
      await _openViolations(tester, server, window: _tabletSideways, rail: true);

      // The checks of the 12th are asked for, and the answer is held.
      await tester.tap(find.text('Thứ 5, 12/11'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(server.checksOf('2026-11-12'), 1);

      // The 18th is chosen before it comes, and answers at once.
      await tester.tap(find.text('Thứ 4, 18/11'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 4, 18/11/2026'), findsOneWidget);
      expect(find.text('Vào · 07:49:00'), findsOneWidget);

      // The answer for the 12th comes now. It is about a day that is not there.
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Thứ 4, 18/11/2026'), findsOneWidget);
      expect(find.text('Vào · 07:49:00'), findsOneWidget);
      expect(find.text('Vào · 08:44:00'), findsNothing);
    });
  });

  group('what scrolls under the controls on a tablet held upright', () {
    // A violation on every day of the month so far, so that the list is longer than
    // the column it stands in.
    _FakeServer crowded() => _FakeServer(
      months: {
        '2026-11': [
          for (var d = 1; d <= 22; d++)
            _row(
              '2026-11-${d.toString().padLeft(2, '0')}',
              first: '07:46',
              last: '16:53',
              early: 37,
              earlyPenalty: 'violation',
            ),
        ],
      },
    );

    testWidgets('the controls draw the line where the list is cut, and the header draws none', (
      tester,
    ) async {
      // Held upright, so taller than it is wide, and wide enough for two columns.
      await _openViolations(tester, crowded(), window: const Size(834, 900));
      final header = find.byType(AzPageHeader);
      final controls = find.byType(AzMonthBar);
      expect(_lineUnder(tester, header), Colors.transparent);
      expect(_lineUnder(tester, controls), Colors.transparent);

      // The first vertical scrolling area is the list; the chips above it scroll
      // sideways and are no use here.
      await tester.drag(_verticalScrolls().first, const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(_lineUnder(tester, header), Colors.transparent);
      expect(_lineUnder(tester, controls), AppPalette.line);
    });

    testWidgets('sideways the controls are in the list, so it is the header that draws the line', (
      tester,
    ) async {
      await _openViolations(
        tester,
        crowded(),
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
          of: find.byType(AzMonthBar),
          matching: find.byWidgetPredicate(_isLineBox),
        ),
        findsNothing,
      );
    });
  });

  group('the status bar', () {
    testWidgets('has dark icons on this half too, read from the middle of the status bar itself', (
      tester,
    ) async {
      // A status bar 24 tall: 48 physical pixels at a ratio of 2.
      const bar = FakeViewPadding(top: 48.0);
      tester.view.padding = bar;
      tester.view.viewPadding = bar;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await _openViolations(tester, _FakeServer());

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

  group('the words (3.2) are gone from this half', () {
    testWidgets('no dash, no "Muộn", no "miễn trừ", no "check", no placeholder', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer(), window: _tabletSideways, rail: true);

      for (final date in ['Thứ 3, 03/11', 'Thứ 6, 06/11', 'Thứ 5, 12/11', 'Thứ 4, 18/11']) {
        await tester.tap(find.text(date));
        await tester.pumpAndSettle();
        final said = _allText(tester);
        expect(said, isNot(contains('—')), reason: date);
        expect(said, isNot(contains('–')), reason: date);
        expect(said, isNot(contains('--:--')), reason: date);
        final lower = said.toLowerCase();
        for (final word in [
          'muộn',
          'đi muộn',
          'miễn trừ',
          'check',
          'chưa có lượt chấm ra',
          'tất cả vi phạm',
        ]) {
          expect(lower, isNot(contains(word)), reason: '$date: "$word"');
        }
        // The board's "Thiếu lượt chấm", and not the chip's "Thiếu lượt chấm công",
        // which has the word whole (3.2.3).
        expect(
          lower,
          isNot(matches(RegExp('thiếu lượt chấm(?! công)'))),
          reason: date,
        );
      }
    });

    testWidgets('the old screen\'s own menu and allowance box are not drawn', (
      tester,
    ) async {
      await _openViolations(tester, _FakeServer());

      expect(find.text('Muộn đã dùng'), findsNothing);
      expect(find.text('Đi muộn'), findsNothing);
      expect(find.text('Thiếu lượt chấm / vắng'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.byType(DropdownButton<ViolationKind?>), findsNothing);
    });
  });
}
