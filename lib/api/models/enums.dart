/// The server's enumerations, mirrored.
///
/// Each one parses by wire value and keeps the raw string when it does not
/// recognise it, so a value added on the server later shows up as itself instead
/// of crashing a list. Display text lives here too, in Vietnamese, because these
/// are the only places the app has to translate a database value for a person.
library;

/// `employees.role`. Authorisation is this column and nothing else.
///
/// v1 decided privilege by comparing a client-held username against the literal
/// `"hradmin"` in fifteen places in this app; the role now arrives from `/login`
/// and the server enforces it independently, so these getters are for hiding
/// controls, never for granting access.
enum Role {
  employee('employee', 'Nhân viên'),
  manager('manager', 'Quản lý'),
  hr('hr', 'Nhân sự'),
  admin('admin', 'Quản trị viên');

  const Role(this.wire, this.label);

  final String wire;
  final String label;

  static Role parse(Object? value) => values.firstWhere(
    (role) => role.wire == value,
    orElse: () => Role.employee,
  );

  /// May read other people's records: `?employee_id=all` is accepted for these.
  /// Mirrors `api.auth.PRIVILEGED`.
  bool get canSeeEveryone =>
      this == Role.manager || this == Role.hr || this == Role.admin;

  /// May file manual checks, excuse days, edit the roster, manage devices and
  /// policies. Mirrors the `MANAGERIAL` tuple the write routes are guarded with.
  bool get canManage => this == Role.hr || this == Role.admin;

  /// Only an admin may change a role or reactivate an account.
  bool get isAdmin => this == Role.admin;
}

enum EmployeeStatus {
  active('active', 'Đang làm việc'),
  inactive('inactive', 'Đã nghỉ');

  const EmployeeStatus(this.wire, this.label);

  final String wire;
  final String label;

  static EmployeeStatus parse(Object? value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => EmployeeStatus.active,
  );
}

/// Where a check came from, which is also how much it is trusted.
enum CheckSource {
  station('station', 'Máy chấm công'),
  mobile('mobile', 'Ứng dụng'),
  manual('manual', 'Nhân sự nhập');

  const CheckSource(this.wire, this.label);

  final String wire;
  final String label;

  static CheckSource parse(Object? value) => values.firstWhere(
    (source) => source.wire == value,
    orElse: () => CheckSource.mobile,
  );
}

/// What KIND of day a closed day was -- not how good it was.
///
/// Lateness is not here. It is `late_minutes` on the timesheet, judged separately
/// by [Penalty], because a day can be both late and short and a single status
/// would have to erase one of them.
enum DayStatus {
  present('present', 'Có mặt'),
  missingCheck('missing_check', 'Thiếu giờ ra'),
  absent('absent', 'Vắng'),
  dayOff('day_off', 'Ngày nghỉ'),
  unknown('', '');

  const DayStatus(this.wire, this.label);

  final String wire;
  final String label;

  static DayStatus parse(Object? value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => DayStatus.unknown,
  );
}

/// The verdict for one deviation, computed by the server at read time.
///
/// Never cache this against a day: excusing an earlier day in the month changes
/// the verdict on later ones, which is precisely why the server refuses to store
/// it. Re-read `/timesheets` instead of remembering what it said.
enum Penalty {
  none('none', 'Không'),
  grace('grace', 'Trong thời gian cho phép'),
  quota('quota', 'Dùng lượt cho phép'),
  violation('violation', 'Vi phạm'),
  unknown('', '');

  const Penalty(this.wire, this.label);

  final String wire;
  final String label;

  static Penalty parse(Object? value) => values.firstWhere(
    (penalty) => penalty.wire == value,
    orElse: () => Penalty.unknown,
  );

  bool get isViolation => this == Penalty.violation;

  /// Spent one of the month's allowances. Not a violation, but worth showing:
  /// the allowance is finite and the next one may not be free.
  bool get spentAllowance => this == Penalty.quota;
}

/// `GET /checks.status` -- presence today, never judgement.
///
/// There is deliberately no `finished`. Mid-afternoon, a second check means the
/// person stepped out; telling them the day is over, or that they left early, is
/// a verdict the data does not support until the day closes.
enum PresenceStatus {
  notStarted('not_started', 'Chưa chấm công'),
  working('working', 'Đang làm việc'),
  steppedOut('stepped_out', 'Đã ra ngoài'),
  unknown('', '');

  const PresenceStatus(this.wire, this.label);

  final String wire;
  final String label;

  static PresenceStatus parse(Object? value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => PresenceStatus.unknown,
  );
}

enum FaceVariant {
  normal('normal'),
  masked('masked');

  const FaceVariant(this.wire);

  final String wire;
}

enum DeviceKind {
  station('station', 'Máy chấm công'),
  mobile('mobile', 'Thiết bị di động');

  const DeviceKind(this.wire, this.label);

  final String wire;
  final String label;

  static DeviceKind parse(Object? value) => values.firstWhere(
    (kind) => kind.wire == value,
    orElse: () => DeviceKind.station,
  );
}

enum NotificationChannel {
  app('app'),
  email('email'),
  sms('sms');

  const NotificationChannel(this.wire);

  final String wire;

  static NotificationChannel parse(Object? value) => values.firstWhere(
    (channel) => channel.wire == value,
    orElse: () => NotificationChannel.app,
  );
}

/// `?kind=` on `GET /timesheets/violations`.
enum ViolationKind {
  late('late'),
  early('early'),
  missing('missing');

  const ViolationKind(this.wire);

  final String wire;
}

/// `push_tokens.platform`.
///
/// Named PushPlatform, not Platform: this is exported from the API barrel and
/// `dart:io` already owns that name in every file that touches the camera or the
/// filesystem. A collision there is silent until it isn't.
enum PushPlatform {
  android('android'),
  ios('ios'),
  web('web');

  const PushPlatform(this.wire);

  final String wire;
}

/// Why a phone check goes without a position: what `location_missing` on
/// `POST /checks/mobile` carries, and the server keeps on the record.
///
/// It no longer decides any mark. Since 2026-12-10 every phone check without a
/// position is marked "Không có vị trí" in a group with an office, whatever the
/// reason, and the app does not send a check at all with permission refused or
/// location switched off, so what goes out is almost always [noFix].
enum LocationMissing {
  /// Location permission refused.
  denied('denied'),

  /// Location switched off on the phone.
  off('off'),

  /// Location on, but no fix arrived in time.
  noFix('no_fix');

  const LocationMissing(this.wire);

  final String wire;
}
