import 'package:flutter/services.dart';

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
DateTime? latestCheckOf(DayFacts facts) =>
    facts.row?.lastCheck ?? facts.row?.firstCheck;
