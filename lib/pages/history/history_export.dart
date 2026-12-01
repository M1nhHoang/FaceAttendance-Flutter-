import '../../api/api.dart';

/// The workbooks the server mails from the Lịch sử tab (slice S6, decision D16):
/// `POST /reports/daily/email`, `/reports/monthly/email` and
/// `/reports/violations/email`. None of them is downloaded: the server builds the
/// file and mails it, and the app says where it went.
enum ExportReport {
  /// One day of the company: who came, when, and what the day came to.
  day,

  /// The month's grid, the file the admin web page exports.
  month,

  /// The days of a month that were violations.
  violations,
}

/// Who a workbook is about, for somebody who may choose (HR and admin).
enum ExportPeople {
  /// The people the list on screen shows, after its chip and its search: the web
  /// page's "Xuất danh sách đã lọc".
  shown,

  /// Everybody, as if nothing narrowed the list: the web page's "xuất toàn bộ nhân
  /// viên".
  everyone,
}

/// What one half of the Lịch sử tab has on screen, as far as the export needs it.
///
/// A half says it when the button is pressed ([ExportSceneSource]), so the dialog
/// offers the day, the month and the people that are on screen at that moment and
/// nothing else: a workbook of something other than the list in front of the person
/// is one they would have to check before trusting.
class ExportScene {
  const ExportScene({
    required this.reports,
    required this.month,
    this.day,
    this.shown = const [],
    this.everyone = 0,
    this.narrowed = false,
    this.kind,
    this.withRow = const {},
  });

  /// The workbooks the half can make, in the order the dialog offers them: the one
  /// that is what the half shows first.
  final List<ExportReport> reports;

  /// The first day of the month on screen.
  final DateTime month;

  /// The day on screen, for [ExportReport.day].
  final DateTime? day;

  /// The ids of the people the list shows, after its chip and its search, in order.
  final List<int> shown;

  /// How many people the list has before the chip and the search narrow it.
  final int everyone;

  /// A chip or a search narrows the list: the web page asks, every time, whether
  /// the export is the narrowed list or everybody.
  final bool narrowed;

  /// The `kind` of the violations route that the chip on screen is, for a workbook
  /// of the narrowed list: `late`, `early`, `absent` or `missing_check`; null for
  /// "Tất cả".
  final String? kind;

  /// The people the server has a row for on [day]. The day's workbook is a column of
  /// the month's grid, and the route answers a day nobody has anything on (today
  /// before the first check, a Sunday) with a 404, so the dialog does not offer it.
  final Set<int> withRow;

  /// Whether [report] can be made for [people], as [caller] would ask for it. HR and
  /// admin are answered for the people they choose; everybody else for themselves.
  bool offers(ExportReport report, ExportPeople people, ExportCaller caller) {
    if (!reports.contains(report)) return false;
    // An empty list is a 400 at the server, never "everybody" (`_export_scope`).
    if (caller.choosesPeople && people == ExportPeople.shown && shown.isEmpty) {
      return false;
    }
    if (report != ExportReport.day) return true;
    if (day == null) return false;
    if (!caller.choosesPeople) {
      final id = caller.id;
      return id != null && withRow.contains(id);
    }
    return people == ExportPeople.everyone || !narrowed
        ? withRow.isNotEmpty
        : shown.any(withRow.contains);
  }
}

/// Where a half of the tab leaves the means of saying what it has on screen, for the
/// page's header to read when its button is pressed. The half attaches its reader
/// when it is built and detaches it when it goes.
class ExportSceneSource {
  ExportScene Function()? _reader;

  void attach(ExportScene Function() reader) => _reader = reader;

  void detach(ExportScene Function() reader) {
    if (_reader == reader) _reader = null;
  }

  /// What the half has on screen now, or null when no half is attached.
  ExportScene? read() => _reader?.call();
}

/// The person who is signed in, as the export routes see them.
///
/// The server decides (`api/v1/report_api.py`, `_export_scope` and `_recipient`):
/// HR and admin may name the people and the address; anybody else is mailed their
/// own record at their own registered address, whatever the request says. The
/// dialog only offers what the server will do.
class ExportCaller {
  const ExportCaller({
    required this.role,
    this.id,
    this.name = '',
    this.email,
    this.code,
  });

  factory ExportCaller.signedIn() {
    final me = Session.instance.employee;
    return ExportCaller(
      role: Session.instance.role,
      id: me?.id,
      name: me?.fullName ?? '',
      email: me?.email,
      code: me?.employeeCode,
    );
  }

  final Role role;
  final int? id;
  final String name;
  final String? email;

  /// The payroll code, which is how the shared administrator login is told apart.
  final String? code;

  /// The code of the shared administrator login (`report_api.ADMIN_CODE`), which has
  /// a placeholder address nobody reads.
  static const String sharedLogin = 'ADMIN';

  /// HR and admin, the server's `MANAGERIAL`.
  bool get choosesPeople => role.canManage;
  bool get choosesAddress => role.canManage;

  /// The address the box starts with: the caller's own, except for the shared
  /// administrator login, whose placeholder looks deliverable and is not, so the
  /// server never falls back to it and the box starts empty.
  String get startAddress {
    final own = (email ?? '').trim();
    if (own.isEmpty || code == sharedLogin) return '';
    return own;
  }
}

/// What the dialog asks the server for.
class ExportRequest {
  const ExportRequest({
    required this.report,
    required this.month,
    this.day,
    this.employeeIds,
    this.kind,
    this.to,
  });

  final ExportReport report;
  final DateTime month;
  final DateTime? day;

  /// The people of the narrowed list, or null for everybody (and for a caller who
  /// does not choose, whom the server answers for themselves).
  final List<int>? employeeIds;
  final String? kind;

  /// The address, or null for a caller who does not choose one.
  final String? to;

  /// The first and the last day of [month], the period of a month of violations.
  DateTime get firstDay => DateTime(month.year, month.month);
  DateTime get lastDay => DateTime(month.year, month.month + 1, 0);
}

/// The request for [report] and [people] out of [scene], as [caller] makes it, with
/// [address] for a caller who names one.
///
/// "Toàn bộ nhân viên" is the list without its chip and its search, so it sends no
/// people and no kind; the narrowed list sends both, so that the file is the list on
/// screen. Somebody who does not choose sends neither, nor an address: the server
/// answers them for themselves at their own address.
ExportRequest exportRequest({
  required ExportScene scene,
  required ExportReport report,
  required ExportPeople people,
  required ExportCaller caller,
  String address = '',
}) {
  final narrowed =
      caller.choosesPeople && scene.narrowed && people == ExportPeople.shown;
  return ExportRequest(
    report: report,
    month: DateTime(scene.month.year, scene.month.month),
    day: scene.day,
    employeeIds: narrowed ? List.unmodifiable(scene.shown) : null,
    kind: narrowed && report == ExportReport.violations ? scene.kind : null,
    to: caller.choosesAddress ? address.trim() : null,
  );
}

/// Sends [request]. Throws [ApiException] when the server says no.
Future<ExportResult> sendExport(ExportRequest request) {
  switch (request.report) {
    case ExportReport.day:
      return Api.reports.emailDaily(
        workDate: request.day!,
        to: request.to,
        employeeIds: request.employeeIds,
      );
    case ExportReport.month:
      return Api.reports.emailMonthly(
        month: request.month,
        to: request.to,
        employeeIds: request.employeeIds,
      );
    case ExportReport.violations:
      return Api.reports.emailViolations(
        from: request.firstDay,
        to: request.lastDay,
        kind: request.kind,
        recipient: request.to,
        employeeIds: request.employeeIds,
      );
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

/// What a workbook is called in the dialog, in the words its mail and its file say it:
/// "Chấm công ngày 19/11/2026", "Bảng chấm công tháng 11/2026", "Vi phạm tháng
/// 11/2026".
String exportReportLabel(ExportReport report, ExportScene scene) {
  final month = '${scene.month.month}/${scene.month.year}';
  switch (report) {
    case ExportReport.day:
      final day = scene.day;
      return day == null
          ? 'Chấm công ngày'
          : 'Chấm công ngày ${_two(day.day)}/${_two(day.month)}/${day.year}';
    case ExportReport.month:
      return 'Bảng chấm công tháng $month';
    case ExportReport.violations:
      return 'Vi phạm tháng $month';
  }
}

/// "Đang hiện 3/13 nhân viên": the count the web page's dialog puts under its
/// question.
String exportShownLine(ExportScene scene) =>
    'Đang hiện ${scene.shown.length}/${scene.everyone} nhân viên';

final RegExp _address = RegExp(r'^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]{2,}$');

/// What is wrong with an address typed into "Gửi tới", or null: one address, as the
/// route takes one.
String? exportAddressProblem(String text) {
  final value = text.trim();
  if (value.isEmpty) return 'Nhập email.';
  if (value.length > 254 || !_address.hasMatch(value)) {
    return 'Email không hợp lệ.';
  }
  return null;
}

/// What a refusal of the export routes says, in a short sentence.
///
/// The routes answer in Vietnamese already, but in the words of a log line: lower
/// case, with the remedy after a semicolon ("tài khoản của bạn chưa có email; nhờ HR
/// cập nhật giúp"). These are the ones a person can meet, matched on the server's own
/// words ([ApiException.rawMessage]). Anything else, the connection failing for one,
/// is what [ApiException.message] says.
String exportFailureText(ApiException error) {
  final raw = error.rawMessage.trim();
  if (raw.startsWith('gửi mail thất bại')) return 'Không gửi được email.';
  return switch (raw) {
    'email chưa được cấu hình trên máy chủ' =>
      'Máy chủ chưa cài đặt gửi email.',
    'tài khoản của bạn chưa có email; nhờ HR cập nhật giúp' =>
      'Tài khoản của bạn chưa có email.',
    'tài khoản này không có hộp thư riêng; nhập địa chỉ nhận báo cáo' =>
      'Nhập email.',
    'không có dữ liệu cho tháng này' => 'Tháng này không có dữ liệu.',
    'ngày này không có lượt chấm công nào' =>
      'Ngày này không có lượt chấm công nào.',
    'không có nhân viên nào khớp với từ khoá tìm kiếm' =>
      'Danh sách đã lọc không có ai.',
    _ => error.message,
  };
}

/// "Đã gửi báo cáo tới ketoan@congty.vn": where the server says it sent the file.
String exportSentText(ExportResult result) =>
    'Đã gửi báo cáo tới ${result.recipients}';
