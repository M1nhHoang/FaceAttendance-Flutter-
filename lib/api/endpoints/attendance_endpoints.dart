import 'dart:typed_data';
import 'dart:ui' show Size;

import '../api_client.dart';
import '../api_exception.dart';
import '../employee_scope.dart';
import '../local_time.dart';
import '../models/attendance.dart';
import '../models/enums.dart' show LocationMissing;
import '../models/json_read.dart';

/// `/checks` -- recording attendance and reading a day's facts.
class AttendanceEndpoints {
  const AttendanceEndpoints(this._client);

  final ApiClient _client;

  /// Submit a kiosk frame. Authenticated by the station headers, not by a login.
  ///
  /// Every recognised face in the frame becomes its own check, so two people
  /// arriving together are both recorded. Read the result per face: a face can be
  /// ignored for being too small (someone walking past in the background), matched
  /// to nobody, recorded, or absorbed as a duplicate -- and one face failing does
  /// not discard the others, because each was written in its own transaction.
  ///
  /// Coordinates are sent only as a pair. The database requires both or neither,
  /// and a half pair used to violate that constraint and fail the whole frame,
  /// losing everybody in it.
  /// Whether this unit's station credentials actually work, in Vietnamese, or
  /// null when they do.
  ///
  /// Provisioning used to write whatever was typed straight to the device and
  /// go directly to the kiosk screen. A wrong shared key is indistinguishable
  /// from a right one until somebody stands in front of the camera, and then the
  /// server answers 401 and the app throws them out -- which is how a tablet ran
  /// for a quarter of an hour looking perfectly normal and checking nobody in.
  ///
  /// `GET /checks/station/face/<id>` is the probe because `require_station` runs
  /// before its handler, so a bad key stops at 401 and an unregistered or
  /// disabled unit at 403 without the handler being reached at all.
  ///
  /// The catch is that 403 is ALSO what the handler answers. Verified against
  /// the live server: correct key + registered device + employee 0 returns
  /// `403 insufficient privileges`, because the route only serves the portrait
  /// of somebody this unit checked in within the last few minutes and employee 0
  /// never was. Reading every 403 as a device fault -- which the first version of
  /// this did -- rejects perfectly good credentials and makes it impossible to
  /// provision any kiosk at all.
  ///
  /// So the two are told apart by message, and the ambiguous case fails OPEN.
  /// `resolve_station` says `unknown device 'X'`, `device 'X' is disabled` and
  /// so on; the handler says `insufficient privileges`. Anything that does not
  /// name a device is treated as having got PAST the station gate, because the
  /// cost of the two mistakes is not symmetric: letting a bad device code
  /// through leaves the kiosk showing the device fault it already knows how to
  /// display, while a false rejection locks provisioning permanently.
  ///
  /// Matched on the raw English, which the server writes; the Vietnamese here is
  /// what the installer reads.
  Future<String?> stationCredentialProblem() async {
    try {
      await _client.get('/checks/station/face/0', station: true);
      return null;
    } on ApiException catch (error) {
      // A 401 comes from one line in `require_station` and means one thing.
      if (error.statusCode == 401) return 'Khoá máy chấm công không đúng';
      if (error.statusCode == 503) {
        return 'Máy chủ chưa bật chế độ chấm công tại quầy';
      }
      if (error.statusCode == 403 &&
          error.rawMessage.toLowerCase().contains('device')) {
        return 'Mã thiết bị chưa được đăng ký hoặc đã bị khoá';
      }
      // Anything else -- including the handler's own 403, and a network failure,
      // which is no verdict on the credentials at all.
      return null;
    }
  }

  ///
  /// [session] is the kiosk's attestation session, sent as `X-Station-Session`
  /// (`services/attestation/station_attestation.dart`); [attest] are the fields
  /// a frame carries when it goes without one because the server's emergency
  /// switch is on (`attest_error`).
  Future<StationCheckResult> stationCheck({
    String? filePath,
    List<int>? bytes,
    double? latitude,
    double? longitude,
    double? accuracy,
    Duration? locationAge,
    bool? mocked,
    String? session,
    Map<String, String> attest = const {},
  }) async {
    final envelope = await _client.postImage(
      '/checks/station',
      filePath: filePath,
      bytes: bytes,
      station: true,
      headers: {'X-Station-Session': ?session},
      fields: {
        ...locationFields(
          latitude,
          longitude,
          accuracy: accuracy,
          age: locationAge,
          mocked: mocked,
        ),
        ...attest,
      },
    );
    final frame = asObject(envelope.meta['frame']);
    final width = asIntOrNull(frame['width']);
    final height = asIntOrNull(frame['height']);
    return StationCheckResult(
      faces: envelope.list.map(StationFace.fromJson).toList(),
      device: asStringOrNull(envelope.meta['device']),
      // Both or neither: half a size cannot place a box, and an older server
      // sends no frame block at all.
      frame: width == null || height == null
          ? null
          : Size(width.toDouble(), height.toDouble()),
      message: asStringOrNull(envelope.meta['message']),
    );
  }

  /// Submit a check from the employee's own app.
  ///
  /// There is no direction to send. A check is a check; which one was the arrival
  /// is decided at the end of the day by which came first, so the paired
  /// check-in/check-out button machine v1 needed has no v2 equivalent.
  ///
  /// The signed-in identity is authoritative and the face has to agree with it:
  /// recognising somebody else is a 403, not a check for that person.
  ///
  /// [missing] says why there is no position, when there is none: the server
  /// marks a check sent with location refused or switched off.
  Future<CheckOutcome> mobileCheck({
    String? filePath,
    List<int>? bytes,
    double? latitude,
    double? longitude,
    double? accuracy,
    Duration? locationAge,
    bool? mocked,
    LocationMissing? missing,
  }) async {
    final envelope = await _client.postImage(
      '/checks/mobile',
      filePath: filePath,
      bytes: bytes,
      fields: locationFields(
        latitude,
        longitude,
        accuracy: accuracy,
        age: locationAge,
        mocked: mocked,
        missing: missing,
      ),
    );
    return CheckOutcome.fromJson(envelope.object);
  }

  /// The same check, sent from values already made into fields: [image] is the
  /// exact bytes uploaded, [fields] the exact strings of [locationFields], and
  /// [attest] what the attestation adds (`attest_challenge` and a token or an
  /// assertion, or `attest_error` when the server's emergency switch is on).
  ///
  /// The check screen uses this one because the attestation is bound to a hash
  /// of those bytes and strings (`services/attestation/client_data.dart`): they
  /// are made once and both the hash and the upload are taken from them, so the
  /// two cannot differ by a rounding or a re-encoding.
  Future<CheckOutcome> sendMobileCheck({
    required List<int> image,
    required Map<String, String> fields,
    Map<String, String> attest = const {},
  }) async {
    final envelope = await _client.postImage(
      '/checks/mobile',
      bytes: image,
      fields: {...fields, ...attest},
    );
    return CheckOutcome.fromJson(envelope.object);
  }

  /// HR records a check the system never saw. HR or admin.
  ///
  /// An insert, never an edit over the top of anything, stamped with who did it.
  /// This is the honest replacement for v1's automatic check-out: rather than
  /// inventing a departure nobody observed, a person decides and the decision is
  /// on the record. The affected day is re-closed immediately, however old it is.
  ///
  /// Refused for your own attendance unless you are an admin -- otherwise an HR
  /// account can manufacture its own arrival and then excuse its own violation.
  Future<CheckOutcome> manualCheck({
    required int employeeId,
    required DateTime loggedAt,
    String? note,
  }) async {
    final envelope = await _client.post(
      '/checks/manual',
      body: {
        'employee_id': employeeId,
        // Wall-clock, no zone. An aware value would be shifted by PostgreSQL while
        // the business day was derived from the unshifted fields, so the stored
        // instant and the day it is filed under would disagree.
        'logged_at': LocalTime.format(loggedAt),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return CheckOutcome.fromJson(envelope.object);
  }

  /// One business day of checks -- facts, never a verdict.
  ///
  /// Defaults to the business day in progress, which is not always the calendar
  /// date: a check before the policy's `day_boundary_hour` belongs to the previous
  /// day, and the server decides that from the DATABASE clock so a handset with a
  /// drifting clock cannot move it.
  ///
  /// Pass [workDate] to reach a past day; this is how HR gets to the evidence
  /// behind a violation it is being asked to excuse. For a verdict on that day,
  /// read `/timesheets` instead.
  Future<DaySummary> checks({
    EmployeeScope scope = EmployeeScope.me,
    DateTime? workDate,
  }) async {
    final envelope = await _client.get(
      '/checks',
      query: {
        'employee_id': scope.queryValue,
        if (workDate != null) 'work_date': LocalTime.formatDate(workDate),
      },
    );
    return DaySummary.fromJson(envelope.object);
  }

  /// Today, for the signed-in caller. The common case, spelled out.
  Future<DaySummary> today() => checks();

  /// Evidence image for one check, as JPEG bytes. 404 when none was captured.
  Future<Uint8List> checkPhoto(int logId) =>
      _client.getImage('/checks/$logId/photo');

  /// The same image for a widget. Send [ApiClient.imageHeaders] with it.
  Uri checkPhotoUrl(int logId) => _client.imageUrl('/checks/$logId/photo');

  /// The whole scene the face was cut out of. 404 when only the crop was kept.
  ///
  /// Its own route rather than a flag on the one above: checks recorded before
  /// 2026-08-07 have the face and no frame, and a parameter that quietly fell
  /// back to the crop would show a reviewer a close-up while letting them
  /// believe they were looking at the room. Gate the call on
  /// [AttendanceCheck.hasFrame].
  Uri checkFrameUrl(int logId) => _client.imageUrl('/checks/$logId/frame');

  /// The enrolled portrait of somebody this kiosk has just clocked in.
  ///
  /// `/employees/<id>/face` needs a session and this device has none, so the
  /// station route stands in for it. The server answers only for people this
  /// unit checked in within the last few minutes, which is exactly the set the
  /// confirmation cards on screen are about.
  Uri stationFaceUrl(int employeeId) =>
      _client.imageUrl('/checks/station/face/$employeeId');

  /// Both coordinates or neither, matching the database constraint. A valid
  /// latitude beside a malformed longitude is not a location.
  ///
  /// The quality of the fix goes only with the fix: `accuracy` in metres,
  /// `location_age` in whole seconds from the fix to the check, measured on
  /// this device, and `mocked` when the OS said a mock provider supplied it.
  /// Each is left out when it is missing or not a sensible number. A server
  /// that predates them reads only `lat` and `lng` and ignores the rest.
  ///
  /// Without a position, `location_missing` carries [missing], why there is
  /// none, when the caller knows. It never goes with coordinates: the server
  /// keeps a reason only while the position is missing.
  ///
  /// The check screen makes these itself, once, for [sendMobileCheck]: an
  /// attested check's client data is built from the very strings sent.
  static Map<String, String> locationFields(
    double? latitude,
    double? longitude, {
    double? accuracy,
    Duration? age,
    bool? mocked,
    LocationMissing? missing,
  }) {
    final none = missing == null
        ? const <String, String>{}
        : {'location_missing': missing.wire};
    if (latitude == null || longitude == null) return none;
    if (!latitude.isFinite || !longitude.isFinite) return none;
    if (latitude.abs() > 90 || longitude.abs() > 180) return none;
    return {
      'lat': latitude.toString(),
      'lng': longitude.toString(),
      if (accuracy != null && accuracy.isFinite && accuracy >= 0)
        'accuracy': accuracy.toStringAsFixed(1),
      if (age != null && !age.isNegative) 'location_age': '${age.inSeconds}',
      if (mocked != null) 'mocked': mocked ? 'true' : 'false',
    };
  }
}
