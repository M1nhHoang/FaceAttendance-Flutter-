import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/company_violations.dart';
import 'package:flutter_application_1/pages/history/day_actions.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/day_roster.dart';
import 'package:flutter_application_1/pages/history/time_entry.dart';
import 'package:flutter_application_1/pages/history/violations.dart';
import 'package:flutter_application_1/theme/app_palette.dart';

/// A working day as a morning and an afternoon shift (the user's design of
/// 2026-12-09), as the app reads it from the server.
///
/// The server reads each check's role from its time and judges each shift
/// (`services/shift_rules.py`); the app reads what it sent, the way the admin web page
/// does (`shiftLine`, `tileTimes`, `dayChips`, `describeDay` in `web/admin/app.js`,
/// `violation_chips` and `matches` in `services/violations_sheet.py`). The rows here are
/// the test server's own answers for Võ Ngọc Đức, 1 to 10 December 2026 (one of every
/// case), and for the cases he does not have, rows of the same shape.

final _today = DateTime(2026, 12, 10);

/// One shift of a `GET /timesheets` row.
Map<String, dynamic> _shift(
  String start,
  String end, {
  String? arrival,
  bool? present,
  bool assumed = false,
  int? worked,
  int late = 0,
}) => {
  'start': start,
  'end': end,
  'arrival': arrival,
  'present': present,
  'assumed': assumed,
  'worked_minutes': worked,
  'late_minutes': late,
};

/// A `GET /timesheets` row of a day of shifts, 08:30 - 12:00 and 13:00 - 17:00.
TimesheetDay _row(
  String date, {
  String status = 'present',
  required String first,
  String? last,
  int checks = 2,
  int late = 0,
  String latePenalty = 'none',
  int early = 0,
  String earlyPenalty = 'none',
  String attendance = 'none',
  bool isFinal = true,
  int? excusedBy,
  required List<Map<String, dynamic>> shifts,
  int absent = 0,
  int unchecked = 0,
}) => TimesheetDay.fromJson({
  'employee_id': 12,
  'work_date': date,
  'status': status,
  'first_check': '${date}T$first:00',
  'last_check': last == null ? null : '${date}T$last:00',
  'check_count': checks,
  'worked_minutes': null,
  'late_minutes': late,
  'early_minutes': early,
  'late_penalty': latePenalty,
  'early_penalty': earlyPenalty,
  'attendance_penalty': attendance,
  'first_source': 'station',
  'last_source': 'station',
  'is_final': isFinal,
  'excused_by': excusedBy,
  'excuse_reason': excusedBy == null ? null : 'Nghỉ phép nửa ngày',
  'shifts': shifts,
  'absent_shifts': absent,
  'unchecked_shifts': unchecked,
});

DayFacts _facts(TimesheetDay row, {String credit = '1', bool dayOff = false}) {
  final date = dateOnly(row.workDate);
  return DayFacts(
    date: date,
    today: _today,
    row: row,
    sheet: SheetDay(date: date, credit: credit, dayOff: dayOff),
  );
}

String _t(String date, String hm) => '${date}T$hm:00';

// --------------------------------------------------- the days of the test server

/// 01/12: on time in the morning, back two minutes late, within the allowance.
final _normal = _row(
  '2026-12-01',
  first: '08:24',
  last: '17:36',
  checks: 3,
  late: 2,
  latePenalty: 'quota',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-01', '08:24'), present: true, worked: 210),
    _shift('13:00', '17:00', arrival: _t('2026-12-01', '13:02'), present: true, worked: 238, late: 2),
  ],
);

/// 02/12: back from lunch 24 minutes late, past the allowance.
final _lateAfternoon = _row(
  '2026-12-02',
  first: '08:27',
  last: '17:33',
  checks: 3,
  late: 24,
  latePenalty: 'violation',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-02', '08:27'), present: true, worked: 210),
    _shift('13:00', '17:00', arrival: _t('2026-12-02', '13:24'), present: true, worked: 216, late: 24),
  ],
);

/// 03/12: never checked in for the afternoon, and left at 17:40: the afternoon was
/// worked without its arrival check.
final _forgotAfternoon = _row(
  '2026-12-03',
  first: '08:20',
  last: '17:40',
  attendance: 'violation',
  unchecked: 1,
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-03', '08:20'), present: true, worked: 210),
    _shift('13:00', '17:00', present: true, assumed: true, worked: 240),
  ],
);

/// 04/12: back from lunch at 13:04 and never checked out: two checks and no
/// departure.
final _neverOut = _row(
  '2026-12-04',
  status: 'missing_check',
  first: '08:25',
  last: null,
  late: 4,
  latePenalty: 'quota',
  attendance: 'violation',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-04', '08:25'), present: true, worked: 210),
    _shift('13:00', '17:00', arrival: _t('2026-12-04', '13:04'), present: true, late: 4),
  ],
);

/// 07/12: worked the morning and went home at 12:02.
final _morningOnly = _row(
  '2026-12-07',
  first: '08:28',
  last: '12:02',
  attendance: 'violation',
  absent: 1,
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-07', '08:28'), present: true, worked: 210),
    _shift('13:00', '17:00', present: false, worked: 0),
  ],
);

/// 08/12: out for lunch at 12:06 and back at 12:58: four checks.
final _lunch = _row(
  '2026-12-08',
  first: '08:22',
  last: '17:31',
  checks: 4,
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-08', '08:22'), present: true, worked: 210),
    _shift('13:00', '17:00', arrival: _t('2026-12-08', '12:58'), present: true, worked: 240),
  ],
);

/// 09/12: in at 10:45, two and a quarter hours late, and a minute late back.
final _veryLate = _row(
  '2026-12-09',
  first: '10:45',
  last: '17:35',
  checks: 3,
  late: 136,
  latePenalty: 'violation',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-09', '10:45'), present: true, worked: 75, late: 135),
    _shift('13:00', '17:00', arrival: _t('2026-12-09', '13:01'), present: true, worked: 239, late: 1),
  ],
);

/// 10/12, today: in at 08:26 and back at 13:03, the day not over.
final _openDay = _row(
  '2026-12-10',
  first: '08:26',
  last: '13:03',
  isFinal: false,
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-10', '08:26')),
    _shift('13:00', '17:00', arrival: _t('2026-12-10', '13:03')),
  ],
);

// ------------------------------------------------- the cases he does not have

/// Came for the afternoon only, at 12:55, and left at 17:32 (Mai, 03/12 on the server).
final _afternoonOnly = _row(
  '2026-12-03',
  first: '12:55',
  last: '17:32',
  attendance: 'violation',
  absent: 1,
  shifts: [
    _shift('08:30', '12:00', present: false, worked: 0),
    _shift('13:00', '17:00', arrival: _t('2026-12-03', '12:55'), present: true, worked: 240),
  ],
);

/// One check at 08:31 and nothing after it (09/12 on the server): the afternoon
/// cannot be known.
final _oneCheck = _row(
  '2026-12-09',
  status: 'missing_check',
  first: '08:31',
  last: null,
  checks: 1,
  late: 1,
  latePenalty: 'quota',
  attendance: 'violation',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-09', '08:31'), present: true, late: 1),
    _shift('13:00', '17:00'),
  ],
);

/// A Saturday worked in the morning: nobody owes a shift on a day off.
final _dayOff = _row(
  '2026-12-05',
  status: 'day_off',
  first: '08:30',
  last: '12:00',
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-05', '08:30'), present: true, worked: 210),
    _shift('13:00', '17:00', present: false, worked: 0),
  ],
);

/// The morning-only day, excused: half a day of leave.
final _excused = _row(
  '2026-12-07',
  first: '08:28',
  last: '12:02',
  excusedBy: 1,
  absent: 1,
  shifts: [
    _shift('08:30', '12:00', arrival: _t('2026-12-07', '08:28'), present: true, worked: 210),
    _shift('13:00', '17:00', present: false, worked: 0),
  ],
);

List<String> _lines(DayFacts facts) => [
  for (final line in facts.tileLines) line.text,
];

void main() {
  group('reading the new fields, and an older server that sends none of them', () {
    test('a row of a day of shifts', () {
      final row = _neverOut;
      expect(row.hasShifts, isTrue);
      expect(row.shifts, hasLength(2));
      final afternoon = row.shifts![1];
      expect(afternoon.span, const ShiftSpan(ClockTime(13, 0), ClockTime(17, 0)));
      expect(afternoon.arrival, DateTime(2026, 12, 4, 13, 4));
      expect(afternoon.present, isTrue);
      expect(afternoon.workedMinutes, isNull);
      expect(afternoon.lateMinutes, 4);
      expect(row.lastCheck, isNull);
      expect(row.absentShifts, 0);
      expect(row.uncheckedShifts, 0);
      // "present" null is not false: an open day.
      expect(_openDay.shifts!.first.present, isNull);
      expect(_forgotAfternoon.shifts![1].assumed, isTrue);
      expect(_forgotAfternoon.uncheckedShifts, 1);
      expect(_morningOnly.absentShifts, 1);
    });

    test('a row from a server before shifts, and one that says null', () {
      final old = TimesheetDay.fromJson({
        'employee_id': 1,
        'work_date': '2026-11-19',
        'status': 'present',
        'first_check': '2026-11-19T07:52:00',
        'last_check': '2026-11-19T17:35:00',
        'check_count': 2,
        'is_final': true,
      });
      expect(old.shifts, isNull);
      expect(old.hasShifts, isFalse);
      expect(old.absentShifts, 0);
      expect(old.uncheckedShifts, 0);
      final none = TimesheetDay.fromJson({
        'work_date': '2026-11-19',
        'status': 'present',
        'shifts': null,
        'absent_shifts': 0,
        'unchecked_shifts': 0,
      });
      expect(none.shifts, isNull);
    });

    test('a shift that cannot be read is not half used', () {
      expect(ShiftFact.listFrom([], DateTime(2026, 12, 1)), isNull);
      expect(ShiftFact.listFrom('x', DateTime(2026, 12, 1)), isNull);
      expect(
        ShiftFact.listFrom([
          {'start': '08:30', 'end': '12:00'},
          {'start': 'later', 'end': '17:00'},
        ], DateTime(2026, 12, 1)),
        isNull,
      );
      expect(ShiftSpan.listFrom([{'start': '8:30'}]), isNull);
    });

    test('a cell of the month: the arrival printed, its ISO time, and the next day', () {
      final cell = SheetCell.fromJson({
        'date': '2026-12-04',
        'day_off': false,
        'is_today': false,
        'text': '?',
        'status': 'missing_check',
        'first_check': '08:25',
        'last_check': null,
        'check_count': 2,
        'is_final': true,
        'late_minutes': 4,
        'late_penalty': 'quota',
        'attendance_penalty': 'violation',
        'policy_id': 27,
        'shifts': [
          {
            'start': '08:30', 'end': '12:00', 'arrival': '08:25',
            'arrival_at': '2026-12-04T08:25:00', 'arrival_next_day': false,
            'present': true, 'assumed': false, 'worked_minutes': 210,
            'late_minutes': 0, 'credit': 0.5,
          },
          {
            'start': '13:00', 'end': '17:00', 'arrival': '13:04',
            'arrival_at': '2026-12-04T13:04:00', 'arrival_next_day': false,
            'present': true, 'assumed': false, 'worked_minutes': null,
            'late_minutes': 4, 'credit': null,
          },
        ],
        'absent_shifts': 0,
        'unchecked_shifts': 0,
      });
      expect(cell.shifts!.first.credit, 0.5);
      expect(cell.shifts![1].credit, isNull);
      final row = cell.toTimesheetDay(12)!;
      expect(row.shifts![1].arrival, DateTime(2026, 12, 4, 13, 4));
      expect(row.lastCheck, isNull);

      // Without its ISO time, the printed "00:40" of the day after.
      final night = SheetCell.fromJson({
        'date': '2026-12-04',
        'status': 'present',
        'is_final': true,
        'shifts': [
          {'start': '08:30', 'end': '12:00', 'arrival': '08:25'},
          {'start': '13:00', 'end': '17:00', 'arrival': '00:40', 'arrival_next_day': true},
        ],
      });
      expect(night.shifts!.first.arrival, DateTime(2026, 12, 4, 8, 25));
      expect(night.shifts![1].arrival, DateTime(2026, 12, 5, 0, 40));
      expect(night.absentShifts, 0);
    });

    test('a policy with shifts, one without, and one from before shifts', () {
      final shifts = WorkPolicy.fromJson({
        'id': 27,
        'group_id': 2,
        'effective_from': '2026-12-01',
        'start_time': '08:30',
        'end_time': '17:00',
        'half_day_minutes': 120,
        'shift_lead_minutes': 30,
        'shifts': [
          {'start': '08:30', 'end': '12:00'},
          {'start': '13:00', 'end': '17:00'},
        ],
        'working_days': [1, 2, 3, 4, 5],
      });
      expect(shifts.shifts, const [
        ShiftSpan(ClockTime(8, 30), ClockTime(12, 0)),
        ShiftSpan(ClockTime(13, 0), ClockTime(17, 0)),
      ]);
      expect(shifts.shiftLeadMinutes, 30);
      expect(shifts.halfDayMinutes, 120);
      expect(shifts.hoursText, '08:30 - 12:00, 13:00 - 17:00');

      final span = WorkPolicy.fromJson({
        'start_time': '08:00',
        'end_time': '17:30',
        'shifts': null,
        'shift_lead_minutes': 45,
      });
      expect(span.shifts, isNull);
      expect(span.shiftLeadMinutes, 45);
      expect(span.hoursText, '08:00 - 17:30');

      final old = WorkPolicy.fromJson({'start_time': '08:00', 'end_time': '17:30'});
      expect(old.shifts, isNull);
      expect(old.shiftLeadMinutes, WorkPolicy.defaultShiftLeadMinutes);
      expect(old.halfDayMinutes, 0);
    });

    test('sending a version with shifts sends them and not the day\'s two ends', () {
      final policy = WorkPolicy.fromJson({
        'group_id': 2,
        'start_time': '08:30',
        'end_time': '17:00',
        'half_day_minutes': 120,
        'shift_lead_minutes': 20,
        'shifts': [
          {'start': '08:30', 'end': '12:00'},
          {'start': '13:00', 'end': '17:00'},
        ],
        'working_days': [1, 2, 3, 4, 5],
      });
      final body = policy.toCreateBody(effectiveFrom: DateTime(2026, 12, 20));
      expect(body['shifts'], [
        {'start': '08:30', 'end': '12:00'},
        {'start': '13:00', 'end': '17:00'},
      ]);
      expect(body['shift_lead_minutes'], 20);
      expect(body['half_day_minutes'], 120);
      expect(body.containsKey('start_time'), isFalse);
      expect(body.containsKey('end_time'), isFalse);

      final span = WorkPolicy.fromJson({'start_time': '08:00', 'end_time': '17:30'});
      final old = span.toCreateBody(effectiveFrom: DateTime(2026, 12, 20));
      expect(old['start_time'], '08:00');
      expect(old.containsKey('shifts'), isFalse);
    });

    test('the hours of a policy in the month\'s grid', () {
      final shifts = PolicyHours.fromJson({
        'start_time': '08:30',
        'end_time': '17:00',
        'shifts': [
          {'start': '08:30', 'end': '12:00'},
          {'start': '13:00', 'end': '17:00'},
        ],
      });
      final span = PolicyHours.fromJson({'start_time': '08:30', 'end_time': '17:00'});
      expect(shifts.text, '08:30 - 12:00, 13:00 - 17:00');
      expect(span.text, '08:30 - 17:00');
      // The same two ends are not the same hours when one has shifts.
      expect(shifts == span, isFalse);
      expect(
        shifts,
        PolicyHours.fromJson({
          'start_time': '08:30',
          'end_time': '17:00',
          'shifts': [
            {'start': '08:30', 'end': '12:00'},
            {'start': '13:00', 'end': '17:00'},
          ],
        }),
      );
    });

    test('today\'s checks: the arrivals so far, and which check started which shift', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-12-10',
        'status': 'stepped_out',
        'first_check': '2026-12-10T08:26:00',
        'last_check': '2026-12-10T13:03:00',
        'check_count': 3,
        'checks': [
          {'id': 1714, 'logged_at': '2026-12-10T08:26:00', 'source': 'station'},
          {'id': 1720, 'logged_at': '2026-12-10T12:05:00', 'source': 'station'},
          {'id': 1715, 'logged_at': '2026-12-10T13:03:00', 'source': 'station'},
        ],
        'expected_start': '08:30:00',
        'shifts': [
          {'start': '08:30', 'end': '12:00', 'arrival': '2026-12-10T08:26:00'},
          {'start': '13:00', 'end': '17:00', 'arrival': '2026-12-10T13:03:00'},
        ],
      });
      expect(day.hasShifts, isTrue);
      expect([for (final check in day.checks) day.shiftStartedBy(check)], [0, null, 1]);

      final span = DaySummary.fromJson({
        'work_date': '2026-12-10',
        'check_count': 1,
        'checks': [
          {'id': 1947, 'logged_at': '2026-12-10T07:54:00', 'source': 'station'},
        ],
        'shifts': null,
      });
      expect(span.hasShifts, isFalse);
      expect(span.shiftStartedBy(span.checks.single), isNull);
    });

    test('a shift\'s arrival is found among the checks to the second', () {
      final at = DateTime(2026, 12, 10, 8, 26, 13);
      expect(sameSecond(at, DateTime(2026, 12, 10, 8, 26, 13, 400)), isTrue);
      expect(sameSecond(at, DateTime(2026, 12, 10, 8, 26, 14)), isFalse);
    });
  });

  group('the colour of a day of shifts is the web page\'s dayKind', () {
    test('a shift not worked is the red of an absence', () {
      expect(_facts(_morningOnly).kind, DayKind.bad);
      expect(_facts(_afternoonOnly).kind, DayKind.bad);
    });

    test('a shift worked without its arrival check is the dashed amber of a missing check', () {
      expect(_facts(_forgotAfternoon).kind, DayKind.miss);
      expect(_facts(_neverOut).kind, DayKind.miss);
      expect(_facts(_oneCheck).kind, DayKind.miss);
    });

    test('lateness in a shift is the amber of a late day, and the rest is on time', () {
      expect(_facts(_normal).kind, DayKind.warn);
      expect(_facts(_lateAfternoon).kind, DayKind.warn);
      expect(_facts(_veryLate).kind, DayKind.warn);
      expect(_facts(_lunch).kind, DayKind.ok);
      expect(_facts(_dayOff).kind, DayKind.ok);
    });

    test('today is today, and an excused day is leave', () {
      expect(_facts(_openDay).kind, DayKind.now);
      expect(_facts(_excused).kind, DayKind.leave);
    });
  });

  group('a shift\'s line is the web page\'s shiftLine', () {
    test('the arrival, strong when the shift was started late on a working day', () {
      final facts = _facts(_lateAfternoon);
      expect(facts.shiftLine(0).text, '08:27');
      expect(facts.shiftLine(0).strong, isFalse);
      expect(facts.shiftLine(1).kind, ShiftLineKind.arrival);
      expect(facts.shiftLine(1).text, '13:24');
      expect(facts.shiftLine(1).strong, isTrue);
    });

    test('"Vắng", "?" and "-"', () {
      expect(_facts(_morningOnly).shiftLine(1), const ShiftLine(ShiftLineKind.absent, 'Vắng', strong: true));
      expect(_facts(_forgotAfternoon).shiftLine(1), const ShiftLine(ShiftLineKind.unchecked, '?', strong: true));
      expect(_facts(_oneCheck).shiftLine(1), const ShiftLine(ShiftLineKind.none, '-'));
      // Nobody owes a shift on a day off: the afternoon not worked is not "Vắng".
      expect(_facts(_dayOff).shiftLine(1).kind, ShiftLineKind.none);
      // Leave takes the rule away: the line stays, not strong.
      expect(_facts(_excused).shiftLine(1), const ShiftLine(ShiftLineKind.absent, 'Vắng'));
    });

    test('a shift a day does not have is empty', () {
      expect(_facts(_normal).shiftLine(2).text, '');
      expect(_facts(_normal).shiftLine(-1).text, '');
    });
  });

  group('the tile has a line per shift and then the departure (tileTimes)', () {
    test('every case of the test server', () {
      expect(_lines(_facts(_normal)), ['08:24', '13:02', '17:36']);
      expect(_lines(_facts(_lateAfternoon)), ['08:27', '13:24', '17:33']);
      expect(_lines(_facts(_forgotAfternoon)), ['08:20', '?', '17:40']);
      expect(_lines(_facts(_neverOut)), ['08:25', '13:04', '?']);
      expect(_lines(_facts(_morningOnly)), ['08:28', 'Vắng', '12:02']);
      expect(_lines(_facts(_lunch)), ['08:22', '12:58', '17:31']);
      expect(_lines(_facts(_veryLate)), ['10:45', '13:01', '17:35']);
    });

    test('the cases the test server does not have', () {
      expect(_lines(_facts(_afternoonOnly)), ['Vắng', '12:55', '17:32']);
      expect(_lines(_facts(_oneCheck)), ['08:31', '-', '?']);
      expect(_lines(_facts(_dayOff)), ['08:30', '-', '12:00']);
      expect(_lines(_facts(_excused)), ['08:28', 'Vắng', '12:02']);
    });

    test('a day that is not over shows its arrivals so far and no departure', () {
      expect(_lines(_facts(_openDay)), ['08:26', '13:03']);
      final morning = _row(
        '2026-12-10',
        first: '08:26',
        last: null,
        checks: 1,
        isFinal: false,
        shifts: [
          _shift('08:30', '12:00', arrival: _t('2026-12-10', '08:26')),
          _shift('13:00', '17:00'),
        ],
      );
      expect(_lines(_facts(morning)), ['08:26']);
      // A morning missed is said, the afternoon to come is not.
      final afternoon = _row(
        '2026-12-10',
        first: '13:03',
        last: null,
        checks: 1,
        isFinal: false,
        shifts: [
          _shift('08:30', '12:00'),
          _shift('13:00', '17:00', arrival: _t('2026-12-10', '13:03')),
        ],
      );
      expect(_lines(_facts(afternoon)), ['-', '13:03']);
    });

    test('a whole day\'s absence stays one "Vắng"', () {
      final absent = TimesheetDay.fromJson({
        'employee_id': 12,
        'work_date': '2026-12-11',
        'status': 'absent',
        'check_count': 0,
        'attendance_penalty': 'violation',
        'is_final': true,
        'shifts': [
          _shift('08:30', '12:00', present: false, worked: 0),
          _shift('13:00', '17:00', present: false, worked: 0),
        ],
      });
      final facts = _facts(absent, credit: '0');
      expect(facts.hasShifts, isFalse);
      expect(facts.tileLines, const [TileLine('Vắng')]);
      expect(facts.chips, const [DayChip('Vắng', DayChipTone.bad)]);
    });

    test('a day without shifts is drawn as it always was', () {
      final old = TimesheetDay.fromJson({
        'employee_id': 1,
        'work_date': '2026-12-04',
        'status': 'present',
        'first_check': '2026-12-04T08:09:00',
        'last_check': '2026-12-04T17:35:00',
        'check_count': 2,
        'late_minutes': 9,
        'late_penalty': 'quota',
        'is_final': true,
        'shifts': null,
      });
      final facts = _facts(old);
      expect(facts.hasShifts, isFalse);
      expect(_lines(facts), ['08:09', '17:35']);
      expect(facts.chips, const [DayChip('Đi trễ 9 phút', DayChipTone.warn)]);
      expect(facts.description, 'vào 08:09 (trễ), ra 17:35');
    });
  });

  group('the words of the day\'s panel are the web page\'s dayChips', () {
    List<DayChip> chips(TimesheetDay row, {String credit = '1'}) =>
        _facts(row, credit: credit).chips;

    test('lateness is said shift by shift, in the colour of the day\'s verdict', () {
      expect(chips(_normal), const [DayChip('Đi trễ ca chiều 2 phút', DayChipTone.warn)]);
      expect(chips(_lateAfternoon), const [DayChip('Đi trễ ca chiều 24 phút', DayChipTone.bad)]);
      expect(chips(_veryLate, credit: '0.5'), const [
        DayChip('Đi trễ ca sáng 2 giờ 15 phút', DayChipTone.bad),
        DayChip('Đi trễ ca chiều 1 phút', DayChipTone.bad),
        DayChip('Nửa ngày công', DayChipTone.warn),
      ]);
    });

    test('a shift not worked, and one worked without its arrival check', () {
      expect(chips(_morningOnly, credit: '0.5'), const [
        DayChip('Vắng ca chiều', DayChipTone.bad),
        DayChip('Nửa ngày công', DayChipTone.warn),
      ]);
      expect(chips(_afternoonOnly, credit: '0.5'), const [
        DayChip('Vắng ca sáng', DayChipTone.bad),
        DayChip('Nửa ngày công', DayChipTone.warn),
      ]);
      expect(chips(_forgotAfternoon), const [
        DayChip('Thiếu lượt ca chiều', DayChipTone.warn),
      ]);
    });

    test('a return from lunch with no check-out after it is "Thiếu giờ ra"', () {
      expect(chips(_neverOut, credit: '?'), const [
        DayChip('Đi trễ ca chiều 4 phút', DayChipTone.warn),
        DayChip('Thiếu giờ ra', DayChipTone.warn),
      ]);
      expect(chips(_oneCheck, credit: '?'), const [
        DayChip('Đi trễ ca sáng 1 phút', DayChipTone.warn),
        DayChip('Thiếu giờ ra', DayChipTone.warn),
      ]);
    });

    test('lunch out and in, a day off, today and a day of leave', () {
      expect(chips(_lunch), isEmpty);
      expect(chips(_dayOff, credit: '0.5'), const [
        DayChip('Nửa ngày công', DayChipTone.warn),
        DayChip('Ngày nghỉ', DayChipTone.neutral),
      ]);
      expect(_facts(_openDay, credit: '').chips, isEmpty);
      // Leave says why the afternoon was not worked: no "Vắng ca chiều".
      expect(chips(_excused, credit: '0.5'), const [
        DayChip('Nửa ngày công', DayChipTone.neutral),
        DayChip('Nghỉ phép nửa buổi', DayChipTone.ok),
      ]);
    });
  });

  group('what a screen reader says is the web page\'s describeDay', () {
    test('every shift by name, then the departure', () {
      // Late is "(trễ)" whether it spent an allowance or not, as for a day without
      // shifts: the web page draws such a time bold.
      expect(_facts(_normal).description, 'vào ca sáng 08:24, vào ca chiều 13:02 (trễ), ra 17:36');
      expect(_facts(_lateAfternoon).description, 'vào ca sáng 08:27, vào ca chiều 13:24 (trễ), ra 17:33');
      expect(_facts(_forgotAfternoon).description, 'vào ca sáng 08:20, thiếu lượt ca chiều, ra 17:40');
      expect(_facts(_neverOut).description, 'vào ca sáng 08:25, vào ca chiều 13:04 (trễ), ra không có');
      expect(_facts(_morningOnly).description, 'vào ca sáng 08:28, vắng ca chiều, ra 12:02');
      expect(_facts(_afternoonOnly).description, 'vắng ca sáng, vào ca chiều 12:55, ra 17:32');
      expect(_facts(_veryLate).description, 'vào ca sáng 10:45 (trễ), vào ca chiều 13:01 (trễ), ra 17:35');
      expect(_facts(_openDay).description, 'vào ca sáng 08:26, vào ca chiều 13:03, chưa chấm công ra');
      expect(_facts(_excused).description, 'vào ca sáng 08:28, vắng ca chiều, ra 12:02, nghỉ phép nửa buổi');
      expect(_facts(_lunch).semanticLabel, 'Ngày 8: vào ca sáng 08:22, vào ca chiều 12:58, ra 17:31');
    });
  });

  group('which check started which shift', () {
    test('matched by time, and the departure only when it is known', () {
      final facts = _facts(_lunch);
      expect(facts.shiftStartedAt(DateTime(2026, 12, 8, 8, 22)), 0);
      expect(facts.shiftStartedAt(DateTime(2026, 12, 8, 12, 6)), isNull);
      expect(facts.shiftStartedAt(DateTime(2026, 12, 8, 12, 58)), 1);
      expect(facts.departureState, DepartureState.known);
      expect(_facts(_neverOut).departureState, DepartureState.unknown);
      expect(_facts(_openDay).departureState, DepartureState.open);
    });
  });

  group('a list of violations reads a day of shifts the way the workbook does', () {
    ViolationDay day(TimesheetDay row, {String credit = '1'}) =>
        ViolationDay(_facts(row, credit: credit));

    test('the words are violation_chips: the day\'s lateness whole, the shift by name', () {
      expect(day(_morningOnly).tags, const [DayChip('Vắng ca chiều', DayChipTone.bad)]);
      expect(day(_afternoonOnly).tags, const [DayChip('Vắng ca sáng', DayChipTone.bad)]);
      expect(day(_forgotAfternoon).tags, const [DayChip('Thiếu lượt ca chiều', DayChipTone.warn)]);
      expect(day(_neverOut).tags, const [DayChip('Thiếu giờ ra', DayChipTone.warn)]);
      expect(day(_lateAfternoon).tags, const [DayChip('Đi trễ 24 phút', DayChipTone.bad)]);
      expect(day(_veryLate).tags, const [DayChip('Đi trễ 2 giờ 16 phút', DayChipTone.bad)]);
    });

    test('"Vắng" has the days with a shift not worked, "Thiếu lượt chấm công" those with a shift not checked', () {
      expect(day(_morningOnly).matches(ViolationFilter.absent), isTrue);
      expect(day(_morningOnly).matches(ViolationFilter.missing), isFalse);
      expect(day(_forgotAfternoon).matches(ViolationFilter.missing), isTrue);
      expect(day(_forgotAfternoon).matches(ViolationFilter.absent), isFalse);
      expect(day(_neverOut).matches(ViolationFilter.missing), isTrue);
      expect(day(_lateAfternoon).matches(ViolationFilter.absent), isFalse);
      expect(day(_lateAfternoon).matches(ViolationFilter.missing), isFalse);
      expect(day(_morningOnly).absentDays, 0.5);
    });

    test('the line under the date: the day\'s two ends, then what its shifts add', () {
      expect(day(_lateAfternoon).timesLine, '08:27 đến 17:33, chiều 13:24');
      expect(day(_morningOnly).timesLine, '08:28 đến 12:02, vắng chiều');
      expect(day(_afternoonOnly).timesLine, '12:55 đến 17:32, vắng sáng');
      expect(day(_forgotAfternoon).timesLine, '08:20 đến 17:40, chiều ?');
      expect(day(_neverOut).timesLine, '08:25, chiều 13:04');
      expect(day(_neverOut).shiftNote!.text, 'Chiều');
      expect(day(_neverOut).shiftNote!.clock, const DayClock('13:04'));
    });

    test('a person\'s total counts a shift not worked as half a day of absence', () {
      expect(violationTotal([day(_morningOnly)]), const ViolationTotal('0.5 ngày vắng', DayChipTone.bad));
      expect(
        violationTotal([day(_forgotAfternoon), day(_neverOut)]),
        const ViolationTotal('2 ngày thiếu lượt', DayChipTone.warn),
      );
      expect(
        violationTotal([day(_morningOnly), day(_forgotAfternoon)]),
        const ViolationTotal('0.5 vắng · 1 thiếu', DayChipTone.bad),
      );
      // Only missing departures: the words they always had.
      expect(violationTotal([day(_neverOut)]), const ViolationTotal('1 ngày thiếu giờ ra', DayChipTone.warn));
      expect(
        violationTotal([day(_morningOnly), day(_lateAfternoon), day(_forgotAfternoon)]),
        const ViolationTotal('3 vi phạm', DayChipTone.bad),
      );
      expect(absentDaysText([day(_morningOnly), day(_afternoonOnly)]), '1');
    });
  });

  group('the day list of a day with shifts', () {
    Map<String, dynamic> cell(TimesheetDay row, {String credit = '1'}) => {
      'date': '2026-12-0${row.workDate.day}',
      'day': row.workDate.day,
      'day_off': false,
      'is_today': false,
      'text': credit,
      'status': row.status.wire,
      'first_check': row.firstCheck == null
          ? null
          : '${row.firstCheck!.hour.toString().padLeft(2, '0')}:${row.firstCheck!.minute.toString().padLeft(2, '0')}',
      'last_check': row.lastCheck == null
          ? null
          : '${row.lastCheck!.hour.toString().padLeft(2, '0')}:${row.lastCheck!.minute.toString().padLeft(2, '0')}',
      'check_count': row.checkCount,
      'late_minutes': row.lateMinutes,
      'late_penalty': row.latePenalty.wire,
      'early_penalty': row.earlyPenalty.wire,
      'attendance_penalty': row.attendancePenalty.wire,
      'is_final': row.isFinal,
      'excused': false,
      'policy_id': 27,
      'shifts': [
        for (final fact in row.shifts!)
          {
            'start': fact.span.start.format(),
            'end': fact.span.end.format(),
            'arrival_at': fact.arrival?.toIso8601String(),
            'present': fact.present,
            'assumed': fact.assumed,
            'worked_minutes': fact.workedMinutes,
            'late_minutes': fact.lateMinutes,
          },
      ],
      'absent_shifts': row.absentShifts,
      'unchecked_shifts': row.uncheckedShifts,
    };

    CompanyMonth month(Map<String, Map<String, dynamic>> people) => CompanyMonth.fromJson({
      'year': 2026,
      'month': 12,
      'today': '2026-12-10',
      'rows': [
        for (final (i, entry) in people.entries.indexed)
          {
            'employee_id': i + 1,
            'employee_code': 'NV${i + 1}',
            'full_name': entry.key,
            'group_name': 'BIM',
            'cells': [entry.value],
          },
      ],
      'policies': {
        '27': {
          'start_time': '08:30',
          'end_time': '17:00',
          'shifts': [
            {'start': '08:30', 'end': '12:00'},
            {'start': '13:00', 'end': '17:00'},
          ],
        },
      },
    });

    test('a column for the afternoon, the lines of the shifts, and the kinds that count them', () {
      final roster = DayRoster.of(
        month({
          'Bình': cell(_neverOut, credit: '?'),
          'An': cell(_lunch),
        }),
        DateTime(2026, 12, 4),
      );
      expect(roster.withShifts, isTrue);
      final binh = roster.people.firstWhere((p) => p.name == 'Bình');
      expect(binh.arrivalText, '08:25');
      expect(binh.shiftLine(1)!.text, '13:04');
      expect(binh.departureText, '?');
      expect(roster.hoursText(month({'Bình': cell(_neverOut)}), roster.people), '08:30 - 12:00, 13:00 - 17:00');
      expect(roster.countOf(DayFilter.missing), 1);
    });

    test('"Vắng" and "Thiếu lượt chấm công" count the shifts too', () {
      final absent = DayRoster.of(month({'Lan': cell(_morningOnly, credit: '0.5')}), DateTime(2026, 12, 7));
      expect(absent.countOf(DayFilter.absent), 1);
      expect(absent.countOf(DayFilter.missing), 0);
      final missing = DayRoster.of(month({'Lan': cell(_forgotAfternoon)}), DateTime(2026, 12, 3));
      expect(missing.countOf(DayFilter.missing), 1);
      expect(missing.countOf(DayFilter.absent), 0);
      expect(DayFilter.missing.label, 'Thiếu lượt chấm công');
    });

    test('a day not over leaves the afternoon it has not come to empty', () {
      final row = _row(
        '2026-12-09',
        first: '08:26',
        last: null,
        checks: 1,
        isFinal: false,
        shifts: [
          _shift('08:30', '12:00', arrival: _t('2026-12-09', '08:26')),
          _shift('13:00', '17:00'),
        ],
      );
      final roster = DayRoster.of(month({'Lan': cell(row, credit: '')}), DateTime(2026, 12, 9));
      final lan = roster.people.single;
      expect(lan.arrivalText, '08:26');
      expect(lan.shiftLine(1), isNull);
      expect(lan.departureText, isNull);
    });
  });

  group('what HR may type on a day of shifts', () {
    final now = DateTime(2026, 12, 10, 18);

    test('the latest check of a day with no departure is the afternoon\'s arrival', () {
      expect(latestCheckOf(_facts(_neverOut)), DateTime(2026, 12, 4, 13, 4));
      expect(latestCheckOf(_facts(_lunch)), DateTime(2026, 12, 8, 17, 31));
    });

    test('"Sửa giờ vào ca chiều": in the afternoon\'s window, first in it', () {
      String? problem(TimesheetDay row, String hm, {int lead = 30}) {
        final facts = _facts(row);
        final parts = hm.split(':').map(int.parse).toList();
        return shiftArrivalProblem(
          moment: DateTime(facts.date.year, facts.date.month, facts.date.day, parts[0], parts[1]),
          now: now,
          facts: facts,
          index: 1,
          leadMinutes: lead,
        );
      }

      // 03/12, the afternoon worked without its arrival, left at 17:40.
      expect(problem(_forgotAfternoon, '13:00'), isNull);
      expect(problem(_forgotAfternoon, '12:30'), isNull);
      expect(problem(_forgotAfternoon, '12:29'), 'Giờ vào ca chiều phải từ 12:30 đến trước 17:00.');
      expect(problem(_forgotAfternoon, '17:00'), 'Giờ vào ca chiều phải từ 12:30 đến trước 17:00.');
      expect(problem(_forgotAfternoon, '12:00', lead: 90), isNull);
      // 02/12, back at 13:24: an earlier one only.
      expect(problem(_lateAfternoon, '13:00'), isNull);
      expect(problem(_lateAfternoon, '13:30'), 'Giờ vào ca chiều phải trước 13:24.');
      // 07/12, home at 12:02: nothing comes after the new check, so the server reads it
      // as the return only from 13:00 until the middle of the afternoon.
      expect(problem(_morningOnly, '13:00'), isNull);
      expect(problem(_morningOnly, '15:00'), isNull);
      expect(problem(_morningOnly, '12:45'), 'Giờ vào ca chiều phải từ 13:00 đến 15:00.');
      expect(problem(_morningOnly, '15:01'), 'Giờ vào ca chiều phải từ 13:00 đến 15:00.');
      // A day still open: the departure is still to come.
      expect(
        shiftArrivalProblem(
          moment: DateTime(2026, 12, 10, 12, 45),
          now: now,
          facts: _facts(_row(
            '2026-12-10',
            first: '08:26',
            last: null,
            checks: 1,
            isFinal: false,
            shifts: [
              _shift('08:30', '12:00', arrival: _t('2026-12-10', '08:26')),
              _shift('13:00', '17:00'),
            ],
          )),
          index: 1,
          leadMinutes: 30,
        ),
        isNull,
      );
      // Not before it has come.
      expect(
        shiftArrivalProblem(
          moment: DateTime(2026, 12, 10, 13),
          now: DateTime(2026, 12, 10, 12),
          facts: _facts(_openDay),
          index: 1,
          leadMinutes: 30,
        ),
        'Giờ này chưa tới.',
      );
    });

    test('"Sửa giờ ra": not where the server would take it for the return from lunch', () {
      String? problem(TimesheetDay row, String hm) {
        final facts = _facts(row);
        final parts = hm.split(':').map(int.parse).toList();
        return shiftDepartureProblem(
          moment: DateTime(facts.date.year, facts.date.month, facts.date.day, parts[0], parts[1]),
          facts: facts,
          leadMinutes: 30,
        );
      }

      // 07/12: nothing in the afternoon's window yet.
      expect(problem(_morningOnly, '12:45'), isNull);
      expect(problem(_morningOnly, '14:00'), 'Giờ ra phải trước 13:00 hoặc sau 15:00.');
      expect(problem(_morningOnly, '15:01'), isNull);
      expect(problem(_morningOnly, '17:30'), isNull);
      // 04/12: the afternoon has its arrival, so any later check is the departure.
      expect(problem(_neverOut, '14:00'), isNull);
      // A day off: the last check is the departure, whatever its time.
      expect(problem(_dayOff, '14:00'), isNull);
    });

    test('"Sửa giờ vào" on a day of shifts is the morning\'s', () {
      expect(
        morningArrivalProblem(moment: DateTime(2026, 12, 3, 12, 40), facts: _facts(_afternoonOnly)),
        'Giờ vào phải trước 12:00.',
      );
      expect(morningArrivalProblem(moment: DateTime(2026, 12, 3, 8, 30), facts: _facts(_afternoonOnly)), isNull);
      expect(morningArrivalProblem(moment: DateTime(2026, 12, 4, 13), facts: _facts(_row(
        '2026-12-04',
        first: '14:00',
        shifts: const [],
      ))), isNull);
    });

    test('who has "Sửa giờ vào ca chiều"', () {
      DayActionSet of(Role role, DayFacts facts) =>
          DayActionRules(role: role, myId: 99).of(facts, 12);

      expect(of(Role.hr, _facts(_morningOnly)).afternoon, isTrue);
      expect(of(Role.admin, _facts(_openDay)).afternoon, isTrue);
      expect(of(Role.employee, _facts(_morningOnly)).afternoon, isFalse);
      expect(of(Role.manager, _facts(_morningOnly)).afternoon, isFalse);
      // Nobody owes a shift on a day off.
      expect(of(Role.hr, _facts(_dayOff)).afternoon, isFalse);
      expect(of(Role.hr, _facts(_dayOff, dayOff: true)).afternoon, isFalse);
      // A day without shifts has no afternoon to start.
      final old = TimesheetDay.fromJson({
        'work_date': '2026-12-04',
        'status': 'present',
        'first_check': '2026-12-04T08:00:00',
        'last_check': '2026-12-04T17:30:00',
        'check_count': 2,
        'is_final': true,
      });
      expect(of(Role.hr, _facts(old)).afternoon, isFalse);
      expect(of(Role.hr, _facts(old)).isEmpty, isFalse);
      expect(TimeEdit.afternoon.title, 'Sửa giờ vào ca chiều');
      expect(TimeEdit.afternoon.label, 'Giờ vào ca chiều');
    });
  });

  test('the names of the shifts', () {
    expect([for (var i = 0; i < 4; i++) shiftName(i)], ['ca sáng', 'ca chiều', 'ca tối', 'ca 4']);
    expect(shiftLabel(1), 'Ca chiều');
    expect(
      shiftsText(const [
        ShiftSpan(ClockTime(8, 30), ClockTime(12, 0)),
        ShiftSpan(ClockTime(13, 0), ClockTime(17, 0)),
      ]),
      '08:30 - 12:00, 13:00 - 17:00',
    );
  });
}
