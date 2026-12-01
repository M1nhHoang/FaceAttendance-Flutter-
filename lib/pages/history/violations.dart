import '../../api/api.dart';
import 'day_facts.dart';
import 'employee_month.dart';

/// The chips above the Vi phạm list: "Tất cả", "Đi trễ", "Về sớm", "Vắng" and
/// "Thiếu giờ ra" (boards 10 and 12, in the words of decisions D1 and D5).
///
/// Four of them are the four things the server can call a violation, and "Vắng" and
/// "Thiếu giờ ra" are the two halves of what it calls the attendance axis: a working
/// day with no checks at all, and one with a single check and no departure.
enum ViolationFilter {
  all('Tất cả'),
  late('Đi trễ'),
  early('Về sớm'),
  absent('Vắng'),
  missing('Thiếu giờ ra');

  const ViolationFilter(this.label);

  final String label;
}

/// One line of the Vi phạm list: a judged day that the server counts as a violation
/// on at least one of its three axes.
///
/// Nothing here decides anything. Whether a day is a violation, and on which axis,
/// is what `/timesheets` already says in `late_penalty`, `early_penalty` and
/// `attendance_penalty`, worked out on the server against the allowances of the
/// month; this reads those words, as the page's own violations export does. An
/// excused day carries no penalty and so is never in the list.
class ViolationDay {
  const ViolationDay(this.facts);

  final DayFacts facts;

  TimesheetDay get row => facts.row!;

  /// Arrived late, past the allowance or beyond the grace window.
  bool get isLate => row.latePenalty.isViolation;

  /// Left early, on the same terms.
  bool get isEarly => row.earlyPenalty.isViolation;

  /// A working day with no check at all.
  bool get isAbsent => row.attendancePenalty.isViolation && facts.isAbsent;

  /// A working day with one check and no departure.
  bool get isMissing =>
      row.attendancePenalty.isViolation && facts.isMissingCheck;

  bool matches(ViolationFilter filter) => switch (filter) {
    ViolationFilter.all => true,
    ViolationFilter.late => isLate,
    ViolationFilter.early => isEarly,
    ViolationFilter.absent => isAbsent,
    ViolationFilter.missing => isMissing,
  };

  /// The words on the right of the line: one for each axis the day broke. Red for
  /// all but "Thiếu giờ ra", which is amber, as on the web page.
  List<DayChip> get tags => [
    if (isLate) ?facts.lateChip,
    if (isEarly) ?facts.earlyChip,
    if (isAbsent) ?facts.absentChip,
    if (isMissing) ?facts.missingChip,
  ];

  /// "Thứ 3, 03/11".
  String get title => shortDayTitle(facts.date);

  /// The two times that go under the date, for drawing: the arrival and the
  /// departure, which is null when the day has none (decision D4). Null for an
  /// absence, which has no time to show, and for a day with neither.
  ({DayClock arrival, DayClock? departure})? get clocks {
    if (facts.isAbsent) return null;
    final arrival = facts.arrival;
    if (arrival == null) return null;
    return (arrival: arrival, departure: facts.departure);
  }

  /// What goes under the date, in words: "07:46 đến 16:53", "08:45 đến 03:58 hôm
  /// sau" after midnight, the arrival alone when the day has no departure (decision
  /// D4), "Không có lượt chấm công" for an absence (D5), and null for a day with
  /// neither. This is the sentence a screen reader reads and a test finds a line by,
  /// so the arrow between the times and the small "+1" are said in words (decision
  /// D143). The line itself is drawn from [clocks], with the app's own arrow and the
  /// "+1", because the arrow is not in the app's font and words after a time do not
  /// belong on the page.
  String? get timesLine {
    if (facts.isAbsent) return 'Không có lượt chấm công';
    final arrival = facts.arrival;
    if (arrival == null) return null;
    final departure = facts.departure;
    return departure == null
        ? arrival.text
        : '${arrival.text} đến ${departure.text}';
  }
}

/// The days of [month] that are violations, oldest first as the boards list them.
///
/// Read off the same rows the calendar is drawn from, so the list and the
/// calendar's "Vi phạm" number can never disagree: that number is the server's count
/// of the same judged days.
List<ViolationDay> violationDaysOf(EmployeeMonth month, DateTime today) => [
  for (final facts in month.days(today))
    if (facts.hasRow && facts.isFinal && facts.row!.hasViolation)
      ViolationDay(facts),
];
