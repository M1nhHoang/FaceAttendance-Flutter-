// Geometry only. `dart:ui` is not Flutter -- it is where the engine's Rect and
// Size live, and the station response now carries both, so the models layer can
// hand a screen a rectangle instead of four loose integers.
import 'dart:ui' show Rect, Size;

import '../local_time.dart';
import '../vi_messages.dart';
import 'enums.dart';
import 'json_read.dart';
import 'shift.dart';

/// One check: a fact, with no direction.
///
/// There is no check-in/check-out flag anywhere in v2. Arrival is the first check
/// of the business day and departure the last, decided when the day closes, so a
/// stray check can no longer flip a day into a wrong state. Anything in this app
/// that wants to say "this was the arrival" must ask the [DaySummary] it came
/// from, not the row.
class TimeCheck {
  final int id;
  final DateTime loggedAt;
  final CheckSource source;
  final int? deviceId;
  final double? matchScore;
  final double? livenessScore;

  /// Whether an evidence image exists. The bytes are NOT here: they come from
  /// `GET /checks/<id>/photo` with an `image/jpeg` content type. v1 embedded two
  /// base64 blobs in every row of every list, so opening a month of history
  /// downloaded several megabytes of JPEG the screen never displayed.
  final bool hasPhoto;

  /// Whether the WHOLE frame was kept, not just the face cut out of it.
  ///
  /// Its own flag rather than an assumption from [hasPhoto], because the two
  /// diverge on every check recorded before 2026-08-07: those have the crop and
  /// nothing to rebuild the scene from. Offering "xem toàn cảnh" on a row that
  /// can only answer with a close-up would be telling a reviewer they had seen
  /// the room when they had not.
  final bool hasFrame;

  final double? latitude;
  final double? longitude;

  /// How far off the coordinates may be, in metres: the "± 12m" the web page prints
  /// after them. Null on a check with no coordinates, and on one from an app build
  /// that did not report it.
  final double? locationAccuracy;

  /// The phone said the fix came from a mock-location provider. Three-valued on
  /// purpose, as on the web page: only an explicit true is worth flagging, and a
  /// null (an older build, or no coordinates) says nothing either way.
  final bool? locationMocked;

  /// What the kiosk is called ("Máy chấm công tầng 3"), for a check it recorded.
  /// Null for a phone or a manual check, which have no device, and for a device
  /// nobody gave a label.
  final String? deviceLabel;

  /// Where the kiosk stands ("Tầng 1, sảnh chính"), for a check it recorded: the
  /// line the web page prints under the machine's name. Null for a phone or a
  /// manual check, and for a device nobody gave a placement.
  final String? deviceLocation;

  /// What the person who entered a manual check wrote about it. The server sends it
  /// to HR and admin only: an employee reading their own day never gets it.
  final String? note;

  /// Who entered a manual check, by name. HR and admin only, like [note].
  final String? createdByName;

  /// The server measured the check as made farther from the group's office than
  /// its radius allows (`services/geofence.py`). Three-valued, as on the web
  /// page: only an explicit true is marked, false is inside, and null is a check
  /// that is not judged (a kiosk or manual one, one without coordinates, or a
  /// group with no office).
  final bool? outside;

  /// How far from the office the check was made, in metres, for a judged check.
  /// Shown only beside [outside] true: "Cách văn phòng 1.2 km".
  final int? distanceM;

  /// A phone check sent without a position, whatever the reason, in a group
  /// with an office (`services/geofence.py`, `no_location`). Only an explicit
  /// true is marked ("Không có vị trí"); false is a phone check with a
  /// position, and null is a check that is not judged (a kiosk or manual one,
  /// or a group with no office).
  final bool? noLocation;

  /// What the attestation the check came with proved, as the server judged it:
  /// "ok", "app_not_genuine" (the app is not the store's), "device_failed" (the
  /// device fails Google's integrity check), "device_basic" (it passes only
  /// the basic one), "missing" (none came: taken while the emergency switch
  /// was on), "pending" (not judged yet), or null (a check from before
  /// attestation, a manual one, or one from a server that does not verify).
  /// Kept as the server's word: a value this build does not know shows
  /// nothing.
  final String? integrity;

  const TimeCheck({
    required this.id,
    required this.loggedAt,
    required this.source,
    this.deviceId,
    this.matchScore,
    this.livenessScore,
    this.hasPhoto = false,
    this.hasFrame = false,
    this.latitude,
    this.longitude,
    this.locationAccuracy,
    this.locationMocked,
    this.deviceLabel,
    this.deviceLocation,
    this.note,
    this.createdByName,
    this.outside,
    this.distanceM,
    this.noLocation,
    this.integrity,
  });

  factory TimeCheck.fromJson(Map<String, dynamic> json) => TimeCheck(
    id: asInt(json['id']),
    loggedAt: LocalTime.parse(json['logged_at']) ?? DateTime(0),
    source: CheckSource.parse(json['source']),
    deviceId: asIntOrNull(json['device_id']),
    matchScore: asDoubleOrNull(json['match_score']),
    livenessScore: asDoubleOrNull(json['liveness_score']),
    hasPhoto: asBool(json['has_photo']),
    hasFrame: asBool(json['has_frame']),
    latitude: asDoubleOrNull(json['latitude']),
    longitude: asDoubleOrNull(json['longitude']),
    locationAccuracy: asDoubleOrNull(json['location_accuracy']),
    // Not `asBool`: that turns a missing value into false, and false and "not
    // reported" are different answers.
    locationMocked: json['location_mocked'] is bool
        ? json['location_mocked'] as bool
        : null,
    deviceLabel: asStringOrNull(json['device_label']),
    deviceLocation: asStringOrNull(json['device_location']),
    note: asStringOrNull(json['note']),
    createdByName: asStringOrNull(json['created_by_name']),
    // Not `asBool`, for the reason given at [locationMocked].
    outside: json['outside'] is bool ? json['outside'] as bool : null,
    distanceM: asIntOrNull(json['distance_m']),
    // Not `asBool`, for the reason given at [locationMocked].
    noLocation: json['no_location'] is bool
        ? json['no_location'] as bool
        : null,
    integrity: asStringOrNull(json['integrity']),
  );

  bool get hasCoordinates => latitude != null && longitude != null;
}

/// `GET /checks` -- one business day of checks, facts only.
///
/// This reads `time_logs`, so it works for TODAY, for which a timesheet cannot
/// exist because the day is not over. It never carries a verdict. Anything about
/// lateness, allowances or violations comes from `GET /timesheets` once the day is
/// closed and `is_final` is set.
class DaySummary {
  final DateTime workDate;
  final PresenceStatus status;

  /// First check of the day -- the arrival, once the day has one.
  final DateTime? firstCheck;

  /// Last check of the day, and null while there is only one. A single check
  /// means the departure is genuinely unknown, not that it equals the arrival.
  final DateTime? lastCheck;

  final int checkCount;

  /// Span from first to last check so far. Not a payable figure and not a
  /// verdict: the day is still running.
  final int minutesSoFar;

  final List<TimeCheck> checks;

  /// The policy in force for this person on this day, when one governs them.
  final ClockTime? expectedStart;
  final ClockTime? expectedEnd;
  final int? minWorkedMinutes;

  /// The day's shifts when the person's policy has them, each with the check that
  /// started it so far, and nothing judged: the day is not over. Null for a person
  /// whose policy has none, and from a server that predates shifts.
  final List<ShiftFact>? shifts;

  const DaySummary({
    required this.workDate,
    required this.status,
    required this.checkCount,
    required this.minutesSoFar,
    required this.checks,
    this.firstCheck,
    this.lastCheck,
    this.expectedStart,
    this.expectedEnd,
    this.minWorkedMinutes,
    this.shifts,
  });

  factory DaySummary.fromJson(Map<String, dynamic> json) {
    final workDate = LocalTime.parse(json['work_date']) ?? DateTime.now();
    return DaySummary(
      workDate: workDate,
      status: PresenceStatus.parse(json['status']),
      firstCheck: LocalTime.parse(json['first_check']),
      lastCheck: LocalTime.parse(json['last_check']),
      checkCount: asInt(json['check_count']),
      minutesSoFar: asInt(json['minutes_so_far']),
      checks: asObjectList(json['checks']).map(TimeCheck.fromJson).toList(),
      expectedStart: ClockTime.tryParse(json['expected_start']),
      expectedEnd: ClockTime.tryParse(json['expected_end']),
      minWorkedMinutes: asIntOrNull(json['min_worked_minutes']),
      shifts: ShiftFact.listFrom(json['shifts'], workDate),
    );
  }

  bool get hasChecks => checkCount > 0;

  /// The person's policy divides the day into shifts.
  bool get hasShifts => shifts != null && shifts!.isNotEmpty;

  /// The shift [check] started, by its position in the day, or null when it
  /// started none. Matched to the second, as the web page matches them: the
  /// server's arrival is the check's own time.
  int? shiftStartedBy(TimeCheck check) {
    final list = shifts;
    if (list == null) return null;
    for (var i = 0; i < list.length; i++) {
      final arrival = list[i].arrival;
      if (arrival != null && sameSecond(arrival, check.loggedAt)) return i;
    }
    return null;
  }

  /// True while exactly one check exists. Nothing should be inferred from it
  /// beyond "they are in": the day may still end normally.
  bool get departureUnknown => checkCount == 1;

  /// Minutes late against the policy start, or null when either fact is missing.
  ///
  /// Advisory only -- the grace window and the monthly allowance are what decide
  /// whether this counts, and only the server knows how many allowances the month
  /// has already spent. Never render this as a violation.
  int? get minutesAfterExpectedStart {
    final start = expectedStart;
    final arrival = firstCheck;
    if (start == null || arrival == null) return null;
    final difference = arrival.difference(start.on(arrival)).inMinutes;
    return difference > 0 ? difference : 0;
  }
}

/// What the server did with a submitted check.
///
/// [recorded] false is a normal outcome, not an error: the database absorbs a
/// second check inside the 60-second debounce window and says so. v1 had two
/// Python-side guards with different windows, so two frames half a second apart
/// could both insert -- one person produced three shifts and six false violations
/// inside 95 seconds. Show [reason] as reassurance, not as a failure.
class CheckOutcome {
  final bool recorded;
  final String? reason;
  final int? logId;
  final DateTime? workDate;
  final DateTime? loggedAt;

  /// Recognition quality, on the two check routes that ran a face through it.
  final double? confidence;
  final double? distance;

  /// `POST /checks/manual` only: the business day that was re-closed immediately
  /// after the correction landed, so an old day's verdict is never left stale.
  final DateTime? reclosed;

  const CheckOutcome({
    required this.recorded,
    this.reason,
    this.logId,
    this.workDate,
    this.loggedAt,
    this.confidence,
    this.distance,
    this.reclosed,
  });

  factory CheckOutcome.fromJson(Map<String, dynamic> json) => CheckOutcome(
    recorded: asBool(json['recorded']),
    // Translated on the way in, because every screen that has a reason to show
    // shows it verbatim. The server writes "a check was already recorded within
    // 60 seconds", which is what an employee saw, in English, one second after
    // being told "Hoàn thành".
    reason: switch (asStringOrNull(json['reason'])) {
      final raw? => viMessage(raw),
      null => null,
    },
    logId: asIntOrNull(json['log_id']),
    workDate: LocalTime.parse(json['work_date']),
    loggedAt: LocalTime.parse(json['logged_at']),
    confidence: asDoubleOrNull(json['confidence']),
    distance: asDoubleOrNull(json['distance']),
    reclosed: LocalTime.parse(json['reclosed']),
  );

  /// The check was refused as a duplicate rather than accepted.
  bool get isDuplicate => !recorded;
}

/// One face out of a kiosk frame.
///
/// A frame yields a list of these, one per detected face, because two people
/// arriving together must both be recorded. Each was written in its own
/// transaction, so a failure on the third face does not discard the first two --
/// which is why [error] is per face and not per request.
class StationFace {
  final bool recognised;

  /// Why this face was skipped before recognition was attempted: too small
  /// (someone walking past in the background) or too weak a detection. Not a
  /// failure -- a guess must not become an attendance row.
  final String? ignored;

  /// This one face could not be written. The rest of the frame still was.
  final String? error;

  final int? employeeId;
  final String? fullName;
  final double? distance;
  final double? confidence;

  /// The display identity behind the name, so a kiosk can draw a whole card
  /// rather than a bare string. All nullable: only `employee_code` is required
  /// of an employee row, and an older server sends none of the three.
  final String? employeeCode;
  final String? position;
  final String? team;

  /// Where this face sat in the uploaded frame, as `[left, top, right, bottom]`
  /// pixels of the image the SERVER decoded -- see [StationCheckResult.frame].
  /// Empty when the server did not report one.
  final List<int> bbox;

  /// Present when the face was recognised: what happened to the check.
  final CheckOutcome? outcome;

  const StationFace({
    required this.recognised,
    this.ignored,
    this.error,
    this.employeeId,
    this.fullName,
    this.distance,
    this.confidence,
    this.employeeCode,
    this.position,
    this.team,
    this.bbox = const [],
    this.outcome,
  });

  factory StationFace.fromJson(Map<String, dynamic> json) {
    final recognised = asBool(json['recognised']);
    return StationFace(
      recognised: recognised,
      ignored: asStringOrNull(json['ignored']),
      error: asStringOrNull(json['error']),
      employeeId: asIntOrNull(json['employee_id']),
      fullName: asStringOrNull(json['full_name']),
      distance: asDoubleOrNull(json['distance']),
      confidence: asDoubleOrNull(json['confidence']),
      employeeCode: asStringOrNull(json['employee_code']),
      position: asStringOrNull(json['position']),
      team: asStringOrNull(json['team']),
      bbox: asIntList(json['bbox']),
      outcome: recognised ? CheckOutcome.fromJson(json) : null,
    );
  }

  /// A face was seen but matched nobody: not enrolled, or not close enough.
  bool get isStranger => !recognised && ignored == null && error == null;

  /// Position and team on one line, the same shape the roster uses.
  String get subtitle => [position, team].whereType<String>().join(' · ');

  /// [bbox] as a rectangle, or null when the server sent no usable box. Guarded
  /// on all four values because a partial list would place a crop at (0,0).
  Rect? get faceRect {
    if (bbox.length != 4) return null;
    final rect = Rect.fromLTRB(
      bbox[0].toDouble(),
      bbox[1].toDouble(),
      bbox[2].toDouble(),
      bbox[3].toDouble(),
    );
    return rect.isEmpty ? null : rect;
  }
}

/// The result of one kiosk frame.
class StationCheckResult {
  /// The device code the server accepted the frame under, echoed back so a kiosk
  /// can show which unit it is registered as.
  final String? device;

  final List<StationFace> faces;

  /// Size of the image the server decoded, which is the coordinate space every
  /// [StationFace.bbox] is expressed in. The kiosk detected its own faces in the
  /// preview stream at a different size, so without this the two sets of boxes
  /// cannot be compared -- and the crop drawn on the confirmation card would be
  /// taken from the wrong part of the frame.
  final Size? frame;

  /// Set when the frame contained no face at all. Not an error: an idle camera
  /// pointed at an empty doorway produces this continuously.
  final String? message;

  const StationCheckResult({
    required this.faces,
    this.device,
    this.frame,
    this.message,
  });

  /// The faces that produced an attendance row, in the order they were written.
  List<StationFace> get checkedIn => faces
      .where((face) => face.recognised && face.outcome?.recorded == true)
      .toList();

  /// Recognised, but inside the debounce window -- already checked this minute.
  List<StationFace> get alreadyChecked => faces
      .where((face) => face.recognised && face.outcome?.recorded == false)
      .toList();

  bool get sawNobody => faces.isEmpty;
}
