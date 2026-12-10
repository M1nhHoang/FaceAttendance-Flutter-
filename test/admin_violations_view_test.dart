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
import 'package:flutter_application_1/pages/history/admin_history_page.dart';
import 'package:flutter_application_1/pages/history/admin_violations_view.dart';
import 'package:flutter_application_1/pages/history/attendance_changes.dart';
import 'package:flutter_application_1/pages/history/check_photo_viewer.dart';
import 'package:flutter_application_1/pages/history/company_month_cache.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_question.dart';
import 'package:flutter_application_1/pages/history/violation_line.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/company_fixture.dart';

/// The "Vi phạm" half of the admin's Lịch sử tab (S4) and the buttons that change a day
/// from it (S5), on the windows the redesign is checked on, against a server that answers
/// with what the real one sends.
///
/// The month is November 2026 and "today" is Thursday the 26th. The people are the four
/// of board 10: Dương, whose three violations are of three kinds; Trung, whose are
/// absences; Minh, who was late once; and Diệu, whose are absences and a day with one
/// check. A fifth person has none, and is not on the list.
///
/// The server has two answers about the month. One is the violations, which have a number
/// for each person and no name; the other is the company's grid, which names the people,
/// puts them in order, and scores each day. The grid is the one the day list reads too, and
/// the two halves read it once between them (decision D100).

const _phone = Size(390, 844);
// The narrowest phone the redesign is checked on, with the largest text the app lets
// through (1.3).
const _narrowPhone = Size(360, 800);
const _tabletSideways = Size(1194, 834);
const _tabletUpright = Size(834, 1194);
// 800 x 1340 at 213 dpi, which is 600.9 x 1006.6 logical: the office tablet, upright.
const _a9Upright = Size(600.9, 1006.6);
const _a9Sideways = Size(1006.6, 600.9);

final _now = DateTime(2026, 11, 26, 9, 30);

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

/// A time of the work day [date] as the server sends it ("2026-11-10T19:44:00").
String? _at(String date, String? hm) => hm == null ? null : '${date}T$hm:00';

/// The calendar day after [date] ("2026-11-12" is followed by "2026-11-13").
String _nextDay(String date) {
  final day = DateTime.parse(date);
  return DateTime(day.year, day.month, day.day + 1)
      .toIso8601String()
      .substring(0, 10);
}

/// One judged day, as `GET /timesheets/violations` sends it. [lastNextDay] puts the last
/// check on the morning after the day: overtime past midnight, which is still the day's.
Map<String, dynamic> _row(
  int employee,
  String date, {
  String status = 'present',
  String? first = '08:00',
  String? last = '17:30',
  bool lastNextDay = false,
  int late = 0,
  int early = 0,
  String latePenalty = 'none',
  String earlyPenalty = 'none',
  String attendance = 'none',
}) => {
  'employee_id': employee,
  'work_date': date,
  'status': status,
  'first_check': _at(date, first),
  'last_check': _at(lastNextDay ? _nextDay(date) : date, last),
  'check_count': first == null ? 0 : (last == null ? 1 : 2),
  'worked_minutes': null,
  'late_minutes': late,
  'early_minutes': early,
  'late_penalty': latePenalty,
  'early_penalty': earlyPenalty,
  'attendance_penalty': attendance,
  'first_source': first == null ? null : 'station',
  'last_source': last == null ? null : 'station',
  'is_final': true,
  'excused_by': null,
  'excuse_reason': null,
};

Map<String, dynamic> _absent(int employee, String date) => _row(
  employee,
  date,
  status: 'absent',
  first: null,
  last: null,
  attendance: 'violation',
);

Map<String, dynamic> _missing(int employee, String date, String first) => _row(
  employee,
  date,
  status: 'missing_check',
  first: first,
  last: null,
  attendance: 'violation',
);

List<Map<String, dynamic>> _board() => [
  _row(1, '2026-11-03', first: '07:46', last: '16:53', early: 37, earlyPenalty: 'violation'),
  _absent(1, '2026-11-06'),
  _missing(1, '2026-11-18', '07:49'),
  _absent(2, '2026-11-04'),
  _absent(2, '2026-11-05'),
  _absent(2, '2026-11-06'),
  _row(3, '2026-11-09', first: '08:14', late: 14, latePenalty: 'violation'),
  _absent(4, '2026-11-10'),
  _absent(4, '2026-11-11'),
  _missing(4, '2026-11-12', '08:02'),
];

/// The people of the company, in the order the grid lists them: the number, the name and
/// the group.
const _people = [
  (1, 'Trần Quang Dương', 'AZ'),
  (2, 'Phạm Thành Trung', 'AZ'),
  (3, 'Lê Bảo Minh', 'BIM'),
  (4, 'Hà Thị Ngọc Diệu', 'Hành chính'),
  (5, 'Người Không Vi Phạm', 'AZ'),
];

/// The day of the month a row of the violations route is of.
int _dayOf(Map<String, dynamic> row) =>
    DateTime.parse(row['work_date'] as String).day;

/// The cell of the month's grid for a day the violations route names: the same day as
/// `GET /reports/monthly` sends it, with its times as "HH:MM" and its score. [credit] is
/// the score where it is not the usual one for the kind of day, and [excused] is a day
/// somebody has written leave for, which carries no penalty.
Map<String, dynamic> _cell(
  Map<String, dynamic> row, {
  String? credit,
  bool excused = false,
}) {
  String? clock(Object? moment) =>
      moment == null ? null : (moment as String).substring(11, 16);
  final status = row['status'] as String;
  final last = row['last_check'] as String?;
  return {
    ...finalDay(
      clock(row['first_check']),
      clock(row['last_check']),
      status: status,
      late: row['late_minutes'] as int,
      early: row['early_minutes'] as int,
      latePenalty: excused ? 'none' : row['late_penalty'] as String,
      earlyPenalty: excused ? 'none' : row['early_penalty'] as String,
      attendance: excused ? 'none' : row['attendance_penalty'] as String,
      excused: excused,
      credit:
          credit ??
          switch (status) {
            'absent' => '0',
            'missing_check' => '?',
            _ => '1',
          },
    ),
    // The morning after, for a last check made after midnight.
    if (last != null && last.substring(0, 10) != row['work_date'])
      'last_check_next_day': true,
  };
}

Map<String, dynamic> _check(
  int id,
  String loggedAt, {
  bool photo = false,
  bool frame = false,
  String source = 'station',
}) => {
  'id': id,
  'logged_at': loggedAt,
  'source': source,
  'device_id': source == 'station' ? 1 : null,
  'device_label': source == 'station' ? 'Máy chấm công tầng 3' : null,
  'device_location': null,
  'has_photo': photo,
  'has_frame': frame,
  'latitude': null,
  'longitude': null,
  'location_accuracy': null,
  'location_mocked': null,
};

/// The checks behind some of the days, by `employee id|date`.
final _checks = <String, List<Map<String, dynamic>>>{
  '1|2026-11-03': [
    _check(901, '2026-11-03T07:46:12', photo: true, frame: true),
    _check(902, '2026-11-03T16:53:30', photo: true),
  ],
  '1|2026-11-18': [_check(911, '2026-11-18T07:49:05')],
  // A check HR typed in: it has no picture, and no machine.
  '4|2026-11-12': [_check(921, '2026-11-12T08:02:00', source: 'manual')],
};

/// What `GET /policies?employee_id=&on=` says for everybody: 08:00 to 17:30 unless a test
/// says otherwise ([start] and [end]), and a day that starts at [boundary] in the morning
/// (four, unless a test says otherwise).
Map<String, dynamic> _policy({
  int boundary = 4,
  String start = '08:00',
  String end = '17:30',
}) => {
  'id': 1,
  'group_id': 1,
  'effective_from': '2026-01-01',
  'effective_to': null,
  'start_time': start,
  'end_time': end,
  'late_grace_minutes': 10,
  'early_grace_minutes': 10,
  'late_quota_per_month': 3,
  'early_quota_per_month': 2,
  'min_worked_minutes': 480,
  'day_boundary_hour': boundary,
  'working_days': [1, 2, 3, 4, 5],
  'working_day_names': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
  'notification_channel': 'app',
};

class _FakeServer {
  _FakeServer({
    List<Map<String, dynamic>>? november,
    Map<String, String>? credits,
    this.crowd = const [],
  }) : november = november ?? _board(),
       credits = credits ?? {};

  /// The violations of November. A leave written for a day takes it out, as it does at
  /// the server: a day with leave carries no penalty.
  final List<Map<String, dynamic>> november;

  /// More people for the grid after the five of [_people], for a list long enough to
  /// scroll.
  final List<(int, String, String)> crowd;

  /// The score the grid gives a day where it is not the usual one, by `person|date`
  /// ("3|2026-11-09" is "0.5" for a day of half a day's work).
  final Map<String, String> credits;

  /// The days somebody has written leave for since the month was first read, which the
  /// grid has as excused.
  final _excusedDays = <String, Map<String, dynamic>>{};

  /// `METHOD /path?query`, for every request.
  final log = <String>[];

  /// The bodies of `POST /checks/manual`, and of the leave written.
  final manual = <Map<String, dynamic>>[];
  final excuses = <String, Map<String, dynamic>>{};
  final unexcuses = <String>[];

  bool failViolations = false;

  /// The business day on the server's clock, as the grid says it. The phone's clock of
  /// the tests is `_now`, which is the same day unless a test says otherwise.
  String today = '2026-11-26';

  /// `GET /reports/monthly` fails, with the rest answering.
  bool failGrid = false;

  /// While it is set the grid is not answered, which is a server that is slow with it.
  Completer<void>? holdGrid;

  /// The same for a check that is typed in and for leave that is written or taken away.
  Completer<void>? holdManual;
  Completer<void>? holdExcuse;

  /// How many of the next answers of the grid are of a grid that was read before the night
  /// closed the days: the people are there and no day is judged yet.
  int staleGrids = 0;

  /// The hour a day starts at, which the policy says.
  int boundary = 4;

  /// The hours of the work day that the policy says, and a hold on its answer, for a test
  /// of what a form does with them and while it waits.
  String policyStart = '08:00';
  String policyEnd = '17:30';
  Completer<void>? holdPolicy;

  /// What `POST /checks/manual` answers.
  int manualStatus = 200;

  /// What it answers instead of filing the check, when a test wants a refusal or a check
  /// that was absorbed. Null: the check is filed, under the day the server would file it
  /// under (a time before the day's first hour belongs to the day before).
  Map<String, dynamic>? manualBody;

  Map<String, dynamic> _filed(String loggedAt) {
    final at = DateTime.parse(loggedAt);
    final day = DateTime(at.year, at.month, at.hour < boundary ? at.day - 1 : at.day);
    final date = day.toIso8601String().substring(0, 10);
    return {
      'ok': true,
      'data': {
        'recorded': true,
        'log_id': 990,
        'work_date': date,
        'logged_at': loggedAt,
        'reclosed': date,
      },
    };
  }

  /// What a manual check does to the month, when a test wants it to do something.
  void Function(Map<String, dynamic> body)? onManual;

  int count(String prefix) =>
      log.where((line) => line.startsWith(prefix)).length;

  /// The days of one person that the grid has a cell for: the violations of the month and
  /// the days that were excused.
  Map<int, Map<String, dynamic>> _daysOf(int id) {
    final days = <int, Map<String, dynamic>>{};
    for (final row in november) {
      if (row['employee_id'] != id) continue;
      days[_dayOf(row)] = _cell(
        row,
        credit: credits['$id|${row['work_date']}'],
      );
    }
    for (final row in _excusedDays.values) {
      if (row['employee_id'] != id) continue;
      days[_dayOf(row)] = _cell(row, excused: true, credit: '0');
    }
    return days;
  }

  /// `GET /reports/monthly?employee_id=all`: everybody, with a cell for each day of the
  /// month. Only November has any day in it.
  Map<String, dynamic> _grid(String month) {
    final year = int.parse(month.substring(0, 4));
    final number = int.parse(month.substring(5));
    final stale = staleGrids > 0;
    if (stale) staleGrids--;
    return companyJson(
      people: [
        for (final (id, name, group) in [..._people, ...crowd])
          personJson(
            id,
            name,
            group,
            year: year,
            month: number,
            days: month == '2026-11' && !stale ? _daysOf(id) : const {},
          ),
      ],
      year: year,
      month: number,
      today: today,
    );
  }

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('${request.method} $path?${request.url.query}');

    final leave = RegExp(
      r'^/timesheets/(\d+)/(\d{4}-\d{2}-\d{2})/excuse$',
    ).firstMatch(path);
    if (leave != null) {
      final key = '${leave[1]}|${leave[2]}';
      await holdExcuse?.future;
      if (request.method == 'POST') {
        excuses[key] = jsonDecode(request.body) as Map<String, dynamic>;
        final index = november.indexWhere(
          (row) => '${row['employee_id']}|${row['work_date']}' == key,
        );
        if (index >= 0) _excusedDays[key] = november.removeAt(index);
      } else {
        unexcuses.add(key);
      }
      return _json({'ok': true, 'data': <String, dynamic>{}});
    }

    switch (path) {
      case '/timesheets/violations':
        if (failViolations) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final month = request.url.queryParameters['month'];
        return _json({
          'ok': true,
          'data': month == '2026-11' ? november : <Object>[],
        });
      case '/reports/monthly':
        final gate = holdGrid;
        if (gate != null) await gate.future;
        if (failGrid) {
          return _json({'ok': false, 'error': 'server error'}, status: 500);
        }
        final month = request.url.queryParameters['month'] ?? '2026-11';
        return _json({'ok': true, 'data': _grid(month)});
      case '/checks':
        final id = request.url.queryParameters['employee_id'];
        final date = request.url.queryParameters['work_date'] ?? '2026-11-26';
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
      case '/policies':
        await holdPolicy?.future;
        return _json({
          'ok': true,
          'data': _policy(boundary: boundary, start: policyStart, end: policyEnd),
        });
      case '/checks/manual':
        await holdManual?.future;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        manual.add(body);
        onManual?.call(body);
        return _json(
          manualBody ?? _filed(body['logged_at'] as String),
          status: manualStatus,
        );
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

/// Sign in as [role] for the length of the test. The id is somebody who is not on the
/// list unless a test says it is.
Future<void> _signInAs(String role, {int id = 99}) async {
  await Session.instance.save(
    'test-token',
    Employee.fromJson({
      'id': id,
      'employee_code': 'NV$id',
      'full_name': 'Người Dùng Thử',
      'role': role,
      'status': 'active',
    }),
  );
  addTearDown(Session.instance.clear);
}

/// The page, opened on its "Vi phạm" half. [now] is the phone's clock where a test wants
/// another than `_now`, and [textScale] the size of the text the person has chosen.
Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  Size window = _phone,
  bool rail = false,
  bool openViolations = true,
  DateTime? now,
  double textScale = 1.0,
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  if (textScale != 1.0) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final page = AdminHistoryPage(clock: () => now ?? _now);
  await tester.pumpWidget(
    MaterialApp(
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
    ),
  );
  await tester.pumpAndSettle();
  if (openViolations) {
    await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
    await tester.pumpAndSettle();
  }
}

Finder _chip(String label) => find.widgetWithText(AzFilterChip, label);

Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(_chip(label));
  await tester.pumpAndSettle();
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

/// A piece of text inside a card, which a chip with the same word is not: "Vắng" is a chip
/// and a tag.
Finder _inCards(String text) =>
    find.descendant(of: find.byType(AzCard), matching: find.text(text));

/// The boxes of a form, which are not the search box of the page.
Finder _formBoxes() =>
    find.descendant(of: find.byType(AzTextBox), matching: find.byType(TextField));

Future<void> _openSearch(WidgetTester tester) async {
  if (find.byType(AzSearchField).evaluate().isEmpty) {
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AzIconTile && w.label == 'Tìm theo tên',
      ),
    );
    await tester.pumpAndSettle();
  }
}

/// Every piece of text on screen, joined, for "this word is nowhere".
String _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');

/// The top of a piece of text, for "this one is above that one".
double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

/// The system's Back key, which goes through `maybePop` as the real one does.
Future<void> _pressBack(WidgetTester tester, {bool settle = true}) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  if (settle) await tester.pumpAndSettle();
}

/// The days that are drawn as the chosen one in the column beside the list: the day of
/// the month of each `ViolationLine` that says it is selected.
List<int> _chosenDays(WidgetTester tester) => [
  for (final line in tester.widgetList<ViolationLine>(find.byType(ViolationLine)))
    if (line.selected) line.day.facts.date.day,
];

/// The app goes to the background and comes back, as it does overnight, through the
/// states the system goes through.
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

/// A status bar 24 dp tall, as a phone has, for a test that reads its style.
void _showStatusBar(WidgetTester tester) {
  const bar = FakeViewPadding(top: 48.0);
  tester.view.padding = bar;
  tester.view.viewPadding = bar;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}

/// The style of the status bar that the engine would take from the screen: what the layer
/// tree says in the middle of the status bar, which is where it reads it.
SystemUiOverlayStyle? _styleAtStatusBar(WidgetTester tester) {
  final view = tester.view;
  final layer = tester.binding.renderViews.first.debugLayer!;
  return layer.find<SystemUiOverlayStyle>(
    Offset(view.physicalSize.width / 2, view.padding.top / 2),
  );
}

/// The button that closes the large picture of a check.
Finder _closeViewer() =>
    find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng');

/// The label of the box of a reason: "Lý do", or "Lý do *" where the box is required (the
/// form of leave). A finder by the whole text would miss the star.
Finder _reasonLabel() => find.textContaining('Lý do');

/// Fails for any piece of text under [within] that is cut short, by "…" or by its line
/// count: a label that does not fit has to go on to another line, and not lose its end.
void _expectNothingCut(WidgetTester tester, Finder within) {
  final texts = find.descendant(of: within, matching: find.byType(RichText));
  expect(texts, findsWidgets, reason: 'there is text to measure');
  for (final element in texts.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'cut: "${paragraph.text.toPlainText()}"',
    );
  }
}

/// The words a screen of this app never has (3.2): the old word for the days of leave, the
/// long and the medium dash, the "(hôm sau)" that a time after midnight no longer carries,
/// "check" for the check-in, and "chấm" without its "công".
List<String> _forbiddenIn(String text) {
  final lower = text.toLowerCase();
  return [
    for (final word in ['miễn trừ', '—', '–', '(hôm sau)', 'muộn'])
      if (lower.contains(word)) word,
    if (RegExp(r'\bcheck\b').hasMatch(lower)) 'check',
    if (RegExp(r'chấm(?! công)').hasMatch(lower)) 'chấm',
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiClient.instance.httpClient = http.Client());

  group('what it asks the server for', () {
    testWidgets('the whole company\'s month and the grid that names it, the grid read once for the two halves (D100)', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      expect(
        server.log,
        contains('GET /timesheets/violations?employee_id=all&month=2026-11'),
      );
      expect(server.count('GET /timesheets/violations'), 1);
      // The day list read the grid when the page opened, and this half used it. The
      // roster is not asked for at all: the grid names the people.
      expect(server.count('GET /reports/monthly'), 1);
      expect(server.count('GET /employees'), 0);
    });

    testWidgets('nothing until the half is asked for', (tester) async {
      final server = _FakeServer();
      await _pump(tester, server, openViolations: false);

      expect(server.count('GET /timesheets/violations'), 0);
      expect(
        find.byType(AdminViolationsView, skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('and nothing for the chips, which narrow what it has', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await _tapChip(tester, 'Vắng');
      await _tapChip(tester, 'Đi trễ');
      await _tapChip(tester, 'Tất cả');

      expect(server.count('GET /timesheets/violations'), 1);
      expect(server.count('GET /reports/monthly'), 1);
    });

    testWidgets('the grid is read by this half, once, when the day list has not read it yet', (
      tester,
    ) async {
      final server = _FakeServer()..holdGrid = Completer<void>();
      ApiClient.instance.httpClient = MockClient(server.handle);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            backgroundColor: AppPalette.page,
            body: AdminHistoryPage(clock: () => _now),
          ),
        ),
      );
      await tester.pump();

      // The day list's reading is still out, and the person goes on to "Vi phạm".
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pump();
      await tester.pump();
      expect(server.count('GET /reports/monthly'), 2);

      server.holdGrid!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Trần Quang Dương'), findsOneWidget);
      // One reading for each half, which is all there was to wait for.
      expect(server.count('GET /reports/monthly'), 2);
      expect(server.count('GET /timesheets/violations'), 1);
    });

    testWidgets('a month whose grid it has is not read again when it is stepped back to', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AzIconTile && w.label == 'Tháng trước',
        ),
      );
      await tester.pumpAndSettle();
      // October had not been read by anybody, so this half read its grid.
      expect(server.count('GET /reports/monthly?month=2026-10'), 1);

      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng sau'),
      );
      await tester.pumpAndSettle();

      // November's grid was the day list's, and it still says what the days need. The
      // violations are read again: they are what is asked for each time a month is shown.
      expect(server.count('GET /reports/monthly?month=2026-11'), 1);
      expect(
        server.count('GET /timesheets/violations?employee_id=all&month=2026-11'),
        2,
      );
      expect(find.text('Trần Quang Dương'), findsOneWidget);
    });

    testWidgets("'Thử lại' reads the month's grid again, and does not take it from the cache (D114)", (
      tester,
    ) async {
      final server = _FakeServer()..failViolations = true;
      await _pump(tester, server);

      expect(find.text('Thử lại'), findsOneWidget);
      // The day list read the grid when the page opened; this half used it.
      expect(server.count('GET /reports/monthly'), 1);

      server.failViolations = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(server.count('GET /reports/monthly'), 2);
    });

    testWidgets('a reading that failed leaves the next one asking for the grid again, which is what it was to do (D100)', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      Future<void> step(String label) async {
        await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == label));
        await tester.pumpAndSettle();
      }

      // October and November are both in the cache now.
      await step('Tháng trước');
      await step('Tháng sau');
      expect(server.count('GET /reports/monthly?month=2026-10'), 1);

      // The app comes back and its reading of the month fails: it was to read the grid
      // from the server, and that is still to be done.
      server.failViolations = true;
      await _backgroundAndBack(tester);
      server.failViolations = false;

      await step('Tháng trước');
      expect(server.count('GET /reports/monthly?month=2026-10'), 2);
    });

    testWidgets('a month that is stepped to has no card or person of the month before: the first card is open again, and the first person is chosen', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      Future<void> step(String label) async {
        await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == label));
        await tester.pumpAndSettle();
      }

      // The person closes the card that was open, and so has touched the cards.
      await tester.tap(find.text('Trần Quang Dương'));
      await tester.pumpAndSettle();
      expect(find.text('Thứ 3, 03/11'), findsNothing);

      await step('Tháng trước');
      await step('Tháng sau');

      expect(find.text('Thứ 3, 03/11'), findsOneWidget, reason: 'the card that is open by default is open again');
    });

    testWidgets('and on a tablet the person chosen in the month before is not the one chosen in this one', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      Future<void> step(String label) async {
        await tester.tap(find.byWidgetPredicate((w) => w is AzIconTile && w.label == label));
        await tester.pumpAndSettle();
      }

      await _tap(tester, find.text('Phạm Thành Trung'));
      // The name is on the person's line and at the head of the column.
      expect(find.text('Phạm Thành Trung'), findsNWidgets(2));

      await step('Tháng trước');
      await step('Tháng sau');

      expect(find.text('Trần Quang Dương'), findsNWidgets(2), reason: 'the first person is chosen again');
      expect(find.text('Phạm Thành Trung'), findsOneWidget);
    });

    testWidgets('a grid that was read before the night closed the days is read again, once, and the day is scored by the new one', (
      tester,
    ) async {
      // The grid the day list read knows the people and has no day judged. Minh's day is
      // scored half a day by the server, which only the grid read after it says.
      final server = _FakeServer(credits: {'3|2026-11-09': '0.5'})
        ..staleGrids = 1;
      await _pump(tester, server);

      expect(server.count('GET /reports/monthly'), 2);
      expect(find.text('Trần Quang Dương'), findsOneWidget);

      await _tap(tester, find.text('Lê Bảo Minh'));
      await _tap(tester, find.text('Thứ 2, 09/11'));
      expect(find.text('Nửa ngày công'), findsOneWidget);
      // That was the last of it: the new grid is kept and asked for no more.
      expect(server.count('GET /reports/monthly'), 2);
    });

    testWidgets('pulling the list down reads the month and its grid again', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.fling(
        find
            .descendant(
              of: find.byType(AdminViolationsView),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();

      expect(server.count('GET /timesheets/violations'), 2);
      expect(server.count('GET /reports/monthly'), 2);
    });

    testWidgets('going to the other half and back asks for nothing when nothing was changed', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(server.count('GET /timesheets/violations'), 1);
      expect(server.count('GET /reports/monthly'), 1);
    });

    testWidgets('says so, with a way to ask again, when the grid cannot be read, and asks for it again', (
      tester,
    ) async {
      final server = _FakeServer()..failGrid = true;
      await _pump(tester, server);

      // Half an answer is no answer: days with no names are not drawn.
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);
      expect(find.text('Nhân viên 1'), findsNothing);

      server.failGrid = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });

    testWidgets('somebody the grid does not have is not listed, and has no name made up from a number', (
      tester,
    ) async {
      // The server no longer sends the admin's days (the web page's grid has no admin);
      // were it to send somebody else's, the app leaves them out.
      final server = _FakeServer(
        november: [
          ..._board(),
          _absent(14, '2026-11-04'),
          _absent(14, '2026-11-05'),
        ],
      );
      await _pump(tester, server);

      expect(_allText(tester), isNot(contains('Nhân viên 14')));
      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(find.text('Hà Thị Ngọc Diệu'), findsOneWidget);
      // The grid the day list read does not have him, which looks like a grid that is old:
      // it is read once more, and still does not have him.
      expect(server.count('GET /reports/monthly'), 2);
    });

    group('on its own, with no page around it', () {
      Future<CompanyMonthCache?> pumpAlone(
        WidgetTester tester,
        _FakeServer server, {
        bool withCache = true,
        DateTime? now,
      }) async {
        ApiClient.instance.httpClient = MockClient(server.handle);
        tester.view.devicePixelRatio = 2.0;
        tester.view.physicalSize = _phone * 2;
        addTearDown(tester.view.reset);
        final cache = withCache ? CompanyMonthCache() : null;
        final master = ScrollController();
        final detail = ScrollController();
        addTearDown(master.dispose);
        addTearDown(detail.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(),
            home: Scaffold(
              backgroundColor: AppPalette.page,
              body: AdminViolationsView(
                query: '',
                active: true,
                masterScroll: master,
                detailScroll: detail,
                cache: cache,
                clock: () => now ?? _now,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return cache;
      }

      /// A pull on the list, which reads the month again.
      Future<void> pull(WidgetTester tester) async {
        await tester.fling(
          find
              .descendant(
                of: find.byType(AdminViolationsView),
                matching: find.byType(SingleChildScrollView),
              )
              .first,
          const Offset(0, 300),
          1000,
        );
        await tester.pumpAndSettle();
      }

      Future<void> stepBack(WidgetTester tester) async {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is AzIconTile && w.label == 'Tháng trước',
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('opens on the month of the server\'s day, not the phone\'s: between midnight and four the server still counts the day before (D54)', (
        tester,
      ) async {
        // 01:30 of the 1st of December on the phone; the server's day is the 30th of
        // November.
        final server = _FakeServer()..today = '2026-11-30';
        await pumpAlone(tester, server, now: DateTime(2026, 12, 1, 1, 30));

        expect(find.text('Tháng 11/2026'), findsOneWidget);
        expect(find.text('Trần Quang Dương'), findsOneWidget);
        // It asked for the phone's month first, and went on to the server's.
        expect(
          server.count('GET /timesheets/violations?employee_id=all&month=2026-12'),
          1,
        );
        expect(
          server.count('GET /timesheets/violations?employee_id=all&month=2026-11'),
          1,
        );
        // And there is no month after the server's day to go on to.
        expect(tester.widget<AzMonthBar>(find.byType(AzMonthBar)).onNext, isNull);
      });

      testWidgets('on the first of a month, whose days are none of them closed yet, the list is empty and says so', (
        tester,
      ) async {
        final server = _FakeServer()..today = '2026-12-01';
        await pumpAlone(tester, server, now: DateTime(2026, 12, 1, 10, 0));

        expect(find.text('Tháng 12/2026'), findsOneWidget);
        expect(find.text('Không có vi phạm'), findsOneWidget);
        // The month before is a step back.
        expect(tester.widget<AzMonthBar>(find.byType(AzMonthBar)).onPrevious, isNotNull);
      });

      testWidgets('stays on the month the person stepped to when it is read again', (
        tester,
      ) async {
        // The server's day is in November, and the person went back to October.
        final server = _FakeServer();
        await pumpAlone(tester, server);
        await stepBack(tester);
        expect(find.text('Tháng 10/2026'), findsOneWidget);

        await pull(tester);

        expect(find.text('Tháng 10/2026'), findsOneWidget);
        expect(
          server.count('GET /timesheets/violations?employee_id=all&month=2026-10'),
          2,
        );
      });

      testWidgets('and coming back to the month of the server\'s day gives the choice back to it', (
        tester,
      ) async {
        final server = _FakeServer();
        await pumpAlone(tester, server);
        await stepBack(tester);
        await tester.tap(
          find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng sau'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tháng 11/2026'), findsOneWidget);

        // The night goes by: the server's day is the 1st of December.
        server.today = '2026-12-01';
        await pull(tester);

        expect(find.text('Tháng 12/2026'), findsOneWidget);
        expect(find.text('Không có vi phạm'), findsOneWidget);
      });

      testWidgets('an app left open over the end of the month opens the new month when it is read again', (
        tester,
      ) async {
        final server = _FakeServer()..today = '2026-11-30';
        await pumpAlone(tester, server, now: DateTime(2026, 11, 30, 23, 0));
        expect(find.text('Tháng 11/2026'), findsOneWidget);

        server.today = '2026-12-01';
        await pull(tester);

        expect(find.text('Tháng 12/2026'), findsOneWidget);
      });

      testWidgets('reads the grid itself, once, and leaves it for whoever comes next', (
        tester,
      ) async {
        final server = _FakeServer();
        final cache = await pumpAlone(tester, server);

        expect(find.text('Trần Quang Dương'), findsOneWidget);
        expect(server.count('GET /reports/monthly'), 1);
        expect(server.count('GET /employees'), 0);
        expect(cache!.of(DateTime(2026, 11)), isNotNull);
      });

      testWidgets('with no cache given it keeps its own, so each month\'s grid is read once', (
        tester,
      ) async {
        final server = _FakeServer();
        await pumpAlone(tester, server, withCache: false);

        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is AzIconTile && w.label == 'Tháng trước',
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is AzIconTile && w.label == 'Tháng sau',
          ),
        );
        await tester.pumpAndSettle();

        // Each month's grid once: November's was kept while October was on screen.
        expect(server.count('GET /reports/monthly?month=2026-11'), 1);
        expect(server.count('GET /reports/monthly?month=2026-10'), 1);
        expect(find.text('Trần Quang Dương'), findsOneWidget);
      });
    });
  });

  group('on a phone', () {
    testWidgets('lists each person with a violation, with the total on the line, in the roster\'s order', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      for (final (name, total) in [
        ('Trần Quang Dương', '3 vi phạm'),
        ('Phạm Thành Trung', '3 ngày vắng'),
        ('Lê Bảo Minh', '1 ngày đi trễ'),
        ('Hà Thị Ngọc Diệu', '2 vắng · 1 thiếu'),
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
        expect(find.text(total), findsOneWidget, reason: total);
      }
      expect(find.text('Người Không Vi Phạm'), findsNothing);

      expect(_top(tester, 'Trần Quang Dương'), lessThan(_top(tester, 'Phạm Thành Trung')));
      expect(_top(tester, 'Phạm Thành Trung'), lessThan(_top(tester, 'Lê Bảo Minh')));
      expect(_top(tester, 'Lê Bảo Minh'), lessThan(_top(tester, 'Hà Thị Ngọc Diệu')));
    });

    testWidgets('has the group under the name', (tester) async {
      await _pump(tester, _FakeServer());

      expect(find.text('Nhóm AZ'), findsNWidgets(2));
      expect(find.text('Nhóm BIM'), findsOneWidget);
      expect(find.text('Nhóm Hành chính'), findsOneWidget);
    });

    testWidgets('has the first person\'s days open, as board 10 draws them, and the others closed', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      // Dương's three days, with what each one broke.
      expect(find.text('Thứ 3, 03/11'), findsOneWidget);
      expect(find.text('Về sớm 37 phút'), findsOneWidget);
      expect(_inCards('Thiếu giờ ra'), findsOneWidget);
      expect(_inCards('Vắng'), findsOneWidget);
      // Trung's are not there until his line is opened.
      expect(find.text('Thứ 4, 04/11'), findsNothing);
    });

    testWidgets('opens a person in place when the line is tapped, and closes it when it is tapped again', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Phạm Thành Trung'));
      expect(find.text('Thứ 4, 04/11'), findsOneWidget);
      expect(find.text('Thứ 5, 05/11'), findsOneWidget);
      // The first is still open: each person's line is its own.
      expect(find.text('Thứ 3, 03/11'), findsOneWidget);

      await _tap(tester, find.text('Phạm Thành Trung'));
      expect(find.text('Thứ 4, 04/11'), findsNothing);
      expect(find.text('Thứ 3, 03/11'), findsOneWidget);
    });

    testWidgets('lets the first person be closed too: it is open by default and no more than that', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Trần Quang Dương'));
      expect(find.text('Thứ 3, 03/11'), findsNothing);
      // Opening another one does not bring the first back.
      await _tap(tester, find.text('Lê Bảo Minh'));
      expect(find.text('Thứ 2, 09/11'), findsOneWidget);
      expect(find.text('Thứ 3, 03/11'), findsNothing);
    });

    testWidgets('has no word of the old screen', (tester) async {
      await _pump(tester, _FakeServer());
      await _tap(tester, find.text('Phạm Thành Trung'));
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));

      final lower = _allText(tester).toLowerCase();
      for (final word in [
        'muộn',
        'miễn trừ',
        'chưa có lượt chấm ra',
        '—',
        '–',
        'check',
      ]) {
        expect(lower, isNot(contains(word)), reason: word);
      }
      // The board's "Thiếu lượt chấm", and not the chip's "Thiếu lượt chấm công",
      // which has the word whole (3.2.3).
      expect(lower, isNot(matches(RegExp('thiếu lượt chấm(?! công)'))));
    });

    testWidgets('shows a day\'s checks in a sheet when the day is tapped', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await _tap(tester, find.text('Thứ 3, 03/11'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(server.log, contains('GET /checks?employee_id=1&work_date=2026-11-03'));
      // The name heads the sheet, and the two tiles are there.
      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Giờ ra'), findsOneWidget);
      expect(find.text('07:46'), findsWidgets);
      expect(find.text('16:53'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('the chips', () {
    testWidgets('are the five of the boards, in their words, with no numbers', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(
        [
          for (final chip in tester.widgetList<AzFilterChip>(find.byType(AzFilterChip)))
            '${chip.label}|${chip.count}',
        ],
        [
          'Tất cả|null',
          'Đi trễ|null',
          'Về sớm|null',
          'Vắng|null',
          'Thiếu lượt chấm công|null',
        ],
      );
    });

    testWidgets('"Vắng" leaves the people with such a day, and the total counts those days', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tapChip(tester, 'Vắng');

      expect(find.text('Lê Bảo Minh'), findsNothing);
      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(find.text('Hà Thị Ngọc Diệu'), findsOneWidget);
      // Dương has three violations and one of them is an absence.
      expect(find.text('1 ngày vắng'), findsOneWidget);
      expect(find.text('3 ngày vắng'), findsOneWidget);
      expect(find.text('2 ngày vắng'), findsOneWidget);
      expect(find.text('3 vi phạm'), findsNothing);
    });

    testWidgets('"Đi trễ" leaves the one who was late', (tester) async {
      await _pump(tester, _FakeServer());

      await _tapChip(tester, 'Đi trễ');

      expect(find.text('Lê Bảo Minh'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);
      expect(find.text('Phạm Thành Trung'), findsNothing);
    });

    testWidgets('under a chip each person\'s total is of that chip\'s kind, whatever else their days were (D101)', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());
      // No chip: Dương has a day of three kinds, so it is "3 vi phạm".
      expect(find.text('3 vi phạm'), findsOneWidget);

      await _tapChip(tester, 'Về sớm');
      expect(find.text('1 ngày về sớm'), findsOneWidget);
      expect(find.text('3 vi phạm'), findsNothing);

      // Dương and Diệu each have a day with one check: amber, a count of those days.
      await _tapChip(tester, 'Thiếu lượt chấm công');
      expect(find.text('1 ngày thiếu giờ ra'), findsNWidgets(2));
      expect(find.text('3 vi phạm'), findsNothing);
      expect(find.text('2 vắng · 1 thiếu'), findsNothing);

      await _tapChip(tester, 'Tất cả');
      expect(find.text('3 vi phạm'), findsOneWidget);
      expect(find.text('2 vắng · 1 thiếu'), findsOneWidget);
    });

    testWidgets('a chip nobody has says so, in one line', (tester) async {
      await _pump(
        tester,
        _FakeServer(november: [_absent(2, '2026-11-04')]),
      );

      await _tapChip(tester, 'Về sớm');

      expect(find.text('Không có vi phạm'), findsOneWidget);
    });
  });

  group('the search', () {
    testWidgets('narrows the people by name, without regard for marks', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'dieu');
      await tester.pumpAndSettle();

      expect(find.text('Hà Thị Ngọc Diệu'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);
      expect(find.text('Phạm Thành Trung'), findsNothing);
    });

    testWidgets('says so when it finds nobody', (tester) async {
      await _pump(tester, _FakeServer());

      await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();

      expect(find.text('Không tìm thấy nhân viên nào'), findsOneWidget);
    });

    testWidgets('is the one the day list has: what is typed there narrows this half too', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), openViolations: false);
      await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'minh');
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();

      expect(find.text('Lê Bảo Minh'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);
    });
  });

  group('the month', () {
    testWidgets('opens on the month of today, with no way on to the next', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      expect(find.text('Tháng 11/2026'), findsOneWidget);
      final bar = tester.widget<AzMonthBar>(find.byType(AzMonthBar));
      expect(bar.onNext, isNull);
      expect(bar.onPrevious, isNotNull);
    });

    testWidgets('steps back a month and asks for it, and a month with no violation says so', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AzIconTile && w.label == 'Tháng trước',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tháng 10/2026'), findsOneWidget);
      expect(
        server.log,
        contains('GET /timesheets/violations?employee_id=all&month=2026-10'),
      );
      expect(find.text('Không có vi phạm'), findsOneWidget);
      expect(tester.widget<AzMonthBar>(find.byType(AzMonthBar)).onNext, isNotNull);

      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng sau'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsOneWidget);
    });
  });

  group('the month the page opens on, in the page (D54)', () {
    testWidgets('is the server\'s day\'s, which the day list has already found, so no wrong month is asked for', (
      tester,
    ) async {
      // 01:30 of the 1st of December on the phone, and the server still on the 30th.
      final server = _FakeServer()..today = '2026-11-30';
      await _pump(tester, server, now: DateTime(2026, 12, 1, 1, 30));

      expect(find.text('Tháng 11/2026'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsOneWidget);
      // The day list asked for December, as it has nothing to go by, and found the
      // server's day. This half went by what it found: it never asked for December.
      expect(
        server.log.where((line) => line.startsWith('GET /timesheets/violations')),
        ['GET /timesheets/violations?employee_id=all&month=2026-11'],
      );
    });

    testWidgets('and on the first of a month with no day closed yet it is empty, which is right', (
      tester,
    ) async {
      final server = _FakeServer()..today = '2026-12-01';
      await _pump(tester, server, now: DateTime(2026, 12, 1, 10, 0));

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(find.text('Không có vi phạm'), findsOneWidget);
    });
  });

  group('when the server does not answer', () {
    testWidgets('says so with a way to ask again, and asks again', (tester) async {
      final server = _FakeServer()..failViolations = true;
      await _pump(tester, server);

      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);

      server.failViolations = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });
  });

  group('the half that is behind the other', () {
    // The view on its own, as the page holds it: `active` is false while the other half
    // is the one on screen, and a change made over there is announced on `changes`.
    Future<void> show(WidgetTester tester, AdminViolationsView Function() view) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(backgroundColor: AppPalette.page, body: view()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('does not read while it is out of sight, and reads the month when it is brought back after a day was changed', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      ApiClient.instance.httpClient = MockClient(server.handle);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      final changes = AttendanceChanges();
      final master = ScrollController();
      final detail = ScrollController();
      addTearDown(master.dispose);
      addTearDown(detail.dispose);
      AdminViolationsView view({required bool active}) => AdminViolationsView(
        query: '',
        active: active,
        masterScroll: master,
        detailScroll: detail,
        changes: changes,
        clock: () => _now,
      );

      await show(tester, () => view(active: true));
      expect(server.count('GET /timesheets/violations'), 1);

      // The other half is shown, and a day is changed over there.
      await show(tester, () => view(active: false));
      changes.changed();
      await tester.pumpAndSettle();
      expect(server.count('GET /timesheets/violations'), 1, reason: 'nothing is read while it is out of sight');

      await show(tester, () => view(active: true));
      expect(server.count('GET /timesheets/violations'), 2, reason: 'it reads when it is brought back');

      // Nothing was changed while it was away this time: nothing to read.
      await show(tester, () => view(active: false));
      await show(tester, () => view(active: true));
      expect(server.count('GET /timesheets/violations'), 2);
    });
  });

  group('the lines of the list and of the column (boards 10 and 12)', () {
    // The line of a person has 60 at the least, and the line of a day 56: both are a
    // Container with that minimum, which is how they are found here.
    Finder personLines() => find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.minHeight == 60,
    );
    Finder dayLines() => find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.minHeight == 56,
    );
    BoxBorder? borderOf(WidgetTester tester, Finder line) =>
        (tester.widget<Container>(line).decoration as BoxDecoration?)?.border;

    testWidgets('a person of the list beside the column is a line 60 tall at the least, and the first has no hairline above it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      final lines = personLines();
      expect(lines, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        expect(
          tester.getSize(lines.at(i)).height,
          greaterThanOrEqualTo(60),
          reason: 'the line of the person at $i',
        );
        final border = borderOf(tester, lines.at(i));
        if (i == 0) {
          expect(border, isNull, reason: 'the first line has nothing above it');
        } else {
          expect(border, isNotNull, reason: 'a hairline is above the line at $i');
        }
      }
    });

    testWidgets('a day in the column is a line 56 tall at the least, 12 in from each side, with a rounded strip for the chosen one', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      final lines = dayLines();
      expect(lines, findsNWidgets(3), reason: 'the three days of Dương');
      for (var i = 0; i < 3; i++) {
        expect(tester.getSize(lines.at(i)).height, greaterThanOrEqualTo(56), reason: 'the day at $i');
        expect(
          tester.widget<Container>(lines.at(i)).padding,
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        );
        final material = tester.widget<Material>(
          find.ancestor(of: lines.at(i), matching: find.byType(Material)).first,
        );
        expect(material.borderRadius, BorderRadius.circular(10), reason: 'the strip of the day at $i');
        final border = borderOf(tester, lines.at(i));
        if (i == 0) {
          expect(border, isNull);
        } else {
          expect(border, isNotNull);
        }
      }
    });

    testWidgets('a day in a card of the phone is a line 56 tall at the least, 14 in from each side, square, with a hairline above it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      final lines = dayLines();
      expect(lines, findsNWidgets(3), reason: "the three days of Dương's open card");
      for (var i = 0; i < 3; i++) {
        expect(tester.getSize(lines.at(i)).height, greaterThanOrEqualTo(56), reason: 'the day at $i');
        expect(
          tester.widget<Container>(lines.at(i)).padding,
          const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        );
        final material = tester.widget<Material>(
          find.ancestor(of: lines.at(i), matching: find.byType(Material)).first,
        );
        expect(material.borderRadius, isNull);
        expect(borderOf(tester, lines.at(i)), isNotNull, reason: 'the first day has the hairline under the head of the card');
      }
    });
  });

  group('on a tablet with room', () {
    testWidgets('has the people as lines and, beside them, the first one with their days', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      // Every person is a line, and the first is also the name over the column.
      expect(find.text('Trần Quang Dương'), findsNWidgets(2));
      expect(find.text('Phạm Thành Trung'), findsOneWidget);
      expect(find.text('Nhóm AZ · Tháng 11/2026'), findsOneWidget);
      // Their days, and the first of them in detail: the two tiles and its checks.
      expect(find.text('Thứ 3, 03/11'), findsOneWidget);
      expect(find.text('Thứ 6, 06/11'), findsOneWidget);
      expect(find.text('Thứ 4, 18/11'), findsOneWidget);
      expect(find.text('Giờ vào'), findsOneWidget);
      expect(find.text('Giờ ra'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has no heading in the detail, which the days above it make', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      // The name of the person, and no date line of the day panel under it.
      expect(find.text('Thứ 3, 03/11/2026'), findsNothing);
      expect(find.text('Thứ 3, 03/11/2026 · Nhóm AZ'), findsNothing);
    });

    testWidgets('chooses a person when the line is tapped, and shows that person\'s days', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);

      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));

      expect(find.text('Hà Thị Ngọc Diệu'), findsNWidgets(2));
      expect(find.text('Nhóm Hành chính · Tháng 11/2026'), findsOneWidget);
      expect(find.text('Thứ 3, 10/11'), findsOneWidget);
      expect(find.text('Thứ 3, 03/11'), findsNothing);
      // The day opened with her is her first, which has no check to read.
      expect(find.text('Giờ vào'), findsNothing);
    });

    testWidgets('shows another day of the person when it is tapped, and reads its checks', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);

      await _tap(tester, find.text('Thứ 4, 18/11'));

      expect(server.log, contains('GET /checks?employee_id=1&work_date=2026-11-18'));
      // One check and no departure: the second tile is empty and the first says 07:49.
      expect(find.text('07:49'), findsWidgets);
    });

    testWidgets('narrows the column with the chip: the days are the ones it leaves', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      await _tapChip(tester, 'Vắng');

      // Dương's one day of nobody there; his other two are not listed.
      expect(find.text('Thứ 6, 06/11'), findsOneWidget);
      expect(find.text('Thứ 3, 03/11'), findsNothing);
      expect(find.text('Thứ 4, 18/11'), findsNothing);
    });

    testWidgets('keeps the person and the day when the tablet is turned upright', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));

      tester.view.physicalSize = _tabletUpright * 2;
      await tester.pumpAndSettle();

      expect(find.text('Hà Thị Ngọc Diệu'), findsNWidgets(2));
      expect(find.text('Nhóm Hành chính · Tháng 11/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('on a tablet, when the day or the person that was chosen is gone, the column moves to the next (D107)', () {
    Future<void> giveLeave(WidgetTester tester) async {
      await _tap(tester, _button('Ghi nghỉ phép'));
      await tester.enterText(_formBoxes().last, 'Di cong tac');
      await _tap(tester, _button('Lưu'));
    }

    testWidgets('a day in the middle of the person\'s days is followed by the day after it', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Thứ 6, 06/11'));
      expect(_chosenDays(tester), [6]);

      await giveLeave(tester);

      // Dương's days are the 3rd and the 18th now: the one after the 6th is the 18th.
      expect(find.text('Thứ 6, 06/11'), findsNothing);
      expect(_chosenDays(tester), [18]);
    });

    testWidgets('the last day is followed by the one before it', (tester) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Thứ 4, 18/11'));
      expect(_chosenDays(tester), [18]);

      await giveLeave(tester);

      expect(find.text('Thứ 4, 18/11'), findsNothing);
      expect(_chosenDays(tester), [6]);
    });

    testWidgets('the first day, which nobody chose, is followed by the second', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      expect(_chosenDays(tester), [3]);

      await giveLeave(tester);

      expect(_chosenDays(tester), [6]);
    });

    testWidgets('a person with no day left is followed by the next person, with their first day', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer(
        november: [
          _absent(1, '2026-11-03'),
          _absent(3, '2026-11-04'),
          _absent(4, '2026-11-05'),
          _absent(4, '2026-11-06'),
        ],
      );
      await _pump(tester, server, window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Lê Bảo Minh'));
      expect(_chosenDays(tester), [4]);

      await giveLeave(tester);

      // Minh is not on the list any more; Diệu, who follows him, is chosen.
      expect(find.text('Lê Bảo Minh'), findsNothing);
      expect(find.text('Hà Thị Ngọc Diệu'), findsNWidgets(2));
      expect(_chosenDays(tester), [5]);
    });

    testWidgets('and the last person of the list by the one before', (tester) async {
      await _signInAs('admin');
      final server = _FakeServer(
        november: [_absent(1, '2026-11-03'), _absent(3, '2026-11-04')],
      );
      await _pump(tester, server, window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Lê Bảo Minh'));

      await giveLeave(tester);

      expect(find.text('Lê Bảo Minh'), findsNothing);
      expect(find.text('Trần Quang Dương'), findsNWidgets(2));
      expect(_chosenDays(tester), [3]);
    });

    testWidgets('a change that leaves the day a violation does not move the column', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Thứ 6, 06/11'));

      await _tap(tester, _button('Sửa giờ vào'));
      await tester.enterText(_formBoxes().first, '0745');
      await _tap(tester, _button('Lưu'));

      expect(server.manual, hasLength(1));
      expect(_chosenDays(tester), [6]);
    });
  });

  group('on the office tablet held upright, which has one column', () {
    testWidgets('has the cards and the sheet of a phone, with a tablet\'s chips', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright);

      expect(find.text('Nhóm AZ · Tháng 11/2026'), findsNothing);
      expect(find.text('Thứ 3, 03/11'), findsOneWidget);
      await _tap(tester, find.text('Thứ 3, 03/11'));
      expect(find.byType(DayDetail), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the buttons that change a day (S5)', () {
    Future<void> openDay(
      WidgetTester tester,
      _FakeServer server,
      String title, {
      Size window = _phone,
      bool rail = false,
    }) async {
      await _pump(tester, server, window: window, rail: rail);
      await _tap(tester, find.text(title));
    }

    for (final role in ['admin', 'hr']) {
      testWidgets('$role has the three of them under the checks of a day', (
        tester,
      ) async {
        await _signInAs(role);
        await openDay(tester, _FakeServer(), 'Thứ 3, 03/11');

        expect(_button('Sửa giờ vào'), findsOneWidget);
        expect(_button('Sửa giờ ra'), findsOneWidget);
        expect(_button('Ghi nghỉ phép'), findsOneWidget);
      });
    }

    for (final role in ['employee', 'manager']) {
      testWidgets('$role has none', (tester) async {
        await _signInAs(role);
        await openDay(tester, _FakeServer(), 'Thứ 3, 03/11');

        expect(find.byType(AzActionButton), findsNothing);
        for (final label in ['Sửa giờ vào', 'Sửa giờ ra', 'Ghi nghỉ phép', 'Bỏ nghỉ phép']) {
          expect(find.text(label), findsNothing, reason: label);
        }
      });
    }

    testWidgets('HR has none on their own day, and has them on anybody else\'s', (
      tester,
    ) async {
      // Dương is employee 1, and the one who is signed in.
      await _signInAs('hr', id: 1);
      final server = _FakeServer();
      await openDay(tester, server, 'Thứ 3, 03/11');
      expect(find.byType(AzActionButton), findsNothing);

      // Trung is somebody else.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Phạm Thành Trung'));
      await _tap(tester, find.text('Thứ 4, 04/11'));
      expect(_button('Sửa giờ vào'), findsOneWidget);
      // A day with nobody there has no departure to change.
      expect(_button('Sửa giờ ra'), findsNothing);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });

    testWidgets('are 8 apart, as board 9 draws them: the two edits side by side, the leave under them', (
      tester,
    ) async {
      await _signInAs('admin');
      await openDay(tester, _FakeServer(), 'Thứ 3, 03/11');

      final enter = tester.getRect(_button('Sửa giờ vào'));
      final leave = tester.getRect(_button('Sửa giờ ra'));
      final write = tester.getRect(_button('Ghi nghỉ phép'));

      expect(leave.left - enter.right, closeTo(8, 0.01));
      expect(enter.top, closeTo(leave.top, 0.01));
      expect(write.top - enter.bottom, closeTo(8, 0.01));
      expect(write.width, closeTo(enter.width + 8 + leave.width, 0.5));
      expect(enter.height, 44);
    });

    testWidgets('are in the column beside the list on a tablet, and are the same there', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      expect(_button('Sửa giờ vào'), findsOneWidget);
      expect(_button('Sửa giờ ra'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });

    testWidgets('the box of a time starts at the hour the policy starts the day and at the hour it ends it, and not at 08:00 and 17:30', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer()
        ..policyStart = '07:30'
        ..policyEnd = '16:45';
      await openDay(tester, server, 'Thứ 3, 03/11');

      await _tap(tester, _button('Sửa giờ vào'));
      expect(tester.widget<TextField>(_formBoxes().first).controller!.text, '07:30');
      await _pressBack(tester);

      await _tap(tester, _button('Sửa giờ ra'));
      expect(tester.widget<TextField>(_formBoxes().first).controller!.text, '16:45');
    });

    testWidgets('while the policy is being read for one button, the other two cannot be pressed, and the one that was pressed shows it waits', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer()..holdPolicy = Completer<void>();
      await openDay(tester, server, 'Thứ 3, 03/11');

      await tester.tap(_button('Sửa giờ vào'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.widget<AzActionButton>(_button('Sửa giờ vào')).busy, isTrue);
      expect(tester.widget<AzActionButton>(_button('Sửa giờ ra')).onPressed, isNull);
      expect(tester.widget<AzActionButton>(_button('Ghi nghỉ phép')).onPressed, isNull);

      server.holdPolicy!.complete();
      await tester.pumpAndSettle();
      expect(_reasonLabel(), findsOneWidget, reason: 'the form of the button that was pressed opens');
      expect(server.count('GET /policies'), 1);
    });

    group('a day with one check (D111)', () {
      testWidgets('before the middle of the hours is an arrival, so only the departure can be typed in', (
        tester,
      ) async {
        await _signInAs('admin');
        // Dương's 18th: one check, at 07:49.
        await openDay(tester, _FakeServer(), 'Thứ 4, 18/11');

        expect(_button('Sửa giờ vào'), findsNothing);
        expect(_button('Sửa giờ ra'), findsOneWidget);
        expect(_button('Ghi nghỉ phép'), findsOneWidget);
      });

      testWidgets('from the middle on may be a departure, so both can be typed in, and an arrival goes in before the check', (
        tester,
      ) async {
        await _signInAs('admin');
        // Trung checked once, at 18:05: he may have forgotten to check in, or come in late.
        final server = _FakeServer(november: [_missing(2, '2026-11-18', '18:05')]);
        await openDay(tester, server, 'Thứ 4, 18/11');

        expect(_button('Sửa giờ vào'), findsOneWidget);
        expect(_button('Sửa giờ ra'), findsOneWidget);
        expect(_button('Ghi nghỉ phép'), findsOneWidget);

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0800');
        await _tap(tester, _button('Lưu'));

        expect(server.manual.single['logged_at'], '2026-11-18T08:00:00');
      });

      testWidgets('a day with two checks has both, early or late', (tester) async {
        await _signInAs('admin');
        // Dương's 3rd: 07:46 and 16:53.
        await openDay(tester, _FakeServer(), 'Thứ 3, 03/11');

        expect(_button('Sửa giờ vào'), findsOneWidget);
        expect(_button('Sửa giờ ra'), findsOneWidget);
      });
    });

    testWidgets('the names of the two buttons are not cut by "…" at 360 dp with the largest text (1.3)', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _narrowPhone, textScale: 1.3);
      await _tap(tester, find.text('Thứ 3, 03/11'));

      for (final label in ['Sửa giờ vào', 'Sửa giờ ra', 'Ghi nghỉ phép']) {
        final words = tester.renderObject<RenderParagraph>(
          find.descendant(of: _button(label), matching: find.text(label)),
        );
        expect(words.didExceedMaxLines, isFalse, reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    group('the forms are not pulled down, before or while they send (D106)', () {
      testWidgets('the form of a time', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer()..holdManual = Completer<void>();
        await openDay(tester, server, 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));

        // Before anything is sent.
        await tester.drag(_reasonLabel(), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsOneWidget);

        await tester.enterText(_formBoxes().first, '0745');
        await tester.tap(_button('Lưu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.widget<AzActionButton>(_button('Lưu')).busy, isTrue);

        // While the server is answering: not a pull, not the Back key, not a tap on the dim.
        await tester.drag(_reasonLabel(), const Offset(0, 500));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_reasonLabel(), findsOneWidget);
        await _pressBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(_reasonLabel(), findsOneWidget);
        await tester.tapAt(const Offset(195, 20));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_reasonLabel(), findsOneWidget);

        server.holdManual!.complete();
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsNothing);
        expect(server.manual, hasLength(1));
      });

      testWidgets('the form of leave', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer()..holdExcuse = Completer<void>();
        await openDay(tester, server, 'Thứ 3, 03/11');
        await _tap(tester, _button('Ghi nghỉ phép'));

        await tester.drag(_reasonLabel(), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsOneWidget);

        await tester.enterText(_formBoxes(), 'Di cong tac');
        await tester.tap(_button('Lưu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.drag(_reasonLabel(), const Offset(0, 500));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_reasonLabel(), findsOneWidget);
        await _pressBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(_reasonLabel(), findsOneWidget);

        server.holdExcuse!.complete();
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsNothing);
        expect(server.excuses.keys, ['1|2026-11-03']);
      });
    });

    group('what is said when a time is refused because of the morning after (D105)', () {
      // Dương worked the night of the 12th: in at 08:44 (late), out at 03:58 of the 13th.
      _FakeServer night() => _FakeServer(
        november: [
          _row(
            1,
            '2026-11-12',
            first: '08:44',
            last: '03:58',
            lastNextDay: true,
            late: 44,
            latePenalty: 'violation',
          ),
        ],
      );

      testWidgets('a time before the last check, of the morning after, is told the room there is', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = night();
        await openDay(tester, server, 'Thứ 5, 12/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0330');
        await _tap(tester, _button('Lưu'));

        expect(
          find.text('Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.'),
          findsOneWidget,
        );
        expect(server.manual, isEmpty);
      });

      testWidgets('so is every time from the hour the day starts, which is of the day itself: 04:30 and 23:00 alike', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = night();
        await openDay(tester, server, 'Thứ 5, 12/11');

        await _tap(tester, _button('Sửa giờ ra'));
        for (final typed in ['0430', '2300']) {
          await tester.enterText(_formBoxes().first, typed);
          await _tap(tester, _button('Lưu'));

          expect(
            find.text('Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.'),
            findsOneWidget,
            reason: typed,
          );
        }
        // Nothing was sent, and the sentence that named only the upper bound is gone.
        expect(server.manual, isEmpty);
        expect(find.text('Giờ ra phải trước 04:00 sáng hôm sau.'), findsNothing);
      });

      testWidgets('the numbers are the last check\'s and the policy\'s own hour', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = night()..boundary = 6;
        await openDay(tester, server, 'Thứ 5, 12/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0630');
        await _tap(tester, _button('Lưu'));

        expect(
          find.text('Giờ ra phải sau 03:58 và trước 06:00 sáng hôm sau.'),
          findsOneWidget,
        );
      });

      testWidgets('the last check of the day itself is told as it was: after it', (
        tester,
      ) async {
        await _signInAs('admin');
        // Dương's 3rd: out at 16:53 on the day itself.
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0430');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Giờ ra phải sau 16:53.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('a time that is later than the last check of the morning after is filed', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = night();
        await openDay(tester, server, 'Thứ 5, 12/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0359');
        await _tap(tester, _button('Lưu'));

        expect(server.manual.single['logged_at'], '2026-11-13T03:59:00');
      });
    });

    group('closing a form with something typed in asks "Bỏ thay đổi?" (D112)', () {
      Finder question() => find.text('Bỏ thay đổi?');

      // The answers are the last two buttons on screen: the question is the top route, and a
      // tablet's form has a "Huỷ" of its own under it.
      Finder goOn() => find.widgetWithText(AzActionButton, 'Huỷ').last;
      Finder discard() => find.byKey(discardChangesConfirmKey);

      testWidgets('the Back key, with a time typed in: "Huỷ" goes on with the form and what was typed, "Bỏ" closes it and sends nothing', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');

        await _pressBack(tester);

        expect(question(), findsOneWidget);
        expect(goOn(), findsOneWidget);
        expect(tester.widget<AzActionButton>(discard()).label, 'Bỏ');
        expect(tester.widget<AzActionButton>(discard()).kind, AzActionKind.danger);

        await tester.tap(goOn());
        await tester.pumpAndSettle();
        expect(question(), findsNothing);
        expect(_reasonLabel(), findsOneWidget);
        expect(tester.widget<TextField>(_formBoxes().first).controller!.text, '07:45');

        await _pressBack(tester);
        expect(question(), findsOneWidget);
        await tester.tap(discard());
        await tester.pumpAndSettle();

        expect(question(), findsNothing);
        expect(_reasonLabel(), findsNothing);
        expect(find.byType(DayDetail), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('a reason alone is something typed in', (tester) async {
        await _signInAs('admin');
        await openDay(tester, _FakeServer(), 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().last, 'Quen cham cong');

        await _pressBack(tester);

        expect(question(), findsOneWidget);
      });

      testWidgets('with nothing typed in, the Back key closes the form at once, and so does a tap outside', (
        tester,
      ) async {
        await _signInAs('admin');
        await openDay(tester, _FakeServer(), 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        expect(_reasonLabel(), findsOneWidget);

        await _pressBack(tester);
        expect(question(), findsNothing);
        expect(_reasonLabel(), findsNothing);

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.tapAt(const Offset(195, 20));
        await tester.pumpAndSettle();
        expect(question(), findsNothing);
        expect(_reasonLabel(), findsNothing);
      });

      testWidgets('the time the box started with, typed again, is not a change', (
        tester,
      ) async {
        await _signInAs('admin');
        await openDay(tester, _FakeServer(), 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await tester.enterText(_formBoxes().first, '0800');

        await _pressBack(tester);

        expect(question(), findsNothing);
        expect(_reasonLabel(), findsNothing);
      });

      testWidgets('a tap outside, with a time typed in, asks as the Back key does', (
        tester,
      ) async {
        await _signInAs('admin');
        await openDay(tester, _FakeServer(), 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');

        await tester.tapAt(const Offset(195, 20));
        await tester.pumpAndSettle();

        expect(question(), findsOneWidget);
        expect(_reasonLabel(), findsOneWidget);
      });

      testWidgets('the form of leave asks too, once a reason is typed', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');
        await _tap(tester, _button('Ghi nghỉ phép'));

        // Nothing typed: closed at once.
        await _pressBack(tester);
        expect(question(), findsNothing);
        expect(_reasonLabel(), findsNothing);

        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'Di cong tac');
        await _pressBack(tester);
        expect(question(), findsOneWidget);

        await tester.tap(discard());
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsNothing);
        expect(server.excuses, isEmpty);
      });

      testWidgets('while it is being sent nothing closes the form, and nothing is asked', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer()..holdManual = Completer<void>();
        await openDay(tester, server, 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await tester.tap(_button('Lưu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await _pressBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        // Asked here and not later: a tap outside, which follows, answers the question
        // and takes it off the screen.
        expect(question(), findsNothing, reason: 'Back asks nothing while the time is on its way');
        await tester.tapAt(const Offset(195, 20));
        await tester.pump(const Duration(milliseconds: 400));

        expect(question(), findsNothing);
        expect(_reasonLabel(), findsOneWidget);

        server.holdManual!.complete();
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsNothing);
        expect(question(), findsNothing);
      });

      testWidgets('and the form of leave, while it is being sent, is not closed or asked about either', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer()..holdExcuse = Completer<void>();
        await openDay(tester, server, 'Thứ 3, 03/11');
        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'Di cong tac');
        await tester.tap(_button('Lưu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await _pressBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(question(), findsNothing, reason: 'Back asks nothing while the leave is on its way');
        expect(_reasonLabel(), findsOneWidget);
        await tester.tapAt(const Offset(195, 20));
        await tester.pump(const Duration(milliseconds: 400));
        expect(question(), findsNothing);
        expect(_reasonLabel(), findsOneWidget);

        server.holdExcuse!.complete();
        await tester.pumpAndSettle();
        expect(_reasonLabel(), findsNothing);
        expect(question(), findsNothing);
        expect(server.excuses.keys, ['1|2026-11-03']);
      });

      testWidgets('on a tablet, "Huỷ" and the close button of the dialog ask too, and "Bỏ" closes both', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await _pump(tester, server, window: _tabletSideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'Di cong tac');

        await _tap(tester, find.widgetWithText(AzActionButton, 'Huỷ'));
        expect(question(), findsOneWidget);
        await tester.tap(goOn());
        await tester.pumpAndSettle();
        expect(question(), findsNothing);
        expect(find.byType(Dialog), findsOneWidget);
        expect(tester.widget<TextField>(_formBoxes()).controller!.text, 'Di cong tac');

        await _tap(tester, find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'));
        expect(question(), findsOneWidget);
        await tester.tap(discard());
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsNothing);
        expect(server.excuses, isEmpty);
      });

      testWidgets('and with nothing typed in, "Huỷ" closes the dialog at once', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        expect(find.byType(Dialog), findsOneWidget);

        await _tap(tester, find.widgetWithText(AzActionButton, 'Huỷ'));

        expect(question(), findsNothing);
        expect(find.byType(Dialog), findsNothing);
      });
    });

    group('a time after midnight in the box of a time (D94)', () {
      testWidgets('has the small "+1" of the lists, in the face of the digits, and no words', (
        tester,
      ) async {
        await _signInAs('admin');
        await openDay(tester, _FakeServer(), 'Thứ 3, 03/11');
        await _tap(tester, _button('Sửa giờ ra'));
        final box = find.byType(AzTextBox).first;

        await tester.enterText(_formBoxes().first, '0800');
        await tester.pumpAndSettle();
        expect(find.descendant(of: box, matching: find.byType(AzClock)), findsNothing);

        await tester.enterText(_formBoxes().first, '0358');
        await tester.pumpAndSettle();

        final clock = find.descendant(of: box, matching: find.byType(AzClock));
        expect(clock, findsOneWidget);
        expect(tester.widget<AzClock>(clock).nextDay, isTrue);
        final mark = find.descendant(of: clock, matching: find.text('+1'));
        expect(mark, findsOneWidget);
        // Smaller than the digits it follows, as the lists' mark is.
        expect(
          tester.widget<Text>(mark).style!.fontSize!,
          lessThan(AppType.field.fontSize!),
        );
        expect(_allText(tester), isNot(contains('hôm sau')));
      });
    });

    group('what the server would answer 500 to is refused before it is sent', () {
      testWidgets('a reason of leave longer than the column', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');
        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'a' * 256);
        await _tap(tester, _button('Lưu'));

        expect(find.text('Tối đa 255 ký tự.'), findsOneWidget);
        expect(server.excuses, isEmpty);
      });

      testWidgets('a note of a check longer than the column', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');
        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await tester.enterText(_formBoxes().last, 'a' * 256);
        await _tap(tester, _button('Lưu'));

        expect(find.text('Tối đa 255 ký tự.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('and one of exactly 255 is sent, with the marks of the language counted as one each', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');
        await _tap(tester, _button('Ghi nghỉ phép'));
        // U+1EC7, the letter in one piece: a letter with its marks is one character, as
        // the column counts it.
        final reason = String.fromCharCode(0x1ec7) * 255;
        await tester.enterText(_formBoxes(), reason);
        await _tap(tester, _button('Lưu'));

        expect(server.excuses, {
          '1|2026-11-03': {'reason': reason},
        });
      });
    });

    group('a form in a low window, and at 360 dp with the largest text (TRACKING 5.1, points 2 and 3)', () {
      testWidgets('in a phone held sideways with the keyboard up it scrolls and overflows nothing, and its button can be reached', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await _pump(tester, server, window: const Size(844, 390));
        await _tap(tester, find.text('Thứ 3, 03/11'));
        await _tap(tester, _button('Sửa giờ vào'));
        expect(_reasonLabel(), findsOneWidget);

        // The keyboard, 300 of the 390.
        tester.view.viewInsets = const FakeViewPadding(bottom: 600.0);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Two sheets are open, the day's and the form's over it, and each has the
        // keyboard's height under it: the form's body has 38 of the 390 to scroll in.
        expect(find.byType(AzSheetFrame), findsNWidgets(2));
        final body = find.descendant(
          of: find.byType(AzSheetFrame).last,
          matching: find.byType(SingleChildScrollView),
        );
        expect(tester.getSize(body.first).height, lessThan(60));

        await tester.enterText(_formBoxes().first, '0745');
        // The text box that was typed in shows its caret on the next frame, and scrolls
        // the body to do it: a button scrolled to before that frame is scrolled away from
        // again, and the tap lands on the sheet's padding.
        await tester.pumpAndSettle();
        await _tap(tester, _button('Lưu'));

        expect(tester.takeException(), isNull);
        expect(server.manual, [
          {'employee_id': 1, 'logged_at': '2026-11-03T07:45:00'},
        ]);
      });

      testWidgets('with the keyboard up in a phone held sideways, the key of the keyboard sends the time', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await _pump(tester, server, window: const Size(844, 390));
        await _tap(tester, find.text('Thứ 3, 03/11'));
        await _tap(tester, _button('Sửa giờ vào'));
        tester.view.viewInsets = const FakeViewPadding(bottom: 600.0);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();

        // With so little room the button is scrolled out of sight, and the key that is
        // already under the finger is the way to send.
        await tester.enterText(_formBoxes().first, '0745');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(server.manual, [
          {'employee_id': 1, 'logged_at': '2026-11-03T07:45:00'},
        ]);
      });

      // The office tablet on its side is 601 dp high and its keyboard, with the row of tools
      // above the letters, takes about 320 of them (427 of 800 pixels, measured on the
      // emulator's keyboard): a dialog is left about 190 dp after the 32 clear above and
      // below it. A header and a footer that both stayed put left the box of the form of
      // leave 15 dp, and it was not on screen at all (the shots of S5, 2026-11-26).
      testWidgets('on the office tablet on its side with the keyboard up, the dialog of leave shows its box, and its button', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await _pump(tester, server, window: _a9Sideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        expect(find.byType(Dialog), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 640.0);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        await tester.enterText(_formBoxes(), 'Di cong tac');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final scroll = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(SingleChildScrollView),
        );
        final room = tester.getRect(scroll.first);
        final box = tester.getRect(_formBoxes());
        expect(box.top, greaterThanOrEqualTo(room.top), reason: 'the box is not above the top of what shows');
        expect(box.bottom, lessThanOrEqualTo(room.bottom), reason: 'the box is not under the bottom of what shows');
        // The footer is outside the part that scrolls, and above the keyboard.
        final save = tester.getRect(_button('Lưu'));
        expect(save.bottom, lessThanOrEqualTo(601 - 320));
        expect(save.top, greaterThanOrEqualTo(room.bottom));

        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();
        expect(server.excuses.values.single, {'reason': 'Di cong tac'});
      });

      testWidgets('and the dialog of a time shows its label and the box that was typed in, whole, with the keyboard of the numbers up', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await _pump(tester, server, window: _a9Sideways, rail: true);
        await _tap(tester, _button('Sửa giờ vào'));

        // The keyboard of the numbers, 276 of the 601, and the 24 of the status bar: the
        // 235 dp that the emulator's dialog had, and the 60 dp for the boxes that a header
        // staying at the top left.
        tester.view.padding = const FakeViewPadding(top: 48.0);
        addTearDown(tester.view.resetPadding);
        tester.view.viewInsets = const FakeViewPadding(bottom: 552.0);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        await tester.enterText(_formBoxes().first, '0745');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final room = tester.getRect(
          find.descendant(of: find.byType(Dialog), matching: find.byType(SingleChildScrollView)).first,
        );
        final box = tester.getRect(_formBoxes().first);
        final label = tester.getRect(
          find.descendant(of: find.byType(Dialog), matching: find.textContaining('Giờ vào')),
        );
        expect(label.top, greaterThanOrEqualTo(room.top), reason: 'the label is not on screen');
        expect(box.bottom, lessThanOrEqualTo(room.bottom), reason: 'the box is cut');
        expect(tester.getRect(_button('Lưu')).top, greaterThanOrEqualTo(room.bottom));
      });

      // What Flutter does to show the caret when the keyboard rises is looked up while the
      // dialog is still the size it was (it follows the keyboard a moment behind), and
      // nothing looks again: the form opened with its box under the fold (the shots of S5,
      // 2026-11-27: the header of the dialog and an empty strip under it). The form looks
      // again a moment after the last change of the window.
      Rect dialogRoom(WidgetTester tester) => tester.getRect(
        find.descendant(of: find.byType(Dialog), matching: find.byType(SingleChildScrollView)).first,
      );

      Future<void> keyboardUp(WidgetTester tester, double dp) async {
        tester.view.padding = const FakeViewPadding(top: 48.0);
        addTearDown(tester.view.resetPadding);
        tester.view.viewInsets = FakeViewPadding(bottom: dp * 2);
        addTearDown(tester.view.resetViewInsets);
        // A frame with the new window; the dialog, which follows it a moment behind, has
        // its new size 100 ms after it; and the box with the focus is looked for 250 ms
        // after the last change. (One pump of 500 ms would let that timer go off before
        // the frame that lays the dialog out again.)
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      }

      testWidgets('the form of leave opens with its box in view when the keyboard is up, before anything is typed', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        await keyboardUp(tester, 320);

        final room = dialogRoom(tester);
        final box = tester.getRect(_formBoxes());
        expect(box.top, greaterThanOrEqualTo(room.top), reason: 'the box is above what shows');
        expect(box.bottom, lessThanOrEqualTo(room.bottom), reason: 'the box is under the fold');
      });

      testWidgets('and when the frame that shows the keyboard comes late, the box is brought into view as the dialog shrinks (D118)', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));

        tester.view.padding = const FakeViewPadding(top: 48.0);
        addTearDown(tester.view.resetPadding);
        tester.view.viewInsets = const FakeViewPadding(bottom: 640.0);
        addTearDown(tester.view.resetViewInsets);
        // A late frame: 500 ms go by before the frame that has the new window, so the form's
        // timer (250 ms after the last change) goes off before the dialog has begun to follow
        // the keyboard, and finds the box in view. The dialog then shrinks a step for each
        // frame, and has to bring the box in by itself (the emulator's frames were that slow:
        // the shot of "Sửa giờ ra" on a9-landscape had its box under the fold five seconds
        // after the form opened, 2026-11-27).
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        final room = dialogRoom(tester);
        final box = tester.getRect(_formBoxes());
        expect(box.top, greaterThanOrEqualTo(room.top), reason: 'the box is above what shows');
        expect(box.bottom, lessThanOrEqualTo(room.bottom), reason: 'the box is under the fold');
      });

      testWidgets('and a form that was scrolled to its header by hand is not pulled back to the box (D118)', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        await keyboardUp(tester, 320);
        // The keyboard is up and the header has scrolled out of sight, which is where the box
        // is brought to.
        final title = find.descendant(of: find.byType(Dialog), matching: find.text('Ghi nghỉ phép'));
        expect(tester.getRect(title).top, lessThan(dialogRoom(tester).top));

        await tester.drag(
          find.descendant(of: find.byType(Dialog), matching: find.byType(SingleChildScrollView)).first,
          const Offset(0, 400),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getRect(title).top,
          greaterThanOrEqualTo(dialogRoom(tester).top),
          reason: 'the header was scrolled to and stays',
        );
      });

      testWidgets('the sheet of a short phone brings the whole box that has the focus into view, with its label, when the keyboard is up', (
        tester,
      ) async {
        await _signInAs('admin');
        // 640 dp tall with a keyboard of 276: the part of the sheet that scrolls has about
        // 165, which is room for the box and its label (a phone held sideways has 39, and
        // cannot show both).
        await _pump(tester, _FakeServer(), window: const Size(411, 640));
        await _tap(tester, find.text('Thứ 3, 03/11'));
        await _tap(tester, _button('Ghi nghỉ phép'));
        await keyboardUp(tester, 276);

        // What Flutter does by itself for the caret (it is looked for again when the keyboard
        // comes up) leaves the lower half of the box out of the part that scrolls; the form
        // brings the whole box in, with its label, to the foot of what shows.
        final room = tester.getRect(
          find.ancestor(of: _formBoxes(), matching: find.byType(SingleChildScrollView)).first,
        );
        final box = tester.getRect(find.ancestor(of: _formBoxes(), matching: find.byType(AzTextBox)).first);
        expect(room.height, greaterThan(box.height), reason: 'the part that scrolls has room for the box: room $room, box $box');
        expect(box.bottom, lessThanOrEqualTo(room.bottom + 0.5), reason: 'the box is cut at its foot: room $room, box $box');
        expect(box.top, greaterThanOrEqualTo(room.top - 0.5), reason: 'the label is above what shows: room $room, box $box');
        expect(room.bottom, lessThanOrEqualTo(640.0 - 276.0), reason: 'what shows ends above the keyboard');
      });

      testWidgets('the sheet of a phone that is turned on its side with a form open brings the box that has the focus back into view (nothing rose: no keyboard)', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: const Size(411, 800));
        await _tap(tester, find.text('Thứ 3, 03/11'));
        await _tap(tester, _button('Ghi nghỉ phép'));
        Rect room() => tester.getRect(
          find.ancestor(of: _formBoxes(), matching: find.byType(SingleChildScrollView)).first,
        );
        Rect box() => tester.getRect(find.ancestor(of: _formBoxes(), matching: find.byType(AzTextBox)).first);
        expect(box().bottom, lessThanOrEqualTo(room().bottom + 0.5), reason: 'the box is in view before the turn');

        // The window is a fifth as tall (a phone in a split screen), and the part of the sheet
        // that scrolls, 118 dp now, shrinks under the box, which starts 84 down it. Flutter
        // looks for the caret again only when the keyboard rises, and it did not: what brings
        // the box back is the form's own look, a moment after the change.
        tester.view.physicalSize = const Size(914, 170) * 2;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(room().height, greaterThan(box().height), reason: 'the part that scrolls has room for the box: room ${room()}, box ${box()}');
        expect(box().bottom, lessThanOrEqualTo(room().bottom + 0.5), reason: 'the box is under the fold after the turn: room ${room()}, box ${box()}');
        expect(box().top, greaterThanOrEqualTo(room().top - 0.5), reason: 'the label is above what shows: room ${room()}, box ${box()}');
      });

      testWidgets('and the sentence under a box that was refused is brought in with the box', (tester) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
        await _tap(tester, _button('Sửa giờ vào'));
        await keyboardUp(tester, 276);

        // The box starts at 08:00, the hour the day starts, and Dương's first check is
        // 07:46: refused, with the sentence under the box.
        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        final sentence = find.textContaining('Giờ vào phải trước');
        expect(sentence, findsOneWidget);
        final room = dialogRoom(tester);
        final said = tester.getRect(sentence);
        expect(said.top, greaterThanOrEqualTo(room.top));
        expect(said.bottom, lessThanOrEqualTo(room.bottom), reason: 'the sentence is under the fold');
      });

      testWidgets('and so is the sentence under the reason of leave that was left empty', (tester) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
        await _tap(tester, _button('Ghi nghỉ phép'));
        await keyboardUp(tester, 320);

        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        final sentence = find.text('Nhập lý do.');
        expect(sentence, findsOneWidget);
        final room = dialogRoom(tester);
        final said = tester.getRect(sentence);
        expect(said.top, greaterThanOrEqualTo(room.top));
        expect(said.bottom, lessThanOrEqualTo(room.bottom), reason: 'the sentence is under the fold');
      });

      testWidgets('and the sentence in which the server refuses, which is under both boxes', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer()
          ..manualStatus = 403
          ..manualBody = {
            'ok': false,
            'error': 'you cannot record your own attendance',
          };
        await _pump(tester, server, window: _a9Sideways, rail: true);
        await _tap(tester, _button('Sửa giờ vào'));
        await keyboardUp(tester, 276);
        await tester.enterText(_formBoxes().first, '0745');
        await tester.pumpAndSettle();

        await tester.tap(_button('Lưu'));
        await tester.pumpAndSettle();

        final sentence = find.text('Bạn không thể tự chấm công cho mình.');
        expect(sentence, findsOneWidget);
        final room = dialogRoom(tester);
        final said = tester.getRect(sentence);
        expect(said.top, greaterThanOrEqualTo(room.top));
        expect(said.bottom, lessThanOrEqualTo(room.bottom), reason: 'the sentence is under the fold');
      });

      testWidgets('the form of a time with the longest refusal it has cuts nothing at 360 dp with the text at 1.3', (
        tester,
      ) async {
        await _signInAs('admin');
        // Dương worked the night of the 12th: in at 08:44, out at 03:58 of the 13th.
        final server = _FakeServer(
          november: [
            _row(
              1,
              '2026-11-12',
              first: '08:44',
              last: '03:58',
              lastNextDay: true,
              late: 44,
              latePenalty: 'violation',
            ),
          ],
        );
        await _pump(tester, server, window: _narrowPhone, textScale: 1.3);
        await _tap(tester, find.text('Thứ 5, 12/11'));
        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '2300');
        await _tap(tester, _button('Lưu'));

        expect(
          find.text('Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.'),
          findsOneWidget,
        );
        final form = find.ancestor(
          of: _reasonLabel(),
          matching: find.byType(AzSheetFrame),
        );
        _expectNothingCut(tester, form);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the form of leave, with its error and the two lines that say whose day it is, cuts nothing either', (
        tester,
      ) async {
        await _signInAs('admin');
        await _pump(tester, _FakeServer(), window: _narrowPhone, textScale: 1.3);
        await _tap(tester, find.text('Thứ 3, 03/11'));
        await _tap(tester, _button('Ghi nghỉ phép'));
        await _tap(tester, _button('Lưu'));

        expect(find.text('Nhập lý do.'), findsOneWidget);
        // Who and which day are two lines, and not one joined by a dot (3.2.4).
        expect(find.text('Trần Quang Dương'), findsWidgets);
        expect(find.text('Thứ 3, 03/11/2026'), findsWidgets);
        expect(find.textContaining('Trần Quang Dương ·'), findsNothing);
        final form = find.ancestor(
          of: find.text('Nhập lý do.'),
          matching: find.byType(AzSheetFrame),
        );
        _expectNothingCut(tester, form);
      });
    });

    group('writing leave', () {
      testWidgets('asks for the reason, and does not send without one', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');

        await _tap(tester, _button('Ghi nghỉ phép'));
        expect(_reasonLabel(), findsOneWidget);

        await _tap(tester, _button('Lưu'));

        expect(find.text('Nhập lý do.'), findsOneWidget);
        expect(server.excuses, isEmpty);
      });

      testWidgets('sends the reason for that person and that day, and the day leaves the list', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');

        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'Di cong tac');
        await _tap(tester, _button('Lưu'));

        expect(server.excuses, {
          '1|2026-11-03': {'reason': 'Di cong tac'},
        });
        // The month was read again, its grid too, since a score can change with a day
        // that was changed: the day is gone, Dương has two, and the sheet that showed it
        // has closed with it.
        expect(server.count('GET /timesheets/violations'), 2);
        expect(server.count('GET /reports/monthly'), 2);
        expect(find.byType(DayDetail), findsNothing);
        expect(find.text('Thứ 3, 03/11'), findsNothing);
        // What is left is a day with nobody there and a day with one check.
        expect(find.text('1 vắng · 1 thiếu'), findsOneWidget);
        expect(find.text('3 vi phạm'), findsNothing);
      });

      testWidgets('tells why when the server refuses, and stays open', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');
        // The server says no, as it does for a day that has no row.
        final refusing = MockClient((request) async {
          if (request.url.path.endsWith('/excuse')) {
            return _json({
              'ok': false,
              'error': 'no timesheet for that employee and date',
            }, status: 404);
          }
          return server.handle(request);
        });
        ApiClient.instance.httpClient = refusing;

        await _tap(tester, _button('Ghi nghỉ phép'));
        await tester.enterText(_formBoxes(), 'Di cong tac');
        await _tap(tester, _button('Lưu'));

        expect(
          find.text('Không có bảng công của nhân viên này vào ngày đó.'),
          findsOneWidget,
        );
        // Still the form, and the day is still where it was.
        expect(_reasonLabel(), findsOneWidget);
        expect(server.count('GET /timesheets/violations'), 1);
      });
    });

    group('typing in a time', () {
      testWidgets('starts the box with the hour the day starts, read from the policy', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));

        expect(server.log, contains('GET /policies?employee_id=1&on=2026-11-06'));
        expect(find.textContaining('Giờ vào'), findsWidgets);
        expect(
          tester.widget<TextField>(_formBoxes().first).controller!.text,
          '08:00',
        );
      });

      testWidgets('files the check for that person at that minute, with the note it was typed with', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await tester.enterText(_formBoxes().last, 'Quen cham cong');
        await _tap(tester, _button('Lưu'));

        expect(server.manual, [
          {
            'employee_id': 1,
            'logged_at': '2026-11-06T07:45:00',
            'note': 'Quen cham cong',
          },
        ]);
        // The month was read again.
        expect(server.count('GET /timesheets/violations'), 2);
        expect(tester.takeException(), isNull);
      });

      testWidgets('sends no note when no reason is typed, and does not write one itself (D105)', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await _tap(tester, _button('Lưu'));

        // Not "Sửa giờ vào" either: the day already says that the check was typed in, by
        // its machine, and who typed it.
        expect(server.manual, [
          {'employee_id': 1, 'logged_at': '2026-11-06T07:45:00'},
        ]);
        expect(server.count('GET /timesheets/violations'), 2);
      });

      testWidgets('a reason of spaces is no reason', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await tester.enterText(_formBoxes().last, '    ');
        await _tap(tester, _button('Lưu'));

        expect(server.manual.single.containsKey('note'), isFalse);
      });

      testWidgets('files a departure at its minute', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 4, 18/11');

        await _tap(tester, _button('Sửa giờ ra'));
        expect(
          tester.widget<TextField>(_formBoxes().first).controller!.text,
          '17:30',
        );
        await tester.enterText(_formBoxes().first, '1730');
        await _tap(tester, _button('Lưu'));

        expect(server.manual.single['logged_at'], '2026-11-18T17:30:00');
        expect(server.manual.single.containsKey('note'), isFalse);
      });

      testWidgets('files a time before the hour a day starts on the morning after, and shows the "+1"', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 4, 18/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0358');
        await tester.pumpAndSettle();
        expect(find.text('+1'), findsOneWidget);

        await _tap(tester, _button('Lưu'));

        expect(server.manual.single['logged_at'], '2026-11-19T03:58:00');
      });

      testWidgets('follows the hour the policy starts a day at', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer()..boundary = 6;
        await openDay(tester, server, 'Thứ 4, 18/11');

        await _tap(tester, _button('Sửa giờ ra'));
        // 05:30 is the morning after for a day that starts at 06:00, and the day's own
        // for one that starts at 04:00.
        await tester.enterText(_formBoxes().first, '0530');
        await tester.pumpAndSettle();
        expect(find.text('+1'), findsOneWidget);
        await tester.enterText(_formBoxes().first, '0630');
        await tester.pumpAndSettle();
        expect(find.text('+1'), findsNothing);
      });

      testWidgets('refuses an arrival that is not earlier than the first check, before sending', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 3, 03/11');

        await _tap(tester, _button('Sửa giờ vào'));
        // 08:00 is later than 07:46, the first check.
        await tester.enterText(_formBoxes().first, '0800');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Giờ vào phải trước 07:46.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('refuses a departure that is not later than the last check', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 4, 18/11');

        await _tap(tester, _button('Sửa giờ ra'));
        await tester.enterText(_formBoxes().first, '0730');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Giờ ra phải sau 07:49.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('refuses what is not a time', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '25');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Giờ không hợp lệ.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('refuses a time that has not come', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer(november: [_absent(2, '2026-11-26')]);
        await _pump(tester, server);
        // The only person, so the first and open: no line to tap before the day.
        await _tap(tester, find.text('Thứ 5, 26/11'));

        await _tap(tester, _button('Sửa giờ vào'));
        // It is half past nine.
        await tester.enterText(_formBoxes().first, '1000');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Giờ này chưa tới.'), findsOneWidget);
        expect(server.manual, isEmpty);
      });

      testWidgets('tells why the server refuses, and stays open', (tester) async {
        await _signInAs('admin');
        final server = _FakeServer()
          ..manualStatus = 403
          ..manualBody = {
            'ok': false,
            'error': 'you cannot record your own attendance',
          };
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await _tap(tester, _button('Lưu'));

        expect(find.text('Bạn không thể tự chấm công cho mình.'), findsOneWidget);
        expect(server.count('GET /timesheets/violations'), 1);
      });

      testWidgets('tells a check that was absorbed, which is an answer and not an error', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer()
          ..manualBody = {
            'ok': true,
            'data': {
              'recorded': false,
              'reason': 'a check already exists within 60 seconds of that time',
            },
          };
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await _tap(tester, _button('Lưu'));

        expect(
          find.text('Đã có lượt chấm công khác trong vòng 60 giây quanh giờ đó.'),
          findsOneWidget,
        );
        expect(server.count('GET /timesheets/violations'), 1);
      });

      testWidgets('does not close the sheet of the day when the day is still a violation after it', (
        tester,
      ) async {
        await _signInAs('admin');
        final server = _FakeServer();
        await openDay(tester, server, 'Thứ 6, 06/11');

        await _tap(tester, _button('Sửa giờ vào'));
        await tester.enterText(_formBoxes().first, '0745');
        await _tap(tester, _button('Lưu'));

        // The month, as the server still has it, still has the day: it is the sheet's
        // day and it stays.
        expect(find.byType(DayDetail), findsOneWidget);
        expect(_button('Sửa giờ vào'), findsOneWidget);
      });
    });

    testWidgets('on a tablet the forms are dialogs, and the column beside the list follows the change', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);

      await _tap(tester, _button('Ghi nghỉ phép'));
      // A dialog has a header with the title and a button that closes it.
      expect(find.byType(Dialog), findsOneWidget);
      await tester.enterText(_formBoxes().last, 'Di cong tac');
      await _tap(tester, _button('Lưu'));

      expect(find.byType(Dialog), findsNothing);
      expect(server.excuses.keys, ['1|2026-11-03']);
      // Dương's first day is gone and the column is on the next one.
      expect(find.text('Thứ 3, 03/11'), findsNothing);
      expect(find.text('Thứ 6, 06/11'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the sheet of a day says what the grid scores the day at (D100)', () {
    testWidgets('"Nửa ngày công" for a day of half a day, as the day list\'s panel says it', (
      tester,
    ) async {
      final server = _FakeServer(credits: {'3|2026-11-09': '0.5'});
      await _pump(tester, server);

      await _tap(tester, find.text('Lê Bảo Minh'));
      await _tap(tester, find.text('Thứ 2, 09/11'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Nửa ngày công'), findsOneWidget);
      // It is the grid that was asked for, once, by the day list.
      expect(server.count('GET /reports/monthly'), 1);
    });

    testWidgets('and nothing of the kind for a day scored in full', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Lê Bảo Minh'));
      await _tap(tester, find.text('Thứ 2, 09/11'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Nửa ngày công'), findsNothing);
    });

    testWidgets('the sheet of the office tablet held upright says it too', (
      tester,
    ) async {
      final server = _FakeServer(credits: {'1|2026-11-03': '0.5'});
      await _pump(tester, server, window: _a9Upright);

      await _tap(tester, find.text('Thứ 3, 03/11'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Nửa ngày công'), findsOneWidget);
    });

    testWidgets('a sheet that is open follows the grid when a change was made, and keeps the label', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer(credits: {'1|2026-11-18': '0.5'});
      await _pump(tester, server);
      await _tap(tester, find.text('Thứ 4, 18/11'));
      expect(find.text('Nửa ngày công'), findsOneWidget);

      // A departure is typed in, and the day is still a violation: the sheet stays, with
      // the score the new grid gives it. (The day has one check, at 07:49, which is its
      // arrival: only the departure can be typed in, D111.)
      server.credits['1|2026-11-18'] = '1';
      await _tap(tester, _button('Sửa giờ ra'));
      await tester.enterText(_formBoxes().first, '1730');
      await _tap(tester, _button('Lưu'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.text('Nửa ngày công'), findsNothing);
      expect(server.count('GET /reports/monthly'), 2);
    });
  });

  group('the photograph of a check', () {
    testWidgets('opens large when it is tapped, with what the check is called over it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      final tile = find
          .ancestor(
            of: find.byType(AuthImage),
            matching: find.byType(GestureDetector),
          )
          .first;
      await tester.tap(tile);
      await tester.pumpAndSettle();

      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      // The page under the picture is still drawn (the viewer does not cover it), and its
      // line for the check says "Vào · 07:46:12": the title is the one inside the viewer.
      expect(
        find.descendant(
          of: find.byType(CheckPhotoViewer),
          matching: find.textContaining('Vào · 07:46', findRichText: true),
        ),
        findsOneWidget,
      );
      // The test's network gives no picture: the sentence stands where it would be.
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Không tải được ảnh.'), findsOneWidget);

      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsNothing);
    });

    /// What was asked of the server so far, which closing a picture must not add to.
    Map<String, int> reads(_FakeServer server) => {
      for (final prefix in [
        'GET /timesheets/violations',
        'GET /reports/monthly',
        'GET /checks?',
      ])
        prefix: server.count(prefix),
    };

    testWidgets('closing it asks the server for nothing: the month and the checks are not read again (column of a tablet)', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);
      final before = reads(server);

      await tester.tap(
        find
            .ancestor(
              of: find.byType(AuthImage),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsNothing);

      expect(reads(server), before);
    });

    testWidgets('closing it asks the server for nothing from the sheet of a phone either', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Thứ 3, 03/11'));
      expect(find.byType(DayDetail), findsOneWidget);
      final before = reads(server);

      await tester.tap(
        find
            .ancestor(
              of: find.byType(AuthImage),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckPhotoViewer), findsNothing);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(reads(server), before);
    });

    testWidgets('the tile of a check that kept no picture (one typed in by HR is such a check) shows none and does not open one', (
      tester,
    ) async {
      // Diệu's 12th has one check, typed in, with no picture kept.
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));
      await _tap(tester, find.text('Thứ 5, 12/11'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.byType(AzFaceTile), findsWidgets);
      expect(find.byType(AuthImage), findsNothing);
      // Nothing to tap opens a picture.
      await tester.tap(find.byType(AzFaceTile).first);
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsNothing);
    });
  });

  group('a change made to a day is news to the other half', () {
    testWidgets('the day list reads again when it is shown after leave was written here', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Thứ 3, 03/11'));
      await _tap(tester, _button('Ghi nghỉ phép'));
      await tester.enterText(_formBoxes(), 'Di cong tac');
      await _tap(tester, _button('Lưu'));
      final before = server.count('GET /reports/monthly');

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();

      // The day list had been opened before the violations, so it was out of sight when
      // the change was made and is read as it comes back.
      expect(server.count('GET /reports/monthly'), before + 1);
    });
  });

  group('TRACKING 5.1, point 1: the status bar (D75, D76)', () {
    testWidgets('has dark glyphs on the half, light ones over the black page of a picture, and dark ones again when it is closed', (
      tester,
    ) async {
      await _signInAs('admin');
      _showStatusBar(tester);
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      expect(_styleAtStatusBar(tester)?.statusBarIconBrightness, Brightness.dark);

      await tester.tap(
        find
            .ancestor(
              of: find.byType(AuthImage),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      expect(_styleAtStatusBar(tester)?.statusBarIconBrightness, Brightness.light);

      await tester.tap(_closeViewer());
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsNothing);
      expect(_styleAtStatusBar(tester)?.statusBarIconBrightness, Brightness.dark);
      expect(_styleAtStatusBar(tester)?.statusBarColor, Colors.transparent);
    });

    testWidgets('keeps them dark under a sheet and under a form, which cover the page and not its status bar', (
      tester,
    ) async {
      await _signInAs('admin');
      _showStatusBar(tester);
      await _pump(tester, _FakeServer());
      await _tap(tester, find.text('Thứ 3, 03/11'));
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_styleAtStatusBar(tester)?.statusBarIconBrightness, Brightness.dark);

      await _tap(tester, _button('Ghi nghỉ phép'));
      expect(_reasonLabel(), findsOneWidget);
      expect(_styleAtStatusBar(tester)?.statusBarIconBrightness, Brightness.dark);
    });
  });

  group('TRACKING 5.1, point 3: 360 dp with the text at 1.3, on the half itself', () {
    // Dương with twelve days of one check: "12 ngày thiếu giờ ra" is the longest total there
    // can be (measured with the font: the pill is 166 dp, and the head of a card leaves 76
    // of its 298 for the name, which the longest word of a name, "Khương", fits at 69).
    _FakeServer twelveMissing() => _FakeServer(
      november: [
        for (var d = 2; d <= 13; d++)
          _missing(1, '2026-11-${d.toString().padLeft(2, '0')}', '08:02'),
        _absent(2, '2026-11-04'),
      ],
    );

    testWidgets('the card of a person with the longest total and a long name cuts nothing, and no word of the name is broken', (
      tester,
    ) async {
      await _pump(tester, twelveMissing(), window: _narrowPhone, textScale: 1.3);
      await _tapChip(tester, 'Thiếu lượt chấm công');

      expect(find.text('12 ngày thiếu giờ ra'), findsOneWidget);
      _expectNothingCut(tester, find.byType(AzCard));

      // Every word of the name fits the room the name has.
      final room = tester.getSize(find.text('Trần Quang Dương')).width;
      for (final word in 'Trần Quang Dương'.split(' ')) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: AppType.bodyStrong),
          textDirection: TextDirection.ltr,
          textScaler: const TextScaler.linear(1.3),
        )..layout();
        expect(painter.width, lessThanOrEqualTo(room + 0.5), reason: word);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the days in an open card, with their tags and times, cut nothing', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _narrowPhone, textScale: 1.3);

      // Dương's three days are open: a day of leaving early, nobody there, one check.
      expect(find.text('Về sớm 37 phút'), findsOneWidget);
      _expectNothingCut(tester, find.byType(AzCard));
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));
      _expectNothingCut(tester, find.byType(AzCard));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the sheet of a day, with its three buttons and its checks, cuts nothing', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _narrowPhone, textScale: 1.3);
      await _tap(tester, find.text('Thứ 3, 03/11'));

      _expectNothingCut(tester, find.byType(DayDetail));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the chips and the month cut nothing', (tester) async {
      await _pump(tester, _FakeServer(), window: _narrowPhone, textScale: 1.3);

      _expectNothingCut(tester, find.byType(AzMonthBar));
      for (final label in ['Tất cả', 'Đi trễ', 'Về sớm', 'Vắng', 'Thiếu lượt chấm công']) {
        _expectNothingCut(tester, _chip(label));
      }
    });
  });

  group('TRACKING 5.1, point 4: cards', () {
    testWidgets('each person of the phone\'s list is on an AzCard, which draws its border over what is in it, so that it is whole at the four corners (D78)', (
      tester,
    ) async {
      await _pump(tester, _FakeServer());

      for (final name in [
        'Trần Quang Dương',
        'Phạm Thành Trung',
        'Lê Bảo Minh',
        'Hà Thị Ngọc Diệu',
      ]) {
        final card = find.ancestor(of: find.text(name), matching: find.byType(AzCard));
        expect(card, findsOneWidget, reason: name);
        final box = tester.widget<Container>(
          find.descendant(of: card, matching: find.byType(Container)).first,
        );
        expect(
          (box.foregroundDecoration! as BoxDecoration).border,
          isNotNull,
          reason: '$name: the hairline is in front of the content',
        );
        expect(box.clipBehavior, Clip.antiAlias, reason: '$name: a row with a colour of its own is cut to the corners');
      }
    });

    testWidgets('the list and the column of a tablet are AzCards too', (tester) async {
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);

      expect(
        find.ancestor(of: find.text('Phạm Thành Trung'), matching: find.byType(AzCard)),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: find.text('Nhóm AZ · Tháng 11/2026'), matching: find.byType(AzCard)),
        findsOneWidget,
      );
    });
  });

  group('TRACKING 5.1, points 6 and 7: when it reads again, and which day is today', () {
    Widget app({required bool shown}) => MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        backgroundColor: AppPalette.page,
        body: TickerMode(
          enabled: shown,
          child: AdminHistoryPage(clock: () => _now),
        ),
      ),
    );

    /// The page on its "Vi phạm" half, inside a tab that can be hidden.
    Future<void> open(WidgetTester tester, _FakeServer server) async {
      ApiClient.instance.httpClient = MockClient(server.handle);
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(shown: true));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Vi phạm'));
      await tester.pumpAndSettle();
    }

    int violations(_FakeServer server) => server.count('GET /timesheets/violations');
    int grids(_FakeServer server) => server.count('GET /reports/monthly');

    testWidgets('a tab that comes back reads the month and its grid again, and nothing flashes', (
      tester,
    ) async {
      final server = _FakeServer();
      await open(tester, server);
      expect([violations(server), grids(server)], [1, 1]);

      await tester.pumpWidget(app(shown: false));
      await tester.pumpAndSettle();
      expect([violations(server), grids(server)], [1, 1]);
      await tester.pumpWidget(app(shown: true));
      await tester.pumpAndSettle();

      // The grid has the server's day in it (D54): it is read again with the month, and
      // not taken from what the day list read when the page opened.
      expect([violations(server), grids(server)], [2, 2]);
      expect(find.text('Trần Quang Dương'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
    });

    testWidgets('an app that comes back from the background does the same', (tester) async {
      final server = _FakeServer();
      await open(tester, server);

      await _backgroundAndBack(tester);

      expect([violations(server), grids(server)], [2, 2]);
    });

    testWidgets('and the checks of the day in the sheet are read again with the month', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await open(tester, server);
      await _tap(tester, find.text('Thứ 3, 03/11'));
      expect(find.byType(DayDetail), findsOneWidget);
      final before = server.count('GET /checks?');
      expect(before, greaterThan(0));

      await _backgroundAndBack(tester);

      // The sheet is still open and follows the month it has read again, and what it
      // shows of the checks (the photographs, the places) is what the server has now.
      expect(find.byType(DayDetail), findsOneWidget);
      expect(server.count('GET /checks?'), before + 1);
    });

    testWidgets('and the checks of the day in the column of a tablet are read again with it', (
      tester,
    ) async {
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);
      expect(find.byType(DayDetail), findsOneWidget);
      final before = server.count('GET /checks?');
      expect(before, greaterThan(0));

      await _backgroundAndBack(tester);

      expect(find.byType(DayDetail), findsOneWidget);
      expect(server.count('GET /checks?'), before + 1);
    });

    testWidgets('a page that covers the screen, when it closes, does the same', (tester) async {
      final server = _FakeServer();
      await open(tester, server);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);

      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Center(child: Text('Trang che kín màn'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trang che kín màn'), findsOneWidget);
      // While it is on top the page under it asks for nothing.
      expect([violations(server), grids(server)], [1, 1]);

      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.text('Trang che kín màn'), findsNothing);
      expect([violations(server), grids(server)], [2, 2]);
    });

    testWidgets('a page that does not cover the screen (the large picture, a sheet, a form) does not', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await open(tester, server);
      await _tap(tester, find.text('Thứ 3, 03/11'));
      await _tap(tester, _button('Ghi nghỉ phép'));
      await _pressBack(tester);
      await _pressBack(tester);

      expect([violations(server), grids(server)], [1, 1]);
    });

    testWidgets('an app left open over the end of the month, when it comes back, opens the new month', (
      tester,
    ) async {
      final server = _FakeServer()..today = '2026-11-30';
      await open(tester, server);
      expect(find.text('Tháng 11/2026'), findsOneWidget);

      // The night goes by, and the server's day is the 1st of December.
      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 12/2026'), findsOneWidget);
      expect(find.text('Không có vi phạm'), findsOneWidget);
      // No month after the server's day to go on to.
      expect(tester.widget<AzMonthBar>(find.byType(AzMonthBar)).onNext, isNull);
    });

    testWidgets('and a person who stepped back to an earlier month stays on it', (
      tester,
    ) async {
      final server = _FakeServer();
      await open(tester, server);
      await tester.tap(
        find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tháng trước'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tháng 10/2026'), findsOneWidget);

      server.today = '2026-12-01';
      await _backgroundAndBack(tester);

      expect(find.text('Tháng 10/2026'), findsOneWidget);
    });

    testWidgets('the half behind the other one reads nothing while it is out of sight, and once when it is back', (
      tester,
    ) async {
      final server = _FakeServer();
      await open(tester, server);
      // The day list is the half behind. It read its grid once, when the page opened.
      expect(grids(server), 1);

      await _backgroundAndBack(tester);
      // The half on screen read the grid again; the list of days waited.
      expect(grids(server), 2);

      await tester.tap(find.widgetWithText(InkWell, 'Lịch sử'));
      await tester.pumpAndSettle();
      expect(grids(server), 3);
    });
  });

  group('TRACKING 5.1, point 10: turning the HR tablet, 601 across and 1007', () {
    Future<void> turn(WidgetTester tester, Size to) async {
      tester.view.physicalSize = to * 2;
      await tester.pumpAndSettle();
    }

    testWidgets('from one column to two: the person whose card was opened and the day that was tapped are the ones beside the list', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _a9Upright, rail: true);
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));
      await _tap(tester, find.text('Thứ 4, 11/11'));
      expect(find.byType(DayDetail), findsOneWidget);
      await _pressBack(tester);
      expect(find.byType(DayDetail), findsNothing);

      await turn(tester, _a9Sideways);

      // The name is a line of the list and the head of the column.
      expect(find.text('Hà Thị Ngọc Diệu'), findsNWidgets(2));
      expect(find.text('Nhóm Hành chính · Tháng 11/2026'), findsOneWidget);
      expect(_chosenDays(tester), [11]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a card that was only opened is the person beside the list, with their first day', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright, rail: true);
      await _tap(tester, find.text('Lê Bảo Minh'));

      await turn(tester, _a9Sideways);

      expect(find.text('Lê Bảo Minh'), findsNWidgets(2));
      expect(_chosenDays(tester), [9]);
    });

    testWidgets('from two columns to one: the person who was chosen has the card that is open, and the first has not', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await _tap(tester, find.text('Hà Thị Ngọc Diệu'));

      await turn(tester, _a9Upright);

      // Diệu's days are on screen, and Dương's, the first person's, are not.
      expect(find.text('Thứ 3, 10/11'), findsOneWidget);
      expect(find.text('Thứ 3, 03/11'), findsNothing);

      await turn(tester, _a9Sideways);
      expect(find.text('Hà Thị Ngọc Diệu'), findsNWidgets(2));
      expect(find.text('Nhóm Hành chính · Tháng 11/2026'), findsOneWidget);
    });

    testWidgets('a card the person has opened or closed themselves stays as they left it', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Upright, rail: true);
      // Dương's card is open when the half opens. Close it, open Trung's.
      await _tap(tester, find.text('Trần Quang Dương'));
      await _tap(tester, find.text('Phạm Thành Trung'));
      expect(find.text('Thứ 3, 03/11'), findsNothing);
      expect(find.text('Thứ 4, 04/11'), findsOneWidget);

      await turn(tester, _a9Sideways);
      await turn(tester, _a9Upright);

      expect(find.text('Thứ 3, 03/11'), findsNothing);
      expect(find.text('Thứ 4, 04/11'), findsOneWidget);
    });

    testWidgets('what was typed into a form is still there after the window turns, and the form is still a dialog', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await _tap(tester, _button('Sửa giờ vào'));
      await tester.enterText(_formBoxes().first, '0745');
      await tester.enterText(_formBoxes().last, 'Quen cham cong');

      await turn(tester, _a9Upright);

      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.widget<TextField>(_formBoxes().first).controller!.text, '07:45');
      expect(tester.widget<TextField>(_formBoxes().last).controller!.text, 'Quen cham cong');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the search typed in the box of the wide window narrows the half, and is still in view in the narrow one', (
      tester,
    ) async {
      await _pump(tester, _FakeServer(), window: _a9Sideways, rail: true);
      await tester.enterText(find.byType(TextField), 'minh');
      await tester.pumpAndSettle();
      expect(find.text('Lê Bảo Minh'), findsWidgets);
      expect(find.text('Trần Quang Dương'), findsNothing);

      await turn(tester, _a9Upright);

      expect(find.text('Lê Bảo Minh'), findsOneWidget);
      expect(find.text('Trần Quang Dương'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'minh');
    });

    testWidgets('the place in a long list is kept, and not taken back to its top', (
      tester,
    ) async {
      final crowd = [
        for (var i = 0; i < 30; i++)
          (200 + i, 'Người Số ${i.toString().padLeft(2, '0')}', 'AZ'),
      ];
      final server = _FakeServer(
        november: [
          ..._board(),
          for (final (id, _, _) in crowd) _absent(id, '2026-11-04'),
        ],
        crowd: crowd,
      );
      await _pump(tester, server, window: _a9Sideways, rail: true);
      final master = find
          .descendant(
            of: find.byType(AdminViolationsView),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      double offset() => tester
          .state<ScrollableState>(
            find.descendant(of: master, matching: find.byType(Scrollable)).first,
          )
          .position
          .pixels;

      await tester.drag(master, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(offset(), greaterThan(0));

      await turn(tester, _a9Upright);
      expect(offset(), greaterThan(0));

      await turn(tester, _a9Sideways);
      expect(offset(), greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  });

  group('TRACKING 5.1, point 12: the words (3.2)', () {
    void clean(WidgetTester tester, String where) {
      expect(_forbiddenIn(_allText(tester)), isEmpty, reason: where);
    }

    testWidgets('the list, a day, the forms with their refusals and the question that closes them have none of the words', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());
      for (final name in ['Phạm Thành Trung', 'Lê Bảo Minh', 'Hà Thị Ngọc Diệu']) {
        await _tap(tester, find.text(name));
      }
      clean(tester, 'the list');
      for (final filter in ['Đi trễ', 'Về sớm', 'Vắng', 'Thiếu lượt chấm công', 'Tất cả']) {
        await _tapChip(tester, filter);
        clean(tester, 'the chip $filter');
      }

      await _tap(tester, find.text('Thứ 3, 03/11'));
      clean(tester, 'a day');

      await _tap(tester, _button('Sửa giờ ra'));
      await tester.enterText(_formBoxes().first, '0830');
      await _tap(tester, _button('Lưu'));
      expect(find.text('Giờ ra phải sau 16:53.'), findsOneWidget);
      clean(tester, 'a refusal of a time');
      await tester.enterText(_formBoxes().first, '25');
      await _tap(tester, _button('Lưu'));
      expect(find.text('Giờ không hợp lệ.'), findsOneWidget);
      clean(tester, 'a time that is no time');
      await tester.enterText(_formBoxes().first, '1800');
      await tester.enterText(_formBoxes().last, 'a' * 256);
      await _tap(tester, _button('Lưu'));
      expect(find.text('Tối đa 255 ký tự.'), findsOneWidget);
      clean(tester, 'a reason that is too long');

      await _pressBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      clean(tester, 'the question that closes a form');
      await tester.tap(find.byKey(discardChangesConfirmKey));
      await tester.pumpAndSettle();

      await _tap(tester, _button('Ghi nghỉ phép'));
      await _tap(tester, _button('Lưu'));
      expect(find.text('Nhập lý do.'), findsOneWidget);
      clean(tester, 'a leave without a reason');
    });

    testWidgets('the refusals of a time after midnight and a check that was filed under another day have none of them either', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer(
        november: [
          _row(
            1,
            '2026-11-12',
            first: '08:44',
            last: '03:58',
            lastNextDay: true,
            late: 44,
            latePenalty: 'violation',
          ),
        ],
      )
        ..manualBody = {
          'ok': true,
          'data': {
            'recorded': true,
            'log_id': 990,
            'work_date': '2026-11-13',
            'logged_at': '2026-11-13T03:59:00',
            'reclosed': '2026-11-13',
          },
        };
      await _pump(tester, server);
      await _tap(tester, find.text('Thứ 5, 12/11'));
      await _tap(tester, _button('Sửa giờ ra'));
      await tester.enterText(_formBoxes().first, '2300');
      await _tap(tester, _button('Lưu'));
      expect(
        find.text('Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.'),
        findsOneWidget,
      );
      clean(tester, 'the room after a check of the morning after');

      await tester.enterText(_formBoxes().first, '0359');
      await _tap(tester, _button('Lưu'));
      expect(find.text('Lượt chấm công đã ghi vào ngày 13/11.'), findsOneWidget);
      clean(tester, 'a check filed under another day');
    });

    testWidgets('the large picture of a check has none of them', (tester) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      await tester.tap(
        find
            .ancestor(
              of: find.byType(AuthImage),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Không tải được ảnh.'), findsOneWidget);
      clean(tester, 'the large picture');
    });

    test('and no source of the half has a long or medium dash, "(hôm sau)" or the old words', () {
      for (final file in [
        'lib/pages/history/admin_violations_view.dart',
        'lib/pages/history/company_violations.dart',
        'lib/pages/history/company_month_cache.dart',
        'lib/pages/history/day_actions.dart',
        'lib/pages/history/day_question.dart',
        'lib/pages/history/check_photo_viewer.dart',
        'lib/pages/history/time_entry.dart',
      ]) {
        final source = File(file).readAsStringSync();
        for (final word in ['—', '–', '(hôm sau)', 'Miễn trừ', 'miễn trừ']) {
          expect(source, isNot(contains(word)), reason: '$file: $word');
        }
      }
    });
  });

  test('the old words are not in the new half', () {
    for (final file in [
      'lib/pages/history/admin_violations_view.dart',
      'lib/pages/history/company_violations.dart',
      'lib/pages/history/company_month_cache.dart',
      'lib/pages/history/day_actions.dart',
      'lib/pages/history/day_question.dart',
      'lib/pages/history/check_photo_viewer.dart',
    ]) {
      final source = File(file).readAsStringSync();
      for (final word in ['Miễn trừ', 'miễn trừ', 'Muộn', '--:--']) {
        expect(source, isNot(contains(word)), reason: '$file: $word');
      }
      // The board's "Thiếu lượt chấm", and not "Thiếu lượt chấm công" (3.2.3).
      expect(
        source,
        isNot(matches(RegExp('Thiếu lượt chấm(?! công)'))),
        reason: file,
      );
    }
  });
}
