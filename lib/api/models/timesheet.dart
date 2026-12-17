import '../local_time.dart';
import 'enums.dart';
import 'json_read.dart';
import 'shift.dart';

/// One closed day and its verdict.
///
/// A timesheet only exists after the day ended and the closing job judged it,
/// which is why nothing here can be asked about today. The three penalties are
/// computed by the server on every read, never stored: a day's verdict depends on
/// how many allowance-consuming days came before it that month, so excusing day 5
/// changes the answer for days 12 and 20. Do not cache these against a date.
class TimesheetDay {
  final int employeeId;
  final DateTime workDate;
  final DayStatus status;

  /// The first check of the day, and the departure.
  ///
  /// [lastCheck] is the departure, so a day of shifts can have two checks or more
  /// and none: somebody who came back from lunch and never checked out
  /// (`missing_check`). While the day is open it is the latest check so far.
  final DateTime? firstCheck;
  final DateTime? lastCheck;

  final int checkCount;

  /// Minutes credited for the day, or null when the departure is unknown.
  ///
  /// NULL means unknown and must render as unknown. A 0 here would be a lie the
  /// schema went out of its way not to tell -- someone who checked in once and
  /// forgot to check out worked a day, and the record says so by refusing to
  /// guess. Use [workedMinutesKnown] before formatting.
  ///
  /// Note also that this is `last_check - first_check`, so it INCLUDES a mid-day
  /// absence. v1 summed completed sessions and excluded it. That trade-off is
  /// accepted but still awaiting sign-off from whoever owns payroll.
  final int? workedMinutes;

  final int lateMinutes;
  final int earlyMinutes;

  /// The three deviations, each judged independently -- a day may spend a late
  /// allowance and still be a violation on the early side, so there is no single
  /// combined verdict to show.
  final Penalty latePenalty;
  final Penalty earlyPenalty;
  final Penalty attendancePenalty;

  /// Which kind of device recorded the arrival and the departure. A day that
  /// starts at a kiosk and ends on a phone is worth a second look.
  final CheckSource? firstSource;
  final CheckSource? lastSource;

  /// False means the day was closed provisionally and is still a draft. Acting on
  /// it is what this flag exists to prevent; `/timesheets` filters to final rows.
  final bool isFinal;

  /// Set when someone forgave the day. The excusal releases the allowance the day
  /// consumed and every later day that month is re-judged on the next read.
  final int? excusedBy;
  final String? excuseReason;

  /// The day read against the shifts of its policy: one fact for each shift, in
  /// order. Null for a day judged by a policy without shifts, and for a server that
  /// predates them. On a day still open, the arrivals so far and nothing judged.
  final List<ShiftFact>? shifts;

  /// Shifts of a working day that were not worked at all ("Vắng ca chiều"). One is
  /// half a day's absence, and makes the day a violation.
  final int absentShifts;

  /// Shifts worked without their own arrival check ("Thiếu lượt ca chiều"), a
  /// violation of their own.
  final int uncheckedShifts;

  const TimesheetDay({
    required this.employeeId,
    required this.workDate,
    required this.status,
    required this.checkCount,
    required this.lateMinutes,
    required this.earlyMinutes,
    required this.latePenalty,
    required this.earlyPenalty,
    required this.attendancePenalty,
    required this.isFinal,
    this.firstCheck,
    this.lastCheck,
    this.workedMinutes,
    this.firstSource,
    this.lastSource,
    this.excusedBy,
    this.excuseReason,
    this.shifts,
    this.absentShifts = 0,
    this.uncheckedShifts = 0,
  });

  factory TimesheetDay.fromJson(Map<String, dynamic> json) {
    final workDate = LocalTime.parse(json['work_date']) ?? DateTime(0);
    return TimesheetDay(
      employeeId: asInt(json['employee_id']),
      workDate: workDate,
      status: DayStatus.parse(json['status']),
      firstCheck: LocalTime.parse(json['first_check']),
      lastCheck: LocalTime.parse(json['last_check']),
      checkCount: asInt(json['check_count']),
      // Read with asIntOrNull, never `?? 0`: the null is the information.
      workedMinutes: asIntOrNull(json['worked_minutes']),
      lateMinutes: asInt(json['late_minutes']),
      earlyMinutes: asInt(json['early_minutes']),
      latePenalty: Penalty.parse(json['late_penalty']),
      earlyPenalty: Penalty.parse(json['early_penalty']),
      attendancePenalty: Penalty.parse(json['attendance_penalty']),
      firstSource: json['first_source'] == null
          ? null
          : CheckSource.parse(json['first_source']),
      lastSource: json['last_source'] == null
          ? null
          : CheckSource.parse(json['last_source']),
      isFinal: asBool(json['is_final']),
      excusedBy: asIntOrNull(json['excused_by']),
      excuseReason: asStringOrNull(json['excuse_reason']),
      // None of the three on a server from before shifts: a day with no shifts.
      shifts: ShiftFact.listFrom(json['shifts'], workDate),
      absentShifts: asInt(json['absent_shifts']),
      uncheckedShifts: asInt(json['unchecked_shifts']),
    );
  }

  bool get workedMinutesKnown => workedMinutes != null;

  /// The day was read against shifts.
  bool get hasShifts => shifts != null && shifts!.isNotEmpty;

  bool get isExcused => excusedBy != null;

  /// Any deviation counted as a violation on any axis.
  bool get hasViolation =>
      latePenalty.isViolation ||
      earlyPenalty.isViolation ||
      attendancePenalty.isViolation;

  /// Arrived on a kiosk and left via the phone app, or the reverse. Not a
  /// violation on its own; the schema records it so it can be questioned.
  bool get sourceMismatch =>
      firstSource != null && lastSource != null && firstSource != lastSource;
}

/// `GET /timesheets/allowances` -- how much of the month's grace is left.
///
/// A COUNT over judged days, never a stored counter, so it cannot drift from the
/// days it summarises and it self-corrects the moment a day is excused. v1 kept
/// decremented counters, which is why an excusal there left the balance wrong
/// until somebody noticed.
class AllowanceUsage {
  final int lateUsed;
  final int lateTotal;
  final int lateRemaining;
  final int earlyUsed;
  final int earlyTotal;
  final int earlyRemaining;

  /// Days this month that went past the allowance entirely.
  final int violations;

  const AllowanceUsage({
    required this.lateUsed,
    required this.lateTotal,
    required this.lateRemaining,
    required this.earlyUsed,
    required this.earlyTotal,
    required this.earlyRemaining,
    required this.violations,
  });

  factory AllowanceUsage.fromJson(Map<String, dynamic> json) => AllowanceUsage(
    lateUsed: asInt(json['late_used']),
    lateTotal: asInt(json['late_total']),
    lateRemaining: asInt(json['late_remaining']),
    earlyUsed: asInt(json['early_used']),
    earlyTotal: asInt(json['early_total']),
    earlyRemaining: asInt(json['early_remaining']),
    violations: asInt(json['violations']),
  );

  bool get lateExhausted => lateRemaining == 0;
  bool get earlyExhausted => earlyRemaining == 0;
}

/// One day of the admin page's month grid, reduced to the facts a
/// `GET /timesheets` row does not carry: the credit, the day-off flag, and the
/// marks about where the day's phone checks were made.
class SheetDay {
  const SheetDay({
    required this.date,
    required this.credit,
    required this.dayOff,
    this.outside = false,
    this.noLocation = false,
    this.locationNote = '',
    this.suspect = false,
    this.suspectNote = '',
  });

  factory SheetDay.fromJson(Map<String, dynamic> json) => SheetDay(
    date: LocalTime.parse(json['date']) ?? DateTime(0),
    credit: asString(json['text']),
    dayOff: asBool(json['day_off']),
    // The server sends which checks ({"first", "last", "others"}) or null; the
    // app needs only whether there are any. Which check it was is in the day's
    // own list of checks.
    outside: json['outside'] != null,
    noLocation: json['no_location'] != null,
    locationNote: asString(json['location_note']),
    // Neither on a server from before attestation: nothing is suspect.
    suspect: asBool(json['suspect']),
    suspectNote: asString(json['suspect_note']),
  );

  /// The calendar day.
  final DateTime date;

  /// How the server scored the day, as the grid prints it: "1", "0.5", "0", "?", or
  /// empty when the day is not scored (it is not over, or there was nothing to
  /// judge). The app reads it and never works it out: it depends on the policy that
  /// was in force on the day and on the minutes worked, which the app does not hold.
  final String credit;

  /// A day nobody is expected on: a weekend, or a holiday under the policy in force.
  final bool dayOff;

  /// A phone check of the day was made outside the group's office
  /// (`services/geofence.py`). Display only: it changes no score.
  final bool outside;

  /// A phone check of the day was sent without a position, in a group with an
  /// office: "Không có vị trí".
  final bool noLocation;

  /// The server's sentence about those checks, one line each: "Chấm công ngoài
  /// phạm vi công ty", "Chấm công không có vị trí", or with the times of the
  /// checks between the arrival and the departure, "Chấm công lúc 10:30, 14:10
  /// không có vị trí". Empty when neither.
  final String locationNote;

  /// A check of the day may have been faked: made with an app that is not the
  /// store's, on a device that fails Google's integrity check, or with a mocked
  /// position. The web page's yellow corner. Display only: it changes no score.
  final bool suspect;

  /// What made the day [suspect], one sentence a line, from a fixed set and in
  /// its order: "Ứng dụng chấm công của người này có thể đã bị sửa để gian
  /// lận", "Thiết bị của người này có thể đã bị chỉnh sửa ...", "Người này đã
  /// dùng ứng dụng giả vị trí khi chấm công". Empty when it is not.
  final String suspectNote;

  /// Half a day's credit: the page's "Nửa ngày công".
  bool get isHalfDay => credit == '0.5';
}

/// `GET /reports/monthly` for one person: the grid the admin page draws, read for
/// the counts above its calendar and for the credit and day-off flag of each day.
///
/// An ordinary employee gets their own row from it (the server scopes the answer to
/// the caller), and the answer always has a row, an empty month and a month before
/// the person joined included: the counts are zero and no day is scored.
///
/// The counts are the page's own, which is why the app asks for them here and not
/// from `/timesheets/allowances`. That one says how many allowances were spent; this
/// one says how many days were late or early, past the allowance or not, and the
/// two differ whenever a late or early day was a violation.
class MonthSheet {
  const MonthSheet({
    required this.lateCount,
    required this.lateViolations,
    required this.earlyCount,
    required this.earlyViolations,
    required this.days,
    this.lateQuota,
    this.earlyQuota,
    this.today,
  });

  factory MonthSheet.fromJson(Map<String, dynamic> json) {
    final rows = asObjectList(json['rows']);
    final row = rows.isEmpty ? const <String, dynamic>{} : rows.first;
    return MonthSheet(
      lateCount: asInt(row['late_count']),
      lateQuota: asIntOrNull(row['late_quota']),
      lateViolations: asInt(row['late_violations']),
      earlyCount: asInt(row['early_count']),
      earlyQuota: asIntOrNull(row['early_quota']),
      earlyViolations: asInt(row['early_violations']),
      days: asObjectList(row['cells']).map(SheetDay.fromJson).toList(),
      today: LocalTime.parse(json['today']),
    );
  }

  /// The business day, from the server's own clock: before the policy's day
  /// boundary (04:00 by default) a check still belongs to the day before, so for
  /// those small hours this is not the phone's date. Null when the answer does not
  /// say, and the caller then falls back to the phone's clock.
  final DateTime? today;

  /// Days that were late, whether or not each spent an allowance: the page's
  /// "Đi trễ".
  final int lateCount;

  /// The month's allowance of late days, or null when no policy covers the month.
  final int? lateQuota;

  /// How many of the late days were violations.
  final int lateViolations;

  final int earlyCount;
  final int? earlyQuota;
  final int earlyViolations;

  /// Every day of the month, in order.
  final List<SheetDay> days;
}

/// What `POST /timesheets/close` reports for one day.
///
/// Safe to call repeatedly: the upsert is keyed on (employee, day) and the row
/// holds only same-day facts, so re-closing a correct day rewrites it to the same
/// values. [skipped] counts the people who had nothing to judge.
class CloseDayResult {
  final DateTime workDate;
  final int closed;
  final int skipped;
  final bool isFinal;

  const CloseDayResult({
    required this.workDate,
    required this.closed,
    required this.skipped,
    required this.isFinal,
  });

  factory CloseDayResult.fromJson(Map<String, dynamic> json) => CloseDayResult(
    workDate: LocalTime.parse(json['work_date']) ?? DateTime(0),
    closed: asInt(json['closed']),
    skipped: asInt(json['skipped']),
    isFinal: asBool(json['is_final']),
  );
}
