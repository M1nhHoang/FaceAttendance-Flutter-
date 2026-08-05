import 'dart:typed_data';
import 'dart:ui' show Size;

import '../api_client.dart';
import '../employee_scope.dart';
import '../local_time.dart';
import '../models/attendance.dart';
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
  Future<StationCheckResult> stationCheck({
    String? filePath,
    List<int>? bytes,
    double? latitude,
    double? longitude,
  }) async {
    final envelope = await _client.postImage(
      '/checks/station',
      filePath: filePath,
      bytes: bytes,
      station: true,
      fields: _coordinateFields(latitude, longitude),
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
  Future<CheckOutcome> mobileCheck({
    String? filePath,
    List<int>? bytes,
    double? latitude,
    double? longitude,
  }) async {
    final envelope = await _client.postImage(
      '/checks/mobile',
      filePath: filePath,
      bytes: bytes,
      fields: _coordinateFields(latitude, longitude),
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
    final envelope = await _client.post('/checks/manual', body: {
      'employee_id': employeeId,
      // Wall-clock, no zone. An aware value would be shifted by PostgreSQL while
      // the business day was derived from the unshifted fields, so the stored
      // instant and the day it is filed under would disagree.
      'logged_at': LocalTime.format(loggedAt),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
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
    final envelope = await _client.get('/checks', query: {
      'employee_id': scope.queryValue,
      if (workDate != null) 'work_date': LocalTime.formatDate(workDate),
    });
    return DaySummary.fromJson(envelope.object);
  }

  /// Today, for the signed-in caller. The common case, spelled out.
  Future<DaySummary> today() => checks();

  /// Evidence image for one check, as JPEG bytes. 404 when none was captured.
  Future<Uint8List> checkPhoto(int logId) =>
      _client.getImage('/checks/$logId/photo');

  /// The same image for a widget. Send [ApiClient.imageHeaders] with it.
  Uri checkPhotoUrl(int logId) => _client.imageUrl('/checks/$logId/photo');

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
  Map<String, String> _coordinateFields(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return const {};
    if (latitude.abs() > 90 || longitude.abs() > 180) return const {};
    return {'lat': latitude.toString(), 'lng': longitude.toString()};
  }
}
