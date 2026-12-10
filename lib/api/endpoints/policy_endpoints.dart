import '../api_client.dart';
import '../local_time.dart';
import '../models/policy.dart';
import '../models/shift.dart';

/// `/groups` and `/policies` -- the attendance rules.
///
/// This replaces v1's single global rule row. A default policy governs everyone
/// who is ungrouped and a group can have its own, so changing one team's hours no
/// longer changes the whole company's.
class PolicyEndpoints {
  const PolicyEndpoints(this._client);

  final ApiClient _client;

  Future<List<WorkGroup>> groups() async =>
      (await _client.get('/groups')).list.map(WorkGroup.fromJson).toList();

  /// Create a work group. HR or admin. Its policy is created separately.
  Future<WorkGroup> createGroup({
    required String name,
    String? description,
  }) async {
    final envelope = await _client.post(
      '/groups',
      body: {
        'name': name.trim(),
        if (description != null && description.isNotEmpty)
          'description': description,
      },
    );
    return WorkGroup.fromJson(envelope.object);
  }

  /// Every policy, newest first per group, optionally filtered to one group.
  ///
  /// Superseded rows are included -- that is the point of keeping them. Each
  /// closed day names the policy that judged it, so the history stays readable.
  Future<List<WorkPolicy>> policies({int? groupId}) async {
    final envelope = await _client.get(
      '/policies',
      query: {if (groupId != null) 'group_id': groupId},
    );
    return envelope.list.map(WorkPolicy.fromJson).toList();
  }

  /// The policy governing one employee on one date.
  ///
  /// `?on=` answers "what were the rules that day", which is the question an
  /// appeal actually asks; a single is_active flag could only ever answer "what
  /// are the rules now". Omit [on] for today. 404 means no policy covers that
  /// person on that date.
  Future<WorkPolicy> policyFor({required int employeeId, DateTime? on}) async {
    final envelope = await _client.get(
      '/policies',
      query: {
        'employee_id': employeeId,
        if (on != null) 'on': LocalTime.formatDate(on),
      },
    );
    return WorkPolicy.fromJson(envelope.object);
  }

  /// Change a group's rules from a date. HR or admin.
  ///
  /// There is no update: closed days point at the policy that judged them, so
  /// editing one in place would silently rewrite history. This inserts a new row
  /// and closes the previous one the day before [effectiveFrom], in one
  /// transaction, and the database refuses the whole thing if the ranges would
  /// overlap.
  ///
  /// Consequences worth putting in front of whoever is editing: [minWorkedMinutes]
  /// is measured against last check minus first check, so it includes a mid-day
  /// absence; and under the current setting any lateness inside the grace window
  /// still spends one of the month's allowances.
  ///
  /// [effectiveFrom] must be later than the current policy's start date -- a 409
  /// says to pick a later one.
  ///
  /// A version with [shifts] (a morning and an afternoon, since 2026-12-09) sends
  /// them with [shiftLeadMinutes] and [halfDayMinutes], the per-shift threshold, and
  /// not [startTime] and [endTime]: the server makes the day's start and end out of
  /// the shifts. A field left null is inherited from the version in force. A version
  /// without shifts sends the day's start and end, as before.
  Future<WorkPolicy> createPolicy({
    int? groupId,
    DateTime? effectiveFrom,
    ClockTime? startTime,
    ClockTime? endTime,
    List<ShiftSpan>? shifts,
    int? shiftLeadMinutes,
    int? halfDayMinutes,
    List<int> workingDays = const [1, 2, 3, 4, 5],
    int lateGraceMinutes = 15,
    int earlyGraceMinutes = 15,
    int lateQuotaPerMonth = 3,
    int earlyQuotaPerMonth = 2,
    int minWorkedMinutes = 480,
    int dayBoundaryHour = 4,
  }) async {
    final envelope = await _client.post(
      '/policies',
      body: {
        // 'default' resolves to the group everyone ungrouped belongs to, so a
        // single-policy deployment never has to look its id up first.
        'group_id': groupId ?? 'default',
        if (effectiveFrom != null)
          'effective_from': LocalTime.formatDate(effectiveFrom),
        if (shifts != null)
          'shifts': [for (final shift in shifts) shift.toJson()]
        else ...{
          'start_time': ?startTime?.format(),
          'end_time': ?endTime?.format(),
        },
        'shift_lead_minutes': ?shiftLeadMinutes,
        'half_day_minutes': ?halfDayMinutes,
        'working_days': workingDays,
        'late_grace_minutes': lateGraceMinutes,
        'early_grace_minutes': earlyGraceMinutes,
        'late_quota_per_month': lateQuotaPerMonth,
        'early_quota_per_month': earlyQuotaPerMonth,
        'min_worked_minutes': minWorkedMinutes,
        'day_boundary_hour': dayBoundaryHour,
      },
    );
    return WorkPolicy.fromJson(envelope.object);
  }

  /// Supersede an existing policy with an edited copy of itself.
  ///
  /// The natural shape for an edit screen: load the current policy, change fields
  /// with [WorkPolicy.copyWith], and post it forward from a date.
  Future<WorkPolicy> supersede(
    WorkPolicy edited, {
    required DateTime effectiveFrom,
    int? groupId,
  }) async {
    final envelope = await _client.post(
      '/policies',
      body: edited.toCreateBody(effectiveFrom: effectiveFrom, groupId: groupId),
    );
    return WorkPolicy.fromJson(envelope.object);
  }
}
