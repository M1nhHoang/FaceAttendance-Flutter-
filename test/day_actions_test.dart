import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/day_actions.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/time_entry.dart';

/// The logic under the buttons that change a day (S5): who is offered which button, how a
/// time is typed and which instant it stands for, what is refused before anything is
/// sent, and what is sent. The screens are in `admin_violations_view_test.dart`,
/// `day_actions_flow_test.dart` and `admin_history_page_test.dart`.

final _today = DateTime(2026, 11, 26);

/// A judged day: [first] and [last] are the times of the checks, or null. [firstNextDay]
/// puts the first on the morning after the day, and [hours] are the policy's.
DayFacts _facts({
  String date = '2026-11-19',
  String? first = '08:01',
  String? last = '17:30',
  bool isFinal = true,
  int? excusedBy,
  DayStatus status = DayStatus.present,
  bool hasRow = true,
  bool firstNextDay = false,
  PolicyHours? hours,
}) {
  final day = DateTime.parse(date);
  final firstAt = first == null
      ? null
      : DateTime.parse('${date}T$first:00').add(
          Duration(days: firstNextDay ? 1 : 0),
        );
  return DayFacts(
    date: day,
    today: _today,
    hours: hours,
    row: hasRow
        ? TimesheetDay(
            employeeId: 12,
            workDate: day,
            status: status,
            checkCount: first == null ? 0 : (last == null ? 1 : 2),
            lateMinutes: 0,
            earlyMinutes: 0,
            latePenalty: Penalty.none,
            earlyPenalty: Penalty.none,
            attendancePenalty: Penalty.none,
            isFinal: isFinal,
            firstCheck: firstAt,
            lastCheck: last == null ? null : DateTime.parse('${date}T$last:00'),
            excusedBy: excusedBy,
          )
        : null,
  );
}

void main() {
  group('who is offered which button', () {
    const mine = 7;
    const theirs = 12;

    DayActionSet of(Role role, DayFacts facts, int employee) =>
        DayActionRules(role: role, myId: mine).of(facts, employee);

    test('HR and an admin have all three on a judged day of somebody else', () {
      for (final role in [Role.hr, Role.admin]) {
        final set = of(role, _facts(), theirs);
        expect(set.arrival, isTrue, reason: role.wire);
        expect(set.departure, isTrue, reason: role.wire);
        expect(set.leave, LeaveAction.write, reason: role.wire);
      }
    });

    test('nobody else has any: an employee, a manager, nobody signed in', () {
      for (final role in [Role.employee, Role.manager]) {
        expect(of(role, _facts(), theirs).isEmpty, isTrue, reason: role.wire);
      }
      expect(
        const DayActionRules(role: Role.employee, myId: null).of(_facts(), theirs).isEmpty,
        isTrue,
      );
    });

    test('HR has nothing on their own day: the server refuses both', () {
      expect(of(Role.hr, _facts(), mine).isEmpty, isTrue);
    });

    test('an admin may file a check for themselves and may not write leave for themselves', () {
      final set = of(Role.admin, _facts(), mine);

      expect(set.arrival, isTrue);
      expect(set.departure, isTrue);
      expect(set.leave, isNull);
    });

    test('a day that has leave offers to take it away', () {
      expect(of(Role.hr, _facts(excusedBy: 3), theirs).leave, LeaveAction.withdraw);
    });

    test('leave belongs to a judged day: today, still open, has none to write', () {
      // An arrival and the check of lunch: two checks, so both can be typed in.
      final open = _facts(isFinal: false, last: '12:05');

      expect(of(Role.hr, open, theirs).leave, isNull);
      // But a check can be typed in for it.
      expect(of(Role.hr, open, theirs).arrival, isTrue);
      expect(of(Role.hr, open, theirs).departure, isTrue);
    });

    test('a day with nobody there has only an arrival to type in', () {
      final absent = _facts(first: null, last: null, status: DayStatus.absent);
      final set = of(Role.hr, absent, theirs);

      expect(set.arrival, isTrue);
      expect(set.departure, isFalse);
      expect(set.leave, LeaveAction.write);
    });

    test('so does a day with no row at all, which is today before the first check', () {
      final set = of(Role.admin, _facts(hasRow: false), theirs);

      expect(set.arrival, isTrue);
      expect(set.departure, isFalse);
      expect(set.leave, isNull);
    });

    group('a day with one check (D111)', () {
      const day = PolicyHours(start: '08:00', end: '17:30');

      test('that is before the middle of the hours is an arrival: only the departure can be typed in', () {
        for (final role in [Role.hr, Role.admin]) {
          final set = of(role, _facts(first: '07:49', last: null), theirs);

          expect(set.arrival, isFalse, reason: role.wire);
          expect(set.departure, isTrue, reason: role.wire);
          // Leave is not about the checks.
          expect(set.leave, LeaveAction.write, reason: role.wire);
        }
      });

      test('that is from the middle on may be a departure: both can be typed in, the departure after it and the arrival before it', () {
        for (final role in [Role.hr, Role.admin]) {
          final set = of(role, _facts(first: '18:05', last: null), theirs);

          expect(set.arrival, isTrue, reason: role.wire);
          // A departure typed in after the check is always right, so it stays: somebody
          // who came in at 14:00 has both.
          expect(set.departure, isTrue, reason: role.wire);
          expect(set.leave, LeaveAction.write, reason: role.wire);
        }
      });

      test('the departure is there on every day that has a first check, whatever side the check is on', () {
        for (final first in ['05:30', '07:49', '12:44', '12:45', '14:00', '18:05', '23:10']) {
          expect(
            of(Role.hr, _facts(first: first, last: null), theirs).departure,
            isTrue,
            reason: first,
          );
        }
      });

      test('the middle of 08:00 to 17:30 is 12:45: a check at 12:44 is an arrival and one at 12:45 a departure', () {
        final before = _facts(first: '12:44', last: null, hours: day);
        final from = _facts(first: '12:45', last: null, hours: day);

        expect(before.lonelyCheck, CheckSide.arrival);
        expect(from.lonelyCheck, CheckSide.departure);
        // Before it, only the departure; from it, the arrival too.
        expect(of(Role.hr, before, theirs).arrival, isFalse);
        expect(of(Role.hr, before, theirs).departure, isTrue);
        expect(of(Role.hr, from, theirs).arrival, isTrue);
        expect(of(Role.hr, from, theirs).departure, isTrue);
      });

      test('somebody who came in at 14:00 has both', () {
        final set = of(Role.hr, _facts(first: '14:00', last: null, hours: day), theirs);

        expect(set.arrival, isTrue);
        expect(set.departure, isTrue);
      });

      test('an early check is an arrival, and a late one a departure', () {
        expect(_facts(first: '05:30', last: null, hours: day).lonelyCheck, CheckSide.arrival);
        expect(_facts(first: '23:10', last: null, hours: day).lonelyCheck, CheckSide.departure);
      });

      test('a check after midnight, which is still the day\'s, is a departure', () {
        final late = _facts(first: '03:58', last: null, firstNextDay: true, hours: day);

        expect(late.lonelyCheck, CheckSide.departure);
        expect(of(Role.hr, late, theirs).arrival, isTrue);
        expect(of(Role.hr, late, theirs).departure, isTrue);
      });

      test('the middle is the policy\'s own', () {
        const afternoon = PolicyHours(start: '12:00', end: '20:00');

        expect(_facts(first: '15:59', last: null, hours: afternoon).lonelyCheck, CheckSide.arrival);
        expect(_facts(first: '16:00', last: null, hours: afternoon).lonelyCheck, CheckSide.departure);
      });

      test('an overnight policy has its middle after midnight', () {
        const night = PolicyHours(start: '22:00', end: '06:00');

        expect(_facts(first: '23:30', last: null, hours: night).lonelyCheck, CheckSide.arrival);
        expect(
          _facts(first: '01:59', last: null, firstNextDay: true, hours: night).lonelyCheck,
          CheckSide.arrival,
        );
        expect(
          _facts(first: '02:00', last: null, firstNextDay: true, hours: night).lonelyCheck,
          CheckSide.departure,
        );
        expect(
          _facts(first: '05:10', last: null, firstNextDay: true, hours: night).lonelyCheck,
          CheckSide.departure,
        );
      });

      test('without the policy\'s hours the usual 08:00 to 17:30 stand in', () {
        expect(_facts(first: '12:44', last: null).lonelyCheck, CheckSide.arrival);
        expect(_facts(first: '12:45', last: null).lonelyCheck, CheckSide.departure);
      });

      test('a day with two checks or more has both, whatever the hour', () {
        for (final first in ['07:49', '12:45', '18:05']) {
          final set = of(Role.hr, _facts(first: first, last: '19:30'), theirs);

          expect(set.arrival, isTrue, reason: first);
          expect(set.departure, isTrue, reason: first);
          expect(_facts(first: first, last: '19:30').lonelyCheck, isNull, reason: first);
        }
      });

      test('a day with none is not one with a lone check', () {
        expect(_facts(first: null, last: null).lonelyCheck, isNull);
        expect(_facts(hasRow: false).lonelyCheck, isNull);
      });

      test('nobody who may not type a check in is offered one for the day, whatever side the check is on', () {
        expect(of(Role.employee, _facts(first: '18:05', last: null), theirs).isEmpty, isTrue);
        expect(of(Role.hr, _facts(first: '18:05', last: null), mine).isEmpty, isTrue);
        expect(of(Role.hr, _facts(first: '07:49', last: null), mine).isEmpty, isTrue);
      });
    });
  });

  group('the box for a time', () {
    TextEditingValue typed(String text) => const ClockMask().formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(text: text),
    );

    test('shows four digits as an hour and minutes', () {
      expect(typed('0830').text, '08:30');
      expect(typed('1730').text, '17:30');
    });

    test('the colon comes with the third digit and goes with it', () {
      expect(typed('0').text, '0');
      expect(typed('08').text, '08');
      expect(typed('083').text, '08:3');
      // Deleting the third digit of "08:30" leaves "08:3", and the next one "08:".
      expect(typed('08:').text, '08');
    });

    test('keeps nothing but digits, four at most', () {
      expect(typed('a1b2').text, '12');
      expect(typed('08301').text, '08:30');
      expect(typed('').text, '');
    });

    test('keeps the cursor at the end', () {
      final value = typed('0830');
      expect(value.selection, const TextSelection.collapsed(offset: 5));
    });
  });

  group('reading a time', () {
    test('reads an hour and minutes', () {
      expect(parseClock('08:30'), (hour: 8, minute: 30));
      expect(parseClock('23:59'), (hour: 23, minute: 59));
      expect(parseClock('00:00'), (hour: 0, minute: 0));
      expect(parseClock(' 17:30 '), (hour: 17, minute: 30));
    });

    test('refuses what is not a time of the day', () {
      for (final text in ['', '0830', '08:3', '08:60', '24:00', '8-30', 'ab:cd', '08:30:00']) {
        expect(parseClock(text), isNull, reason: '"$text"');
      }
    });

    test('says a time the way the lists do', () {
      expect(clockText(DateTime(2026, 11, 19, 7, 5)), '07:05');
      expect(clockText(DateTime(2026, 11, 19, 17, 30, 40)), '17:30');
    });
  });

  group('which instant a time is', () {
    final day = DateTime(2026, 11, 19);

    test('is that day at that time', () {
      expect(
        clockMoment(day, 17, 30, boundaryHour: 4),
        DateTime(2026, 11, 19, 17, 30),
      );
      expect(
        clockMoment(day, 4, 0, boundaryHour: 4),
        DateTime(2026, 11, 19, 4, 0),
        reason: 'the hour a day starts is the day\'s own',
      );
    });

    test('is the morning after for a time before the hour a day starts', () {
      expect(
        clockMoment(day, 3, 58, boundaryHour: 4),
        DateTime(2026, 11, 20, 3, 58),
      );
      expect(
        clockMoment(day, 0, 0, boundaryHour: 4),
        DateTime(2026, 11, 20),
      );
    });

    test('follows the hour the policy gives', () {
      expect(clockMoment(day, 5, 0, boundaryHour: 6), DateTime(2026, 11, 20, 5, 0));
      expect(clockMoment(day, 5, 0, boundaryHour: 4), DateTime(2026, 11, 19, 5, 0));
      expect(clockIsNextDay(5, boundaryHour: 6), isTrue);
      expect(clockIsNextDay(6, boundaryHour: 6), isFalse);
    });

    test('goes over the end of a month and of a year', () {
      expect(
        clockMoment(DateTime(2026, 11, 30), 2, 0, boundaryHour: 4),
        DateTime(2026, 12, 1, 2, 0),
      );
      expect(
        clockMoment(DateTime(2026, 12, 31), 2, 0, boundaryHour: 4),
        DateTime(2027, 1, 1, 2, 0),
      );
    });

    test('the server files it under the day it was typed for', () {
      // `resolve_work_date`: before the boundary, the day before the instant's own.
      for (final (hour, minute) in [(0, 0), (3, 59), (4, 0), (12, 30), (23, 59)]) {
        final moment = clockMoment(day, hour, minute, boundaryHour: 4);
        final filed = moment.hour < 4
            ? DateTime(moment.year, moment.month, moment.day - 1)
            : DateTime(moment.year, moment.month, moment.day);
        expect(filed, day, reason: '$hour:$minute');
      }
    });
  });

  group('what is refused before it is sent', () {
    final now = DateTime(2026, 11, 26, 9, 30);
    final first = DateTime(2026, 11, 19, 8, 20, 45);
    final latest = DateTime(2026, 11, 19, 17, 30, 10);

    /// `timeProblem` for the work day of the 19th, which starts at [boundaryHour].
    String? problem({
      required bool departure,
      required DateTime moment,
      required DateTime now,
      DateTime? first,
      DateTime? latest,
      int boundaryHour = 4,
    }) => timeProblem(
      departure: departure,
      moment: moment,
      now: now,
      workDate: DateTime(2026, 11, 19),
      boundaryHour: boundaryHour,
      first: first,
      latest: latest,
    );

    test('a time that has not come', () {
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 26, 9, 31),
          now: now,
          first: first,
          latest: latest,
        ),
        'Giờ này chưa tới.',
      );
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 27, 3, 0),
          now: now,
        ),
        'Giờ này chưa tới.',
      );
    });

    test('the minute that is this one is not in the future', () {
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 26, 9, 30),
          now: DateTime(2026, 11, 26, 9, 30, 40),
        ),
        isNull,
      );
    });

    test('an arrival that is not earlier than the first check changes nothing', () {
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 19, 8, 30),
          now: now,
          first: first,
        ),
        'Giờ vào phải trước 08:20.',
      );
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 19, 8, 0),
          now: now,
          first: first,
        ),
        isNull,
      );
    });

    test('a departure that is not later than the last check changes nothing', () {
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 19, 17, 30),
          now: now,
          first: first,
          latest: latest,
        ),
        'Giờ ra phải sau 17:30.',
      );
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 19, 17, 31),
          now: now,
          first: first,
          latest: latest,
        ),
        isNull,
      );
    });

    test('a time at the very moment of the first check is not earlier than it, and one at the very moment of the last check is not later than it', () {
      // The checks above have seconds, which a minute typed in never equals.
      final firstSharp = DateTime(2026, 11, 19, 8, 20);
      final latestSharp = DateTime(2026, 11, 19, 17, 30);
      expect(
        problem(
          departure: false,
          moment: firstSharp,
          now: now,
          first: firstSharp,
        ),
        'Giờ vào phải trước 08:20.',
      );
      expect(
        problem(
          departure: true,
          moment: latestSharp,
          now: now,
          first: first,
          latest: latestSharp,
        ),
        'Giờ ra phải sau 17:30.',
      );
    });

    test('a departure after midnight is later than the last check', () {
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 20, 3, 58),
          now: now,
          first: first,
          latest: latest,
        ),
        isNull,
      );
    });

    test('a departure that is not later than a last check of the morning after is told the room there is: after it, and before the next day starts', () {
      final night = DateTime(2026, 11, 20, 3, 58);

      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 20, 3, 30),
          now: now,
          first: first,
          latest: night,
        ),
        'Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.',
      );
      // The very minute of the last check changes nothing either.
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 20, 3, 58),
          now: now,
          first: first,
          latest: night,
        ),
        'Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.',
      );
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 20, 3, 59),
          now: now,
          first: first,
          latest: night,
        ),
        isNull,
      );
    });

    test('and so is every time typed from the hour the day starts, which is of the day itself: 04:30 and 23:00 get the same sentence', () {
      final night = DateTime(2026, 11, 20, 3, 58);

      // 04:30 typed for the 19th is the 19th at 04:30, and the day ends where the next
      // one starts: the room after a check at 03:58 of the morning after is the two
      // minutes before that.
      for (final hour in [4, 12, 23]) {
        expect(
          problem(
            departure: true,
            moment: DateTime(2026, 11, 19, hour, 30),
            now: now,
            first: first,
            latest: night,
          ),
          'Giờ ra phải sau 03:58 và trước 04:00 sáng hôm sau.',
          reason: '$hour:30',
        );
      }
    });

    test('the numbers are the last check\'s and the hour the policy starts a day at', () {
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 19, 6, 30),
          now: now,
          first: first,
          latest: DateTime(2026, 11, 20, 5, 58),
          boundaryHour: 6,
        ),
        'Giờ ra phải sau 05:58 và trước 06:00 sáng hôm sau.',
      );
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 20, 0, 10),
          now: now,
          first: first,
          latest: DateTime(2026, 11, 20, 1, 5),
          boundaryHour: 5,
        ),
        'Giờ ra phải sau 01:05 và trước 05:00 sáng hôm sau.',
      );
    });

    test('the sentence that stands alone, "trước 04:00 sáng hôm sau", is no longer said', () {
      // Whatever is refused for a last check of the morning after has the lower bound
      // in it: a refusal that named only the upper one is the thing this replaces.
      final night = DateTime(2026, 11, 20, 3, 58);
      for (final moment in [
        DateTime(2026, 11, 19, 4, 30),
        DateTime(2026, 11, 20, 3, 30),
      ]) {
        final said = problem(
          departure: true,
          moment: moment,
          now: now,
          first: first,
          latest: night,
        );
        expect(said, contains('sau 03:58'), reason: '$moment');
        expect(said, isNot(startsWith('Giờ ra phải trước')), reason: '$moment');
      }
    });

    test('a last check of the day itself is told by its hour alone, whatever time is typed', () {
      // 04:30 typed for the 19th, with the last check at 17:30 of the 19th: it is
      // earlier than that, and the sentence is the plain one.
      expect(
        problem(
          departure: true,
          moment: DateTime(2026, 11, 19, 4, 30),
          now: now,
          first: first,
          latest: latest,
        ),
        'Giờ ra phải sau 17:30.',
      );
    });

    test('an arrival that is not earlier than a first check of the morning after says so too', () {
      // A day whose only check is the 03:58 of the morning after.
      final only = DateTime(2026, 11, 20, 3, 58);

      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 20, 3, 59),
          now: now,
          first: only,
        ),
        'Giờ vào phải trước 03:58 sáng hôm sau.',
      );
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 19, 20, 0),
          now: now,
          first: only,
        ),
        isNull,
      );
    });

    test('a day with no checks has nothing to be earlier or later than', () {
      expect(
        problem(
          departure: false,
          moment: DateTime(2026, 11, 19, 8, 0),
          now: now,
        ),
        isNull,
      );
    });

    test('the latest check of a day is its last, or its first when it has one', () {
      expect(latestCheckOf(_facts()), DateTime(2026, 11, 19, 17, 30));
      expect(latestCheckOf(_facts(last: null)), DateTime(2026, 11, 19, 8, 1));
      expect(latestCheckOf(_facts(first: null, last: null)), isNull);
      expect(latestCheckOf(_facts(hasRow: false)), isNull);
    });
  });

  group('what is sent', () {
    final requests = <({String method, String path, Object? body})>[];
    var told = 0;

    DayActions actions({VoidCallback? onChanged}) => DayActions(
      employeeId: 12,
      name: 'Hồ Lê Minh Hoàng',
      onChanged: onChanged ?? () => told++,
    );

    /// A server that answers every request with [answer], and keeps what it was asked.
    void serve(Map<String, dynamic> answer, {int status = 200}) {
      ApiClient.instance.httpClient = MockClient((request) async {
        requests.add((
          method: request.method,
          path: request.url.path.replaceFirst('/api/v1', ''),
          body: request.body.isEmpty ? null : jsonDecode(request.body),
        ));
        return http.Response.bytes(
          utf8.encode(jsonEncode(answer)),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
    }

    /// What `POST /checks/manual` answers when it filed the check under [workDate].
    Map<String, dynamic> filed({String workDate = '2026-11-19'}) => {
      'ok': true,
      'data': {
        'recorded': true,
        'log_id': 990,
        'work_date': workDate,
        'logged_at': '2026-11-19T07:45:00',
        'reclosed': workDate,
      },
    };

    final day = DateTime(2026, 11, 19);
    final moment = DateTime(2026, 11, 19, 7, 45);

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      requests.clear();
      told = 0;
    });
    tearDown(() => ApiClient.instance.httpClient = http.Client());

    test('a check with no reason is filed with no note (D105)', () async {
      serve(filed());

      final error = await submitManualCheck(actions(), day, moment, '');

      expect(error, isNull);
      expect(requests.single.method, 'POST');
      expect(requests.single.path, '/checks/manual');
      // Nothing under "note": not an empty string, and not the name of the button.
      expect(requests.single.body, {
        'employee_id': 12,
        'logged_at': '2026-11-19T07:45:00',
      });
      expect(told, 1);
    });

    test('a reason that was typed is filed as the note', () async {
      serve(filed());

      await submitManualCheck(actions(), day, moment, 'Quen cham cong');

      expect(requests.single.body, {
        'employee_id': 12,
        'logged_at': '2026-11-19T07:45:00',
        'note': 'Quen cham cong',
      });
    });

    test('a check the server absorbs is told as why, and the page is not told', () async {
      serve({
        'ok': true,
        'data': {
          'recorded': false,
          'reason': 'a check already exists within 60 seconds of that time',
        },
      });

      final error = await submitManualCheck(actions(), day, moment, '');

      expect(error, 'Đã có lượt chấm công khác trong vòng 60 giây quanh giờ đó.');
      expect(told, 0);
    });

    test('a check the server filed under another day says so, and the page is told all the same', () async {
      serve(filed(workDate: '2026-11-20'));

      final error = await submitManualCheck(actions(), day, moment, '');

      expect(error, 'Lượt chấm công đã ghi vào ngày 20/11.');
      expect(told, 1);
    });

    test('a refusal of the server is told in words, and the page is not told', () async {
      serve({
        'ok': false,
        'error': 'you cannot record your own attendance',
      }, status: 403);

      final error = await submitManualCheck(actions(), day, moment, '');

      expect(error, 'Bạn không thể tự chấm công cho mình.');
      expect(told, 0);
    });

    test('leave is written for the person and the day, with the reason', () async {
      serve({'ok': true, 'data': <String, dynamic>{}});

      final error = await submitExcuse(actions(), day, 'Di cong tac');

      expect(error, isNull);
      expect(requests.single.method, 'POST');
      expect(requests.single.path, '/timesheets/12/2026-11-19/excuse');
      expect(requests.single.body, {'reason': 'Di cong tac'});
      expect(told, 1);
    });

    test('leave is taken away for the person and the day', () async {
      serve({'ok': true, 'data': <String, dynamic>{}});

      final error = await submitUnexcuse(actions(), day);

      expect(error, isNull);
      expect(requests.single.method, 'DELETE');
      expect(requests.single.path, '/timesheets/12/2026-11-19/excuse');
      expect(told, 1);
    });

    test('a refusal to take leave away is told in words, and the page is not told', () async {
      serve({
        'ok': false,
        'error': 'you cannot alter the excusal on your own day',
      }, status: 403);

      final error = await submitUnexcuse(actions(), day);

      expect(error, 'Bạn không thể sửa phần duyệt trên ngày của chính mình.');
      expect(told, 0);
    });

    test('a fault that is not an answer of the server is reported and told in two words', () async {
      serve({'ok': true, 'data': <String, dynamic>{}});
      final reported = <FlutterErrorDetails>[];
      final handler = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = handler);

      final error = await submitUnexcuse(
        actions(onChanged: () => throw StateError('broken')),
        day,
      );

      expect(error, 'Không làm được.');
      expect(reported.single.exception, isA<StateError>());
    });
  });

  group('a day in a sentence', () {
    test('is the day and the month, each with its zero, and no year', () {
      expect(dayMonthText(DateTime(2026, 11, 19)), '19/11');
      expect(dayMonthText(DateTime(2026, 1, 5)), '05/01');
      expect(dayMonthText(DateTime(2026, 12, 31, 23, 59)), '31/12');
    });
  });

  group('the reason', () {
    test('leave needs one', () {
      expect(reasonProblem('', required: true), 'Nhập lý do.');
      expect(reasonProblem('   ', required: true), 'Nhập lý do.');
      expect(reasonProblem('Đi công tác', required: true), isNull);
    });

    test('a check does not', () {
      expect(reasonProblem('', required: false), isNull);
      expect(reasonProblem('  ', required: false), isNull);
    });

    test('is as long as the column is', () {
      expect(reasonProblem('a' * 255, required: true), isNull);
      expect(reasonProblem('a' * 256, required: true), 'Tối đa 255 ký tự.');
      expect(reasonProblem('${' ' * 10}${'a' * 255}', required: false), isNull);
      // A letter with its marks is one character, as the column counts it.
      expect(reasonProblem('\u1ec7' * 255, required: true), isNull);
    });
  });
}
