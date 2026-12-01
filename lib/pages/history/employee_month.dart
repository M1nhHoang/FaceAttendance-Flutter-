import '../../api/api.dart';
import 'day_facts.dart';

/// One month of the signed-in employee, as the server answered for it.
///
/// Three requests, all for the caller and all for the same month:
///
/// * `GET /timesheets?month=` gives a row for every day that has something to say:
///   the judged days with their verdicts, and the days with checks that the closing
///   job has not reached, as bare facts. It is what the tiles are drawn from.
/// * `GET /reports/monthly?month=` is the admin page's own grid for the person. It
///   gives the counts of late and early days above the calendar, and for each day
///   what a timesheet row does not say: its credit (a day worth half is labelled so)
///   and whether it is a day off.
/// * `GET /timesheets/allowances?month=` gives the third number above the calendar,
///   the violations, as the server counted them over the same judged days.
///
/// None is cached between loads. A penalty depends on the days that came before it
/// in the month, and excusing day 5 changes the answer for day 12, so a row is
/// never kept against its date.
class EmployeeMonth {
  EmployeeMonth({
    required this.month,
    required Iterable<TimesheetDay> rows,
    required this.allowance,
    required this.sheet,
  }) : _byDay = {
         for (final row in rows)
           if (row.workDate.year == month.year &&
               row.workDate.month == month.month)
             row.workDate.day: row,
       },
       _sheetDays = {
         for (final day in sheet.days)
           if (day.date.year == month.year && day.date.month == month.month)
             day.date.day: day,
       };

  /// The first day of the month this is about.
  final DateTime month;

  /// The server's count of allowances spent and violations, for [month].
  final AllowanceUsage allowance;

  /// The admin page's grid for [month]: the counts of late and early days and the
  /// credit of each day.
  final MonthSheet sheet;

  final Map<int, TimesheetDay> _byDay;
  final Map<int, SheetDay> _sheetDays;

  /// How many rows the server sent for this month.
  int get rowCount => _byDay.length;

  /// The business day on the server's clock, or null when the answer did not say.
  /// The server counts the hours before the day boundary (04:00 by default) as the
  /// day before, so for those hours this is not the phone's date, and it is the one
  /// the page's "today" has to be.
  DateTime? get serverToday {
    final today = sheet.today;
    return today == null ? null : dateOnly(today);
  }

  /// The number of days in [month].
  int get daysInMonth => DateTime(month.year, month.month + 1, 0).day;

  /// The first day, with no time of day.
  DateTime get first => DateTime(month.year, month.month);

  /// What is known about [day], as of [today].
  DayFacts factsFor(DateTime day, DateTime today) => DayFacts(
    date: day,
    today: today,
    row: _byDay[day.day],
    sheet: _sheetDays[day.day],
  );

  /// Every day of the month, in order.
  List<DayFacts> days(DateTime today) => [
    for (var d = 1; d <= daysInMonth; d++)
      factsFor(DateTime(month.year, month.month, d), today),
  ];

  /// The day the panel opens on: the latest day with a row, else today if today is
  /// in this month and can be opened, else none. A month with nothing in it that is
  /// not the current one has no day worth opening, and opening its first day would
  /// show a panel for a date nothing could have happened on. The page's own rule,
  /// in `loadEmployee`.
  DateTime? defaultSelection(DateTime today) {
    if (_byDay.isNotEmpty) {
      final latest = _byDay.keys.reduce((a, b) => a > b ? a : b);
      return DateTime(month.year, month.month, latest);
    }
    if (today.year == month.year &&
        today.month == month.month &&
        factsFor(today, today).isOpenable) {
      return today;
    }
    return null;
  }

  /// All three requests for [month], at the same time. Throws [ApiException] when
  /// any fails: the page treats them as one load, because a calendar with no
  /// numbers above it, or numbers with no calendar, is a half-answer and not a
  /// result.
  static Future<EmployeeMonth> load(DateTime month) async {
    final first = DateTime(month.year, month.month);
    final results = await Future.wait<Object>([
      // A month has at most 31 rows, so one page is the whole of it.
      Api.timesheets.list(month: first, limit: 500),
      Api.timesheets.allowances(month: first),
      Api.reports.monthSheet(month: first),
    ]);
    final page = results[0] as Paged<TimesheetDay>;
    return EmployeeMonth(
      month: first,
      rows: page.items,
      allowance: results[1] as AllowanceUsage,
      sheet: results[2] as MonthSheet,
    );
  }
}
