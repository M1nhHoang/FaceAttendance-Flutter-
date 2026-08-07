import '../api_client.dart';
import '../local_time.dart';
import '../models/enums.dart';

/// What came back from an export: where the server actually sent it.
///
/// The address is reported rather than assumed. An ordinary employee cannot name
/// a recipient -- the server mails their own registered address and ignores
/// anything else -- so a client that echoed back what it *asked* for would tell
/// somebody their report went somewhere it did not.
class ExportResult {
  const ExportResult({required this.sentTo, required this.period, this.count});

  final List<String> sentTo;
  final String period;

  /// Violations only: how many rows the file holds. Null for the other reports.
  final int? count;

  factory ExportResult.fromJson(Map<String, dynamic> json) => ExportResult(
    sentTo: [
      for (final address in (json['sent_to'] as List? ?? const []))
        address.toString(),
    ],
    period: json['period']?.toString() ?? '',
    count: json['count'] is int ? json['count'] as int : null,
  );

  String get recipients => sentTo.join(', ');
}

/// The report exports, all of which are mailed rather than downloaded.
///
/// Mailing instead of saving is the server's design, not a shortcut here: the
/// workbook is built server-side from `timesheets`, and sending it to a person's
/// registered address means the file arrives somewhere they can keep it rather
/// than in an app sandbox they cannot browse.
///
/// Scope rules, enforced on the server and repeated here because the dialog has
/// to know which questions to ask:
///
/// * an ordinary employee gets themselves, at their own registered address, and
///   may not name a recipient;
/// * hr and admin may name a recipient and may narrow to one person or to a
///   list -- which is what a name search on the history screen resolves to;
/// * an account with no e-mail on record (the `ADMIN` login has none) is asked
///   for an address rather than mailed into a void.
class ReportEndpoints {
  const ReportEndpoints(this._client);

  final ApiClient _client;

  /// The month grid: one row per person, one column per day.
  Future<ExportResult> emailMonthly({
    required DateTime month,
    String? to,
    int? employeeId,
    List<int>? employeeIds,
  }) async {
    final envelope = await _client.post(
      '/reports/monthly/email',
      query: {'month': LocalTime.formatMonth(month)},
      body: {
        if (to != null && to.isNotEmpty) 'to': to,
        if (employeeId != null) 'employee_id': employeeId,
        if (employeeIds != null) 'employee_ids': employeeIds,
      },
    );
    return ExportResult.fromJson(envelope.object);
  }

  /// One business day: the times, which the month grid reduces away.
  Future<ExportResult> emailDaily({
    required DateTime workDate,
    String? to,
    int? employeeId,
    List<int>? employeeIds,
  }) async {
    final envelope = await _client.post(
      '/reports/daily/email',
      body: {
        'work_date': LocalTime.formatDate(workDate),
        if (to != null && to.isNotEmpty) 'to': to,
        if (employeeId != null) 'employee_id': employeeId,
        if (employeeIds != null) 'employee_ids': employeeIds,
      },
    );
    return ExportResult.fromJson(envelope.object);
  }

  /// The violations for a period. A single day is [from] == [to].
  ///
  /// The period fields are `date_from`/`date_to` and not `from`/`to`, because
  /// `to` is the recipient on every one of these routes.
  Future<ExportResult> emailViolations({
    required DateTime from,
    required DateTime to,
    ViolationKind? kind,
    String? recipient,
    int? employeeId,
    List<int>? employeeIds,
  }) async {
    final envelope = await _client.post(
      '/reports/violations/email',
      body: {
        'date_from': LocalTime.formatDate(from),
        'date_to': LocalTime.formatDate(to),
        if (kind != null) 'kind': kind.wire,
        if (recipient != null && recipient.isNotEmpty) 'to': recipient,
        if (employeeId != null) 'employee_id': employeeId,
        if (employeeIds != null) 'employee_ids': employeeIds,
      },
    );
    return ExportResult.fromJson(envelope.object);
  }
}
