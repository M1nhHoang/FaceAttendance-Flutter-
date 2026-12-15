import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/employee_month.dart';
import 'package:flutter_application_1/pages/history/month_calendar.dart';
import 'package:flutter_application_1/theme/app_palette.dart';

/// What the calendar and the day panel make of a row the server judged.
///
/// Every expectation here is the web page's own rule (`web/admin/app.js`:
/// `dayKind`, `departureOf`, `leaveText`, `dayChips`, `describeDay`), restated over
/// the fields `GET /timesheets` carries. The point of the file is that the phone
/// and the page cannot disagree about a day, and that the app never decides one
/// for itself.

final _today = DateTime(2026, 11, 23);

/// A row as `GET /timesheets` sends it. Everything the app reads is a parameter.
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
  String? reason,
  bool lastNextDay = false,
}) {
  String? at(String? hm, {bool next = false}) {
    if (hm == null) return null;
    final day = next ? DateTime.parse(date).add(const Duration(days: 1)) : null;
    final shown = day == null
        ? date
        : '${day.year}-${day.month.toString().padLeft(2, '0')}-'
              '${day.day.toString().padLeft(2, '0')}';
    return '${shown}T$hm:00';
  }

  return TimesheetDay.fromJson({
    'employee_id': 12,
    'work_date': date,
    'status': status,
    'first_check': at(first),
    'last_check': at(last, next: lastNextDay),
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
  });
}

DayFacts _facts(
  TimesheetDay? row, {
  DateTime? date,
  DateTime? today,
  SheetDay? sheet,
}) {
  final day = date ?? (row == null ? _today : dateOnly(row.workDate));
  return DayFacts(date: day, today: today ?? _today, row: row, sheet: sheet);
}

/// What the admin page's grid says about a day: its credit, and whether it is a day
/// off.
SheetDay _sheetDay(DateTime date, {String credit = '', bool dayOff = false}) =>
    SheetDay(date: date, credit: credit, dayOff: dayOff);

/// A month's grid with the given counts and no days.
MonthSheet _sheet({
  int late = 0,
  int? lateQuota = 3,
  int lateViolations = 0,
  int early = 0,
  int? earlyQuota = 2,
  int earlyViolations = 0,
  List<SheetDay> days = const [],
}) => MonthSheet(
  lateCount: late,
  lateQuota: lateQuota,
  lateViolations: lateViolations,
  earlyCount: early,
  earlyQuota: earlyQuota,
  earlyViolations: earlyViolations,
  days: days,
);

/// A day in the past, which is what most of these are about.
DayFacts _past(TimesheetDay row) => _facts(row);

void main() {
  group('the colour of a day is the web page\'s dayKind', () {
    test('a day with no row is only a number, unless it is today', () {
      expect(_facts(null, date: DateTime(2026, 11, 22)).kind, isNull);
      expect(_facts(null, date: DateTime(2026, 11, 30)).kind, isNull);
      expect(_facts(null, date: _today).kind, DayKind.now);
    });

    test('a day that is not final is never judged', () {
      // Today: still in progress.
      expect(
        _facts(
          _row('2026-11-23', isFinal: false, last: null, checks: 1),
          date: _today,
        ).kind,
        DayKind.now,
      );
      // A past day the closing job has not reached.
      expect(
        _past(_row('2026-11-20', isFinal: false, last: null, checks: 1)).kind,
        DayKind.open,
      );
      // Even a late arrival on such a day is not painted as late: the server has
      // given it no verdict.
      expect(
        _past(_row('2026-11-20', isFinal: false, late: 9)).kind,
        DayKind.open,
      );
    });

    test('the checks come in the page\'s order', () {
      // Excused beats everything, so an absence with leave is green, not red.
      expect(
        _past(
          _row(
            '2026-11-05',
            status: 'absent',
            first: null,
            last: null,
            checks: 0,
            excusedBy: 1,
            reason: 'Nghỉ phép có đơn đã duyệt',
          ),
        ).kind,
        DayKind.leave,
      );
      expect(
        _past(_row('2026-11-11', excusedBy: 1, late: 9)).kind,
        DayKind.leave,
      );
      expect(
        _past(
          _row('2026-11-12', status: 'absent', first: null, last: null, checks: 0),
        ).kind,
        DayKind.bad,
      );
      // A missing check outranks lateness, as it does on the page.
      expect(
        _past(
          _row('2026-11-18', status: 'missing_check', last: null, checks: 1, late: 1),
        ).kind,
        DayKind.miss,
      );
      expect(_past(_row('2026-11-03', late: 9)).kind, DayKind.warn);
      expect(_past(_row('2026-11-17', early: 5)).kind, DayKind.warn);
      expect(_past(_row('2026-11-04')).kind, DayKind.ok);
      expect(_past(_row('2026-11-06', status: 'day_off')).kind, DayKind.ok);
    });

    test('a day can be opened when it has a row or is today', () {
      expect(_facts(null, date: DateTime(2026, 11, 22)).isOpenable, isFalse);
      expect(_facts(null, date: _today).isOpenable, isTrue);
      expect(_past(_row('2026-11-04')).isOpenable, isTrue);
    });

    test('the open kind has the web page\'s colours', () {
      final open = DayKind.open.colors;
      expect(open.fill, const Color(0xFFF9FAFB));
      expect(open.border, const Color(0xFFD0D5DD));
      expect(open.ink, const Color(0xFF475467));
      expect(open.dashed, isFalse);
    });
  });

  group('what a tile says', () {
    test('an ordinary day shows both times', () {
      expect(
        _past(_row('2026-11-04', first: '07:50', last: '17:36')).tileLines,
        const [TileLine('07:50'), TileLine('17:36')],
      );
    });

    test('a day with one check shows a question mark where the departure is', () {
      expect(
        _past(
          _row('2026-11-12', status: 'missing_check', first: '07:37', last: null, checks: 1),
        ).tileLines,
        const [TileLine('07:37'), TileLine('?')],
      );
    });

    test('today shows an ellipsis until the day is over', () {
      expect(
        _facts(
          _row('2026-11-23', isFinal: false, first: '08:06', last: null, checks: 1),
          date: _today,
        ).tileLines,
        const [TileLine('08:06'), TileLine('…')],
      );
      // More than one check today is still no departure: the last may be lunch.
      expect(
        _facts(
          _row('2026-11-23', isFinal: false, first: '08:06', last: '12:00'),
          date: _today,
        ).tileLines,
        const [TileLine('08:06'), TileLine('…')],
      );
    });

    test('an absence says so, and keeps saying so when it is excused', () {
      final absent = _row(
        '2026-11-12',
        status: 'absent',
        first: null,
        last: null,
        checks: 0,
      );
      expect(_past(absent).tileLines, const [TileLine('Vắng')]);

      final onLeave = _row(
        '2026-11-05',
        status: 'absent',
        first: null,
        last: null,
        checks: 0,
        excusedBy: 1,
        reason: 'Nghỉ phép có đơn đã duyệt',
      );
      expect(_past(onLeave).tileLines, const [TileLine('Vắng')]);
    });

    test('a half day of leave keeps its real times', () {
      expect(
        _past(
          _row('2026-11-11', first: '07:42', last: '17:34', excusedBy: 1, reason: 'Nghỉ phép nửa ngày'),
        ).tileLines,
        const [TileLine('07:42'), TileLine('17:34')],
      );
    });

    test('a departure after midnight is marked, as the page marks it', () {
      final facts = _past(_row('2026-11-10', first: '19:00', last: '01:15', lastNextDay: true));
      expect(facts.tileLines.last, const TileLine('01:15', nextDay: true));
      // What a screen reader says for the small "+1" the page draws: the words, with
      // no brackets (decision D143).
      expect(facts.departure!.text, '01:15 hôm sau');
      expect(facts.departure!.hm, '01:15');
    });

    test('the sentence a screen reader says for that day reads "hôm sau" in words (D143)', () {
      final facts = _past(_row('2026-11-10', first: '19:00', last: '01:15', lastNextDay: true));
      expect(facts.description, 'vào 19:00, ra 01:15 hôm sau');
      expect(facts.semanticLabel, 'Ngày 10: vào 19:00, ra 01:15 hôm sau');
      for (final drawn in ['(hôm sau)', '+1', '→']) {
        expect(facts.semanticLabel, isNot(contains(drawn)), reason: drawn);
      }
      // A time on the work date itself says nothing more.
      expect(facts.arrival!.text, '19:00');
    });

    test('a day with nothing in it has no lines', () {
      expect(_facts(null, date: DateTime(2026, 11, 22)).tileLines, isEmpty);
      expect(_facts(null, date: _today).tileLines, isEmpty);
    });
  });

  group('the departure', () {
    test('open while the day is open, unknown when final with none, known otherwise', () {
      expect(
        _facts(_row('2026-11-23', isFinal: false), date: _today).departureState,
        DepartureState.open,
      );
      expect(
        _past(
          _row('2026-11-18', status: 'missing_check', last: null, checks: 1),
        ).departureState,
        DepartureState.unknown,
      );
      expect(_past(_row('2026-11-04')).departureState, DepartureState.known);
      // An absence has no arrival and therefore nothing to depart from.
      expect(
        _past(
          _row('2026-11-12', status: 'absent', first: null, last: null, checks: 0),
        ).departureState,
        isNull,
      );
      expect(_facts(null).departureState, isNull);
    });

    test('the amber flags need a final, unexcused day', () {
      expect(_past(_row('2026-11-03', late: 9)).flaggedLate, isTrue);
      expect(_past(_row('2026-11-17', early: 5)).flaggedEarly, isTrue);
      expect(
        _past(_row('2026-11-18', status: 'missing_check', last: null, checks: 1)).flaggedMissing,
        isTrue,
      );
      // Excused: nobody is late on a day off.
      expect(_past(_row('2026-11-11', late: 9, excusedBy: 1)).flaggedLate, isFalse);
      // Not final: no verdict, so nothing is late yet.
      expect(_past(_row('2026-11-20', late: 9, isFinal: false)).flaggedLate, isFalse);
      expect(_past(_row('2026-11-04')).flaggedLate, isFalse);
    });
  });

  group('what an excused day is called (3.2.5)', () {
    test('a whole day is "Nghỉ phép", half a day "Nghỉ phép nửa buổi"', () {
      final whole = _past(
        _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
      );
      final half = _past(_row('2026-11-11', excusedBy: 1));
      expect(whole.leaveLabel, 'Nghỉ phép');
      expect(half.leaveLabel, 'Nghỉ phép nửa buổi');
      expect(_past(_row('2026-11-04')).leaveLabel, isNull);
    });

    test('an excused day shows no lateness and no early leave', () {
      final chips = _past(
        _row('2026-11-11', late: 9, early: 20, latePenalty: 'quota', earlyPenalty: 'violation', excusedBy: 1),
      ).chips;
      expect(chips, const [DayChip('Nghỉ phép nửa buổi', DayChipTone.ok)]);
      expect(chips.map((c) => c.label).join(' '), isNot(contains('trễ')));
      expect(chips.map((c) => c.label).join(' '), isNot(contains('sớm')));
    });

    test('an excused absence keeps "Vắng", gone neutral, beside the green label', () {
      final chips = _past(
        _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
      ).chips;
      expect(chips, const [
        DayChip('Vắng', DayChipTone.neutral),
        DayChip('Nghỉ phép', DayChipTone.ok),
      ]);
    });
  });

  group('the words of the panel are the page\'s dayChips', () {
    test('lateness that spent an allowance is amber, one that did not is red', () {
      expect(
        _past(_row('2026-11-03', late: 9, latePenalty: 'quota')).chips,
        const [DayChip('Đi trễ 9 phút', DayChipTone.warn)],
      );
      expect(
        _past(_row('2026-11-09', late: 14, latePenalty: 'violation')).chips,
        const [DayChip('Đi trễ 14 phút', DayChipTone.bad)],
      );
    });

    test('an early leave is judged the same way, and says so in words', () {
      expect(
        _past(_row('2026-11-17', early: 5, earlyPenalty: 'quota')).chips,
        const [DayChip('Về sớm 5 phút', DayChipTone.warn)],
      );
      expect(
        _past(_row('2026-11-03', early: 37, earlyPenalty: 'violation')).chips,
        const [DayChip('Về sớm 37 phút', DayChipTone.bad)],
      );
    });

    test('an hour and over is said in hours, as the page says it', () {
      expect(durationText(9), '9 phút');
      expect(durationText(59), '59 phút');
      expect(durationText(60), '1 giờ 0 phút');
      expect(durationText(130), '2 giờ 10 phút');
    });

    test('a missing check, an absence and a day off', () {
      expect(
        _past(_row('2026-11-18', status: 'missing_check', last: null, checks: 1)).chips,
        const [DayChip('Thiếu giờ ra', DayChipTone.warn)],
      );
      expect(
        _past(_row('2026-11-12', status: 'absent', first: null, last: null, checks: 0)).chips,
        const [DayChip('Vắng', DayChipTone.bad)],
      );
      expect(
        _past(_row('2026-11-14', status: 'day_off')).chips,
        const [DayChip('Ngày nghỉ', DayChipTone.neutral)],
      );
      // A single check on a day off breaks no rule, so its chip is neutral.
      expect(
        _past(_row('2026-11-14', status: 'day_off', last: null, checks: 1)).chips,
        const [
          DayChip('Ngày nghỉ', DayChipTone.neutral),
          DayChip('Chỉ 1 lượt chấm công', DayChipTone.neutral),
        ],
      );
    });

    test('an ordinary day, and today, carry no chip (D21)', () {
      expect(_past(_row('2026-11-04')).chips, isEmpty);
      expect(
        _facts(_row('2026-11-23', isFinal: false, last: null, checks: 1), date: _today).chips,
        isEmpty,
      );
      // A day that has not been closed has no verdict to put a word to.
      expect(_past(_row('2026-11-20', isFinal: false, late: 9)).chips, isEmpty);
    });

    test('today with nothing recorded says so', () {
      expect(
        _facts(null, date: _today).chips,
        const [DayChip('Chưa chấm công', DayChipTone.neutral)],
      );
      expect(_facts(null, date: DateTime(2026, 11, 22)).chips, isEmpty);
    });

    test('lateness and an early leave together are both said', () {
      final chips = _past(
        _row('2026-11-24', late: 9, early: 5, latePenalty: 'quota', earlyPenalty: 'quota'),
      ).chips;
      expect(chips.map((c) => c.label), ['Đi trễ 9 phút', 'Về sớm 5 phút']);
    });
  });

  group('where the phone checks were made: the web page corner, chips and words', () {
    SheetDay marked(String date, {bool outside = false, bool none = false, String note = ''}) =>
        SheetDay(
          date: DateTime.parse(date),
          credit: '1',
          dayOff: false,
          outside: outside,
          noLocation: none,
          locationNote: note,
        );

    test('a day with a check outside the office has the mark and the chip, last', () {
      final day = _facts(
        _row('2026-11-03', first: '08:09', last: '18:20', late: 9, latePenalty: 'quota'),
        sheet: marked('2026-11-03', outside: true, note: 'Chấm công ngoài phạm vi công ty'),
      );
      expect(day.hasPlaceMark, isTrue);
      expect(day.isOutside, isTrue);
      expect(day.isNoLocation, isFalse);
      expect(day.chips, const [
        DayChip('Đi trễ 9 phút', DayChipTone.warn),
        DayChip('Ngoài phạm vi', DayChipTone.bad),
      ]);
    });

    test('a check without a position has its own chip, after the other', () {
      final day = _facts(
        _row('2026-11-04', first: '07:55', last: '17:31'),
        sheet: marked('2026-11-04', outside: true, none: true),
      );
      expect(day.hasPlaceMark, isTrue);
      expect(day.isNoLocation, isTrue);
      expect(day.chips, const [
        DayChip('Ngoài phạm vi', DayChipTone.bad),
        DayChip('Không có vị trí', DayChipTone.bad),
      ]);
    });

    test('a check without a position alone has the mark too', () {
      final day = _facts(
        _row('2026-11-06', first: '07:55', last: '17:31'),
        sheet: marked('2026-11-06', none: true, note: 'Chấm công không có vị trí'),
      );
      expect(day.hasPlaceMark, isTrue);
      expect(day.chips, const [DayChip('Không có vị trí', DayChipTone.bad)]);
      expect(
        day.semanticLabel,
        'Ngày 6: vào 07:55, ra 17:31, chấm công không có vị trí',
      );
    });

    test('a day with neither has no mark and no such chip', () {
      final day = _facts(
        _row('2026-11-05', first: '07:55', last: '17:31'),
        sheet: marked('2026-11-05'),
      );
      expect(day.hasPlaceMark, isFalse);
      expect(day.chips, isEmpty);
      // And a day the grid did not come with says nothing either.
      expect(_past(_row('2026-11-05', first: '07:55', last: '17:31')).hasPlaceMark, isFalse);
    });

    test('a screen reader hears the server sentence after the times', () {
      final day = _facts(
        _row('2026-11-16', first: '07:52', last: '17:34'),
        sheet: marked(
          '2026-11-16',
          outside: true,
          none: true,
          note: 'Chấm công lúc 10:30, 14:10 ngoài phạm vi công ty\nChấm công lúc 12:05 không có vị trí',
        ),
      );
      expect(
        day.semanticLabel,
        'Ngày 16: vào 07:52, ra 17:34, chấm công lúc 10:30, 14:10 ngoài phạm vi '
        'công ty, chấm công lúc 12:05 không có vị trí',
      );
    });
  });

  group('what a screen reader says', () {
    test('the web page\'s describeDay, with the day in front', () {
      expect(
        _past(_row('2026-11-03', first: '08:09', last: '18:20', late: 9)).semanticLabel,
        'Ngày 3: vào 08:09 (trễ), ra 18:20',
      );
      expect(
        _past(_row('2026-11-17', first: '07:46', last: '17:25', early: 5)).semanticLabel,
        'Ngày 17: vào 07:46, ra 17:25 (về sớm)',
      );
      expect(
        _past(_row('2026-11-18', status: 'missing_check', first: '08:01', last: null, checks: 1)).semanticLabel,
        'Ngày 18: vào 08:01, ra không có',
      );
      expect(
        _past(_row('2026-11-12', status: 'absent', first: null, last: null, checks: 0)).semanticLabel,
        'Ngày 12: vắng, không có lượt chấm công',
      );
      expect(
        _past(
          _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
        ).semanticLabel,
        'Ngày 5: vắng, không có lượt chấm công, nghỉ phép',
      );
      expect(
        _past(_row('2026-11-11', first: '07:42', last: '17:34', excusedBy: 1)).semanticLabel,
        'Ngày 11: vào 07:42, ra 17:34, nghỉ phép nửa buổi',
      );
      expect(
        _facts(_row('2026-11-23', isFinal: false, first: '08:06', last: null, checks: 1), date: _today)
            .semanticLabel,
        'Ngày 23: vào 08:06, chưa chấm công ra',
      );
      expect(_facts(null, date: _today).semanticLabel, 'Ngày 23: hôm nay, chưa có lượt chấm công');
    });

    test('every tile\'s label starts "Ngày N:", with the colon', () {
      // `tap:Ngày 1:` must not also match the 10th to the 19th.
      for (var d = 1; d <= 30; d++) {
        final label = _facts(null, date: DateTime(2026, 11, d)).semanticLabel;
        expect(label, startsWith('Ngày $d: '));
      }
    });
  });

  group('the title of a day', () {
    test('weekday, then day, month and year', () {
      expect(_facts(null, date: DateTime(2026, 11, 19)).title, 'Thứ 5, 19/11/2026');
      expect(_facts(null, date: DateTime(2026, 11, 22)).title, 'Chủ Nhật, 22/11/2026');
      expect(_facts(null, date: DateTime(2026, 9, 3)).title, 'Thứ 5, 03/09/2026');
    });
  });

  group('the words the user\'s rules forbid never appear (3.2)', () {
    test('no dash, no "Muộn", no "miễn trừ", no "check" in anything a day can say', () {
      final rows = <TimesheetDay?>[
        null,
        _row('2026-11-04'),
        _row('2026-11-03', late: 9, latePenalty: 'quota'),
        _row('2026-11-09', late: 14, latePenalty: 'violation'),
        _row('2026-11-17', early: 5, earlyPenalty: 'quota'),
        _row('2026-11-18', status: 'missing_check', last: null, checks: 1),
        _row('2026-11-12', status: 'absent', first: null, last: null, checks: 0),
        _row('2026-11-05', status: 'absent', first: null, last: null, checks: 0, excusedBy: 1),
        _row('2026-11-11', late: 9, excusedBy: 1),
        _row('2026-11-14', status: 'day_off', last: null, checks: 1),
        _row('2026-11-20', isFinal: false, last: null, checks: 1),
        _row('2026-11-10', first: '19:00', last: '01:15', lastNextDay: true),
      ];
      for (final row in rows) {
        for (final date in [
          if (row != null) dateOnly(row.workDate),
          _today,
          DateTime(2026, 11, 22),
        ]) {
          final facts = _facts(row, date: date);
          final said = [
            facts.title,
            facts.semanticLabel,
            ...facts.chips.map((c) => c.label),
            ...facts.tileLines.map((l) => l.text),
            if (facts.leaveLabel != null) facts.leaveLabel!,
          ].join('\n');
          expect(said, isNot(contains('—')), reason: said);
          expect(said, isNot(contains('–')), reason: said);
          expect(said.toLowerCase(), isNot(contains('muộn')), reason: said);
          expect(said.toLowerCase(), isNot(contains('miễn trừ')), reason: said);
          expect(said.toLowerCase(), isNot(contains('check')), reason: said);
        }
      }
    });
  });

  group('EmployeeMonth', () {
    EmployeeMonth month(
      List<TimesheetDay> rows, {
      int year = 2026,
      int m = 11,
      MonthSheet? sheet,
    }) => EmployeeMonth(
      month: DateTime(year, m),
      rows: rows,
      allowance: const AllowanceUsage(
        lateUsed: 2,
        lateTotal: 3,
        lateRemaining: 1,
        earlyUsed: 0,
        earlyTotal: 2,
        earlyRemaining: 2,
        violations: 1,
      ),
      sheet: sheet ?? _sheet(),
    );

    test('says the server\'s business day, with no time of day, or nothing', () {
      final said = month(
        const [],
        sheet: MonthSheet.fromJson({
          'today': '2026-11-30T00:00:00',
          'rows': <Object>[],
        }),
      );
      expect(said.serverToday, DateTime(2026, 11, 30));
      expect(month(const []).serverToday, isNull);
    });

    test('the panel opens on the latest day that has a row', () {
      final data = month([
        _row('2026-11-03'),
        _row('2026-11-19'),
        _row('2026-11-12', status: 'absent', first: null, last: null, checks: 0),
      ]);
      expect(data.defaultSelection(_today), DateTime(2026, 11, 19));
    });

    test('with nothing in it, today if it is in the month, else no day', () {
      expect(month(const []).defaultSelection(_today), _today);
      expect(month(const [], m: 10).defaultSelection(_today), isNull);
      expect(month(const [], m: 12).defaultSelection(_today), isNull);
    });

    test('every day of the month is there, in order, with its row', () {
      final data = month([_row('2026-11-03', late: 9)]);
      final days = data.days(_today);
      expect(days, hasLength(30));
      expect(days.first.date, DateTime(2026, 11, 1));
      expect(days.last.date, DateTime(2026, 11, 30));
      expect(days[2].row, isNotNull);
      expect(days[2].kind, DayKind.warn);
      expect(days[3].row, isNull);
      expect(days[22].isToday, isTrue);
    });

    test('a row from another month is ignored rather than drawn on the wrong day', () {
      final data = month([_row('2026-10-31'), _row('2026-11-02')]);
      expect(data.rowCount, 1);
    });

    test('February has its own length', () {
      expect(month(const [], year: 2028, m: 2).daysInMonth, 29);
      expect(month(const [], year: 2026, m: 2).daysInMonth, 28);
    });

    test('a day takes what the grid says about it, by its date', () {
      final data = month(
        [_row('2026-11-10')],
        sheet: _sheet(
          days: [
            _sheetDay(DateTime(2026, 11, 10), credit: '0.5'),
            _sheetDay(DateTime(2026, 11, 14), dayOff: true),
            // A day of another month does not land on a day of this one.
            _sheetDay(DateTime(2026, 10, 14), credit: '0.5', dayOff: true),
          ],
        ),
      );
      final days = data.days(_today);
      expect(days[9].isHalfDay, isTrue);
      expect(days[13].isDayOff, isTrue);
      expect(days[13].isHalfDay, isFalse);
      expect(days[12].isDayOff, isFalse);
    });

    test('today as a day off with nothing in the month is not opened', () {
      final off = month(
        const [],
        sheet: _sheet(days: [_sheetDay(_today, dayOff: true)]),
      );
      expect(off.defaultSelection(_today), isNull);
      // A working day is: the same month, the same nothing.
      final working = month(const [], sheet: _sheet());
      expect(working.defaultSelection(_today), _today);
    });
  });

  group('what the admin page\'s grid adds to a row', () {
    final tenth = DateTime(2026, 11, 10);

    test('a day scored as half a day says so, after lateness and early leave', () {
      final facts = _facts(
        _row(
          '2026-11-10',
          late: 9,
          latePenalty: 'quota',
          early: 20,
          earlyPenalty: 'quota',
        ),
        sheet: _sheetDay(tenth, credit: '0.5'),
      );
      expect(facts.isHalfDay, isTrue);
      expect(
        [for (final chip in facts.chips) chip.label],
        ['Đi trễ 9 phút', 'Về sớm 20 phút', 'Nửa ngày công'],
      );
      expect(facts.chips.last.tone, DayChipTone.warn);
    });

    test('a whole day, a zero, a question mark or no score is not a half day', () {
      for (final credit in ['1', '0', '?', '']) {
        final facts = _facts(
          _row('2026-11-10'),
          sheet: _sheetDay(tenth, credit: credit),
        );
        expect(facts.isHalfDay, isFalse, reason: 'credit "$credit"');
        expect(facts.chips, isEmpty, reason: 'credit "$credit"');
      }
    });

    test('an absence and a day that is not over take no such chip', () {
      final absent = _facts(
        _row('2026-11-10', status: 'absent', first: null, last: null, checks: 0),
        sheet: _sheetDay(tenth, credit: '0.5'),
      );
      expect([for (final chip in absent.chips) chip.label], ['Vắng']);

      final open = _facts(
        _row('2026-11-23', isFinal: false, last: null, checks: 1),
        sheet: _sheetDay(_today, credit: '0.5'),
      );
      expect(open.chips, isEmpty);
    });

    test('a half day that was excused keeps the words and loses the alarm', () {
      final facts = _facts(
        _row('2026-11-10', excusedBy: 1, reason: 'Nghỉ phép nửa ngày'),
        sheet: _sheetDay(tenth, credit: '0.5'),
      );
      expect([for (final chip in facts.chips) chip.label], [
        'Nửa ngày công',
        'Nghỉ phép nửa buổi',
      ]);
      expect(facts.chips.first.tone, DayChipTone.neutral);
    });

    test('with no grid to hand there is no such chip and no day off', () {
      final facts = _facts(_row('2026-11-10'));
      expect(facts.isHalfDay, isFalse);
      expect(facts.isDayOff, isFalse);
    });

    group('today as a day off with nothing recorded', () {
      final off = _facts(null, sheet: _sheetDay(_today, dayOff: true));

      test('keeps the outline of today and says nothing', () {
        expect(off.isDayOff, isTrue);
        // The outline says "this is today", whether or not anyone is expected.
        expect(off.kind, DayKind.now);
        expect(off.chips, isEmpty);
      });

      test('is not a day to open, as on the page, where it is not a button', () {
        expect(off.isOpenable, isFalse);
      });

      test('on a working day it opens and says "Chưa chấm công"', () {
        final working = _facts(null, sheet: _sheetDay(_today));
        expect(working.isOpenable, isTrue);
        expect([for (final chip in working.chips) chip.label], [
          'Chưa chấm công',
        ]);
      });

      test('a day off with checks in it is still opened', () {
        final worked = _facts(
          _row('2026-11-23', isFinal: false, last: null, checks: 1),
          sheet: _sheetDay(_today, dayOff: true),
        );
        expect(worked.isOpenable, isTrue);
      });
    });
  });

  group('the counts above the calendar are coloured as the page colours them', () {
    test('plain below the allowance', () {
      expect(countTone(2, 3, 0), StatTone.plain);
      expect(countTone(0, 3, 0), StatTone.plain);
    });

    test('amber when the allowance is all spent', () {
      expect(countTone(3, 3, 0), StatTone.amber);
    });

    test('red past the allowance', () {
      expect(countTone(14, 3, 0), StatTone.red);
    });

    test('red when any of the days was a violation, however few there are', () {
      expect(countTone(1, 3, 1), StatTone.red);
      expect(countTone(2, 2, 2), StatTone.red);
    });

    test('plain when no policy gives an allowance to compare with', () {
      expect(countTone(5, null, 0), StatTone.plain);
      // A violation is red whatever the allowance is.
      expect(countTone(5, null, 2), StatTone.red);
    });
  });

  group('MonthSheet reads the admin page\'s row', () {
    test('the counts, the allowances and the days', () {
      final sheet = MonthSheet.fromJson({
        'rows': [
          {
            'late_count': 14,
            'late_quota': 3,
            'late_violations': 11,
            'early_count': 3,
            'early_quota': 2,
            'early_violations': 3,
            'cells': [
              {'date': '2026-07-01', 'text': '0.5', 'day_off': false},
              {'date': '2026-07-04', 'text': '', 'day_off': true},
            ],
          },
        ],
      });
      expect(sheet.lateCount, 14);
      expect(sheet.lateQuota, 3);
      expect(sheet.lateViolations, 11);
      expect(sheet.earlyCount, 3);
      expect(sheet.earlyQuota, 2);
      expect(sheet.earlyViolations, 3);
      expect(sheet.days, hasLength(2));
      expect(sheet.days.first.date, DateTime(2026, 7, 1));
      expect(sheet.days.first.isHalfDay, isTrue);
      expect(sheet.days.last.dayOff, isTrue);
    });

    test('a month no policy covers has no allowance, not a zero one', () {
      final sheet = MonthSheet.fromJson({
        'rows': [
          {
            'late_count': 0,
            'late_quota': null,
            'early_count': 0,
            'early_quota': null,
            'cells': <Object>[],
          },
        ],
      });
      expect(sheet.lateQuota, isNull);
      expect(sheet.earlyQuota, isNull);
    });

    test('an answer with no row is an empty month, not an error', () {
      final sheet = MonthSheet.fromJson({'rows': <Object>[]});
      expect(sheet.lateCount, 0);
      expect(sheet.earlyCount, 0);
      expect(sheet.days, isEmpty);
    });

    test('the server\'s business day is read, and is null when the answer has none', () {
      // Before the day boundary the server counts the day before, so this is not
      // always the phone's date.
      final said = MonthSheet.fromJson({
        'today': '2026-11-30',
        'rows': <Object>[],
      });
      expect(said.today, DateTime(2026, 11, 30));
      expect(MonthSheet.fromJson({'rows': <Object>[]}).today, isNull);
    });
  });
}
