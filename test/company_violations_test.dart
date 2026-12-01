import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/company_violations.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/violations.dart';

import 'support/company_fixture.dart';

/// The violations of a month for the whole company (S4): who is on the list, in what
/// order, with what total, and what a chip and a search leave of it.
///
/// Nothing here decides what a violation is. The tests build the days the way the server
/// sends them, with the penalties it judged them with, and check that the list says
/// what they say. The people, their groups and the score of each day come from the
/// month's grid, which is built here the way `GET /reports/monthly?employee_id=all` sends
/// it (decision D100).

final _today = DateTime(2026, 11, 26);

/// One judged day, as `GET /timesheets/violations` sends it.
TimesheetDay _row(
  int employee,
  String date, {
  DayStatus status = DayStatus.present,
  String? first = '08:00',
  String? last = '17:30',
  int late = 0,
  int early = 0,
  Penalty latePenalty = Penalty.none,
  Penalty earlyPenalty = Penalty.none,
  Penalty attendance = Penalty.none,
  bool isFinal = true,
  int? excusedBy,
}) => TimesheetDay(
  employeeId: employee,
  workDate: DateTime.parse(date),
  status: status,
  checkCount: first == null ? 0 : (last == null ? 1 : 2),
  lateMinutes: late,
  earlyMinutes: early,
  latePenalty: latePenalty,
  earlyPenalty: earlyPenalty,
  attendancePenalty: attendance,
  isFinal: isFinal,
  firstCheck: first == null ? null : DateTime.parse('${date}T$first:00'),
  lastCheck: last == null ? null : DateTime.parse('${date}T$last:00'),
  excusedBy: excusedBy,
);

/// Nobody there on a working day.
TimesheetDay _absent(int employee, String date) => _row(
  employee,
  date,
  status: DayStatus.absent,
  first: null,
  last: null,
  attendance: Penalty.violation,
);

/// One check and no departure.
TimesheetDay _missing(int employee, String date) => _row(
  employee,
  date,
  status: DayStatus.missingCheck,
  last: null,
  attendance: Penalty.violation,
);

TimesheetDay _late(int employee, String date) =>
    _row(employee, date, first: '08:44', late: 44, latePenalty: Penalty.violation);

TimesheetDay _early(int employee, String date) => _row(
  employee,
  date,
  last: '16:53',
  early: 37,
  earlyPenalty: Penalty.violation,
);

ViolationDay _day(TimesheetDay row) => ViolationDay(
  DayFacts(date: dateOnly(row.workDate), today: _today, row: row),
);

/// One person of the month's grid. A group of null is a person who has none.
Map<String, dynamic> _member(
  int id,
  String name,
  String? group, {
  Map<int, Map<String, dynamic>> days = const {},
}) => {
  ...personJson(id, name, group ?? '', days: days),
  if (group == null) ...{'group_name': null, 'team': null},
};

/// The month's grid as the server sends it, with "today" the 26th: [people] are its rows,
/// in the order the page lists them.
CompanyMonth _grid(List<Map<String, dynamic>> people) =>
    CompanyMonth.fromJson(companyJson(people: people, today: '2026-11-26'));

final _people = [
  _member(1, 'Trần Quang Dương', 'AZ'),
  _member(2, 'Phạm Thành Trung', 'AZ'),
  _member(3, 'Lê Bảo Minh', 'BIM'),
  _member(4, 'Hà Thị Ngọc Diệu', 'Hành chính'),
  _member(5, 'Người Không Vi Phạm', 'AZ'),
];

CompanyViolations _build(
  List<TimesheetDay> rows, {
  List<Map<String, dynamic>>? people,
}) => CompanyViolations.build(
  month: DateTime(2026, 11),
  grid: _grid(people ?? _people),
  rows: rows,
);

/// The month the board draws: Dương with three kinds of violation, Trung with absences,
/// Minh with a lateness, Diệu with absences and a day with no departure.
List<TimesheetDay> _board() => [
  _early(1, '2026-11-03'),
  _absent(1, '2026-11-06'),
  _missing(1, '2026-11-18'),
  _absent(2, '2026-11-04'),
  _absent(2, '2026-11-05'),
  _absent(2, '2026-11-06'),
  _late(3, '2026-11-09'),
  _absent(4, '2026-11-10'),
  _absent(4, '2026-11-11'),
  _missing(4, '2026-11-12'),
];

void main() {
  group('the total on a person\'s line', () {
    test('days with nobody there are "ngày vắng"', () {
      final total = violationTotal([
        _day(_absent(2, '2026-11-04')),
        _day(_absent(2, '2026-11-05')),
        _day(_absent(2, '2026-11-06')),
      ]);
      expect(total, const ViolationTotal('3 ngày vắng', DayChipTone.bad));
    });

    test('days with nobody there and days with one check are told apart, in the board\'s words', () {
      final total = violationTotal([
        for (var d = 10; d < 17; d++) _day(_absent(4, '2026-11-$d')),
        _day(_missing(4, '2026-11-17')),
        _day(_missing(4, '2026-11-18')),
      ]);
      expect(total.text, '7 vắng · 2 thiếu');
      expect(total.tone, DayChipTone.bad);
    });

    test('days with one check alone are amber, as their own tag is', () {
      final total = violationTotal([
        _day(_missing(4, '2026-11-17')),
        _day(_missing(4, '2026-11-18')),
      ]);
      expect(total, const ViolationTotal('2 ngày thiếu giờ ra', DayChipTone.warn));
    });

    test('days of lateness alone, and of early leaving alone, are named', () {
      expect(
        violationTotal([_day(_late(3, '2026-11-09')), _day(_late(3, '2026-11-10'))]).text,
        '2 ngày đi trễ',
      );
      expect(violationTotal([_day(_early(3, '2026-11-09'))]).text, '1 ngày về sớm');
    });

    test('anything with a lateness or an early leave among other things is "vi phạm"', () {
      final total = violationTotal([
        _day(_early(1, '2026-11-03')),
        _day(_absent(1, '2026-11-06')),
        _day(_missing(1, '2026-11-18')),
      ]);
      expect(total, const ViolationTotal('3 vi phạm', DayChipTone.bad));
    });

    test('is a count of days: a day that was late and left early is one', () {
      final both = _row(
        1,
        '2026-11-12',
        first: '08:44',
        late: 44,
        latePenalty: Penalty.violation,
        last: '17:25',
        early: 5,
        earlyPenalty: Penalty.violation,
      );
      expect(violationTotal([_day(both)]).text, '1 vi phạm');
    });
  });

  group('who is on the list', () {
    test('everybody with a violation, in the grid\'s order, and nobody else', () {
      final month = _build(_board());

      expect([for (final p in month.people) p.name], [
        'Trần Quang Dương',
        'Phạm Thành Trung',
        'Lê Bảo Minh',
        'Hà Thị Ngọc Diệu',
      ]);
      expect(month.person(5), isNull);
      expect(month.dayCount, 10);
      expect(month.isEmpty, isFalse);
    });

    test('in the order of the grid, which is neither the order of the numbers nor of the days', () {
      final month = _build(
        [_absent(1, '2026-11-02'), _absent(2, '2026-11-03'), _absent(3, '2026-11-04')],
        people: [
          _member(3, 'Lê Bảo Minh', 'BIM'),
          _member(1, 'Trần Quang Dương', 'AZ'),
          _member(2, 'Phạm Thành Trung', 'AZ'),
        ],
      );

      expect([for (final p in month.people) p.employeeId], [3, 1, 2]);
    });

    test('a month with no violation has nobody', () {
      expect(_build(const []).isEmpty, isTrue);
    });

    test('the days of a person are in date order, whatever order the server sent them in', () {
      final month = _build([
        _missing(1, '2026-11-18'),
        _absent(1, '2026-11-06'),
        _early(1, '2026-11-03'),
      ]);

      expect(
        [for (final d in month.person(1)!.days) d.facts.date.day],
        [3, 6, 18],
      );
    });

    test('a day with no penalty on any axis, or not judged, is not a violation', () {
      final month = _build([
        _row(1, '2026-11-03'),
        // Late inside the allowance: a spent allowance, not a violation.
        _row(1, '2026-11-04', first: '08:09', late: 9, latePenalty: Penalty.quota),
        // Somebody wrote leave for it: the server sends no penalty for it.
        _row(
          1,
          '2026-11-05',
          status: DayStatus.absent,
          first: null,
          last: null,
          excusedBy: 7,
        ),
        // Not final: a draft, which the server does not send and the list would not trust.
        _row(1, '2026-11-06', isFinal: false, attendance: Penalty.violation),
      ]);

      expect(month.isEmpty, isTrue);
    });

    test('a person the grid does not have is left out, and not listed under a name made up from a number', () {
      // The grid is the people of the web page, which has no admin account (it has no
      // timesheet). The server no longer sends the admin's days either; this is what the
      // app does with anybody else it is sent and the grid lacks.
      final month = _build([_absent(99, '2026-11-04'), _absent(1, '2026-11-05')]);

      expect([for (final p in month.people) p.employeeId], [1]);
      expect(month.person(99), isNull);
      expect(month.dayCount, 1);
      expect(
        [for (final p in month.people) p.name].where((n) => n.startsWith('Nhân viên')),
        isEmpty,
      );
    });

    test('and a month of nobody but such people is an empty month', () {
      final month = _build([_absent(99, '2026-11-04'), _late(98, '2026-11-05')]);

      expect(month.isEmpty, isTrue);
      expect(month.dayCount, 0);
    });

    test('a person who has left is named like any other, when the grid has them', () {
      final month = _build(
        [_absent(6, '2026-11-04')],
        people: [..._people, _member(6, 'Đinh Quốc Tuấn', 'BIM')],
      );

      expect(month.person(6)!.name, 'Đinh Quốc Tuấn');
    });

    test('a person is named by the code the grid gives', () {
      final month = _build([_absent(3, '2026-11-04')]);

      expect(month.person(3)!.employeeCode, 'NV0003');
    });
  });

  group('a person\'s line', () {
    test('has the group under the name, and nothing under it for somebody with none', () {
      final month = _build(
        [_absent(1, '2026-11-04'), _absent(7, '2026-11-04')],
        people: [..._people, _member(7, 'Chưa Có Nhóm', null)],
      );

      expect(month.person(1)!.groupLine, 'Nhóm AZ');
      expect(month.person(7)!.groupLine, isNull);
    });

    test('says the month under the name in the column beside the list', () {
      final month = _build(_board());

      expect(month.person(1)!.subtitle(DateTime(2026, 11)), 'Nhóm AZ · Tháng 11/2026');
      expect(
        _build(
          [_absent(7, '2026-11-04')],
          people: [_member(7, 'Chưa Có Nhóm', null)],
        ).person(7)!.subtitle(DateTime(2026, 11)),
        'Tháng 11/2026',
      );
    });

    test('finds its day by the date, and has none for a day that is not one of its violations', () {
      final duong = _build(_board()).person(1)!;

      expect(duong.dayOn(DateTime(2026, 11, 6))!.facts.isAbsent, isTrue);
      expect(duong.dayOn(DateTime(2026, 11, 6, 15, 30))!.facts.date, DateTime(2026, 11, 6));
      expect(duong.dayOn(DateTime(2026, 11, 7)), isNull);
    });
  });

  group('a day carries the cell the month\'s grid has for it (D100)', () {
    /// Dương, late on the 3rd, with the grid's score for that day.
    CompanyViolations lateOn3rd(String credit, {bool dayOff = false}) {
      final cell = finalDay(
        '08:44',
        '17:30',
        late: 44,
        latePenalty: 'violation',
        credit: credit,
      );
      return _build(
        [_late(1, '2026-11-03')],
        people: [
          _member(1, 'Trần Quang Dương', 'AZ', days: {
            3: {...cell, 'day_off': dayOff},
          }),
        ],
      );
    }

    List<String> chips(CompanyViolations month) => [
      for (final chip in month.person(1)!.days.single.facts.chips) chip.label,
    ];

    test('so a day the server scored as half a day says "Nửa ngày công", as the day list does', () {
      final month = lateOn3rd('0.5');

      expect(month.person(1)!.days.single.facts.isHalfDay, isTrue);
      expect(chips(month), ['Đi trễ 44 phút', 'Nửa ngày công']);
    });

    test('and a day scored in full does not', () {
      final month = lateOn3rd('1');

      expect(month.person(1)!.days.single.facts.isHalfDay, isFalse);
      expect(chips(month), ['Đi trễ 44 phút']);
    });

    test('the flag of a day off is the grid\'s too', () {
      expect(lateOn3rd('1', dayOff: true).person(1)!.days.single.facts.isDayOff, isTrue);
      expect(lateOn3rd('1').person(1)!.days.single.facts.isDayOff, isFalse);
    });

    test('today is the grid\'s, which is the business day of the server', () {
      final month = _build([_absent(1, '2026-11-26')]);

      final facts = month.person(1)!.days.single.facts;
      expect(facts.today, DateTime(2026, 11, 26));
      expect(facts.isToday, isTrue);
      expect(month.today, DateTime(2026, 11, 26));
    });

    test('the hours of the policy that covers the day travel with it, for the day with one check', () {
      final month = _build(
        [_missing(1, '2026-11-18')],
        people: [
          _member(1, 'Trần Quang Dương', 'AZ', days: {
            18: finalDay('07:49', null, status: 'missing_check', attendance: 'violation', credit: '?'),
          }),
        ],
      );

      final facts = month.person(1)!.days.single.facts;
      expect(facts.hours, const PolicyHours(start: '08:00', end: '17:30'));
      // One check, before the middle of the hours: it is the arrival (D111).
      expect(facts.lonelyCheck, CheckSide.arrival);
    });

    test('a cell with no policy leaves the hours unknown, and the usual ones stand in', () {
      final month = _build(
        [_missing(1, '2026-11-18')],
        people: [
          _member(1, 'Trần Quang Dương', 'AZ', days: {
            18: {'policy_id': null},
          }),
        ],
      );

      final facts = month.person(1)!.days.single.facts;
      expect(facts.hours, isNull);
      expect(facts.lonelyCheck, CheckSide.arrival);
    });
  });

  group('whether a grid that was kept still says what the days need', () {
    /// A person with the 6th of November judged, and one with it still open.
    Map<String, dynamic> judged() => _member(
      1,
      'Trần Quang Dương',
      'AZ',
      days: {
        6: finalDay(null, null, status: 'absent', attendance: 'violation', credit: '0'),
      },
    );

    Map<String, dynamic> open() =>
        _member(1, 'Trần Quang Dương', 'AZ', days: {6: openDay('08:00')});

    test('does, for days the grid has judged', () {
      expect(gridDescribes(_grid([judged()]), [_absent(1, '2026-11-06')]), isTrue);
    });

    test('does, for a month with no violation: nothing is needed from it', () {
      expect(gridDescribes(_grid(_people), const []), isTrue);
    });

    test('does not, for a day the grid had not judged: it was read before the night closed it', () {
      expect(gridDescribes(_grid([open()]), [_absent(1, '2026-11-06')]), isFalse);
    });

    test('does not, for a day with no cell: it is not in the month the grid is of', () {
      expect(gridDescribes(_grid([judged()]), [_absent(1, '2026-10-06')]), isFalse);
    });

    test('does not, for a person it does not have', () {
      expect(gridDescribes(_grid([judged()]), [_absent(2, '2026-11-06')]), isFalse);
    });

    test('is not satisfied by the first of the days only: every one of them counts', () {
      final rows = [_absent(1, '2026-11-06'), _absent(1, '2026-11-09')];

      expect(gridDescribes(_grid([judged()]), rows), isFalse);
    });
  });

  group('the chips', () {
    test('"Tất cả" leaves everybody', () {
      final month = _build(_board());

      expect(month.visible(ViolationFilter.all, ''), hasLength(4));
    });

    test('"Vắng" leaves the people with a day of nobody there, and only those days', () {
      final month = _build(_board());
      final shown = month.visible(ViolationFilter.absent, '');

      expect([for (final p in shown) p.name], [
        'Trần Quang Dương',
        'Phạm Thành Trung',
        'Hà Thị Ngọc Diệu',
      ]);
      expect(shown.first.daysFor(ViolationFilter.absent), hasLength(1));
      // The total is of the days the chip leaves.
      expect(shown.first.totalFor(ViolationFilter.absent).text, '1 ngày vắng');
      expect(shown[2].totalFor(ViolationFilter.absent).text, '2 ngày vắng');
    });

    test('"Thiếu giờ ra" is the days with one check, which "Vắng" is not', () {
      final month = _build(_board());
      final shown = month.visible(ViolationFilter.missing, '');

      expect([for (final p in shown) p.name], ['Trần Quang Dương', 'Hà Thị Ngọc Diệu']);
      expect(
        shown.first.totalFor(ViolationFilter.missing),
        const ViolationTotal('1 ngày thiếu giờ ra', DayChipTone.warn),
      );
    });

    test('"Đi trễ" and "Về sớm" read the penalty of their own axis', () {
      final month = _build(_board());

      expect(
        [for (final p in month.visible(ViolationFilter.late, '')) p.name],
        ['Lê Bảo Minh'],
      );
      expect(
        [for (final p in month.visible(ViolationFilter.early, '')) p.name],
        ['Trần Quang Dương'],
      );
    });

    test('the total with no chip is the total of all the days', () {
      final month = _build(_board());

      expect(month.person(1)!.totalFor(ViolationFilter.all).text, '3 vi phạm');
      expect(month.person(2)!.totalFor(ViolationFilter.all).text, '3 ngày vắng');
      expect(month.person(4)!.totalFor(ViolationFilter.all).text, '2 vắng · 1 thiếu');
    });

    group('the total under a chip says that chip\'s kind, whatever else the days were (D101)', () {
      // Dương has a day of leaving early, a day with nobody there and a day with one
      // check: three kinds, one day each.
      PersonViolations duong() => _build(_board()).person(1)!;

      test('"Đi trễ" and "Về sớm" count the days of their kind, in red', () {
        final month = _build([
          // Late, and early too.
          _row(
            1,
            '2026-11-03',
            first: '08:44',
            late: 44,
            latePenalty: Penalty.violation,
            last: '17:25',
            early: 5,
            earlyPenalty: Penalty.violation,
          ),
          _late(1, '2026-11-04'),
          _early(1, '2026-11-05'),
          _absent(1, '2026-11-06'),
        ]);
        final person = month.person(1)!;

        expect(
          person.totalFor(ViolationFilter.late),
          const ViolationTotal('2 ngày đi trễ', DayChipTone.bad),
        );
        expect(
          person.totalFor(ViolationFilter.early),
          const ViolationTotal('2 ngày về sớm', DayChipTone.bad),
        );
        // Under no chip the same days are of several kinds.
        expect(person.totalFor(ViolationFilter.all).text, '4 vi phạm');
      });

      test('"Vắng" is a count of days with nobody there, in red', () {
        expect(
          duong().totalFor(ViolationFilter.absent),
          const ViolationTotal('1 ngày vắng', DayChipTone.bad),
        );
      });

      test('"Thiếu giờ ra" is a count of days with one check and no departure, in amber', () {
        expect(
          duong().totalFor(ViolationFilter.missing),
          const ViolationTotal('1 ngày thiếu giờ ra', DayChipTone.warn),
        );
      });

      test('a person who has days of other kinds too is not "N vi phạm" under a chip', () {
        final person = duong();

        for (final filter in [
          ViolationFilter.early,
          ViolationFilter.absent,
          ViolationFilter.missing,
        ]) {
          expect(person.totalFor(filter).text, isNot(contains('vi phạm')), reason: '$filter');
          expect(person.totalFor(filter).text, startsWith('1 ngày '), reason: '$filter');
        }
        expect(person.totalFor(ViolationFilter.all).text, '3 vi phạm');
      });

      test('the count is of the days the chip leaves, and nothing else', () {
        final person = duong();

        for (final filter in ViolationFilter.values) {
          if (filter == ViolationFilter.all) continue;
          expect(
            person.totalFor(filter).text,
            startsWith('${person.daysFor(filter).length} ngày '),
            reason: '$filter',
          );
        }
      });
    });
  });

  group('the search', () {
    test('finds a person without regard for capitals or marks', () {
      final month = _build(_board());

      expect(
        [for (final p in month.visible(ViolationFilter.all, 'DUONG')) p.name],
        ['Trần Quang Dương'],
      );
      expect(
        [for (final p in month.visible(ViolationFilter.all, 'ngoc dieu')) p.name],
        ['Hà Thị Ngọc Diệu'],
      );
    });

    test('finds a person by the code too', () {
      final month = _build(_board());

      expect(
        [for (final p in month.visible(ViolationFilter.all, 'nv0003')) p.name],
        ['Lê Bảo Minh'],
      );
    });

    test('leaves nobody for a name nobody has, and works with the chip', () {
      final month = _build(_board());

      expect(month.visible(ViolationFilter.all, 'zzzz'), isEmpty);
      // Trung has no early leave: the chip and the search both have to hold.
      expect(month.visible(ViolationFilter.early, 'trung'), isEmpty);
      expect(
        [for (final p in month.visible(ViolationFilter.absent, 'trung')) p.name],
        ['Phạm Thành Trung'],
      );
    });

    test('a person with no violation of the chosen kind is not left by the search either', () {
      final month = _build(_board());

      expect(month.visible(ViolationFilter.late, 'duong'), isEmpty);
    });
  });
}
