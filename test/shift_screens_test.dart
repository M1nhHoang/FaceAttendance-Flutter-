import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/checkin_page.dart';
import 'package:flutter_application_1/pages/config_time_page.dart';
import 'package:flutter_application_1/pages/history/admin_day_view.dart';
import 'package:flutter_application_1/pages/history/day_actions.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/month_calendar.dart';
import 'package:flutter_application_1/theme/app_palette.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

/// The screens of a day of shifts: the calendar's tile, the day's panel, the admin's day
/// list, the attendance tab, the rules page and the button HR files the afternoon's
/// arrival with. The reading under them is in `shift_day_test.dart`.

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

const _phone = Size(411, 914);
const _tablet = Size(834, 1194);

http.Response _json(Object body, {int status = 200}) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _window(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
}

Future<void> _signInAs(String role, {int id = 99}) async {
  SharedPreferences.setMockInitialValues({});
  await Session.instance.save(
    'test-token',
    Employee.fromJson({
      'id': id,
      'employee_code': 'NV$id',
      'full_name': 'Nguyễn Thị Như Ý',
      'role': role,
      'status': 'active',
    }),
  );
  addTearDown(Session.instance.clear);
}

// ------------------------------------------------------------------- the days

/// The shifts of BIM from 2026-12-01: 08:30 - 12:00 and 13:00 - 17:00.
const _shiftHours = [
  {'start': '08:30', 'end': '12:00'},
  {'start': '13:00', 'end': '17:00'},
];

Map<String, dynamic> _fact(
  int index,
  String date, {
  String? arrival,
  bool? present,
  bool assumed = false,
  int late = 0,
}) => {
  ..._shiftHours[index],
  'arrival': arrival == null ? null : '${date}T$arrival:00',
  'present': present,
  'assumed': assumed,
  'worked_minutes': null,
  'late_minutes': late,
};

/// 04/12: back from lunch at 13:04, four minutes late, and never checked out.
TimesheetDay get _neverOut => TimesheetDay.fromJson({
  'employee_id': 12,
  'work_date': '2026-12-04',
  'status': 'missing_check',
  'first_check': '2026-12-04T08:25:00',
  'last_check': null,
  'check_count': 2,
  'late_minutes': 4,
  'late_penalty': 'quota',
  'attendance_penalty': 'violation',
  'is_final': true,
  'shifts': [
    _fact(0, '2026-12-04', arrival: '08:25', present: true),
    _fact(1, '2026-12-04', arrival: '13:04', present: true, late: 4),
  ],
});

/// 08/12: out for lunch at 12:06 and back at 12:58.
TimesheetDay get _lunch => TimesheetDay.fromJson({
  'employee_id': 12,
  'work_date': '2026-12-08',
  'status': 'present',
  'first_check': '2026-12-08T08:22:00',
  'last_check': '2026-12-08T17:31:00',
  'check_count': 4,
  'is_final': true,
  'shifts': [
    _fact(0, '2026-12-08', arrival: '08:22', present: true),
    _fact(1, '2026-12-08', arrival: '12:58', present: true),
  ],
});

/// 07/12: the morning, and home at 12:02.
TimesheetDay get _morningOnly => TimesheetDay.fromJson({
  'employee_id': 12,
  'work_date': '2026-12-07',
  'status': 'present',
  'first_check': '2026-12-07T08:28:00',
  'last_check': '2026-12-07T12:02:00',
  'check_count': 2,
  'attendance_penalty': 'violation',
  'is_final': true,
  'absent_shifts': 1,
  'shifts': [
    _fact(0, '2026-12-07', arrival: '08:28', present: true),
    _fact(1, '2026-12-07', present: false),
  ],
});

DayFacts _facts(TimesheetDay row) {
  final date = dateOnly(row.workDate);
  return DayFacts(
    date: date,
    today: DateTime(2026, 12, 10),
    row: row,
    sheet: SheetDay(date: date, credit: '1', dayOff: false),
  );
}

TimeCheck _check(int id, String at) =>
    TimeCheck.fromJson({'id': id, 'logged_at': at, 'source': 'station'});

/// Every text on screen, joined, for "this word is nowhere".
String _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
  for (final rich in tester.widgetList<RichText>(find.byType(RichText)))
    rich.text.toPlainText(),
].join('\n');

void main() {
  setUpAll(_loadFonts);

  group('the calendar\'s tile of a day of shifts', () {
    testWidgets('has the morning, the afternoon and the departure, and a whole week stays one height', (
      tester,
    ) async {
      await _window(tester, _phone);
      final days = [
        for (var d = 1; d <= 31; d++)
          switch (d) {
            4 => _facts(_neverOut),
            8 => _facts(_lunch),
            _ => DayFacts(date: DateTime(2026, 12, d), today: DateTime(2026, 12, 10)),
          },
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MonthCalendar(
                days: days,
                scale: CalendarScale.phone,
                selected: null,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );

      List<String> lines(int day) => [
        for (final text in tester.widgetList<RichText>(
          find.descendant(of: find.byKey(ValueKey('day-$day')), matching: find.byType(RichText)),
        ))
          text.text.toPlainText(),
      ];
      expect(lines(4), ['4', '08:25', '13:04', '?']);
      expect(lines(8), ['8', '08:22', '12:58', '17:31']);
      // The tile grows to hold its third line, and nothing is cut.
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const ValueKey('day-4'))).height,
        tester.getSize(find.byKey(const ValueKey('day-3'))).height,
      );
      // A dashed amber tile: the departure is missing.
      expect(_facts(_neverOut).kind, DayKind.miss);
    });
  });

  group('the day\'s panel of a day of shifts', () {
    Future<void> show(
      WidgetTester tester,
      TimesheetDay row,
      List<TimeCheck> checks,
      DayDetailStyle style,
    ) async {
      await _window(tester, style == DayDetailStyle.phone ? _phone : _tablet);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayDetail(
                facts: _facts(row),
                checks: checks,
                loading: false,
                error: null,
                onRetry: () {},
                style: style,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final lunchChecks = [
      _check(1707, '2026-12-08T08:22:00'),
      _check(1708, '2026-12-08T12:06:00'),
      _check(1709, '2026-12-08T12:58:00'),
      _check(1710, '2026-12-08T17:31:00'),
    ];

    testWidgets('on a tablet: three tiles, and each check by what it was', (tester) async {
      await show(tester, _lunch, lunchChecks, DayDetailStyle.panel);

      for (final label in ['Vào ca sáng', 'Vào ca chiều', 'Giờ ra']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Giờ vào'), findsNothing);
      final text = _allText(tester);
      for (final row in [
        'Vào ca sáng · 08:22:00',
        'Lượt chấm công · 12:06:00',
        'Vào ca chiều · 12:58:00',
        'Ra · 17:31:00',
      ]) {
        expect(text, contains(row), reason: row);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a return from lunch with no check-out after it is not a departure', (
      tester,
    ) async {
      await show(
        tester,
        _neverOut,
        [_check(1705, '2026-12-04T08:25:00'), _check(1706, '2026-12-04T13:04:00')],
        DayDetailStyle.panel,
      );

      final text = _allText(tester);
      expect(text, contains('Vào ca chiều · 13:04:00'));
      expect(text, isNot(contains('Ra · 13:04:00')));
      // The afternoon started four minutes late is amber; the unknown departure too.
      final late = tester.widget<Text>(find.text('13:04'));
      expect(late.style?.color, AppPalette.warn);
      final out = tester.widget<Text>(find.text('?'));
      expect(out.style?.color, AppPalette.warn);
    });

    testWidgets('a shift not worked is "Vắng" in red', (tester) async {
      await show(
        tester,
        _morningOnly,
        [_check(1711, '2026-12-07T08:28:00'), _check(1712, '2026-12-07T12:02:00')],
        DayDetailStyle.panel,
      );
      final absent = tester.widget<Text>(find.text('Vắng'));
      expect(absent.style?.color, AppPalette.danger);
      expect(find.text('Vắng ca chiều'), findsOneWidget);
      expect(_allText(tester), contains('Ra · 12:02:00'));
    });

    testWidgets('on a phone: a row for each check, in the same words', (tester) async {
      await show(tester, _lunch, lunchChecks, DayDetailStyle.phone);
      final text = _allText(tester);
      for (final row in [
        'Vào ca sáng 08:22',
        'Lượt chấm công 12:06',
        'Vào ca chiều 12:58',
        'Ra 17:31',
      ]) {
        expect(text, contains(row), reason: row);
      }
    });

    testWidgets('held upright: the tiles show the three checks, and the rows only the others', (
      tester,
    ) async {
      await show(tester, _lunch, lunchChecks, DayDetailStyle.section);
      final text = _allText(tester);
      expect(text, contains('Lượt chấm công · 12:06:00'));
      expect(text, isNot(contains('Vào ca sáng · 08:22:00')));
      expect(text, isNot(contains('Ra · 17:31:00')));
      expect(tester.takeException(), isNull);
    });
  });

  group('the admin\'s day list on a day of shifts', () {
    Map<String, dynamic> cell(int day, Map<String, dynamic> facts) => {
      'day': day,
      'date': '2026-12-${day.toString().padLeft(2, '0')}',
      'text': '',
      'day_off': DateTime(2026, 12, day).weekday >= DateTime.saturday,
      'is_today': day == 10,
      'status': null,
      'check_count': 0,
      'late_minutes': 0,
      'early_minutes': 0,
      'is_final': false,
      'excused': false,
      'policy_id': 27,
      ...facts,
    };

    Map<String, dynamic> person(int id, String name, String group, Map<int, Map<String, dynamic>> days) => {
      'employee_id': id,
      'employee_code': 'NV$id',
      'full_name': name,
      'group_name': group,
      'cells': [for (var d = 1; d <= 31; d++) cell(d, days[d] ?? const {})],
    };

    Map<String, dynamic> month() => {
      'year': 2026,
      'month': 12,
      'today': '2026-12-10',
      'policies': {
        '27': {'start_time': '08:30', 'end_time': '17:00', 'shifts': _shiftHours},
        '7': {'start_time': '08:00', 'end_time': '17:30', 'shifts': null},
      },
      'rows': [
        person(1, 'Trần Quang Dương', 'AZ', {
          4: {
            'status': 'present', 'first_check': '08:00', 'last_check': '16:45',
            'check_count': 2, 'early_minutes': 45, 'early_penalty': 'violation',
            'late_penalty': 'none', 'attendance_penalty': 'none', 'is_final': true,
            'text': '1', 'policy_id': 7, 'shifts': null,
          },
        }),
        person(12, 'Võ Ngọc Đức', 'BIM', {
          4: {
            'status': 'missing_check', 'first_check': '08:25', 'last_check': null,
            'check_count': 2, 'late_minutes': 4, 'late_penalty': 'quota',
            'early_penalty': 'none', 'attendance_penalty': 'violation', 'is_final': true,
            'text': '?',
            'shifts': [
              {..._fact(0, '2026-12-04', arrival: '08:25', present: true)},
              {..._fact(1, '2026-12-04', arrival: '13:04', present: true, late: 4)},
            ],
          },
          7: {
            'status': 'present', 'first_check': '08:28', 'last_check': '12:02',
            'check_count': 2, 'late_penalty': 'none', 'early_penalty': 'none',
            'attendance_penalty': 'violation', 'is_final': true, 'text': '0.5',
            'absent_shifts': 1,
            'shifts': [
              {..._fact(0, '2026-12-07', arrival: '08:28', present: true)},
              {..._fact(1, '2026-12-07', present: false)},
            ],
          },
        }),
      ],
    };

    Future<void> pump(WidgetTester tester) async {
      ApiClient.instance.httpClient = MockClient((request) async {
        final path = request.url.path.replaceFirst('/api/v1', '');
        if (path == '/reports/monthly') return _json({'ok': true, 'data': month()});
        return _json({'ok': false, 'error': 'x'}, status: 404);
      });
      await _window(tester, _phone);
      final master = ScrollController();
      final detail = ScrollController();
      addTearDown(master.dispose);
      addTearDown(detail.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: AdminDayView(
              query: '',
              active: true,
              masterScroll: master,
              detailScroll: detail,
              clock: () => DateTime(2026, 12, 10, 9),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> chooseDay(WidgetTester tester, int d) async {
      final strip = find.byKey(ValueKey('strip-$d'));
      for (var i = 0; i < 12 && strip.evaluate().isEmpty; i++) {
        await tester.drag(find.byKey(const ValueKey('strip-10')).first, const Offset(150, 0));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(strip);
      await tester.pumpAndSettle();
      await tester.tap(strip);
      await tester.pumpAndSettle();
    }

    testWidgets('has a column for the afternoon, between the arrival and the departure', (
      tester,
    ) async {
      await pump(tester);
      await chooseDay(tester, 4);

      for (final head in ['Vào', 'Chiều', 'Ra']) {
        expect(find.text(head), findsOneWidget, reason: head);
      }
      final text = _allText(tester);
      expect(text, contains('08:25'));
      expect(text, contains('13:04'));
      // The day without shifts keeps its two times, and the column stays empty.
      expect(text, contains('08:00'));
      expect(text, contains('16:45'));
      // Two groups on different hours: no hours in the head of the list.
      expect(text, isNot(contains('Giờ làm')));
      expect(tester.takeException(), isNull);

      await chooseDay(tester, 7);
      expect(_allText(tester), contains('Vắng'));
      expect(find.text('Chiều'), findsOneWidget);
    });
  });

  group('the attendance tab of a person whose rule has shifts', () {
    Map<String, dynamic> today({bool shifts = true}) => {
      'work_date': '2026-12-10',
      'status': 'stepped_out',
      'first_check': '2026-12-10T08:26:00',
      'last_check': '2026-12-10T13:03:00',
      'check_count': 2,
      'minutes_so_far': 277,
      'checks': [
        {'id': 1714, 'logged_at': '2026-12-10T08:26:00', 'source': 'station'},
        {'id': 1715, 'logged_at': '2026-12-10T13:03:00', 'source': 'station'},
      ],
      'expected_start': '08:30:00',
      'expected_end': '17:00:00',
      'min_worked_minutes': 480,
      'shifts': shifts
          ? [
              {'start': '08:30', 'end': '12:00', 'arrival': '2026-12-10T08:26:00'},
              {'start': '13:00', 'end': '17:00', 'arrival': '2026-12-10T13:03:00'},
            ]
          : null,
    };

    Future<void> pump(WidgetTester tester, {bool shifts = true}) async {
      await _signInAs('employee', id: 12);
      ApiClient.instance.httpClient = MockClient((request) async {
        final path = request.url.path.replaceFirst('/api/v1', '');
        final data = switch (path) {
          '/me' => {
            'id': 12,
            'employee_code': 'NV0012',
            'full_name': 'Võ Ngọc Đức',
            'role': 'employee',
            'status': 'active',
          },
          '/checks' || '/checks/today' => today(shifts: shifts),
          _ => null,
        };
        if (data == null) return _json({'ok': false, 'error': 'x'}, status: 404);
        return _json({'ok': true, 'data': data});
      });
      await _window(tester, const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const Scaffold(body: CheckinPage())),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('each shift\'s arrival, the latest check, and the shifts\' hours on two lines', (
      tester,
    ) async {
      await pump(tester);

      // The two arrivals as the summary's captions and as the list's labels.
      expect(find.text('Vào ca sáng'), findsNWidgets(2));
      expect(find.text('Vào ca chiều'), findsNWidgets(2));
      expect(find.text('Gần nhất'), findsOneWidget);
      expect(find.text('Vào'), findsNothing);
      expect(find.text('Ca sáng 08:30 - 12:00'), findsOneWidget);
      expect(find.text('Ca chiều 13:00 - 17:00'), findsOneWidget);
      expect(find.textContaining('Giờ vào theo quy định'), findsNothing);
      expect(find.textContaining('·'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a rule without shifts is as it was', (tester) async {
      await pump(tester, shifts: false);
      expect(find.text('Vào'), findsNWidgets(2));
      expect(find.text('Gần nhất'), findsOneWidget);
      expect(find.text('Giờ vào theo quy định: 08:30'), findsOneWidget);
      expect(find.textContaining('Ca sáng'), findsNothing);
    });
  });

  group('the rules page', () {
    late List<Map<String, dynamic>> posted;
    String? refuse;

    Map<String, dynamic> policy({required bool shifts}) => {
      'id': shifts ? 27 : 7,
      'group_id': shifts ? 2 : 3,
      'effective_from': '2026-11-01',
      'effective_to': null,
      'start_time': shifts ? '08:30' : '08:00',
      'end_time': shifts ? '17:00' : '17:30',
      'late_grace_minutes': 15,
      'early_grace_minutes': 15,
      'late_quota_per_month': 3,
      'early_quota_per_month': 2,
      'min_worked_minutes': 480,
      'day_boundary_hour': 4,
      'half_day_minutes': shifts ? 150 : 0,
      'full_day_minutes': shifts ? 450 : 240,
      'shift_lead_minutes': shifts ? 20 : 30,
      'shifts': shifts ? _shiftHours : null,
      'working_days': [1, 2, 3, 4, 5],
    };

    Future<void> pump(WidgetTester tester, {required bool shifts}) async {
      posted = [];
      refuse = null;
      ApiClient.instance.httpClient = MockClient((request) async {
        final path = request.url.path.replaceFirst('/api/v1', '');
        if (path == '/groups') {
          return _json({
            'ok': true,
            'data': [
              {'id': shifts ? 2 : 3, 'name': shifts ? 'BIM' : 'AZ', 'is_default': true, 'members': 2},
            ],
          });
        }
        if (path == '/policies' && request.method == 'POST') {
          posted.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (refuse != null) return _json({'ok': false, 'error': refuse}, status: 400);
          return _json({'ok': true, 'data': policy(shifts: true)}, status: 201);
        }
        if (path == '/policies') {
          return _json({'ok': true, 'data': [policy(shifts: shifts)]});
        }
        return _json({'ok': false, 'error': 'x'}, status: 404);
      });
      // Tall enough for the whole form to be built: the list builds what is on
      // screen.
      await _window(tester, const Size(411, 2400));
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const ConfigTimePage()),
      );
      await tester.pumpAndSettle();
    }

    String field(WidgetTester tester, String label) {
      final box = find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
        matching: find.byType(TextField),
      );
      return tester.widget<TextField>(box).controller!.text;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Lưu quy định mới'));
      await tester.pumpAndSettle();
    }

    testWidgets('a version with shifts: its own shifts, minutes and hours', (tester) async {
      await pump(tester, shifts: true);

      expect(find.text('Ca sáng 08:30 - 12:00'), findsOneWidget);
      expect(find.text('Ca chiều 13:00 - 17:00'), findsOneWidget);
      for (final (label, value) in [
        ('Bắt đầu ca sáng', '08:30'),
        ('Kết thúc ca sáng', '12:00'),
        ('Bắt đầu ca chiều', '13:00'),
        ('Kết thúc ca chiều', '17:00'),
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
        expect(find.text(value), findsOneWidget, reason: value);
      }
      expect(field(tester, 'Được chấm công vào ca trước'), '20');
      expect(field(tester, 'Mốc tính 0.5 công'), '2.5');
      expect(find.text('Giờ vào'), findsNothing);
      expect(find.text('Giờ ra'), findsNothing);
    });

    testWidgets('a version without shifts starts the form from its day split at lunch, and two hours a shift', (
      tester,
    ) async {
      await pump(tester, shifts: false);

      expect(find.text('Giờ làm 08:00 - 17:30'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('13:00'), findsOneWidget);
      expect(find.text('17:30'), findsOneWidget);
      expect(field(tester, 'Được chấm công vào ca trước'), '30');
      expect(field(tester, 'Mốc tính 0.5 công'), '2');

      await save(tester);
      final body = posted.single;
      expect(body['shifts'], [
        {'start': '08:00', 'end': '12:00'},
        {'start': '13:00', 'end': '17:30'},
      ]);
      expect(body['shift_lead_minutes'], 30);
      expect(body['half_day_minutes'], 120);
      expect(body.containsKey('start_time'), isFalse);
      expect(body.containsKey('end_time'), isFalse);
      // Let the line that says it was saved go, as it does after four seconds.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the server\'s sentence is shown as it comes', (tester) async {
      await pump(tester, shifts: true);
      refuse = 'Số phút được chấm công vào ca trước phải từ 0 đến 240.';
      final lead = find.descendant(
        of: find.ancestor(
          of: find.text('Được chấm công vào ca trước'),
          matching: find.byType(Column),
        ).first,
        matching: find.byType(TextField),
      );
      await tester.enterText(lead, '300');
      await tester.pumpAndSettle();
      await save(tester);

      expect(posted.single['shift_lead_minutes'], 300);
      expect(
        find.text('Số phút được chấm công vào ca trước phải từ 0 đến 240.'),
        findsOneWidget,
      );
      // Let the line go, as it does after four seconds.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('has no notes under its fields, and no "muộn"', (tester) async {
      await pump(tester, shifts: true);
      final text = _allText(tester).toLowerCase();
      for (final word in ['muộn', 'lượt chấm đầu', 'lượt chấm trước', 'vẫn tính', 'giữ nguyên']) {
        expect(text, isNot(contains(word)), reason: word);
      }
    });
  });

  group('HR files the afternoon\'s arrival', () {
    late List<Map<String, dynamic>> filed;

    Future<void> pump(WidgetTester tester, TimesheetDay row) async {
      await _signInAs('hr');
      filed = [];
      ApiClient.instance.httpClient = MockClient((request) async {
        final path = request.url.path.replaceFirst('/api/v1', '');
        if (path == '/policies') {
          return _json({
            'ok': true,
            'data': {
              'id': 27, 'group_id': 2, 'effective_from': '2026-12-01',
              'start_time': '08:30', 'end_time': '17:00', 'day_boundary_hour': 4,
              'shift_lead_minutes': 30, 'half_day_minutes': 120,
              'shifts': _shiftHours, 'working_days': [1, 2, 3, 4, 5],
            },
          });
        }
        if (path == '/checks/manual') {
          filed.add(jsonDecode(request.body) as Map<String, dynamic>);
          return _json({
            'ok': true,
            'data': {'recorded': true, 'log_id': 3001, 'work_date': '2026-12-07'},
          }, status: 201);
        }
        return _json({'ok': false, 'error': 'x'}, status: 404);
      });
      await _window(tester, _phone);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayActionButtons(
                facts: _facts(row),
                actions: DayActions(
                  employeeId: 12,
                  name: 'Võ Ngọc Đức',
                  onChanged: () {},
                  clock: () => DateTime(2026, 12, 10, 9),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the button, its form, a refusal in the server\'s own reading, and the check', (
      tester,
    ) async {
      await pump(tester, _morningOnly);
      expect(find.text('Sửa giờ vào'), findsOneWidget);
      expect(find.text('Sửa giờ ra'), findsOneWidget);
      await tester.tap(find.text('Sửa giờ vào ca chiều'));
      await tester.pumpAndSettle();

      // The form is titled as the button, and starts at the afternoon's start.
      expect(find.text('Sửa giờ vào ca chiều'), findsWidgets);
      expect(find.text('Giờ vào ca chiều *'), findsOneWidget);
      final box = find.byType(TextField).first;
      expect(tester.widget<TextField>(box).controller!.text, '13:00');

      // 12:45 with nothing after it would be read as leaving after the morning.
      await tester.enterText(box, '1245');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Giờ vào ca chiều phải từ 13:00 đến 15:00.'), findsOneWidget);
      expect(filed, isEmpty);

      await tester.enterText(box, '1305');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(filed.single['employee_id'], 12);
      expect(filed.single['logged_at'], '2026-12-07T13:05:00');
    });

    testWidgets('a day without shifts has no such button', (tester) async {
      await pump(
        tester,
        TimesheetDay.fromJson({
          'employee_id': 12,
          'work_date': '2026-12-07',
          'status': 'present',
          'first_check': '2026-12-07T08:00:00',
          'last_check': '2026-12-07T17:30:00',
          'check_count': 2,
          'is_final': true,
        }),
      );
      expect(find.text('Sửa giờ vào'), findsOneWidget);
      expect(find.text('Sửa giờ vào ca chiều'), findsNothing);
    });
  });
}
