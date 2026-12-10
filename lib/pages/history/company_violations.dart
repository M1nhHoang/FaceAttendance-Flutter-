import '../../api/api.dart';
import 'company_month_cache.dart';
import 'day_facts.dart';
import 'name_search.dart';
import 'violations.dart';

/// The words on a person's line of the violations list, and the colour they carry:
/// "3 vi phạm", "12 ngày vắng", "7 vắng · 2 thiếu" (boards 10 and 12, decision D101).
class ViolationTotal {
  const ViolationTotal(this.text, this.tone);

  final String text;

  /// Red, or amber for a person whose only violations are days with no departure,
  /// as the tag of such a day is amber.
  final DayChipTone tone;

  @override
  bool operator ==(Object other) =>
      other is ViolationTotal && other.text == text && other.tone == tone;

  @override
  int get hashCode => Object.hash(text, tone);

  @override
  String toString() => 'ViolationTotal($text, $tone)';
}

/// What one person's total says about [days], which are the days the list is showing
/// for them (the chip that is chosen has already narrowed them).
///
/// It is a count of days, never of tags: a day that was late and left early is one
/// day. The wording depends on what kinds of violation the days are.
///
/// * All of one kind: "12 ngày vắng", "3 ngày đi trễ", "2 ngày về sớm", "2 ngày thiếu
///   giờ ra" (or "2 ngày thiếu lượt", see [missingWords]).
/// * Only days with nobody there and days with a missing check: "7 vắng · 2 thiếu",
///   the counts of each (the board's way of saying both, in the room a tag has).
/// * Anything else, which has a lateness or an early leave among other things: "3 vi
///   phạm".
///
/// Absence is counted as the web page counts a person's month: a day nobody came is
/// a day, a shift not worked is half of one ("0.5 ngày vắng"). A missing check is a
/// missing departure or a shift worked without its arrival check, at most one a day.
///
/// Nothing is worked out here. Which kind a day is, is [ViolationDay]'s reading of the
/// penalties the server judged the day with.
ViolationTotal violationTotal(List<ViolationDay> days) {
  var late = 0;
  var early = 0;
  var absent = 0;
  var missing = 0;
  for (final day in days) {
    if (day.isLate) late++;
    if (day.isEarly) early++;
    if (day.isAbsent) absent++;
    if (day.isMissing) missing++;
  }
  final kinds = [late, early, absent, missing].where((n) => n > 0).length;
  final all = days.length;

  if (kinds == 1) {
    if (late > 0) return ViolationTotal('$all ngày đi trễ', DayChipTone.bad);
    if (early > 0) return ViolationTotal('$all ngày về sớm', DayChipTone.bad);
    if (absent > 0) {
      return ViolationTotal('${absentDaysText(days)} ngày vắng', DayChipTone.bad);
    }
    return ViolationTotal('$all ngày ${missingWords(days)}', DayChipTone.warn);
  }
  if (kinds == 2 && absent > 0 && missing > 0) {
    return ViolationTotal(
      '${absentDaysText(days)} vắng · $missing thiếu',
      DayChipTone.bad,
    );
  }
  return ViolationTotal('$all vi phạm', DayChipTone.bad);
}

/// What a total calls the missing checks of [days]: "thiếu giờ ra" when every one of
/// them is a departure that was never recorded, as it always was; "thiếu lượt" when
/// one is a shift worked without its arrival check, the short form of the chip's
/// "Thiếu lượt chấm công", as "thiếu" is of both in "7 vắng · 2 thiếu". The words of
/// the chip itself do not fit the pill beside a name on the narrowest phone at the
/// largest text size (the longest total, "12 ngày thiếu giờ ra", leaves the name 76
/// dp there).
String missingWords(Iterable<ViolationDay> days) =>
    days.any((day) => day.isMissing && day.row.uncheckedShifts > 0)
    ? 'thiếu lượt'
    : 'thiếu giờ ra';

/// The absence of [days] in days, as the web page prints a person's "Vắng": "2",
/// "0.5", "1.5".
String absentDaysText(Iterable<ViolationDay> days) {
  final total = days.fold<double>(0, (sum, day) => sum + day.absentDays);
  return total == total.roundToDouble()
      ? '${total.round()}'
      : total.toStringAsFixed(1);
}

/// One person of the violations list: who they are, and the days of the month that the
/// server counts against them.
class PersonViolations {
  PersonViolations({
    required this.employeeId,
    required this.name,
    required this.employeeCode,
    required Iterable<ViolationDay> days,
    this.group,
  }) : days = List.unmodifiable(days);

  final int employeeId;
  final String name;
  final String employeeCode;

  /// The work group's name ("AZ"), or null for somebody with none.
  final String? group;

  /// Their violation days, the earliest first. Never empty.
  final List<ViolationDay> days;

  /// "Nhóm AZ", the line under the name, or null: a line with no value is left out
  /// (3.2.1).
  String? get groupLine {
    final name = group?.trim();
    return name == null || name.isEmpty ? null : 'Nhóm $name';
  }

  /// The days a chip leaves, in date order.
  List<ViolationDay> daysFor(ViolationFilter filter) => [
    for (final day in days)
      if (day.matches(filter)) day,
  ];

  /// The total for the days a chip leaves. With "Tất cả" it says what the days are
  /// ([violationTotal]). With any other chip it says that chip's kind and no other, "3
  /// ngày đi trễ", in the colour of that kind, whatever else the same days also were: a
  /// person who was late on three days that were also days of leaving early is, under
  /// "Đi trễ", three days late (decision D101).
  ViolationTotal totalFor(ViolationFilter filter) {
    final days = daysFor(filter);
    final count = days.length;
    return switch (filter) {
      ViolationFilter.all => violationTotal(days),
      ViolationFilter.late => ViolationTotal(
        '$count ngày đi trễ',
        DayChipTone.bad,
      ),
      ViolationFilter.early => ViolationTotal(
        '$count ngày về sớm',
        DayChipTone.bad,
      ),
      ViolationFilter.absent => ViolationTotal(
        '${absentDaysText(days)} ngày vắng',
        DayChipTone.bad,
      ),
      ViolationFilter.missing => ViolationTotal(
        '$count ngày ${missingWords(days)}',
        DayChipTone.warn,
      ),
    };
  }

  /// The day of [date], or null when it is not one of their violations (it is not
  /// any more, once somebody has written leave for it).
  ViolationDay? dayOn(DateTime date) {
    final wanted = dateOnly(date);
    for (final day in days) {
      if (day.facts.date == wanted) return day;
    }
    return null;
  }

  /// "Nhóm AZ", then the name of the month: the line under a person's name in the
  /// column beside the list (board 12).
  String subtitle(DateTime month) =>
      [?groupLine, 'Tháng ${month.month}/${month.year}'].join(' · ');
}

/// Whether [grid] says what the days of [rows] are: every person of them is in it, and
/// its cell for each day is a day the server has judged. A grid that was read before a
/// day was closed (the night's closing job, a check typed in for a day that is over) does
/// not, and what is read from it would be missing the person, or the score of the day.
bool gridDescribes(CompanyMonth grid, Iterable<TimesheetDay> rows) {
  final byId = {for (final person in grid.people) person.employeeId: person};
  for (final row in rows) {
    final cell = byId[row.employeeId]?.cellOn(dateOnly(row.workDate));
    if (cell == null || !cell.isFinal) return false;
  }
  return true;
}

/// The violations of a month for the whole company, as the server counts them
/// (`GET /timesheets/violations?employee_id=all&month=`), with the people they belong
/// to (decision D100).
///
/// The server decides what a violation is: the route sends exactly the judged days for
/// which `is_violation` is true, which is also what the violations workbook is made of,
/// and a day that somebody has written leave for carries no penalty and is not sent.
/// This only groups those days by person and names them: the route gives an id and no
/// name, no group and no score. Those come from the company's month grid
/// (`GET /reports/monthly?employee_id=all`), which the day list reads too and the two
/// halves share ([CompanyMonthCache]). The people are in the grid's order, which is the
/// page's (group, then name), and a day carries the grid's cell for it, so that the
/// panel of a day says "Nửa ngày công" where the day list's panel does. Nobody who has no
/// violation is here, and nobody the grid does not have.
class CompanyViolations {
  CompanyViolations._(this.month, this.today, this.people);

  /// The people and the days of [rows] (the days the server sent), named, ordered and
  /// scored by [grid]. A day of somebody the grid does not have is left out, and not
  /// listed under a name made up from a number: the grid is the people of the web page
  /// (it has no admin account, which has no timesheet, and which the route for the
  /// company's violations no longer sends either), so a person it lacks is one the page
  /// does not show, and the app must not show them (3.3). [load] reads the grid again
  /// before this is reached when the one it had may only be old.
  factory CompanyViolations.build({
    required DateTime month,
    required CompanyMonth grid,
    required Iterable<TimesheetDay> rows,
  }) {
    final today = dateOnly(grid.today);
    final people = {
      for (final person in grid.people) person.employeeId: person,
    };

    final byPerson = <int, List<ViolationDay>>{};
    for (final row in rows) {
      final person = people[row.employeeId];
      if (person == null) continue;
      final date = dateOnly(row.workDate);
      final cell = person.cellOn(date);
      final facts = DayFacts(
        date: date,
        today: today,
        row: row,
        sheet: cell?.toSheetDay(),
        hours: grid.hours[cell?.policyId],
      );
      // The same test as the employee's own list (S2): a judged day with a violation
      // on one of its three axes.
      if (!facts.isFinal || !row.hasViolation) continue;
      byPerson.putIfAbsent(row.employeeId, () => []).add(ViolationDay(facts));
    }

    final list = <PersonViolations>[];
    for (final person in grid.people) {
      final days = byPerson.remove(person.employeeId);
      if (days == null) continue;
      list.add(
        PersonViolations(
          employeeId: person.employeeId,
          name: person.fullName,
          employeeCode: person.employeeCode,
          group: person.groupName,
          days: _byDate(days),
        ),
      );
    }
    return CompanyViolations._(
      DateTime(month.year, month.month),
      today,
      List.unmodifiable(list),
    );
  }

  static List<ViolationDay> _byDate(List<ViolationDay> days) =>
      [...days]..sort((a, b) => a.facts.date.compareTo(b.facts.date));

  /// The first day of the month.
  final DateTime month;

  /// The business day on the server's clock when the grid was read, as a date: the
  /// "today" of the page (decision D54), which can be a day behind the phone's.
  final DateTime today;

  /// Everybody with at least one violation, in the grid's order.
  final List<PersonViolations> people;

  bool get isEmpty => people.isEmpty;

  /// How many violation days the month has, all people together.
  int get dayCount => people.fold(0, (sum, person) => sum + person.days.length);

  /// The person with the id [employeeId], or null when they have none this month.
  PersonViolations? person(int employeeId) {
    for (final person in people) {
      if (person.employeeId == employeeId) return person;
    }
    return null;
  }

  /// The people a chip and a search leave, in the list's order. A person is left when
  /// the chip has at least one of their days and what was typed finds them by name or
  /// by code.
  List<PersonViolations> visible(ViolationFilter filter, String query) {
    final words = searchWords(query);
    return [
      for (final person in people)
        if (person.daysFor(filter).isNotEmpty &&
            matchesWords(words, person.name, person.employeeCode))
          person,
    ];
  }

  /// A month, read from the server: the violations, and the month's grid that names the
  /// people and scores the days. Throws [ApiException] when either fails: a list of
  /// days with no names, or names with no days, is a half-answer and not a result.
  ///
  /// The grid is the one in [cache] when there is one that still describes every day
  /// the violations name ([gridDescribes]), which it does when the day list read it
  /// and nothing was closed since; otherwise it is read, once, and left in [cache] for
  /// the other half. [fresh] reads it whatever is in [cache], for a month that was just
  /// changed or that the person asked to read again: a score can change with a check
  /// typed in, and the grid that was kept does not know. What a grid read just now
  /// still lacks is not the grid's being old, and [CompanyViolations.build] leaves it
  /// out.
  static Future<CompanyViolations> load(
    DateTime month, {
    CompanyMonthCache? cache,
    bool fresh = false,
  }) async {
    final first = DateTime(month.year, month.month);
    final kept = fresh ? null : cache?.of(first);
    final results = await Future.wait<Object>([
      Api.timesheets.violations(scope: EmployeeScope.everyone, month: first),
      if (kept == null) Api.reports.companyMonth(month: first),
    ]);
    final rows = results[0] as List<TimesheetDay>;
    var grid = kept ?? results[1] as CompanyMonth;
    if (kept != null && !gridDescribes(grid, rows)) {
      grid = await Api.reports.companyMonth(month: first);
    }
    if (!identical(grid, kept)) cache?.put(grid);
    return CompanyViolations.build(month: first, grid: grid, rows: rows);
  }
}
