import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/employee_month.dart';
import 'package:flutter_application_1/pages/history/violations.dart';

/// The Vi phạm list of an employee's own month, and the pieces of a day's words it
/// is made from.
///
/// The list is the days the server judged a violation, read from the penalties the
/// server sent: this file checks that it keeps exactly those, says each in the words
/// of the page (decisions D1 and D5), and does not count a day the page would not.

final _today = DateTime(2026, 11, 23);

/// A row as `GET /timesheets` sends it.
TimesheetDay _row(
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
  // The calendar day of the last check, when it is not [date] (after midnight).
  String? lastDate,
}) => TimesheetDay.fromJson({
  'employee_id': 12,
  'work_date': date,
  'status': status,
  'first_check': first == null ? null : '${date}T$first:00',
  'last_check': last == null ? null : '${lastDate ?? date}T$last:00',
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
});

EmployeeMonth _month(List<TimesheetDay> rows) => EmployeeMonth(
  month: DateTime(2026, 11),
  rows: rows,
  allowance: const AllowanceUsage(
    lateUsed: 0,
    lateTotal: 3,
    lateRemaining: 3,
    earlyUsed: 0,
    earlyTotal: 2,
    earlyRemaining: 2,
    violations: 4,
  ),
  sheet: const MonthSheet(
    lateCount: 0,
    lateViolations: 0,
    earlyCount: 0,
    earlyViolations: 0,
    days: [],
  ),
);

/// A month with every kind of day: four violations, and the days that must not be
/// listed beside them.
List<TimesheetDay> _november() => [
  // A violation: left 37 minutes early.
  _row(
    '2026-11-03',
    first: '07:46',
    last: '16:53',
    early: 37,
    earlyPenalty: 'violation',
  ),
  // Late within the allowance: not a violation, though it is on the calendar.
  _row('2026-11-04', first: '08:09', last: '17:30', late: 9, latePenalty: 'quota'),
  // Excused leave: the server wrote no penalty for it.
  _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
  // A whole day absent.
  _row(
    '2026-11-06',
    status: 'absent',
    first: null,
    last: null,
    checks: 0,
    attendance: 'violation',
  ),
  // Both late and early, each past the grace window.
  _row(
    '2026-11-12',
    first: '08:44',
    last: '17:25',
    late: 44,
    latePenalty: 'violation',
    early: 5,
    earlyPenalty: 'violation',
  ),
  // One check, no departure.
  _row(
    '2026-11-18',
    status: 'missing_check',
    first: '07:49',
    last: null,
    checks: 1,
    attendance: 'violation',
  ),
  // An ordinary day, and today, which is not over.
  _row('2026-11-17'),
  _row('2026-11-23', isFinal: false, first: '05:17', last: null, checks: 1),
];

List<ViolationDay> _list() => violationDaysOf(_month(_november()), _today);

List<String> _titles(Iterable<ViolationDay> days) => [
  for (final day in days) day.title,
];

void main() {
  group('which days are in the list', () {
    test('the days the server judged a violation, oldest first', () {
      expect(_titles(_list()), [
        'Thứ 3, 03/11',
        'Thứ 6, 06/11',
        'Thứ 5, 12/11',
        'Thứ 4, 18/11',
      ]);
    });

    test('not a late day that spent an allowance, an excused day, a clean day or today', () {
      final titles = _titles(_list());
      expect(titles, isNot(contains('Thứ 4, 04/11')));
      expect(titles, isNot(contains('Thứ 5, 05/11')));
      expect(titles, isNot(contains('Thứ 3, 17/11')));
      expect(titles, isNot(contains('Thứ 2, 23/11')));
    });

    test('as many as the server counts in the calendar\'s "Vi phạm"', () {
      // `/timesheets/allowances` counts the judged days with a violation on any axis.
      // The list is those days.
      expect(_list(), hasLength(4));
    });

    test('a month with none has none', () {
      expect(
        violationDaysOf(_month([_row('2026-11-02'), _row('2026-11-03')]), _today),
        isEmpty,
      );
      expect(violationDaysOf(_month(const []), _today), isEmpty);
    });

    test('a day that is not final is never listed, whatever its penalties say', () {
      final month = _month([
        _row(
          '2026-11-20',
          isFinal: false,
          late: 30,
          latePenalty: 'violation',
        ),
      ]);
      expect(violationDaysOf(month, _today), isEmpty);
    });
  });

  group('the chips', () {
    List<String> kept(ViolationFilter filter) => _titles(
      _list().where((day) => day.matches(filter)),
    );

    test('are the five of decisions D1 and D5, in the boards\' order', () {
      expect([for (final f in ViolationFilter.values) f.label], [
        'Tất cả',
        'Đi trễ',
        'Về sớm',
        'Vắng',
        'Thiếu lượt chấm công',
      ]);
    });

    test('"Tất cả" keeps every day', () {
      expect(kept(ViolationFilter.all), hasLength(4));
    });

    test('"Đi trễ" keeps the days late past the allowance or the grace window', () {
      expect(kept(ViolationFilter.late), ['Thứ 5, 12/11']);
    });

    test('"Về sớm" keeps the days that were left early past the allowance', () {
      expect(kept(ViolationFilter.early), ['Thứ 3, 03/11', 'Thứ 5, 12/11']);
    });

    test('"Vắng" and "Thiếu giờ ra" are the two halves of the attendance axis', () {
      expect(kept(ViolationFilter.absent), ['Thứ 6, 06/11']);
      expect(kept(ViolationFilter.missing), ['Thứ 4, 18/11']);
    });
  });

  group('the line of one day', () {
    ViolationDay day(String title) => _list().firstWhere((d) => d.title == title);

    test('the date, and the arrival with the departure under it', () {
      final early = day('Thứ 3, 03/11');
      // In words, as a screen reader says it: the line draws an arrow between the
      // two times, and "đến" is what it means (decision D143).
      expect(early.timesLine, '07:46 đến 16:53');
      expect(early.tags.map((t) => t.label), ['Về sớm 37 phút']);
      expect(early.tags.single.tone, DayChipTone.bad);
    });

    test('a departure after midnight is said "hôm sau", with no arrow, no brackets and no "+1" (D143)', () {
      final month = _month([
        _row(
          '2026-11-12',
          first: '08:45',
          last: '03:58',
          lastDate: '2026-11-13',
          late: 45,
          latePenalty: 'violation',
        ),
      ]);
      final night = violationDaysOf(month, _today).single;
      expect(night.timesLine, '08:45 đến 03:58 hôm sau');
      for (final drawn in ['→', '(', ')', '+1']) {
        expect(night.timesLine, isNot(contains(drawn)), reason: drawn);
      }
      // What the line draws: the two times, the second with its small mark.
      expect(night.clocks!.departure, const DayClock('03:58', nextDay: true));
    });

    test('an absence has no times, and says there were no checks (D5)', () {
      final absent = day('Thứ 6, 06/11');
      expect(absent.timesLine, 'Không có lượt chấm công');
      expect(absent.tags.map((t) => t.label), ['Vắng']);
      expect(absent.tags.single.tone, DayChipTone.bad);
    });

    test('no departure is the arrival alone, with no arrow and no dash (D4)', () {
      final missing = day('Thứ 4, 18/11');
      expect(missing.timesLine, '07:49');
      expect(missing.timesLine, isNot(contains('→')));
      expect(missing.timesLine, isNot(contains('đến')));
      expect(missing.timesLine, isNot(contains('--')));
      expect(missing.tags.map((t) => t.label), ['Thiếu giờ ra']);
      // Amber, as the page draws it, and not red.
      expect(missing.tags.single.tone, DayChipTone.warn);
    });

    test('a day that broke two rules has a tag for each', () {
      final both = day('Thứ 5, 12/11');
      expect(both.tags.map((t) => t.label), ['Đi trễ 44 phút', 'Về sớm 5 phút']);
      expect(both.tags.every((t) => t.tone == DayChipTone.bad), isTrue);
    });

    test('a tag only for what was a violation, not for a late day that was within the allowance', () {
      // Late and early, but only the early one is a violation.
      final month = _month([
        _row(
          '2026-11-09',
          first: '08:14',
          last: '17:00',
          late: 14,
          latePenalty: 'quota',
          early: 90,
          earlyPenalty: 'violation',
        ),
      ]);
      final only = violationDaysOf(month, _today).single;
      expect(only.tags.map((t) => t.label), ['Về sớm 1 giờ 30 phút']);
    });

  });

  group('the words the list is made of, on one day (DayFacts)', () {
    DayFacts facts(TimesheetDay row) =>
        DayFacts(date: dateOnly(row.workDate), today: _today, row: row);

    test('"Đi trễ" is red when the server called it a violation, amber when it spent an allowance', () {
      expect(
        facts(_row('2026-11-09', late: 9, latePenalty: 'violation')).lateChip,
        const DayChip('Đi trễ 9 phút', DayChipTone.bad),
      );
      expect(
        facts(_row('2026-11-09', late: 9, latePenalty: 'quota')).lateChip,
        const DayChip('Đi trễ 9 phút', DayChipTone.warn),
      );
    });

    test('"Về sớm" is the same, with the hours spelt out from an hour up', () {
      expect(
        facts(_row('2026-11-09', early: 65, earlyPenalty: 'violation')).earlyChip,
        const DayChip('Về sớm 1 giờ 5 phút', DayChipTone.bad),
      );
    });

    test('no lateness to report on a day on time, not judged, absent or excused', () {
      expect(facts(_row('2026-11-09')).lateChip, isNull);
      expect(
        facts(_row('2026-11-09', late: 9, latePenalty: 'quota', isFinal: false)).lateChip,
        isNull,
      );
      expect(
        facts(_row('2026-11-09', status: 'absent', first: null, last: null, checks: 0)).lateChip,
        isNull,
      );
      expect(
        facts(_row('2026-11-09', late: 9, excusedBy: 1)).lateChip,
        isNull,
      );
      expect(facts(_row('2026-11-09')).earlyChip, isNull);
    });

    test('"Vắng" is red, and plain once the day is excused', () {
      final absent = _row('2026-11-09', status: 'absent', first: null, last: null, checks: 0);
      expect(
        facts(absent).absentChip,
        const DayChip('Vắng', DayChipTone.bad),
      );
      expect(
        facts(
          _row('2026-11-09', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
        ).absentChip,
        const DayChip('Vắng', DayChipTone.neutral),
      );
      expect(facts(_row('2026-11-09')).absentChip, isNull);
    });

    test('"Thiếu giờ ra" is amber on a final day with one check, and nothing otherwise', () {
      final missing = _row(
        '2026-11-09',
        status: 'missing_check',
        last: null,
        checks: 1,
      );
      expect(
        facts(missing).missingChip,
        const DayChip('Thiếu giờ ra', DayChipTone.warn),
      );
      expect(
        facts(
          _row('2026-11-09', status: 'missing_check', last: null, checks: 1, isFinal: false),
        ).missingChip,
        isNull,
      );
      expect(facts(_row('2026-11-09')).missingChip, isNull);
    });

    test('the day panel says what it said before, in the same order', () {
      // The four chips were folded into the single list the panel prints. A day with
      // all of them keeps the page's order: late, early, no departure.
      final row = _row(
        '2026-11-09',
        first: '08:44',
        last: null,
        status: 'missing_check',
        checks: 1,
        late: 44,
        latePenalty: 'violation',
        attendance: 'violation',
      );
      expect(facts(row).chips.map((c) => c.label), [
        'Đi trễ 44 phút',
        'Thiếu giờ ra',
      ]);
    });

    test('the short title has no year, and a Sunday is "Chủ Nhật"', () {
      expect(shortDayTitle(DateTime(2026, 11, 19)), 'Thứ 5, 19/11');
      expect(shortDayTitle(DateTime(2026, 11, 22)), 'Chủ Nhật, 22/11');
      expect(shortDayTitle(DateTime(2026, 11, 3)), 'Thứ 3, 03/11');
    });

    test('the signature changes when the checks of the day do', () {
      final one = facts(_row('2026-11-09', last: null, checks: 1));
      final two = facts(_row('2026-11-09'));
      expect(one.signature, isNot(two.signature));
      expect(two.signature, facts(_row('2026-11-09')).signature);
    });
  });
}
