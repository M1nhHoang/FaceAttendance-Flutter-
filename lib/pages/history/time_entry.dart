import 'package:flutter/services.dart';

import '../../api/api.dart';
import 'day_facts.dart';

/// What typing a time and a reason for a check involves, apart from the screen that asks
/// for them (decision D105): how the box reads digits, which instant a typed time is,
/// and what the server could not be told.
///
/// Nothing here decides whether a day was good or bad. It only says whether an instant
/// can be filed as a check and where, which is the same question the server answers, so
/// that a mistake is told before it is sent: a manual check is an insert that nothing can
/// take back (`time_logs` is insert-only).

/// The hour before which the server files a check under the day before, when the
/// person's policy does not say (`DEFAULT_DAY_BOUNDARY_HOUR`). The policy's own is read
/// when it can be.
const int defaultDayBoundaryHour = 4;

/// The longest a note or a reason can be: the column is `varchar(255)`, and a longer
/// text is a server error and not a refusal.
const int maxNoteLength = 255;

/// Reads the digits typed into a box for a time and shows them as "HH:MM": "0830"
/// becomes "08:30", the colon appearing with the third digit and going again with it
/// when that is deleted. Four digits at most, and nothing but digits.
class ClockMask extends TextInputFormatter {
  const ClockMask();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final kept = digits.length > 4 ? digits.substring(0, 4) : digits;
    final text = kept.length > 2
        ? '${kept.substring(0, 2)}:${kept.substring(2)}'
        : kept;
    return TextEditingValue(
      text: text,
      // A box of five characters: the end is where the next digit goes.
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// "08:30" as the hour and the minute it says, or null when it is not a time of the
/// day: not two digits, a colon and two digits, or an hour past 23 or a minute past 59.
({int hour, int minute})? parseClock(String text) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  if (hour > 23 || minute > 59) return null;
  return (hour: hour, minute: minute);
}

/// "08:30", the time of [moment] as the lists print it.
String clockText(DateTime moment) =>
    '${moment.hour.toString().padLeft(2, '0')}:'
    '${moment.minute.toString().padLeft(2, '0')}';

/// "19/11", the day and the month of [day], for a sentence that names a day without its
/// year ("Bỏ nghỉ phép ngày 19/11?").
String dayMonthText(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}/'
    '${day.month.toString().padLeft(2, '0')}';

/// A typed time falls on the calendar day after the work day: it is before the hour at
/// which the server starts a day ([boundaryHour]), and a check at 03:58 on the work
/// day itself would be filed under the day before. Overtime past midnight is the
/// only thing a work day has there.
bool clockIsNextDay(int hour, {required int boundaryHour}) =>
    hour < boundaryHour;

/// The instant a time typed for the work day [workDate] stands for: that day at the
/// time, or the morning after it for a time before [boundaryHour] (the server files
/// the check under [workDate] either way, `resolve_work_date`).
DateTime clockMoment(
  DateTime workDate,
  int hour,
  int minute, {
  required int boundaryHour,
}) {
  final day = clockIsNextDay(hour, boundaryHour: boundaryHour)
      ? DateTime(workDate.year, workDate.month, workDate.day + 1)
      : DateTime(workDate.year, workDate.month, workDate.day);
  return DateTime(day.year, day.month, day.day, hour, minute);
}

/// Why [moment] cannot be filed as the arrival or the departure of the work day
/// [workDate], or null when it can. [first] is the day's first check and [latest] its
/// last (the first, for a day with one), [now] is the phone's clock, and [boundaryHour]
/// the hour at which the server starts a day.
///
/// The server files what it is given, so these are what it would let through that does
/// nothing: a departure no later than the last check changes nothing about the day, and
/// neither does an arrival no earlier than the first, and a check cannot be filed for an
/// instant that has not come (the database refuses it).
///
/// A last check of the morning after the day (made after midnight, which is still that
/// day's work) leaves a room for a departure that is neither of the two bounds a bare
/// "phải sau 03:58" would say: the day ends where the next one starts, at [boundaryHour].
/// So every time that is refused for it, 23:00 and 04:30 and 03:30 alike, is told that
/// room: "Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau." A last check of the day
/// itself is "Giờ ra phải sau 17:30.", as it was.
String? timeProblem({
  required bool departure,
  required DateTime moment,
  required DateTime now,
  required DateTime workDate,
  required int boundaryHour,
  DateTime? first,
  DateTime? latest,
}) {
  if (moment.isAfter(now)) return 'Giờ này chưa tới.';
  if (departure) {
    if (latest != null && !moment.isAfter(latest)) {
      if (_isMorningAfter(latest, workDate)) {
        return 'Giờ ra phải sau ${clockText(latest)} và trước '
            '${boundaryHour.toString().padLeft(2, '0')}:00 sáng hôm sau.';
      }
      return 'Giờ ra phải sau ${clockText(latest)}.';
    }
  } else {
    if (first != null && !moment.isBefore(first)) {
      return 'Giờ vào phải trước ${clockText(first)}'
          '${_isMorningAfter(first, workDate) ? ' sáng hôm sau' : ''}.';
    }
  }
  return null;
}

/// [moment] is on a calendar day after the work day [workDate]: overtime past midnight.
bool _isMorningAfter(DateTime moment, DateTime workDate) =>
    dateOnly(moment).isAfter(dateOnly(workDate));

/// What is wrong with a note or a reason, or null: nothing when it is not [required]
/// and empty, and nothing when it fits the column.
String? reasonProblem(String text, {required bool required}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return required ? 'Nhập lý do.' : null;
  if (trimmed.runes.length > maxNoteLength) {
    return 'Tối đa $maxNoteLength ký tự.';
  }
  return null;
}

/// The latest check a day has, as the row says it: the last, or the first for a day
/// with one check. Null for a day with none.
///
/// A day of shifts can have two checks or more and no departure: somebody who came
/// back from lunch and never checked out. The server reads the last check then as the
/// return, the arrival of the afternoon (`shift_rules.judge`), so the latest check is
/// the latest of the shifts' arrivals.
DateTime? latestCheckOf(DayFacts facts) {
  final row = facts.row;
  if (row == null) return null;
  final last = row.lastCheck;
  if (last != null) return last;
  var latest = row.firstCheck;
  for (final fact in facts.shiftFacts) {
    final arrival = fact.arrival;
    if (arrival != null && (latest == null || arrival.isAfter(latest))) {
      latest = arrival;
    }
  }
  return latest;
}

// ------------------------------------------------------------- a day of shifts
//
// On a day read against shifts the server does not take a check for what the button
// that filed it said: it reads the role of every check from its time
// (`services/shift_rules.py`). A shift's arrival is the first check inside its window,
// which for the morning is everything before the morning ends and for the afternoon
// opens `shift_lead_minutes` before it starts (never before the morning ends) and closes
// when it ends. The last check of the day is the departure, except when it is the only
// check in the afternoon's window: from the afternoon's start until its middle it is the
// return of somebody who then forgot to check out, and the departure is unknown.
//
// A manual check cannot be taken back, so a time that the server would read as
// something other than what the form is for is refused before it is sent, as decision
// D111 does for a day with one check. These say why, in the form's own words.

/// The window in which a check of the day [facts] starts the shift at [index]: from
/// [leadMinutes] before the shift starts, never before the shift ahead of it ends
/// (null for the first, whose window has no start), until the shift ends.
({DateTime? opens, DateTime closes}) shiftWindow(
  DayFacts facts,
  int index,
  int leadMinutes,
) {
  final shifts = facts.shiftFacts;
  final day = facts.date;
  final closes = shifts[index].span.end.on(day);
  if (index == 0) return (opens: null, closes: closes);
  var opens = shifts[index].span.start
      .on(day)
      .subtract(Duration(minutes: leadMinutes < 0 ? 0 : leadMinutes));
  final previousEnd = shifts[index - 1].span.end.on(day);
  if (opens.isBefore(previousEnd)) opens = previousEnd;
  return (opens: opens, closes: closes);
}

/// The last minute of the shift at [index] at which a check nothing follows is still
/// its arrival: its middle, rounded down (a check is read as the arrival while it is
/// no farther from the start than from the end).
DateTime shiftMiddle(DayFacts facts, int index) {
  final span = facts.shiftFacts[index].span;
  return span.start.on(facts.date).add(Duration(minutes: span.minutes ~/ 2));
}

/// The check already in the window of the shift at [index]: its arrival, or on a
/// closed day the departure when it fell inside the window (the server then took it
/// for the departure, the shift having no arrival of its own). Null when the window
/// holds none.
DateTime? checkInShiftWindow(DayFacts facts, int index, int leadMinutes) {
  final arrival = facts.shiftFacts[index].arrival;
  if (arrival != null) return arrival;
  if (!facts.isFinal) return null;
  final departure = facts.row?.lastCheck;
  if (departure == null) return null;
  final window = shiftWindow(facts, index, leadMinutes);
  final opens = window.opens;
  final inside =
      (opens == null || !departure.isBefore(opens)) &&
      departure.isBefore(window.closes);
  return inside ? departure : null;
}

/// Why [moment] cannot be filed as the arrival of the shift at [index] (1 for the
/// afternoon: "Sửa giờ vào ca chiều"), or null when it can. [now] is the phone's
/// clock and [leadMinutes] the policy's "Được chấm công vào ca trước".
///
/// It must fall inside the shift's window and before any check already there (the
/// first check of the window is the arrival). On a closed day, a check after every
/// other one is read the server's way: only from the shift's start until its middle
/// is it the arrival, and anything else would be the departure.
String? shiftArrivalProblem({
  required DateTime moment,
  required DateTime now,
  required DayFacts facts,
  required int index,
  required int leadMinutes,
}) {
  if (moment.isAfter(now)) return 'Giờ này chưa tới.';
  final shifts = facts.shiftFacts;
  if (index <= 0 || index >= shifts.length) return null;
  final name = shiftName(index);
  final window = shiftWindow(facts, index, leadMinutes);
  final opens = window.opens!;
  if (moment.isBefore(opens) || !moment.isBefore(window.closes)) {
    return 'Giờ vào $name phải từ ${clockText(opens)} '
        'đến trước ${clockText(window.closes)}.';
  }
  final there = checkInShiftWindow(facts, index, leadMinutes);
  if (there != null && !moment.isBefore(there)) {
    return 'Giờ vào $name phải trước ${clockText(there)}.';
  }
  final latest = latestCheckOf(facts);
  if (facts.isFinal && (latest == null || moment.isAfter(latest))) {
    final start = shifts[index].span.start.on(facts.date);
    final middle = shiftMiddle(facts, index);
    if (moment.isBefore(start) || moment.isAfter(middle)) {
      return 'Giờ vào $name phải từ ${clockText(start)} '
          'đến ${clockText(middle)}.';
    }
  }
  return null;
}

/// Why [moment] cannot be filed as the arrival of a day of shifts ("Sửa giờ vào"), on
/// top of [timeProblem]'s: the morning's arrival is a check before the morning ends.
/// Null when it can, and for a day without shifts.
String? morningArrivalProblem({
  required DateTime moment,
  required DayFacts facts,
}) {
  if (!facts.hasShifts) return null;
  final ends = facts.shiftFacts.first.span.end.on(facts.date);
  if (moment.isBefore(ends)) return null;
  return 'Giờ vào phải trước ${clockText(ends)}.';
}

/// Why [moment], filed as the departure of a day of shifts ("Sửa giờ ra"), would not
/// be read as one, on top of [timeProblem]'s; null when it would, and for a day without
/// shifts or on a day off (where the last check is always the departure).
///
/// A departure is after every other check, so it is the last one. When it is also the
/// first check in the window of a later shift, from that shift's start until its
/// middle, the server reads it as the return from lunch of somebody who then forgot to
/// check out: the shift's arrival, and no departure.
String? shiftDepartureProblem({
  required DateTime moment,
  required DayFacts facts,
  required int leadMinutes,
}) {
  if (!facts.hasShifts ||
      facts.isDayOff ||
      facts.row?.status == DayStatus.dayOff) {
    return null;
  }
  final shifts = facts.shiftFacts;
  for (var i = 1; i < shifts.length; i++) {
    final window = shiftWindow(facts, i, leadMinutes);
    if (moment.isBefore(window.opens!) || !moment.isBefore(window.closes)) {
      continue;
    }
    if (checkInShiftWindow(facts, i, leadMinutes) != null) continue;
    final start = shifts[i].span.start.on(facts.date);
    final middle = shiftMiddle(facts, i);
    if (!moment.isBefore(start) && !moment.isAfter(middle)) {
      return 'Giờ ra phải trước ${clockText(start)} '
          'hoặc sau ${clockText(middle)}.';
    }
  }
  return null;
}
