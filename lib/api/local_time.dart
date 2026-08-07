/// Timestamp handling for a server whose timestamps carry no zone.
///
/// Every timestamp in schema v2 is naive Asia/Ho_Chi_Minh wall-clock time and is
/// serialised as ISO-8601 with no zone designator: `2026-08-04T08:12:33`. There
/// is nothing to convert. v1 rendered the same naive values through Flask's
/// `http_date()`, which appended `GMT`; a client that believed the suffix shifted
/// them +7h and put an 08:12 arrival on the previous business day.
///
/// So the rules here are one-directional and deliberate:
///   * parse a zone-less string into a local-flavoured [DateTime];
///   * never call `toUtc()` on anything bound for the wire;
///   * send wall-clock fields back exactly as they read on the clock.
library;

class LocalTime {
  const LocalTime._();

  /// Parse a timestamp or date from the API.
  ///
  /// A trailing `Z` or `+07:00` is stripped before parsing rather than honoured.
  /// The server does not emit one, and if a proxy or a future change ever adds
  /// it, `DateTime.parse` would return a UTC-flagged value that every screen then
  /// renders seven hours out. Dropping the designator keeps the value meaning
  /// what the database stored: a wall-clock reading.
  static DateTime? parse(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    var text = value.toString().trim();
    if (text.isEmpty) return null;

    if (text.endsWith('Z') || text.endsWith('z')) {
      text = text.substring(0, text.length - 1);
    } else {
      // An offset only counts as one after the time part, so search from there:
      // the '-' in the date would otherwise match.
      final timeAt = text.indexOf('T');
      if (timeAt > 0) {
        final offsetAt = text.lastIndexOf(RegExp(r'[+\-]'));
        if (offsetAt > timeAt) text = text.substring(0, offsetAt);
      }
    }
    return DateTime.tryParse(text);
  }

  /// Serialise for the API: wall-clock fields, no zone, no fractional seconds.
  ///
  /// This is what `POST /checks/manual` needs for `logged_at`. The server passes
  /// it through `datetime.fromisoformat` and then normalises it, but an aware
  /// value would be shifted by PostgreSQL while the business day was derived from
  /// the unshifted fields -- so the honest thing to send is the naive reading.
  static String format(DateTime moment) {
    final local = moment.isUtc ? moment.toLocal() : moment;
    return '${_pad4(local.year)}-${_pad2(local.month)}-${_pad2(local.day)}'
        'T${_pad2(local.hour)}:${_pad2(local.minute)}:${_pad2(local.second)}';
  }

  /// `YYYY-MM-DD`, for `?work_date=`, `?from=`, `?to=` and the excuse routes.
  static String formatDate(DateTime day) =>
      '${_pad4(day.year)}-${_pad2(day.month)}-${_pad2(day.day)}';

  /// `YYYY-MM`, for `?month=`.
  static String formatMonth(DateTime month) =>
      '${_pad4(month.year)}-${_pad2(month.month)}';

  /// The weekday as Vietnamese names it: `Thứ 2`..`Thứ 7`, and `Chủ Nhật`.
  ///
  /// Written out here rather than taken from `intl`. `DateFormat('EEE')` with no
  /// locale renders `Fri`, which is the bug this replaces; passing `vi_VN`
  /// renders `Thứ Sáu` in words, and the numeral is what this app was asked for.
  /// It also removes the initialisation trap -- `intl` needs
  /// `initializeDateFormatting` to have completed before a Vietnamese pattern
  /// works, so a screen that formats a date before that future resolves silently
  /// falls back to English.
  ///
  /// Sunday is not `Thứ 1`. Vietnamese counts Monday as the second day of the
  /// week and names the first one outright.
  static String weekdayVi(DateTime day) => switch (day.weekday) {
    DateTime.monday => 'Thứ 2',
    DateTime.tuesday => 'Thứ 3',
    DateTime.wednesday => 'Thứ 4',
    DateTime.thursday => 'Thứ 5',
    DateTime.friday => 'Thứ 6',
    DateTime.saturday => 'Thứ 7',
    _ => 'Chủ Nhật',
  };

  /// `Thứ 6 07/08/2026` -- the weekday above in front of the date as read here.
  static String formatDayVi(DateTime day) =>
      '${weekdayVi(day)} ${_pad2(day.day)}/${_pad2(day.month)}/${_pad4(day.year)}';

  static String _pad2(int value) => value.toString().padLeft(2, '0');
  static String _pad4(int value) => value.toString().padLeft(4, '0');
}

/// A time of day with no date attached, as `work_policies.start_time` is stored.
///
/// Not `TimeOfDay`: this layer stays free of Flutter imports so it can be used
/// from a test or an isolate. Two wire formats have to be accepted -- the policy
/// routes render `HH:MM` and the day-summary route renders `HH:MM:SS` -- which is
/// exactly the kind of difference a hand-rolled `substring(0, 5)` gets wrong
/// once and then everywhere.
class ClockTime implements Comparable<ClockTime> {
  final int hour;
  final int minute;

  const ClockTime(this.hour, this.minute);

  static ClockTime? tryParse(Object? value) {
    if (value == null) return null;
    final parts = value.toString().trim().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return ClockTime(hour, minute);
  }

  /// Minutes since midnight -- the unit the policy's grace and quota rules use.
  int get minutesSinceMidnight => hour * 60 + minute;

  /// `HH:MM`, which is the format `POST /policies` accepts.
  String format() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// This time on a given day, as a local wall-clock [DateTime].
  DateTime on(DateTime day) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  @override
  int compareTo(ClockTime other) =>
      minutesSinceMidnight - other.minutesSinceMidnight;

  @override
  String toString() => format();

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}
