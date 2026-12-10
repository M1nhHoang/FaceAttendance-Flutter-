import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/day_roster.dart';

import 'support/company_fixture.dart';

/// Who a day lists, in what order, what the chips count, and what a search keeps:
/// everything the admin's day list decides for itself, with nothing on screen.
///
/// The month is November 2026 and "today" is Monday the 23rd, as in the test
/// database. The cells are in the shape `GET /reports/monthly` sends them
/// (`services/monthly_sheet.py`).

CompanyMonth _month({Map<String, dynamic>? policies}) =>
    CompanyMonth.fromJson(companyJson(policies: policies));

DayRoster _roster(int day, {CompanyMonth? month}) =>
    DayRoster.of(month ?? _month(), DateTime(2026, 11, day));

List<String> _names(Iterable<PersonDay> people) => [
  for (final person in people) person.name,
];

void main() {
  group('CompanyMonth reads the grid the page reads', () {
    test('the month, the server\'s today, the people and the hours', () {
      final month = _month();
      expect(month.month, DateTime(2026, 11));
      expect(month.today, DateTime(2026, 11, 23));
      expect(month.daysInMonth, 30);
      expect([for (final person in month.people) person.fullName], [
        'Hồ Lê Minh Hoàng',
        'Trần Quang Dương',
        'Châu Đoàn Anh Thư',
        'Võ Ngọc Đức',
        'Nguyễn Ngọc Kỳ Duyên',
      ]);
      expect(month.people.first.groupName, 'AZ');
      expect(month.hours[3]!.text, '08:00 - 17:30');
    });

    test('the server\'s today is the business day, whatever the phone says', () {
      // Before the day boundary the server still counts the day before.
      final month = CompanyMonth.fromJson(companyJson(today: '2026-11-30'));
      expect(month.today, DateTime(2026, 11, 30));
      final next = CompanyMonth.fromJson(
        companyJson(year: 2026, month: 12, today: '2026-11-30'),
      );
      expect(next.month, DateTime(2026, 12));
      expect(next.today, DateTime(2026, 11, 30));
    });

    test('an answer with no today is read as the phone\'s date', () {
      final json = companyJson()..remove('today');
      final month = CompanyMonth.fromJson(json);
      final now = DateTime.now();
      expect(month.today, DateTime(now.year, now.month, now.day));
    });

    test('a cell with no status has no row', () {
      final person = _month().people.first;
      final cell = person.cellOn(DateTime(2026, 11, 20))!;
      expect(cell.hasRow, isFalse);
      expect(cell.toTimesheetDay(2), isNull);
      // The page's own rule for the grid: a weekend is a day off, Friday is not.
      expect(cell.dayOff, isFalse);
      expect(person.cellOn(DateTime(2026, 11, 21))!.dayOff, isTrue);
    });

    test('a day of another month is not in the person\'s cells', () {
      expect(_month().people.first.cellOn(DateTime(2026, 12, 1)), isNull);
      expect(_month().people.first.cellOn(DateTime(2026, 11, 1)), isNotNull);
    });

    test('a cell becomes the row the employee\'s own calendar reads', () {
      final cell = _month().people.first.cellOn(DateTime(2026, 11, 19))!;
      final row = cell.toTimesheetDay(2)!;
      expect(row.employeeId, 2);
      expect(row.status, DayStatus.present);
      expect(row.firstCheck, DateTime(2026, 11, 19, 8, 9));
      expect(row.lastCheck, DateTime(2026, 11, 19, 17, 35));
      expect(row.lateMinutes, 9);
      expect(row.latePenalty, Penalty.quota);
      expect(row.isFinal, isTrue);
      expect(row.isExcused, isFalse);
    });

    test('a check after midnight is on the next calendar day, as the page marks it', () {
      final json = companyJson(
        people: [
          personJson(
            2,
            'Hồ Lê Minh Hoàng',
            'AZ',
            days: {
              19: {...finalDay('08:00', '00:30'), 'last_check_next_day': true},
            },
          ),
        ],
      );
      final cell = CompanyMonth.fromJson(
        json,
      ).people.single.cellOn(DateTime(2026, 11, 19))!;
      final row = cell.toTimesheetDay(2)!;
      final facts = DayFacts(
        date: DateTime(2026, 11, 19),
        today: DateTime(2026, 11, 23),
        row: row,
      );
      expect(row.lastCheck, DateTime(2026, 11, 20, 0, 30));
      expect(facts.departure!.nextDay, isTrue);
      // Said in words, with no brackets (decision D143).
      expect(facts.departure!.text, '00:30 hôm sau');
    });

    test('an excused day carries an id for whoever excused it, which is 0 here', () {
      final cell = _month().people[2].cellOn(DateTime(2026, 11, 19))!;
      expect(cell.excused, isTrue);
      expect(cell.toTimesheetDay(6)!.isExcused, isTrue);
      expect(cell.toTimesheetDay(6)!.excusedBy, 0);
    });

    test('a policy with no hours in the answer is no hours', () {
      final month = CompanyMonth.fromJson(companyJson(policies: const {}));
      expect(month.hours, isEmpty);
    });
  });

  group('who a day lists', () {
    test('today lists everybody who is expected, with a row or not', () {
      final roster = _roster(23);
      expect(roster.isToday, isTrue);
      expect(roster.people, hasLength(5));
    });

    test('today does not list somebody it is a day off for, unless they came', () {
      // Monday is a working day for all five. Make it a day off for one of them and
      // give nobody a row.
      final people = samplePeople();
      final cells = (people[1]['cells'] as List).cast<Map<String, dynamic>>();
      cells[22] = {...cells[22], 'day_off': true};
      final roster = DayRoster.of(
        CompanyMonth.fromJson(companyJson(people: people)),
        DateTime(2026, 11, 23),
      );
      expect(_names(roster.people), isNot(contains('Trần Quang Dương')));
      expect(roster.people, hasLength(4));
    });

    test('a past day lists those the server has a row for and no one else', () {
      // The 20th: nobody has a row, so nobody is listed. "Chưa chấm công" on a day
      // that is over would be said of people who were never owed it.
      expect(_roster(20).people, isEmpty);
      // The 21st, a Saturday, has a row for the one who worked it.
      expect(_names(_roster(21).people), ['Châu Đoàn Anh Thư']);
    });

    test('a day that is a day off for everybody says so, and a working one does not', () {
      expect(_roster(22).people, isEmpty);
      expect(_roster(22).dayOff, isTrue);
      expect(_roster(20).dayOff, isFalse);
    });

    test('a day outside the month lists nobody', () {
      expect(DayRoster.of(_month(), DateTime(2026, 12, 1)).people, isEmpty);
    });

    test('is today only when the server says the day is', () {
      expect(_roster(19).isToday, isFalse);
      expect(_roster(23).isToday, isTrue);
    });
  });

  group('the order of the list', () {
    test('by the time of arrival, the earliest first', () {
      expect(_names(_roster(19).people).take(3), [
        'Trần Quang Dương', // 07:46
        'Võ Ngọc Đức', // 08:01
        'Hồ Lê Minh Hoàng', // 08:09
      ]);
    });

    test('with those who have no arrival after them, in the order of the grid', () {
      expect(_names(_roster(19).people).skip(3), [
        'Châu Đoàn Anh Thư', // on leave
        'Nguyễn Ngọc Kỳ Duyên', // absent
      ]);
      expect(_names(_roster(23).people), [
        'Võ Ngọc Đức', // 07:38
        'Châu Đoàn Anh Thư', // 07:49
        'Hồ Lê Minh Hoàng', // 08:09
        'Trần Quang Dương', // not yet
        'Nguyễn Ngọc Kỳ Duyên', // not yet
      ]);
    });

    test('a check after midnight sorts after every check of the evening', () {
      final json = companyJson(
        people: [
          personJson(
            2,
            'Hồ Lê Minh Hoàng',
            'AZ',
            days: {
              19: {
                ...finalDay('00:20', '09:00'),
                'first_check_next_day': true,
                'last_check_next_day': true,
              },
            },
          ),
          personJson(1, 'Trần Quang Dương', 'AZ', days: {
            19: finalDay('23:50', '23:55'),
          }),
        ],
      );
      final roster = DayRoster.of(
        CompanyMonth.fromJson(json),
        DateTime(2026, 11, 19),
      );
      expect(_names(roster.people), ['Trần Quang Dương', 'Hồ Lê Minh Hoàng']);
    });
  });

  group('the chips and their numbers (D13)', () {
    List<String> labels(DayRoster roster) => [
      for (final chip in roster.chips) '${chip.label} ${chip.count}',
    ];

    test('today: everybody, those with no departure yet, those who have not come', () {
      expect(labels(_roster(23)), [
        'Tất cả 5',
        'Chưa có giờ ra 3',
        'Chưa chấm công 2',
      ]);
    });

    test('today has no "Đi trễ": a day that is not over has no verdict on it', () {
      final roster = _roster(23);
      expect(roster.chips.map((c) => c.filter), isNot(contains(DayFilter.late)));
      // The arrival of somebody who came at 08:09 is not amber today.
      final hoang = roster.people.firstWhere((p) => p.name == 'Hồ Lê Minh Hoàng');
      expect(hoang.facts.flaggedLate, isFalse);
    });

    test('a past day: late, early, no departure, absent and on leave', () {
      expect(labels(_roster(19)), [
        'Tất cả 5',
        'Đi trễ 1',
        'Về sớm 1',
        'Thiếu lượt chấm công 1',
        'Vắng 1',
        'Nghỉ phép 1',
      ]);
    });

    test('a chip with nobody under it is not there, "Tất cả" always is', () {
      expect(labels(_roster(21)), ['Tất cả 1']);
      expect(labels(_roster(20)), ['Tất cả 0']);
    });

    test('somebody on leave is not counted as absent, nor as late', () {
      final roster = _roster(19);
      final leave = roster.people.firstWhere((p) => p.name == 'Châu Đoàn Anh Thư');
      expect(DayFilter.leave.matches(leave), isTrue);
      expect(DayFilter.absent.matches(leave), isFalse);
      final absent = roster.people.firstWhere(
        (p) => p.name == 'Nguyễn Ngọc Kỳ Duyên',
      );
      expect(DayFilter.absent.matches(absent), isTrue);
      expect(DayFilter.leave.matches(absent), isFalse);
    });

    test('a day closed before it was over still reaches everybody it should', () {
      // A manual check closes the day at once (TRACKING, section 9): today then has
      // a row that is final and says "thiếu giờ ra". It must be on a chip of its own.
      final people = samplePeople();
      final cells = (people[3]['cells'] as List).cast<Map<String, dynamic>>();
      cells[22] = {
        ...cells[22],
        ...finalDay('07:38', null, status: 'missing_check', attendance: 'violation'),
      };
      final roster = DayRoster.of(
        CompanyMonth.fromJson(companyJson(people: people)),
        DateTime(2026, 11, 23),
      );
      expect(labels(roster), contains('Thiếu lượt chấm công 1'));
    });

    test('the filter keeps the people it counts', () {
      final roster = _roster(19);
      for (final chip in roster.chips) {
        expect(
          roster.visible(chip.filter, '').length,
          chip.count,
          reason: chip.label,
        );
      }
      expect(_names(roster.visible(DayFilter.late, '')), ['Hồ Lê Minh Hoàng']);
      expect(_names(roster.visible(DayFilter.early, '')), ['Trần Quang Dương']);
    });

    test('a check outside the office, or with location off, has a kind of its own, '
        'before "Nghỉ phép"', () {
      // On the 19th Hoàng checked in outside the office, and Dương left with location
      // switched off: the marks the server puts on a cell (services/geofence.py).
      final people = samplePeople();
      List<Map<String, dynamic>> cellsOfPerson(int index) =>
          (people[index]['cells'] as List).cast<Map<String, dynamic>>();
      final hoang = cellsOfPerson(0);
      hoang[18] = {
        ...hoang[18],
        'outside': {'first': true, 'last': false, 'others': <String>[]},
        'location_note': 'Chấm công ngoài phạm vi công ty',
      };
      final duong = cellsOfPerson(1);
      duong[18] = {
        ...duong[18],
        'location_off': {'first': false, 'last': true, 'others': <String>[]},
        'location_note': 'Chấm công khi đã tắt định vị',
      };
      final roster = DayRoster.of(
        CompanyMonth.fromJson(companyJson(people: people)),
        DateTime(2026, 11, 19),
      );
      expect(labels(roster), [
        'Tất cả 5',
        'Đi trễ 1',
        'Về sớm 1',
        'Thiếu lượt chấm công 1',
        'Vắng 1',
        'Ngoài phạm vi văn phòng 1',
        'Tắt định vị 1',
        'Nghỉ phép 1',
      ]);
      expect(_names(roster.visible(DayFilter.outside, '')), ['Hồ Lê Minh Hoàng']);
      expect(_names(roster.visible(DayFilter.locationOff, '')), ['Trần Quang Dương']);
      expect(roster.countOf(DayFilter.outside), 1);
      expect(roster.countOf(DayFilter.all), 5);
    });

    test('a day with no such check offers neither kind', () {
      expect(
        _roster(19).chips.map((c) => c.filter),
        isNot(anyOf(contains(DayFilter.outside), contains(DayFilter.locationOff))),
      );
    });
  });

  group('the search', () {
    test('finds a name with no marks, in any case', () {
      final roster = _roster(19);
      expect(_names(roster.visible(DayFilter.all, 'duc')), ['Võ Ngọc Đức']);
      expect(_names(roster.visible(DayFilter.all, 'ĐỨC')), ['Võ Ngọc Đức']);
      expect(_names(roster.visible(DayFilter.all, 'dương')), [
        'Trần Quang Dương',
      ]);
    });

    test('wants every word, in any order', () {
      final roster = _roster(19);
      expect(_names(roster.visible(DayFilter.all, 'hoang minh')), [
        'Hồ Lê Minh Hoàng',
      ]);
      expect(_names(roster.visible(DayFilter.all, 'ho le')), [
        'Hồ Lê Minh Hoàng',
      ]);
      expect(roster.visible(DayFilter.all, 'hoang tran'), isEmpty);
    });

    test('finds a code', () {
      expect(_names(_roster(19).visible(DayFilter.all, 'nv0006')), [
        'Châu Đoàn Anh Thư',
      ]);
    });

    test('works inside a chip, and does not change the numbers on the chips', () {
      final roster = _roster(19);
      expect(roster.visible(DayFilter.late, 'duc'), isEmpty);
      expect(_names(roster.visible(DayFilter.late, 'hoang')), [
        'Hồ Lê Minh Hoàng',
      ]);
      expect(roster.chips.first.count, 5);
    });

    test('nothing typed finds everybody', () {
      expect(_roster(19).visible(DayFilter.all, '   '), hasLength(5));
    });
  });

  group('the hours in the header of the table', () {
    test('one answer when everybody listed has the same hours', () {
      final month = _month();
      final roster = _roster(19, month: month);
      expect(roster.hoursText(month, roster.people), '08:00 - 17:30');
    });

    test('none when the people listed have different hours', () {
      final people = samplePeople();
      final cells = (people[0]['cells'] as List).cast<Map<String, dynamic>>();
      cells[18] = {...cells[18], 'policy_id': 4};
      final month = CompanyMonth.fromJson(
        companyJson(
          people: people,
          policies: {
            ...samplePolicies,
            '4': {'id': 4, 'start_time': '07:30', 'end_time': '16:00'},
          },
        ),
      );
      final roster = DayRoster.of(month, DateTime(2026, 11, 19));
      expect(roster.hoursText(month, roster.people), isNull);
      // Narrowed to people who share them, it has an answer again.
      expect(
        roster.hoursText(month, roster.visible(DayFilter.early, '')),
        '08:00 - 17:30',
      );
    });

    test('none when the month does not say the hours', () {
      final month = _month(policies: const {});
      final roster = _roster(19, month: month);
      expect(roster.hoursText(month, roster.people), isNull);
    });

    test('none for nobody', () {
      final month = _month();
      expect(_roster(20, month: month).hoursText(month, const []), isNull);
    });
  });

  group('the words of a line', () {
    PersonDay person(DayRoster roster, String name) =>
        roster.people.firstWhere((p) => p.name == name);

    test('the arrival, and a departure only when the day is over and has one', () {
      final duong = person(_roster(19), 'Trần Quang Dương');
      expect(duong.arrivalText, '07:46');
      expect(duong.departureText, '16:53');
      expect(duong.statusText, isNull);

      // Today nothing is a departure yet, even with two checks.
      final hoang = person(_roster(23), 'Hồ Lê Minh Hoàng');
      expect(hoang.arrivalText, '08:09');
      expect(hoang.departureText, isNull);
    });

    test('a question mark for a day that is over and has no departure', () {
      final duc = person(_roster(19), 'Võ Ngọc Đức');
      expect(duc.arrivalText, '08:01');
      expect(duc.departureText, '?');
    });

    test('"Vắng" for an absence, "Nghỉ phép" when it was excused, nothing for not yet', () {
      final past = _roster(19);
      expect(person(past, 'Nguyễn Ngọc Kỳ Duyên').statusText, 'Vắng');
      expect(person(past, 'Châu Đoàn Anh Thư').statusText, 'Nghỉ phép');
      final notYet = person(_roster(23), 'Trần Quang Dương');
      expect(notYet.statusText, isNull);
      expect(notYet.arrivalText, isNull);
      expect(notYet.departureText, isNull);
    });

    test('the group line has no value for a person with no group', () {
      final json = companyJson(
        people: [
          {
            ...personJson(
              2,
              'Hồ Lê Minh Hoàng',
              'AZ',
              days: {19: finalDay('08:00', '17:30')},
            ),
            'group_name': null,
          },
        ],
      );
      final roster = DayRoster.of(
        CompanyMonth.fromJson(json),
        DateTime(2026, 11, 19),
      );
      expect(roster.people.single.groupLine, isNull);
      expect(person(_roster(19), 'Trần Quang Dương').groupLine, 'Nhóm AZ');
    });

    test('a screen reader hears the name, the group and what the day was', () {
      expect(
        person(_roster(19), 'Trần Quang Dương').readOut,
        'Trần Quang Dương, Nhóm AZ, vào 07:46, ra 16:53 (về sớm)',
      );
      expect(
        person(_roster(23), 'Trần Quang Dương').readOut,
        'Trần Quang Dương, Nhóm AZ, hôm nay, chưa có lượt chấm công',
      );
    });
  });

  group('the hours of the policy on a person\'s day (D111)', () {
    PersonDay person(CompanyMonth month, String name) =>
        _roster(19, month: month).people.firstWhere((p) => p.name == name);

    test('are the hours of the policy the cell refers to, and tell a lone check from an arrival and from a departure as that policy does', () {
      // Võ Ngọc Đức has one check on the 19th, at 08:01. On 08:00 to 17:30 it is before the
      // middle of the hours: an arrival.
      final usual = person(_month(), 'Võ Ngọc Đức').facts;
      expect(usual.hours!.text, '08:00 - 17:30');
      expect(usual.lonelyCheck, CheckSide.arrival);

      // On 04:00 to 12:00 the same check is after the middle, which is 08:00: a departure.
      final early = person(
        _month(
          policies: {
            '3': {'id': 3, 'start_time': '04:00', 'end_time': '12:00'},
          },
        ),
        'Võ Ngọc Đức',
      ).facts;
      expect(early.hours!.text, '04:00 - 12:00');
      expect(early.lonelyCheck, CheckSide.departure);
    });
  });
}
