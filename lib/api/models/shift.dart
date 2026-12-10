import '../local_time.dart';
import 'json_read.dart';

/// A working day divided into shifts (the user's design of 2026-12-09): a morning
/// and an afternoon, each started with a check of its own, and one check when the
/// person leaves. The server reads which check was which from its time and judges
/// each shift (`services/shift_rules.py`); everything here is a reading of what it
/// sent, never a judgement of the app's own.
///
/// A policy version without shifts (every one written before them) keeps the older
/// rule, where the day is the span from the first check to the last. Its days come
/// with no shifts at all, and every screen draws them as it always has.

/// "ca sáng", "ca chiều": a shift as a sentence names it, by its position in the
/// day. The server's `shift_name`, and the web page's `shiftWord`.
String shiftName(int index) => switch (index) {
  0 => 'ca sáng',
  1 => 'ca chiều',
  2 => 'ca tối',
  _ => 'ca ${index + 1}',
};

/// "Ca sáng", "Ca chiều": a shift as a label names it (the web page's `shiftLabel`).
String shiftLabel(int index) {
  final name = shiftName(index);
  return '${name[0].toUpperCase()}${name.substring(1)}';
}

/// One shift of a policy: when it starts and when it ends, on one calendar day.
class ShiftSpan {
  const ShiftSpan(this.start, this.end);

  /// The span `{"start": "08:30", "end": "12:00"}` describes, or null when either
  /// time cannot be read.
  static ShiftSpan? tryParse(Object? json) {
    if (json is! Map) return null;
    final start = ClockTime.tryParse(json['start']);
    final end = ClockTime.tryParse(json['end']);
    if (start == null || end == null) return null;
    return ShiftSpan(start, end);
  }

  /// A policy's shifts as the server sends them, or null for a policy that has
  /// none: a null, an empty list, or anything that is not a list of readable
  /// shifts. A list with a shift that cannot be read is not half used: a day cut
  /// into the wrong pieces would be drawn wrong, and the day's span is still there.
  static List<ShiftSpan>? listFrom(Object? raw) {
    if (raw is! List || raw.isEmpty) return null;
    final spans = <ShiftSpan>[];
    for (final item in raw) {
      final span = tryParse(item);
      if (span == null) return null;
      spans.add(span);
    }
    return List.unmodifiable(spans);
  }

  final ClockTime start;
  final ClockTime end;

  /// "08:30 - 12:00", with the plain hyphen of the rest of the app (3.2.2).
  String get text => '${start.format()} - ${end.format()}';

  /// How long the shift is.
  int get minutes => end.minutesSinceMidnight - start.minutesSinceMidnight;

  /// What `POST /policies` takes for it.
  Map<String, String> toJson() => {'start': start.format(), 'end': end.format()};

  @override
  bool operator ==(Object other) =>
      other is ShiftSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'ShiftSpan($text)';
}

/// "08:30 - 12:00, 13:00 - 17:00": a policy's shifts in one line, the web page's
/// `hoursOf`.
String shiftsText(List<ShiftSpan> shifts) =>
    shifts.map((shift) => shift.text).join(', ');

/// Whether two instants are the same to the second: how a shift's arrival is found
/// among the day's checks (the web page compares the first 19 characters of the two
/// ISO times). A fraction of a second on either side does not count.
bool sameSecond(DateTime a, DateTime b) =>
    a.year == b.year &&
    a.month == b.month &&
    a.day == b.day &&
    a.hour == b.hour &&
    a.minute == b.minute &&
    a.second == b.second;

/// What happened to one shift of one day, as the server read it.
///
/// Three answers send these, with more or fewer of the fields:
///
/// * a `GET /timesheets` row: the arrival as an ISO time, and once the day is closed
///   whether the shift was worked, whether without its arrival check, and its
///   minutes;
/// * a cell of `GET /reports/monthly`: the same, the arrival printed "13:05" with a
///   flag for the day after and the ISO time in `arrival_at`, and what it earned;
/// * `GET /checks`: the arrival so far and nothing judged.
class ShiftFact {
  const ShiftFact({
    required this.span,
    this.arrival,
    this.present,
    this.assumed = false,
    this.workedMinutes,
    this.lateMinutes = 0,
    this.credit,
  });

  /// One shift of [workDate]. Null when its hours cannot be read.
  static ShiftFact? tryParse(Object? json, DateTime workDate) {
    if (json is! Map) return null;
    final span = ShiftSpan.tryParse(json);
    if (span == null) return null;
    final map = json.cast<String, dynamic>();
    return ShiftFact(
      span: span,
      arrival: _arrival(map, workDate),
      // Not `asBool`: null means the server cannot know yet (the day is still
      // open, or the departure was never recorded), and that is not false.
      present: map['present'] is bool ? map['present'] as bool : null,
      assumed: asBool(map['assumed']),
      // Null is the information here as on the day: unknown, not zero.
      workedMinutes: asIntOrNull(map['worked_minutes']),
      lateMinutes: asInt(map['late_minutes']),
      credit: asDoubleOrNull(map['credit']),
    );
  }

  /// A day's shifts as the server sends them, or null for a day not read against
  /// shifts. The same all-or-nothing as [ShiftSpan.listFrom].
  static List<ShiftFact>? listFrom(Object? raw, DateTime workDate) {
    if (raw is! List || raw.isEmpty) return null;
    final facts = <ShiftFact>[];
    for (final item in raw) {
      final fact = tryParse(item, workDate);
      if (fact == null) return null;
      facts.add(fact);
    }
    return List.unmodifiable(facts);
  }

  /// The arrival: the ISO time when the answer has one (`arrival_at` in a cell,
  /// `arrival` in a row), else the cell's printed "13:05" on the work date or, with
  /// `arrival_next_day`, the day after it.
  static DateTime? _arrival(Map<String, dynamic> json, DateTime workDate) {
    final at = LocalTime.parse(json['arrival_at']);
    if (at != null) return at;
    final raw = json['arrival'];
    if (raw == null) return null;
    final text = raw.toString();
    if (text.contains('T')) return LocalTime.parse(text);
    final clock = ClockTime.tryParse(text);
    if (clock == null) return null;
    final nextDay = asBool(json['arrival_next_day']);
    return clock.on(
      DateTime(workDate.year, workDate.month, workDate.day + (nextDay ? 1 : 0)),
    );
  }

  /// The shift's hours under the policy that read the day.
  final ShiftSpan span;

  /// The check that started the shift, or null when none did.
  final DateTime? arrival;

  /// Whether the shift was worked at all; null while that cannot be known (the day
  /// is still open, or comes after a departure that was never recorded).
  final bool? present;

  /// Worked without a check of its own at its start: the person checked in before
  /// it and left after it began. Credited, and on a working day a violation of its
  /// own ("Thiếu lượt ca chiều").
  final bool assumed;

  /// Minutes worked inside the shift, or null when unknown.
  final int? workedMinutes;

  /// How late the shift was started. The day's lateness is the sum of these.
  final int lateMinutes;

  /// What the shift earned (0.5, 0, or null while unknown). Only a cell of the
  /// month's grid says it.
  final double? credit;

  @override
  String toString() =>
      'ShiftFact(${span.text}, arrival: $arrival, present: $present, '
      'assumed: $assumed, late: $lateMinutes)';
}
