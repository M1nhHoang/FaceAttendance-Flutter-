import '../../api/api.dart';
import 'day_facts.dart';
import 'employee_month.dart';

/// The chips above the Vi phạm list: "Tất cả", "Đi trễ", "Về sớm", "Vắng" and
/// "Thiếu lượt chấm công" (boards 10 and 12, in the words of decisions D1 and D5).
///
/// Four of them are the four things the server can call a violation, and "Vắng" and
/// "Thiếu lượt chấm công" are the two halves of what it calls the attendance axis: a
/// working day with no checks at all, or a shift of it not worked; and a day with no
/// departure, or a shift worked without its arrival check (`matches` in
/// `services/violations_sheet.py`). The second was "Thiếu giờ ra" until a day could
/// miss a check other than its departure; the web page's legend made the same change
/// on 2026-12-10.
enum ViolationFilter {
  all('Tất cả'),
  late('Đi trễ'),
  early('Về sớm'),
  absent('Vắng'),
  missing('Thiếu lượt chấm công');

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

  /// A working day with no check at all, or with a shift not worked: half a day's
  /// absence is an absence too.
  bool get isAbsent =>
      row.attendancePenalty.isViolation &&
      (facts.isAbsent || row.absentShifts > 0);

  /// A working day with no departure, or with a shift worked without its arrival
  /// check.
  bool get isMissing =>
      row.attendancePenalty.isViolation &&
      (facts.isMissingCheck || row.uncheckedShifts > 0);

  /// How much absence the day is, in days: 1 for a day nobody came, 0.5 for each
  /// shift not worked (the web page's count of "Vắng" for a person's month).
  double get absentDays {
    if (!isAbsent) return 0;
    if (facts.isAbsent) return 1;
    return row.absentShifts / 2;
  }

  bool matches(ViolationFilter filter) => switch (filter) {
    ViolationFilter.all => true,
    ViolationFilter.late => isLate,
    ViolationFilter.early => isEarly,
    ViolationFilter.absent => isAbsent,
    ViolationFilter.missing => isMissing,
  };

  /// The words on the right of the line: one for each axis the day broke. Red for
  /// all but a missing check, which is amber, as on the web page.
  ///
  /// The words of the violations workbook (`violation_chips` on the server): the
  /// lateness is the day's whole, and on a day of shifts the attendance axis says
  /// which shift was not worked ("Vắng ca chiều") or was worked without its arrival
  /// check ("Thiếu lượt ca chiều"), then "Thiếu giờ ra" when the departure is missing.
  List<DayChip> get tags => [
    if (isLate) ?facts.lateChip,
    if (isEarly) ?facts.earlyChip,
    if (row.attendancePenalty.isViolation) ...[
      if (facts.isAbsent)
        ?facts.absentChip
      else ...[
        ...facts.shiftWords,
        if (facts.isMissingCheck) ?facts.missingChip,
      ],
    ],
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

  /// The second line under the date of a day of shifts: the web page's calendar puts
  /// it under the day's two ends. A shift not worked ("Vắng chiều"), else the
  /// afternoon's arrival ("Chiều" and its time) or "Chiều ?" for an afternoon worked
  /// without its arrival check; null for any other day, and when there is nothing to
  /// say.
  ShiftNote? get shiftNote => ShiftNote.of(facts);

  /// What goes under the date, in words: "07:46 đến 16:53", "08:45 đến 03:58 hôm
  /// sau" after midnight, the arrival alone when the day has no departure (decision
  /// D4), "Không có lượt chấm công" for an absence (D5), and null for a day with
  /// neither. This is the sentence a screen reader reads and a test finds a line by,
  /// so the arrow between the times and the small "+1" are said in words (decision
  /// D143). The line itself is drawn from [clocks], with the app's own arrow and the
  /// "+1", because the arrow is not in the app's font and words after a time do not
  /// belong on the page. A day of shifts adds its [shiftNote] after a comma.
  String? get timesLine {
    if (facts.isAbsent) return 'Không có lượt chấm công';
    final arrival = facts.arrival;
    if (arrival == null) return null;
    final departure = facts.departure;
    final times = departure == null
        ? arrival.text
        : '${arrival.text} đến ${departure.text}';
    final note = shiftNote;
    return note == null ? times : '$times, ${note.spoken}';
  }
}

/// The line a day of shifts adds under its two ends, where there is room for one
/// line only (the web page's calendar tile, `calendarTile` in `app.js`): a shift not
/// worked, "Vắng chiều"; else the afternoon's arrival, "Chiều 13:24", or "Chiều ?"
/// for an afternoon worked without its arrival check.
class ShiftNote {
  const ShiftNote(this.text, {this.clock});

  /// The note for [facts], or null for a day that has nothing to add.
  static ShiftNote? of(DayFacts facts) {
    if (!facts.hasShifts) return null;
    final lines = facts.shiftLines;
    final absent = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].kind == ShiftLineKind.absent) i,
    ];
    if (absent.isNotEmpty) {
      return ShiftNote(absent.map((i) => 'Vắng ${_part(i)}').join(', '));
    }
    if (lines.length < 2) return null;
    final afternoon = lines[1];
    return switch (afternoon.kind) {
      ShiftLineKind.arrival => ShiftNote('Chiều', clock: afternoon.clock),
      ShiftLineKind.unchecked => const ShiftNote('Chiều ?'),
      _ => null,
    };
  }

  /// "sáng", "chiều": the part of the day a shift is, as the note names it.
  static String _part(int index) => shiftName(index).replaceFirst('ca ', '');

  /// "Vắng chiều", "Chiều ?", or "Chiều" with [clock] after it.
  final String text;

  /// The afternoon's arrival, drawn after [text] with its small "+1" when it has one.
  final DayClock? clock;

  /// The note in words, for a screen reader: "chiều 13:24", "vắng chiều".
  String get spoken {
    final said = clock == null ? text : '$text ${clock!.text}';
    return '${said[0].toLowerCase()}${said.substring(1)}';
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
