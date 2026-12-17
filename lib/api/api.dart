/// The FaceAttendance v2 client.
///
/// One entry point for the whole API: `Api.auth`, `Api.employees`,
/// `Api.attendance`, `Api.timesheets`, `Api.policies`, `Api.devices`.
///
/// ```dart
/// await Api.bootstrap(onSignedOut: () => goToLogin());
/// final today = await Api.attendance.today();
/// ```
///
/// ## What this layer assumes about the server
///
/// Schema v2, PostgreSQL, `/api/v1`. The contract differs from v1 in ways the
/// screens have to know about, so they are stated once here:
///
/// * **Envelope.** `{"ok": true, "data": ...}` or `{"ok": false, "error": "..."}`,
///   and a failure keeps its real HTTP status. Failures arrive as [ApiException],
///   never as a null result -- so `try`/`catch`, not `if (result['success'])`.
/// * **Timestamps** are ISO-8601 with no zone: wall-clock time, nothing to
///   convert. See [LocalTime]; never call `toUtc()` on a value bound for the wire.
/// * **Auth** is `Authorization: Bearer` only. `employee.role` from `/login`
///   decides what the UI offers; the server decides what is allowed.
/// * **No check direction.** A check is a check. Arrival is the first of the
///   business day and departure the last, so there is no check-in/check-out pair
///   to track and no shift ordinal.
/// * **Today is facts, closed days are verdicts.** `/checks` never judges;
///   `/timesheets` judges only days that have ended.
/// * **`worked_minutes` may be null**, meaning the departure is unknown. Render it
///   as unknown -- never as 0.
/// * **Photos are endpoints** returning `image/jpeg`, not base64 fields.
/// * **`employee_code` is not `id`.** The first is payroll's reference, the second
///   is what every route accepts.
///
/// ## v1 screens with no v2 endpoint behind them
///
/// These are not oversights in this client -- the server does not offer them:
///
/// * **Self-registration** (`/register`, `/register_info`, confirm-account). HR
///   creates people with `POST /employees`; there is no public sign-up.
/// * **Self-service password change** for an ordinary employee. The profile
///   PATCH route requires HR or admin, so the v1 change-password screen has no
///   equivalent an employee can reach on their own.
/// * **PDF export.** The Excel exports arrived on 2026-08-07 -- see
///   [ReportEndpoints] -- and are mailed rather than downloaded, because the
///   workbook is built on the server and a person's inbox is somewhere they can
///   keep it. There is still no PDF anywhere.
/// * **Push notifications.** The `notifications` and `push_tokens` tables exist
///   and `/login` stores the FCM token, but nothing on the server produces or
///   dispatches a message yet, so no reminder or violation notice is delivered.
/// * **v1's per-shift rows "Ca 1 / Ca 2"**, made of alternating checks. Shifts came
///   back on 2026-12-09 in another form: a policy may list a morning and an
///   afternoon shift, and the server reads each check's role from its time and
///   judges each shift ([ShiftFact]). A check still has no direction.
/// * **`/config`, `/attendance_config`, `/rules`.** Replaced by `/groups` and
///   `/policies`, which are dated rather than global.
library;

import '../config/app_version.dart';
import '../config/remembered_login.dart';
import '../config/server_config.dart';
import 'api_client.dart';
import 'endpoints/app_endpoints.dart';
import 'endpoints/attendance_endpoints.dart';
import 'endpoints/attest_endpoints.dart';
import 'endpoints/auth_endpoints.dart';
import 'endpoints/device_endpoints.dart';
import 'endpoints/employee_endpoints.dart';
import 'endpoints/policy_endpoints.dart';
import 'endpoints/report_endpoints.dart';
import 'endpoints/timesheet_endpoints.dart';
import 'local_time.dart';
import 'session.dart';
import 'station_config.dart';

export 'api_client.dart' show ApiClient, ApiEnvelope;
export 'api_exception.dart';
export 'employee_scope.dart';
export 'endpoints/report_endpoints.dart' show ExportResult;
export 'local_time.dart';
export 'models/attendance.dart';
export 'models/attest.dart';
export 'models/company_month.dart';
export 'models/device.dart';
export 'models/employee.dart';
export 'models/enums.dart';
export 'models/paged.dart';
export 'models/policy.dart';
export 'models/shift.dart';
export 'models/timesheet.dart';
export 'session.dart';
export 'station_config.dart';

class Api {
  const Api._();

  static final ApiClient client = ApiClient.instance;

  static final AppEndpoints app = AppEndpoints(client);
  static final AuthEndpoints auth = AuthEndpoints(client);
  static final EmployeeEndpoints employees = EmployeeEndpoints(client);
  static final AttendanceEndpoints attendance = AttendanceEndpoints(client);
  static final AttestEndpoints attest = AttestEndpoints(client);
  static final TimesheetEndpoints timesheets = TimesheetEndpoints(client);
  static final PolicyEndpoints policies = PolicyEndpoints(client);
  static final DeviceEndpoints devices = DeviceEndpoints(client);
  static final ReportEndpoints reports = ReportEndpoints(client);

  /// Restore the stored session and kiosk settings, and decide where to start.
  ///
  /// Call once before the first frame. [onSignedOut] fires whenever any request
  /// gets a 401 -- the token expired, or the account was deactivated while the app
  /// was open -- and is the single place the app has to handle that, instead of
  /// every screen inspecting a status code. [onUpgradeRequired] is the same for a
  /// 426: this version is older than the server's minimum.
  static Future<void> bootstrap({
    void Function()? onSignedOut,
    void Function()? onUpgradeRequired,
  }) async {
    await Future.wait([
      // Before the first request: every request carries the version.
      AppVersion.load(),
      Session.instance.restore(),
      StationConfig.instance.restore(),
      // Before anything else reads it: `AppConfig.serverUrl` is resolved
      // synchronously on every request, so a request issued before this
      // completes would go to the compiled-in default rather than to the server
      // this installation was pointed at.
      ServerConfig.instance.restore(),
      // Same reason, for the first screen rather than the first request:
      // `AppInitializer` reads `RememberedLogin.enabled` synchronously to decide
      // whether to open on the shell, and a build cannot await.
      RememberedLogin.instance.restore(),
    ]);

    client.onUnauthorized = () {
      // Drop the dead token first: anything retried before it is cleared would
      // send the same credential and fail identically.
      Session.instance.clear();
      onSignedOut?.call();
    };
    client.onUpgradeRequired = onUpgradeRequired;
  }

  /// Whether a session is stored. Not proof it is still valid -- the account may
  /// have been deactivated since. `Api.auth.me()` is what confirms it.
  static bool get isSignedIn => Session.instance.isSignedIn;

  /// This installation is a kiosk, and has both station credentials.
  static bool get isKiosk =>
      StationConfig.instance.kioskMode && StationConfig.instance.isProvisioned;

  /// Convenience re-export so a screen does not import the time helper directly
  /// to format one date for a query.
  static String formatDate(DateTime day) => LocalTime.formatDate(day);
}
