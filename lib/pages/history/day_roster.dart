import '../../api/api.dart';
import 'day_facts.dart';
import 'name_search.dart';

/// One person on the day the list is about: who they are, and what the day held for
/// them, read the way the admin web page reads a cell of its grid.
class PersonDay {
  PersonDay({
    required this.person,
    required this.cell,
    required this.facts,
    required this.order,
  });

  final SheetPerson person;

  /// The grid's cell for the person and the day.
  final SheetCell cell;

  /// What the cell says, as [DayFacts] reads a day for the employee's own calendar:
  /// the same tile colour, the same words, the same "?" and "…".
  final DayFacts facts;

  /// Where the person stands in the grid, which orders those with nothing to order
  /// them by.
  final int order;

  int get employeeId => person.employeeId;
  String get name => person.fullName;

  /// "BIM", or null for a person with no group.
  String? get group => person.groupName;

  /// "Nhóm BIM", the line under the name, or null: a line with no value is left out
  /// (3.2.1).
  String? get groupLine {
    final name = group?.trim();
    return name == null || name.isEmpty ? null : 'Nhóm $name';
  }

  /// The sentence a screen reader says for the line.
  String get readOut {
    final line = groupLine;
    return [name, ?line, facts.description].join(', ');
  }

  /// The time of arrival, "07:38", or null for a person who has not arrived or was
  /// absent. On a day of shifts the morning's line ([shiftLine]).
  String? get arrivalText =>
      facts.hasShifts ? shiftLine(0)?.text : facts.arrival?.hm;

  /// What the column of a shift says on a day of shifts: its arrival, "Vắng", "?" or
  /// "-", as the web page's tile and the day's workbook print it. Null for any other
  /// day, and for a shift a day that is not over has nothing for yet (the afternoon
  /// of somebody still in the morning): the tile leaves those out, and the list
  /// leaves the cell empty, as it leaves an open day's departure (3.2.2).
  ShiftLine? shiftLine(int index) {
    if (!facts.hasShifts || index >= facts.shiftFacts.length) return null;
    final lines = facts.shiftLines;
    if (!facts.isFinal &&
        lines.skip(index).every((line) => line.kind == ShiftLineKind.none)) {
      return null;
    }
    return lines[index];
  }

  /// The time of departure, "17:30"; "?" for a day that is over and has none; null
  /// while the day is open, when nothing is a departure yet, and for a person who has
  /// no arrival to depart from.
  String? get departureText => switch (facts.departureState) {
    DepartureState.known => facts.departure!.hm,
    DepartureState.unknown => '?',
    _ => null,
  };

  /// What stands where the times would, for a person who was not there and has a
  /// word for it: "Vắng", or "Nghỉ phép" when somebody excused the day. Null for
  /// everybody else, including the person who has simply not checked in yet.
  String? get statusText {
    if (facts.arrival != null || !facts.isAbsent) return null;
    return facts.isExcused ? facts.leaveLabel : 'Vắng';
  }

  /// The policy hours that cover the person on the day, when the month says them.
  PolicyHours? hoursIn(CompanyMonth month) {
    final id = cell.policyId;
    return id == null ? null : month.hours[id];
  }
}

/// The kinds the day list can be filtered by, in the order the filter lists them
/// (decision D13; since 2026-12-08 they are chosen from the filter button's list
/// instead of a row of chips, which grew too long on a phone).
///
/// "Tất cả" and the five that read a verdict are the same on every day; the two that
/// are about a day not over (a departure that is not there yet, a person who has not
/// checked in) only ever have people on today. The list shows each one that has
/// anybody to show, so the set of a past day and the set of today are what D13 says
/// without the page having to know which is which, and an odd day (one the closing
/// job has not reached, or one a manual check closed early) still reaches everybody.
enum DayFilter {
  all('Tất cả'),

  /// Arrived, and the day is not over: no departure to show yet.
  openDeparture('Chưa có giờ ra'),
  late('Đi trễ'),
  early('Về sớm'),

  /// A departure never recorded, or a shift worked without its arrival check: the
  /// web page's dashed amber tile, "Thiếu lượt chấm công" in its legend.
  missing('Thiếu lượt chấm công'),

  /// Nobody came, or a shift of the day was not worked: the web page's red tile.
  absent('Vắng'),

  /// A phone check made outside the group's office. The user's own label.
  outside('Ngoài phạm vi văn phòng'),

  /// A phone check sent without a position.
  noLocation('Không có vị trí'),

  /// A check that may have been faked: the yellow corner. The user's label.
  suspect('Nghi gian lận'),

  /// A day the server was told to excuse, whole or half.
  leave('Nghỉ phép'),

  /// A working day with no check at all yet.
  notChecked('Chưa chấm công');

  const DayFilter(this.label);

  final String label;

  bool matches(PersonDay day) {
    final facts = day.facts;
    return switch (this) {
      DayFilter.all => true,
      DayFilter.openDeparture => facts.departureState == DepartureState.open,
      DayFilter.late => facts.flaggedLate,
      DayFilter.early => facts.flaggedEarly,
      DayFilter.missing =>
        facts.flaggedMissing ||
            (facts.isFinal && !facts.isExcused && facts.uncheckedShifts > 0),
      // A person on leave is not absent: "Nghỉ phép" says so, and the count of
      // the absent is of the people the day is held against.
      DayFilter.absent =>
        facts.isFinal &&
            !facts.isExcused &&
            (facts.isAbsent || facts.absentShifts > 0),
      DayFilter.outside => facts.isOutside,
      DayFilter.noLocation => facts.isNoLocation,
      DayFilter.suspect => facts.isSuspect,
      DayFilter.leave => facts.isExcused,
      DayFilter.notChecked => !facts.hasRow && !facts.isDayOff,
    };
  }
}

/// A chip: what it asks, what it says, and how many people it would leave.
class DayChipSpec {
  const DayChipSpec(this.filter, this.count);

  final DayFilter filter;
  final int count;

  String get label => filter.label;
}

/// Everybody a day lists, and what the controls above the list do with them.
///
/// Built from the month's grid for one date. The server's cells say what each person
/// did; this decides only who is listed, in what order, and how the chips and the
/// search narrow them. Nothing here works out a verdict.
class DayRoster {
  DayRoster._(this.date, this.today, this.people, this.dayOff);

  /// The list for [date] out of [month].
  ///
  /// Who is listed: everyone the server has a row for on that day (they came, or
  /// they were judged absent), and, on today, everyone who is expected and has not
  /// checked in yet. A past day lists no one the server has no row for: they were
  /// not employed, or the day was not theirs to work, and "Chưa chấm công" on a day
  /// that is over would be a claim about somebody who was never owed it. Admin
  /// accounts are not in the grid at all.
  ///
  /// The order is the one the day's workbook has: by the time of arrival, the
  /// earliest first, and those with no arrival after them in the order of the grid
  /// (group, then name).
  factory DayRoster.of(CompanyMonth month, DateTime date) {
    final day = dateOnly(date);
    final today = dateOnly(month.today);
    final people = <PersonDay>[];
    for (var i = 0; i < month.people.length; i++) {
      final person = month.people[i];
      final cell = person.cellOn(day);
      if (cell == null) continue;
      final row = cell.toTimesheetDay(person.employeeId);
      final listed = row != null || (day == today && !cell.dayOff);
      if (!listed) continue;
      people.add(
        PersonDay(
          person: person,
          cell: cell,
          facts: DayFacts(
            date: day,
            today: today,
            row: row,
            sheet: cell.toSheetDay(),
            hours: month.hours[cell.policyId],
          ),
          order: i,
        ),
      );
    }
    people.sort((a, b) {
      final first = a.facts.row?.firstCheck;
      final other = b.facts.row?.firstCheck;
      if (first != null && other != null) {
        final byTime = first.compareTo(other);
        if (byTime != 0) return byTime;
      } else if (first != null) {
        return -1;
      } else if (other != null) {
        return 1;
      }
      return a.order.compareTo(b.order);
    });
    // A day nobody is expected on, which is what makes an empty list "Ngày nghỉ" and
    // not "Không có dữ liệu".
    final dayOff =
        month.people.isNotEmpty &&
        month.people.every((person) => person.cellOn(day)?.dayOff ?? false);
    return DayRoster._(day, today, List.unmodifiable(people), dayOff);
  }

  final DateTime date;
  final DateTime today;

  /// Everybody the day lists, before any chip or search.
  final List<PersonDay> people;

  /// The day is a day off for every person the month has.
  final bool dayOff;

  bool get isToday => date == today;

  /// Somebody's day was read against shifts, so the list has a column for the
  /// afternoon's arrival, as the day's workbook has "Vào ca chiều" (`columns_for` in
  /// `services/day_sheet.py`). Decided over everybody the day lists, so that a chip
  /// or a search does not make the column come and go.
  bool get withShifts => people.any((person) => person.facts.hasShifts);

  /// Every chip that has somebody under it, with how many, "Tất cả" first and always.
  /// The counts are the day's, and a search does not change them.
  List<DayChipSpec> get chips => [
    for (final filter in DayFilter.values)
      if (filter == DayFilter.all || _count(filter) > 0)
        DayChipSpec(filter, _count(filter)),
  ];

  int _count(DayFilter filter) =>
      people.where((person) => filter.matches(person)).length;

  /// How many people [filter] leaves on this day: the count the filter button shows
  /// beside the kind in force.
  int countOf(DayFilter filter) => _count(filter);

  /// The people a chip and a search leave, in the list's order.
  List<PersonDay> visible(DayFilter filter, String query) {
    final words = searchWords(query);
    return [
      for (final person in people)
        if (filter.matches(person) &&
            matchesWords(words, person.name, person.person.employeeCode))
          person,
    ];
  }

  /// "08:00 - 17:30" when everyone in [shown] works the same hours that day, and
  /// null otherwise: with two groups on different hours there is no one answer, and a
  /// line with no value is left out (3.2.1).
  String? hoursText(CompanyMonth month, List<PersonDay> shown) {
    PolicyHours? common;
    for (final person in shown) {
      final hours = person.hoursIn(month);
      if (hours == null) continue;
      if (common != null && common != hours) return null;
      common = hours;
    }
    return common?.text;
  }
}
