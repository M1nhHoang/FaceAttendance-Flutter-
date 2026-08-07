import '../api_client.dart';
import '../employee_scope.dart';
import '../local_time.dart';
import '../models/enums.dart';
import '../models/paged.dart';
import '../models/timesheet.dart';

/// `/timesheets` -- closed days, violations, allowances, excusals.
class TimesheetEndpoints {
  const TimesheetEndpoints(this._client);

  final ApiClient _client;

  /// Closed days in a range.
  ///
  /// Give either [month] or a [from]/[to] pair; with neither, the server answers
  /// for the current month to date. Only final rows are returned -- a provisional
  /// close is a draft, and acting on one is what `is_final` exists to prevent.
  ///
  /// Today never appears here, because a day cannot be judged before it ends. Use
  /// `AttendanceEndpoints.today()` for that and expect facts, not a verdict.
  ///
  /// Rows carry `employee_id` and no name: for a whole-roster view, resolve names
  /// from `EmployeeEndpoints.list()` once rather than expecting them per row.
  Future<Paged<TimesheetDay>> list({
    EmployeeScope scope = EmployeeScope.me,
    DateTime? month,
    DateTime? from,
    DateTime? to,
    int limit = 500,
    int offset = 0,
  }) async {
    final envelope = await _client.get(
      '/timesheets',
      query: {
        'employee_id': scope.queryValue,
        ..._rangeQuery(month: month, from: from, to: to),
        'limit': limit,
        'offset': offset,
      },
    );
    return Paged.fromEnvelope(
      envelope.list.map(TimesheetDay.fromJson).toList(),
      envelope.meta,
    );
  }

  /// Days carrying a violation on any axis, or on one named axis.
  ///
  /// Filtered on the computed penalties, not on `status`: a day has one status but
  /// can deviate on more than one axis, so keying this to the status enum would
  /// drop lateness on a day where the person also forgot to check out.
  ///
  /// Unpaged -- the range is the bound.
  Future<List<TimesheetDay>> violations({
    EmployeeScope scope = EmployeeScope.me,
    ViolationKind? kind,
    DateTime? month,
    DateTime? from,
    DateTime? to,
  }) async {
    final envelope = await _client.get(
      '/timesheets/violations',
      query: {
        'employee_id': scope.queryValue,
        if (kind != null) 'kind': kind.wire,
        ..._rangeQuery(month: month, from: from, to: to),
      },
    );
    return envelope.list.map(TimesheetDay.fromJson).toList();
  }

  /// Allowances spent and left in a calendar month, for one person.
  ///
  /// Counted from the judged days every time it is asked, so it cannot drift and
  /// it self-corrects the moment a day is excused. Do not cache it against a day
  /// that was later forgiven.
  Future<AllowanceUsage> allowances({
    EmployeeScope scope = EmployeeScope.me,
    DateTime? month,
  }) async {
    final envelope = await _client.get(
      '/timesheets/allowances',
      query: {
        'employee_id': scope.queryValue,
        if (month != null) 'month': LocalTime.formatMonth(month),
      },
    );
    return AllowanceUsage.fromJson(envelope.object);
  }

  /// Forgive a day. HR or admin, and never your own -- the person who benefits
  /// must not be the person who signs it off.
  ///
  /// A [reason] is required. The excusal releases the allowance that day consumed,
  /// and because penalties are computed on read, every later day in the month is
  /// re-judged on the next request -- there is no recompute to trigger afterwards.
  /// 404 means no timesheet exists for that person and date, so nothing was
  /// changed: the day may not be closed yet.
  Future<void> excuse({
    required int employeeId,
    required DateTime workDate,
    required String reason,
  }) => _client.post(
    '/timesheets/$employeeId/${LocalTime.formatDate(workDate)}/excuse',
    body: {'reason': reason.trim()},
  );

  /// Withdraw an excusal. HR or admin, and never your own day.
  Future<void> unexcuse({
    required int employeeId,
    required DateTime workDate,
  }) => _client.delete(
    '/timesheets/$employeeId/${LocalTime.formatDate(workDate)}/excuse',
  );

  /// Close one day by hand. HR or admin.
  ///
  /// Safe to repeat: the write is keyed on (employee, day) and the row holds only
  /// same-day facts, so re-closing a correct day rewrites it to the same values.
  /// Defaults to yesterday, which is the day the scheduled job would have judged.
  ///
  /// Pass `isFinal: false` to produce a draft that `/timesheets` will not return.
  Future<CloseDayResult> close({
    DateTime? workDate,
    bool isFinal = true,
  }) async {
    final envelope = await _client.post(
      '/timesheets/close',
      body: {
        if (workDate != null) 'work_date': LocalTime.formatDate(workDate),
        'final': isFinal,
      },
    );
    return CloseDayResult.fromJson(envelope.object);
  }

  /// Close everything that was missed. HR or admin.
  ///
  /// Covers the last [days] business days AND any older day that has checks but no
  /// timesheet, so an outage from six weeks ago is picked up too. v1 looked back a
  /// fixed seven days, which left a corrected old day permanently marked as
  /// missing a check.
  Future<List<CloseDayResult>> catchUp({int days = 7}) async {
    final envelope = await _client.post(
      '/timesheets/close',
      body: {'catch_up': true, 'days': days},
    );
    return envelope.list.map(CloseDayResult.fromJson).toList();
  }

  /// `?month=YYYY-MM` when a month is given, otherwise `?from=&to=`. The server
  /// accepts both and a month is one parameter instead of two derived dates, so
  /// the month form is preferred where the screen shows a month.
  Map<String, dynamic> _rangeQuery({
    DateTime? month,
    DateTime? from,
    DateTime? to,
  }) {
    if (month != null) return {'month': LocalTime.formatMonth(month)};
    return {
      if (from != null) 'from': LocalTime.formatDate(from),
      if (to != null) 'to': LocalTime.formatDate(to),
    };
  }
}
