import '../local_time.dart';
import 'enums.dart';
import 'json_read.dart';
import 'shift.dart';

/// A work group. Everyone ungrouped is governed by the default group's policy.
class WorkGroup {
  final int id;
  final String name;
  final String? description;

  /// The group whose policy applies to anyone with no `group_id`. There is
  /// exactly one, so a new employee is never left with no rules at all.
  final bool isDefault;

  final int members;

  const WorkGroup({
    required this.id,
    required this.name,
    this.description,
    this.isDefault = false,
    this.members = 0,
  });

  factory WorkGroup.fromJson(Map<String, dynamic> json) => WorkGroup(
    id: asInt(json['id']),
    name: asString(json['name']),
    description: asStringOrNull(json['description']),
    isDefault: asBool(json['is_default']),
    members: asInt(json['members']),
  );
}

/// The attendance rules for one group over one date range.
///
/// Policies are never edited in place. `timesheets.policy_id` points at the row
/// that judged each closed day, so changing a policy creates a new row from a
/// date and closes the previous one the day before -- which is what makes "what
/// were the rules that day" answerable, and it is the question an appeal asks.
/// Read a past policy with `GET /policies?on=YYYY-MM-DD`.
class WorkPolicy {
  final int id;
  final int groupId;
  final DateTime effectiveFrom;

  /// Null means still in force. A dated value means this policy was superseded.
  final DateTime? effectiveTo;

  /// The day's start and end. With [shifts] they are the morning's start and the
  /// afternoon's end, kept so by the server.
  final ClockTime startTime;
  final ClockTime endTime;

  /// The day as shifts, a morning and an afternoon, or null for a version that
  /// credits the span of the day (every version written before 2026-12-09).
  final List<ShiftSpan>? shifts;

  /// How long before a shift starts a check already counts as arriving for it:
  /// the page's "Được chấm công vào ca trước".
  final int shiftLeadMinutes;

  /// "Mốc tính 0.5 công". With [shifts], per shift: a shift worked this long earns
  /// 0.5. Without, a day worked this long earns at least 0.5.
  final int halfDayMinutes;

  final int lateGraceMinutes;
  final int earlyGraceMinutes;

  /// Allowances per calendar month. Being inside the grace window still consumes
  /// one of these under the current setting -- grace IS the allowance mechanism,
  /// as it was in v1. Flipping that is a policy decision, not a display detail.
  final int lateQuotaPerMonth;
  final int earlyQuotaPerMonth;

  /// Below this, a day is short. Note it is measured against
  /// `last_check - first_check`, which includes a mid-day absence.
  final int minWorkedMinutes;

  /// A check before this hour belongs to the PREVIOUS business day. This is what
  /// keeps a 00:30 departure on the shift it actually ended.
  final int dayBoundaryHour;

  /// ISO weekday numbers, 1 = Monday. Numbers are what the database stores and
  /// what date arithmetic uses; [workingDayNames] is for display only.
  final List<int> workingDays;
  final List<String> workingDayNames;

  final NotificationChannel notificationChannel;

  const WorkPolicy({
    required this.id,
    required this.groupId,
    required this.effectiveFrom,
    required this.startTime,
    required this.endTime,
    required this.lateGraceMinutes,
    required this.earlyGraceMinutes,
    required this.lateQuotaPerMonth,
    required this.earlyQuotaPerMonth,
    required this.minWorkedMinutes,
    required this.dayBoundaryHour,
    required this.workingDays,
    required this.workingDayNames,
    required this.notificationChannel,
    this.effectiveTo,
    this.shifts,
    this.shiftLeadMinutes = defaultShiftLeadMinutes,
    this.halfDayMinutes = 0,
  });

  /// The server's own default for [shiftLeadMinutes]
  /// (`shift_rules.DEFAULT_LEAD_MINUTES`), for an answer that does not say.
  static const int defaultShiftLeadMinutes = 30;

  factory WorkPolicy.fromJson(Map<String, dynamic> json) => WorkPolicy(
    id: asInt(json['id']),
    groupId: asInt(json['group_id']),
    effectiveFrom: LocalTime.parse(json['effective_from']) ?? DateTime(0),
    effectiveTo: LocalTime.parse(json['effective_to']),
    startTime: ClockTime.tryParse(json['start_time']) ?? const ClockTime(8, 0),
    endTime: ClockTime.tryParse(json['end_time']) ?? const ClockTime(17, 0),
    // None of the three on a server from before shifts: a version without them.
    shifts: ShiftSpan.listFrom(json['shifts']),
    shiftLeadMinutes: asInt(
      json['shift_lead_minutes'],
      fallback: defaultShiftLeadMinutes,
    ),
    halfDayMinutes: asInt(json['half_day_minutes']),
    lateGraceMinutes: asInt(json['late_grace_minutes']),
    earlyGraceMinutes: asInt(json['early_grace_minutes']),
    lateQuotaPerMonth: asInt(json['late_quota_per_month']),
    earlyQuotaPerMonth: asInt(json['early_quota_per_month']),
    minWorkedMinutes: asInt(json['min_worked_minutes'], fallback: 480),
    dayBoundaryHour: asInt(json['day_boundary_hour'], fallback: 4),
    workingDays: asIntList(json['working_days']),
    workingDayNames:
        (json['working_day_names'] as List?)
            ?.map((day) => day.toString())
            .toList() ??
        const [],
    notificationChannel: NotificationChannel.parse(
      json['notification_channel'],
    ),
  );

  bool get isCurrent => effectiveTo == null;

  /// Whether this policy expects work on a given date.
  bool coversWeekdayOf(DateTime day) => workingDays.contains(day.weekday);

  /// Vietnamese day names, in ISO order, for a policy screen.
  String get workingDaysLabel {
    const names = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    final sorted = [...workingDays]..sort();
    return sorted
        .where((day) => day >= 1 && day <= 7)
        .map((day) => names[day - 1])
        .join(', ');
  }

  /// The day's hours on one line: "08:30 - 12:00, 13:00 - 17:00" for a version with
  /// shifts, "08:00 - 17:30" for one without (the web page's `hoursOf`).
  String get hoursText {
    final spans = shifts;
    return spans == null
        ? '${startTime.format()} - ${endTime.format()}'
        : shiftsText(spans);
  }

  /// The body `POST /policies` expects. Sending a policy back is how it is
  /// changed: there is no PATCH, because an edit would rewrite closed history.
  ///
  /// A version with shifts sends them, and not the day's start and end: those are
  /// the server's to work out from the shifts.
  Map<String, dynamic> toCreateBody({
    required DateTime effectiveFrom,
    int? groupId,
  }) => {
    'group_id': groupId ?? this.groupId,
    'effective_from': LocalTime.formatDate(effectiveFrom),
    if (shifts case final spans?) ...{
      'shifts': [for (final span in spans) span.toJson()],
      'shift_lead_minutes': shiftLeadMinutes,
      'half_day_minutes': halfDayMinutes,
    } else ...{
      'start_time': startTime.format(),
      'end_time': endTime.format(),
    },
    'late_grace_minutes': lateGraceMinutes,
    'early_grace_minutes': earlyGraceMinutes,
    'late_quota_per_month': lateQuotaPerMonth,
    'early_quota_per_month': earlyQuotaPerMonth,
    'min_worked_minutes': minWorkedMinutes,
    'day_boundary_hour': dayBoundaryHour,
    'working_days': workingDays,
  };

  WorkPolicy copyWith({
    ClockTime? startTime,
    ClockTime? endTime,
    int? lateGraceMinutes,
    int? earlyGraceMinutes,
    int? lateQuotaPerMonth,
    int? earlyQuotaPerMonth,
    int? minWorkedMinutes,
    int? dayBoundaryHour,
    List<int>? workingDays,
    List<ShiftSpan>? shifts,
    int? shiftLeadMinutes,
    int? halfDayMinutes,
  }) => WorkPolicy(
    id: id,
    groupId: groupId,
    effectiveFrom: effectiveFrom,
    effectiveTo: effectiveTo,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
    shifts: shifts ?? this.shifts,
    shiftLeadMinutes: shiftLeadMinutes ?? this.shiftLeadMinutes,
    halfDayMinutes: halfDayMinutes ?? this.halfDayMinutes,
    lateGraceMinutes: lateGraceMinutes ?? this.lateGraceMinutes,
    earlyGraceMinutes: earlyGraceMinutes ?? this.earlyGraceMinutes,
    lateQuotaPerMonth: lateQuotaPerMonth ?? this.lateQuotaPerMonth,
    earlyQuotaPerMonth: earlyQuotaPerMonth ?? this.earlyQuotaPerMonth,
    minWorkedMinutes: minWorkedMinutes ?? this.minWorkedMinutes,
    dayBoundaryHour: dayBoundaryHour ?? this.dayBoundaryHour,
    workingDays: workingDays ?? this.workingDays,
    workingDayNames: workingDayNames,
    notificationChannel: notificationChannel,
  );
}
