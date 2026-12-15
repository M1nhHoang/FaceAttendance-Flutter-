import 'dart:convert';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract tests for the schema-v2 client.
///
/// The payloads below are the shapes the server actually produces -- envelope,
/// zone-less timestamps, a null `worked_minutes`, a trimmed roster row, one kiosk
/// frame holding four different per-face outcomes. Each test pins a decision that
/// the refactor made and that a client can silently get wrong: a +7h drift, a
/// null rendered as zero, a duplicate reported as a failure.
void main() {
  group('timestamps', () {
    test('a zone-less timestamp keeps its wall-clock reading', () {
      final parsed = LocalTime.parse('2026-08-04T08:12:33')!;

      expect(parsed.hour, 8);
      expect(parsed.minute, 12);
      // Not UTC: flagging it as UTC is what shifted v1's values +7h and moved an
      // 08:12 arrival onto the previous business day.
      expect(parsed.isUtc, isFalse);
    });

    test('a zone designator is dropped rather than honoured', () {
      expect(LocalTime.parse('2026-08-04T08:12:33Z')!.hour, 8);
      expect(LocalTime.parse('2026-08-04T08:12:33+07:00')!.hour, 8);
    });

    test('a date-only value parses', () {
      final parsed = LocalTime.parse('2026-08-04')!;
      expect(parsed.year, 2026);
      expect(parsed.month, 8);
      expect(parsed.day, 4);
    });

    test('formatting sends wall-clock fields, no zone, no fractional seconds', () {
      final moment = DateTime(2026, 8, 4, 8, 12, 33, 456);

      expect(LocalTime.format(moment), '2026-08-04T08:12:33');
      expect(LocalTime.formatDate(moment), '2026-08-04');
      expect(LocalTime.formatMonth(moment), '2026-08');
    });

    test('ClockTime accepts both formats the server emits', () {
      // Policy routes render HH:MM, the day summary renders HH:MM:SS.
      expect(ClockTime.tryParse('08:00')!.minutesSinceMidnight, 480);
      expect(ClockTime.tryParse('08:00:00')!.minutesSinceMidnight, 480);
      expect(ClockTime.tryParse('rubbish'), isNull);
      expect(const ClockTime(17, 30).format(), '17:30');
    });
  });

  group('envelope', () {
    setUp(() {
      // Session.save writes through SharedPreferences, so the two tests that sign
      // in need the platform channel stubbed.
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() => ApiClient.instance.httpClient = http.Client());

    test('data is unwrapped and the sibling counters are kept', () async {
      ApiClient.instance.httpClient = MockClient((_) async => _json({
            'ok': true,
            'data': [
              {'id': 1, 'employee_code': 'E01', 'full_name': 'A'},
            ],
            'total': 17,
            'limit': 1,
            'offset': 0,
          }));

      final page = await Api.employees.list(limit: 1);

      expect(page.items.single.employeeCode, 'E01');
      expect(page.total, 17);
      // The counters are what say more rows exist; v1 had a page number the
      // client had to keep in step by itself.
      expect(page.hasMore, isTrue);
      expect(page.nextOffset, 1);
    });

    test('a failure keeps its real HTTP status', () async {
      ApiClient.instance.httpClient = MockClient(
        (_) async => _json({'ok': false, 'error': 'insufficient privileges'},
            status: 403),
      );

      await expectLater(
        Api.timesheets.list(scope: EmployeeScope.everyone),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 403)
            .having((e) => e.isForbidden, 'isForbidden', isTrue)
            .having((e) => e.message, 'message',
                'Bạn không có quyền thực hiện việc này.')),
      );
    });

    test('a 401 clears the session and reports itself once', () async {
      var signedOut = 0;
      await Session.instance.save(
        'stale-token',
        const Employee(id: 9, employeeCode: '001', fullName: 'Thang Nguyen'),
      );
      ApiClient.instance.onUnauthorized = () => signedOut++;
      ApiClient.instance.httpClient = MockClient(
        (_) async => _json({'ok': false, 'error': 'token has expired'},
            status: 401),
      );

      await expectLater(
        Api.auth.me(),
        throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)),
      );
      expect(signedOut, 1);

      ApiClient.instance.onUnauthorized = null;
      await Session.instance.clear();
    });

    test('a rejected sign-in is not treated as an expired session', () async {
      var signedOut = 0;
      ApiClient.instance.onUnauthorized = () => signedOut++;
      ApiClient.instance.httpClient = MockClient(
        (_) async => _json({'ok': false, 'error': 'invalid credentials'},
            status: 401),
      );

      await expectLater(
        Api.auth.login(loginName: 'hradmin', password: 'wrong'),
        throwsA(isA<ApiException>()
            .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)),
      );
      // Otherwise a typo would throw the user off the screen they are typing in.
      expect(signedOut, 0);

      ApiClient.instance.onUnauthorized = null;
    });

    test('a body that is not this API is reported, not parsed as success', () async {
      ApiClient.instance.httpClient = MockClient(
        (_) async => http.Response('<html>502 Bad Gateway</html>', 502),
      );

      await expectLater(
        Api.policies.groups(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 502)),
      );
    });

    test('Vietnamese names survive a response with no charset', () async {
      // Decoded from bodyBytes as UTF-8. `response.body` would fall back to
      // latin-1 here and mangle every name the server sends.
      ApiClient.instance.httpClient = MockClient((_) async => http.Response.bytes(
            utf8.encode(jsonEncode({
              'ok': true,
              'data': {
                'id': 11,
                'employee_code': 'E11',
                'full_name': 'Nguyễn Lê Bảo Lân',
              },
            })),
            200,
            headers: {'content-type': 'application/json'},
          ));

      final employee = await Api.employees.get(11);

      expect(employee.fullName, 'Nguyễn Lê Bảo Lân');
    });

    test('the token travels in the header and never in the query string', () async {
      Uri? seen;
      Map<String, String>? headers;
      await Session.instance.save(
        'tok-123',
        const Employee(id: 9, employeeCode: '001', fullName: 'HR'),
      );
      ApiClient.instance.httpClient = MockClient((request) async {
        seen = request.url;
        headers = request.headers;
        return _json({'ok': true, 'data': []});
      });

      await Api.policies.groups();

      expect(headers!['Authorization'], 'Bearer tok-123');
      expect(seen!.query, isEmpty);
      await Session.instance.clear();
    });
  });

  group('today is facts, never a verdict', () {
    test('a two-check day reports presence and a running span', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-08-04',
        'status': 'stepped_out',
        'first_check': '2026-08-04T08:12:33',
        'last_check': '2026-08-04T12:01:04',
        'check_count': 2,
        'minutes_so_far': 228,
        'checks': [
          {
            'id': 41,
            'logged_at': '2026-08-04T08:12:33',
            'source': 'station',
            'device_id': 1,
            'match_score': 0.71,
            'liveness_score': 0.93,
            'has_photo': true,
            'latitude': null,
            'longitude': null,
          },
          {
            'id': 44,
            'logged_at': '2026-08-04T12:01:04',
            'source': 'mobile',
            'device_id': null,
            // NUMERIC 1 arrives as an int on a confident match, which is why
            // these are not read as `as double`.
            'match_score': 1,
            'liveness_score': 0.88,
            'has_photo': false,
            'latitude': 10.77,
            'longitude': 106.69,
          },
        ],
        'expected_start': '08:00:00',
        'expected_end': '17:00:00',
        'min_worked_minutes': 480,
      });

      expect(day.status, PresenceStatus.steppedOut);
      expect(day.checkCount, 2);
      expect(day.departureUnknown, isFalse);
      expect(day.checks.first.source, CheckSource.station);
      expect(day.checks.first.hasPhoto, isTrue);
      expect(day.checks.last.matchScore, 1.0);
      expect(day.checks.last.hasCoordinates, isTrue);
      expect(day.expectedStart, const ClockTime(8, 0));
      // Advisory only: whether 12 minutes counts is the server's call, made
      // against the grace window and the month's remaining allowances.
      expect(day.minutesAfterExpectedStart, 12);
    });

    test('one check means the departure is unknown, not equal to the arrival', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-08-04',
        'status': 'working',
        'first_check': '2026-08-04T08:31:00',
        'last_check': null,
        'check_count': 1,
        'minutes_so_far': 0,
        'checks': [
          {'id': 51, 'logged_at': '2026-08-04T08:31:00', 'source': 'station'},
        ],
      });

      expect(day.status, PresenceStatus.working);
      expect(day.departureUnknown, isTrue);
      expect(day.lastCheck, isNull);
    });

    test('where a phone check was made: outside, how far, and without a position', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-11-19',
        'status': 'stepped_out',
        'first_check': '2026-11-19T07:52:00',
        'last_check': '2026-11-19T09:30:00',
        'check_count': 3,
        'minutes_so_far': 98,
        'checks': [
          {
            'id': 1,
            'logged_at': '2026-11-19T07:52:00',
            'source': 'mobile',
            'latitude': 16.03,
            'longitude': 108.22,
            'outside': true,
            'distance_m': 2980,
            'no_location': false,
          },
          {
            'id': 2,
            'logged_at': '2026-11-19T09:30:00',
            'source': 'mobile',
            'outside': null,
            'distance_m': null,
            'no_location': true,
          },
          // A kiosk check, and an older server that sends none of the three.
          {'id': 3, 'logged_at': '2026-11-19T12:00:00', 'source': 'station'},
        ],
      });

      final [away, none, kiosk] = day.checks;
      expect(away.outside, isTrue);
      expect(away.distanceM, 2980);
      expect(away.noLocation, isFalse);
      expect(none.outside, isNull);
      expect(none.noLocation, isTrue);
      // Missing is not false: "not judged" and "inside" are different answers.
      expect(kiosk.outside, isNull);
      expect(kiosk.distanceM, isNull);
      expect(kiosk.noLocation, isNull);
    });

    test('the old name of the mark, location_off, is not read any more', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-11-19',
        'status': 'working',
        'check_count': 1,
        'checks': [
          {
            'id': 2,
            'logged_at': '2026-11-19T09:30:00',
            'source': 'mobile',
            'location_off': true,
          },
        ],
      });
      expect(day.checks.single.noLocation, isNull);
      expect(
        SheetDay.fromJson({
          'date': '2026-11-16',
          'text': '1',
          'location_off': {'first': true, 'last': false, 'others': []},
        }).noLocation,
        isFalse,
      );
    });

    test('a month cell keeps whether any check was outside or without a position, '
        'and the sentence', () {
      final marked = {
        'date': '2026-11-16',
        'day_off': false,
        'text': '1',
        'outside': {'first': false, 'last': false, 'others': ['10:30']},
        'no_location': {'first': true, 'last': false, 'others': []},
        'location_note':
            'Chấm công lúc 10:30 ngoài phạm vi công ty\nChấm công không có vị trí',
      };
      final day = SheetDay.fromJson(marked);
      expect(day.outside, isTrue);
      expect(day.noLocation, isTrue);
      expect(day.locationNote, contains('ngoài phạm vi công ty'));
      expect(day.locationNote, contains('Chấm công không có vị trí'));

      final cell = SheetCell.fromJson({
        ...marked,
        'is_today': false,
        'is_final': true,
        'excused': false,
        'check_count': 2,
        'late_minutes': 0,
        'early_minutes': 0,
      });
      expect(cell.toSheetDay().outside, isTrue);
      expect(cell.toSheetDay().noLocation, isTrue);
      expect(cell.toSheetDay().locationNote, day.locationNote);

      // Only checks in between: still a mark, with their times in the sentence.
      final between = SheetDay.fromJson({
        'date': '2026-11-17',
        'text': '1',
        'no_location': {
          'first': false,
          'last': false,
          'others': ['10:30', '14:10'],
        },
        'location_note': 'Chấm công lúc 10:30, 14:10 không có vị trí',
      });
      expect(between.noLocation, isTrue);
      expect(between.locationNote, 'Chấm công lúc 10:30, 14:10 không có vị trí');

      // An older server, or a day with nothing to say: no marks, no sentence.
      final plain = SheetDay.fromJson({'date': '2026-11-17', 'text': '1'});
      expect(plain.outside, isFalse);
      expect(plain.noLocation, isFalse);
      expect(plain.locationNote, isEmpty);
      final none = SheetDay.fromJson({
        'date': '2026-11-18',
        'text': '1',
        'outside': null,
        'no_location': null,
        'location_note': '',
      });
      expect(none.outside, isFalse);
      expect(none.noLocation, isFalse);
    });

    test('an empty day carries no checks and no verdict', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-08-04',
        'status': 'not_started',
        'first_check': null,
        'last_check': null,
        'check_count': 0,
        'minutes_so_far': 0,
        'checks': [],
      });

      expect(day.status, PresenceStatus.notStarted);
      expect(day.hasChecks, isFalse);
      expect(day.minutesAfterExpectedStart, isNull);
    });
  });

  group('closed days carry the verdict', () {
    test('a null worked_minutes stays null', () {
      final day = TimesheetDay.fromJson(_missingCheckDay);

      // The null is the information: the person worked a day and the record
      // refuses to guess how long. A 0 here would be a lie.
      expect(day.workedMinutes, isNull);
      expect(day.workedMinutesKnown, isFalse);
      expect(day.status, DayStatus.missingCheck);
      expect(day.lastCheck, isNull);
    });

    test('each deviation is judged on its own axis', () {
      final day = TimesheetDay.fromJson(_missingCheckDay);

      // Late spent an allowance and is not a violation; the absent departure is.
      // One combined status would have had to erase one of the two.
      expect(day.latePenalty, Penalty.quota);
      expect(day.latePenalty.spentAllowance, isTrue);
      expect(day.attendancePenalty, Penalty.violation);
      expect(day.hasViolation, isTrue);
      // The words of a violation are the screen's now (`ViolationDay.tags`); what is
      // left of the old list's wording is the label of the attendance axis, in the
      // page's words (decision D5).
      expect(day.status.label, 'Thiếu giờ ra');
    });

    test('a source mismatch is visible without being a violation', () {
      final day = TimesheetDay.fromJson({
        ..._missingCheckDay,
        'status': 'present',
        'last_check': '2026-08-03T17:40:00',
        'check_count': 2,
        'worked_minutes': 549,
        'late_penalty': 'none',
        'attendance_penalty': 'none',
        'last_source': 'mobile',
      });

      expect(day.workedMinutesKnown, isTrue);
      expect(day.sourceMismatch, isTrue);
      expect(day.hasViolation, isFalse);
    });

    test('allowances come back as counts, with the total they were measured against',
        () {
      final usage = AllowanceUsage.fromJson({
        'late_used': 3,
        'late_total': 3,
        'late_remaining': 0,
        'early_used': 0,
        'early_total': 2,
        'early_remaining': 2,
        'violations': 1,
      });

      expect(usage.lateExhausted, isTrue);
      expect(usage.earlyRemaining, 2);
      expect(usage.violations, 1);
    });
  });

  group('one kiosk frame, four outcomes', () {
    final result = StationCheckResult(
      device: 'STATION-LOBBY-01',
      faces: [
        StationFace.fromJson({
          'recognised': true,
          'employee_id': 9,
          'full_name': 'Nguyễn Lê Bảo Lân',
          'distance': 0.3421,
          'confidence': 0.66,
          'recorded': true,
          'log_id': 42,
          'work_date': '2026-08-04',
          'logged_at': '2026-08-04T08:12:33',
        }),
        StationFace.fromJson({
          'recognised': false,
          'ignored': 'face too small (26px < 80px)',
        }),
        StationFace.fromJson({'recognised': false}),
        StationFace.fromJson({
          'recognised': true,
          'employee_id': 11,
          'full_name': 'Chau Thu',
          'distance': 0.2,
          'confidence': 0.8,
          'recorded': false,
          'reason': 'a check was already recorded within 60 seconds',
        }),
      ],
    );

    test('every face is reported independently', () {
      expect(result.faces, hasLength(4));
      expect(result.checkedIn.single.employeeId, 9);
      expect(result.checkedIn.single.outcome!.logId, 42);
    });

    test('a background bystander is ignored, not clocked in', () {
      expect(result.faces[1].ignored, contains('too small'));
      expect(result.faces[1].isStranger, isFalse);
    });

    test('an unrecognised face is neither an error nor a check', () {
      expect(result.faces[2].isStranger, isTrue);
      expect(result.faces[2].outcome, isNull);
    });

    test('a debounced repeat is a normal outcome, not a failure', () {
      final repeat = result.alreadyChecked.single;

      expect(repeat.recognised, isTrue);
      expect(repeat.outcome!.isDuplicate, isTrue);
      expect(repeat.outcome!.reason, 'Bạn vừa chấm công xong rồi.');
    });
  });

  group('identity', () {
    test('a roster row for an ordinary employee is trimmed, not empty', () {
      final trimmed = Employee.fromJson({
        'id': 12,
        'employee_code': 'E12',
        'full_name': 'Duong Tran',
        'position': 'Engineer',
        'team': 'Backend',
        'face_enrolled': false,
      });

      // Absent because the caller was not entitled to them -- which is different
      // from the fields being blank.
      expect(trimmed.isFullRecord, isFalse);
      expect(trimmed.role, isNull);
      expect(trimmed.faceEnrolled, isFalse);
      expect(trimmed.subtitle, 'Engineer · Backend');
    });

    test('employee_code and id stay apart', () {
      final employee = Employee.fromJson({
        'id': 9,
        'employee_code': '001',
        'full_name': 'Thang Nguyen',
        'login_name': 'hradmin',
        'role': 'hr',
        'status': 'active',
      });

      expect(employee.id, 9);
      expect(employee.employeeCode, '001');
      expect(employee.isFullRecord, isTrue);
      expect(employee.role, Role.hr);
    });

    test('role decides what the UI offers', () {
      expect(Role.employee.canSeeEveryone, isFalse);
      expect(Role.manager.canSeeEveryone, isTrue);
      // A manager may read the roster's records but files nothing on anyone's
      // behalf: the write routes are HR and admin.
      expect(Role.manager.canManage, isFalse);
      expect(Role.hr.canManage, isTrue);
      expect(Role.hr.isAdmin, isFalse);
    });

    test('an unknown enum value degrades instead of throwing', () {
      expect(Role.parse('overlord'), Role.employee);
      expect(Penalty.parse('something_new'), Penalty.unknown);
      expect(DayStatus.parse(null), DayStatus.unknown);
    });

    test('the three-way employee scope maps to what the server reads', () {
      expect(EmployeeScope.me.queryValue, isNull);
      expect(EmployeeScope.everyone.queryValue, 'all');
      expect(const EmployeeScope.of(9).queryValue, '9');
    });
  });

  group('policy', () {
    test('a policy round-trips into the body that supersedes it', () {
      final policy = WorkPolicy.fromJson({
        'id': 1,
        'group_id': 1,
        'effective_from': '2026-01-01',
        'effective_to': null,
        'start_time': '08:00',
        'end_time': '17:00',
        'late_grace_minutes': 15,
        'early_grace_minutes': 15,
        'late_quota_per_month': 3,
        'early_quota_per_month': 2,
        'min_worked_minutes': 480,
        'day_boundary_hour': 4,
        'working_days': [1, 2, 3, 4, 5],
        'working_day_names': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
        'notification_channel': 'app',
      });

      expect(policy.isCurrent, isTrue);
      expect(policy.workingDaysLabel, 'T2, T3, T4, T5, T6');
      expect(policy.coversWeekdayOf(DateTime(2026, 8, 8)), isFalse); // Saturday

      final body = policy
          .copyWith(startTime: const ClockTime(8, 30))
          .toCreateBody(effectiveFrom: DateTime(2026, 9, 1));

      expect(body['start_time'], '08:30');
      expect(body['effective_from'], '2026-09-01');
      // ISO weekday numbers, which is what the smallint[] column stores.
      expect(body['working_days'], [1, 2, 3, 4, 5]);
    });
  });
}

/// A day where the person arrived 31 minutes late and never checked out.
const Map<String, dynamic> _missingCheckDay = {
  'employee_id': 9,
  'work_date': '2026-08-03',
  'status': 'missing_check',
  'first_check': '2026-08-03T08:31:00',
  'last_check': null,
  'check_count': 1,
  'worked_minutes': null,
  'late_minutes': 31,
  'early_minutes': 0,
  'late_penalty': 'quota',
  'early_penalty': 'none',
  'attendance_penalty': 'violation',
  'first_source': 'station',
  'last_source': null,
  'is_final': true,
  'excused_by': null,
  'excuse_reason': null,
};

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
