import '../local_time.dart';
import 'enums.dart';
import 'json_read.dart';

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

  /// Arrival and departure: the first and last check of the day.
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
  });

  factory TimesheetDay.fromJson(Map<String, dynamic> json) => TimesheetDay(
        employeeId: asInt(json['employee_id']),
        workDate: LocalTime.parse(json['work_date']) ?? DateTime(0),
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
      );

  bool get workedMinutesKnown => workedMinutes != null;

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

  /// The violations of this day, ready to list. Empty when the day was clean.
  List<String> get violationLabels => [
        if (latePenalty.isViolation) 'Đi muộn $lateMinutes phút',
        if (earlyPenalty.isViolation) 'Về sớm $earlyMinutes phút',
        if (attendancePenalty.isViolation) status.label,
      ];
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
