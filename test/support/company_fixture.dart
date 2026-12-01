/// The answer of `GET /reports/monthly?employee_id=all` in the shape the server sends
/// it (`services/monthly_sheet.py`), for the tests of the admin's day list.
///
/// The month is November 2026 and "today" is Monday the 23rd, as in the test
/// database. [samplePeople] is five people with every kind of day the list tells
/// apart; the builders are public so that a test can lay its own day over a cell.
library;

/// A cell for a day with nothing in it: no row, and a day off at the weekend.
Map<String, dynamic> blankCell(
  int day, {
  int year = 2026,
  int month = 11,
  int policy = 3,
  DateTime? today,
}) {
  final date = DateTime(year, month, day);
  final now = today ?? DateTime(2026, 11, 23);
  return {
    'day': day,
    'date':
        '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
    'text': '',
    'value': null,
    'day_off': date.weekday >= DateTime.saturday,
    'is_today': date == now,
    'status': null,
    'first_check': null,
    'last_check': null,
    'first_check_next_day': false,
    'last_check_next_day': false,
    'check_count': 0,
    'worked_minutes': null,
    'late_minutes': 0,
    'early_minutes': 0,
    'late_penalty': null,
    'early_penalty': null,
    'attendance_penalty': null,
    'is_final': false,
    'excused': false,
    'excuse_reason': null,
    'policy_id': policy,
  };
}

/// The cells of one person for a whole month, with [days] laid over the blank ones.
List<Map<String, dynamic>> cellsOf(
  Map<int, Map<String, dynamic>> days, {
  int year = 2026,
  int month = 11,
}) => [
  for (var d = 1; d <= DateTime(year, month + 1, 0).day; d++)
    {...blankCell(d, year: year, month: month), ...?days[d]},
];

/// One person's row of the grid.
Map<String, dynamic> personJson(
  int id,
  String name,
  String group, {
  Map<int, Map<String, dynamic>> days = const {},
  int year = 2026,
  int month = 11,
}) => {
  'employee_id': id,
  'employee_code': 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'position': 'IT',
  'team': group,
  'group_id': 1,
  'group_name': group,
  'cells': cellsOf(days, year: year, month: month),
};

/// A day somebody is still working: not final, with an arrival and maybe a second
/// check that is lunch and not a departure.
Map<String, dynamic> openDay(String first, {String? last}) => {
  'status': last == null ? 'missing_check' : 'present',
  'first_check': first,
  'last_check': last,
  'check_count': last == null ? 1 : 2,
  'is_final': false,
};

/// A day the closing job has judged.
Map<String, dynamic> finalDay(
  String? first,
  String? last, {
  String status = 'present',
  int late = 0,
  int early = 0,
  String latePenalty = 'none',
  String earlyPenalty = 'none',
  String attendance = 'none',
  bool excused = false,
  String credit = '1',
}) => {
  'status': status,
  'first_check': first,
  'last_check': last,
  'check_count': first == null ? 0 : (last == null ? 1 : 2),
  'late_minutes': late,
  'early_minutes': early,
  'late_penalty': latePenalty,
  'early_penalty': earlyPenalty,
  'attendance_penalty': attendance,
  'is_final': true,
  'excused': excused,
  'text': credit,
};

/// The policy every cell refers to: 08:00 to 17:30.
const samplePolicies = {
  '3': {'id': 3, 'start_time': '08:00', 'end_time': '17:30'},
};

/// Five people, in the order the server lists them (group, then name), with:
///
/// * today (the 23rd): three have arrived and are not over (one with a lunch check),
///   two have not checked in;
/// * the 19th: one late within the allowance, one left early past it, one on leave,
///   one with no departure, one absent;
/// * the 21st, a Saturday: the person on leave worked half a day.
List<Map<String, dynamic>> samplePeople() => [
  // AZ
  personJson(
    2,
    'Hồ Lê Minh Hoàng',
    'AZ',
    days: {
      23: openDay('08:09', last: '12:05'),
      19: finalDay('08:09', '17:35', late: 9, latePenalty: 'quota'),
    },
  ),
  personJson(
    1,
    'Trần Quang Dương',
    'AZ',
    days: {
      19: finalDay('07:46', '16:53', early: 37, earlyPenalty: 'violation'),
    },
  ),
  // BIM
  personJson(
    6,
    'Châu Đoàn Anh Thư',
    'BIM',
    days: {
      23: openDay('07:49'),
      // Excused, and nothing recorded: a whole day of leave.
      19: finalDay(null, null, status: 'absent', excused: true, credit: '0'),
      // A Saturday somebody worked.
      21: finalDay('08:30', '12:00'),
    },
  ),
  personJson(
    12,
    'Võ Ngọc Đức',
    'BIM',
    days: {
      23: openDay('07:38'),
      19: finalDay(
        '08:01',
        null,
        status: 'missing_check',
        attendance: 'violation',
        credit: '?',
      ),
    },
  ),
  // Hành chính
  personJson(
    4,
    'Nguyễn Ngọc Kỳ Duyên',
    'Hành chính',
    days: {
      19: finalDay(
        null,
        null,
        status: 'absent',
        attendance: 'violation',
        credit: '0',
      ),
    },
  ),
];

/// The whole answer for [month] of [year]. The people default to [samplePeople],
/// which are for November 2026; for another month pass people built for it.
Map<String, dynamic> companyJson({
  List<Map<String, dynamic>>? people,
  Map<String, dynamic>? policies,
  int year = 2026,
  int month = 11,
  String today = '2026-11-23',
}) => {
  'year': year,
  'month': month,
  'today': today,
  'rows': people ?? samplePeople(),
  'policies': policies ?? samplePolicies,
};
