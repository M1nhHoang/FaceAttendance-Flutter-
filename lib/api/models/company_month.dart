import '../local_time.dart';
import 'enums.dart';
import 'json_read.dart';
import 'shift.dart';
import 'timesheet.dart';

/// What `GET /reports/monthly` says about one person on one day: the cell of the
/// admin page's grid.
///
/// A cell carries everything a `GET /timesheets` row does, and what that row does
/// not: whether the day is a day off for the person, whether it is today, and how the
/// server scored it. That is why the list of a day's people is drawn from these cells
/// and not from the rows: the people the day has no row for are in it too, and the
/// page's grid, which the app has to agree with, is made of the same cells.
///
/// The times arrive as "HH:MM" with a flag for the calendar day after the work date,
/// as the page prints them. [toTimesheetDay] puts them back into dates, so that the
/// reading of a day written for the rows (`DayFacts`) serves the cells as well.
class SheetCell {
  const SheetCell({
    required this.date,
    required this.dayOff,
    required this.isToday,
    required this.credit,
    required this.isFinal,
    required this.excused,
    required this.checkCount,
    required this.lateMinutes,
    required this.earlyMinutes,
    this.status,
    this.firstCheck,
    this.lastCheck,
    this.firstCheckNextDay = false,
    this.lastCheckNextDay = false,
    this.workedMinutes,
    this.latePenalty = Penalty.unknown,
    this.earlyPenalty = Penalty.unknown,
    this.attendancePenalty = Penalty.unknown,
    this.excuseReason,
    this.policyId,
    this.outside = false,
    this.noLocation = false,
    this.locationNote = '',
    this.suspect = false,
    this.suspectNote = '',
    this.shifts,
    this.absentShifts = 0,
    this.uncheckedShifts = 0,
  });

  factory SheetCell.fromJson(Map<String, dynamic> json) {
    final date = LocalTime.parse(json['date']) ?? DateTime(0);
    return SheetCell(
      date: date,
      dayOff: asBool(json['day_off']),
      isToday: asBool(json['is_today']),
      credit: asString(json['text']),
      // Null is the information: no row for the day, nothing is known.
      status: json['status'] == null ? null : DayStatus.parse(json['status']),
      firstCheck: asStringOrNull(json['first_check']),
      lastCheck: asStringOrNull(json['last_check']),
      firstCheckNextDay: asBool(json['first_check_next_day']),
      lastCheckNextDay: asBool(json['last_check_next_day']),
      checkCount: asInt(json['check_count']),
      workedMinutes: asIntOrNull(json['worked_minutes']),
      lateMinutes: asInt(json['late_minutes']),
      earlyMinutes: asInt(json['early_minutes']),
      latePenalty: Penalty.parse(json['late_penalty']),
      earlyPenalty: Penalty.parse(json['early_penalty']),
      attendancePenalty: Penalty.parse(json['attendance_penalty']),
      isFinal: asBool(json['is_final']),
      excused: asBool(json['excused']),
      excuseReason: asStringOrNull(json['excuse_reason']),
      policyId: asIntOrNull(json['policy_id']),
      // Which checks, or null: only whether there are any is kept ([SheetDay]).
      outside: json['outside'] != null,
      noLocation: json['no_location'] != null,
      locationNote: asString(json['location_note']),
      suspect: asBool(json['suspect']),
      suspectNote: asString(json['suspect_note']),
      // A day read against shifts; none of the three on a server from before them.
      shifts: ShiftFact.listFrom(json['shifts'], date),
      absentShifts: asInt(json['absent_shifts']),
      uncheckedShifts: asInt(json['unchecked_shifts']),
    );
  }

  /// The calendar day.
  final DateTime date;

  /// A day nobody is expected on, under the policy that covers the person.
  final bool dayOff;
  final bool isToday;

  /// How the server scored the day: "1", "0.5", "0", "?", or empty when it is not
  /// scored. Read, never worked out.
  final String credit;

  /// Null when the server has no row for the day: a weekend, a day to come, today
  /// before the first check.
  final DayStatus? status;

  /// "08:03", or null.
  final String? firstCheck;
  final String? lastCheck;

  /// The check fell on the calendar day after [date]: overtime past midnight.
  final bool firstCheckNextDay;
  final bool lastCheckNextDay;

  final int checkCount;
  final int? workedMinutes;
  final int lateMinutes;
  final int earlyMinutes;
  final Penalty latePenalty;
  final Penalty earlyPenalty;
  final Penalty attendancePenalty;
  final bool isFinal;

  /// Somebody forgave the day.
  final bool excused;
  final String? excuseReason;

  /// The policy that judged the day, or covers it when it has no verdict yet.
  final int? policyId;

  /// A phone check of the day was made outside the group's office.
  final bool outside;

  /// A phone check of the day was sent without a position.
  final bool noLocation;

  /// The server's sentence about those checks; empty when neither.
  final String locationNote;

  /// A check of the day may have been faked: the app was not the store's, the
  /// device failed Google's integrity check, or the position was mocked. The
  /// calendar's yellow corner.
  final bool suspect;

  /// What made the day [suspect], one sentence a line; empty when it is not.
  final String suspectNote;

  /// Each shift of a day read against shifts, or null (see [TimesheetDay.shifts]).
  final List<ShiftFact>? shifts;

  /// Shifts of the day not worked, and worked without their arrival check.
  final int absentShifts;
  final int uncheckedShifts;

  bool get hasRow => status != null;

  /// What [SheetDay] keeps of the cell: the credit, the day-off flag, the marks
  /// about where the day's phone checks were made, and whether any may have
  /// been faked.
  SheetDay toSheetDay() => SheetDay(
    date: date,
    credit: credit,
    dayOff: dayOff,
    outside: outside,
    noLocation: noLocation,
    locationNote: locationNote,
    suspect: suspect,
    suspectNote: suspectNote,
  );

  /// The cell as the row `GET /timesheets` would have sent for it, or null when the
  /// cell has no row.
  ///
  /// The cell does not say who excused the day, only that somebody did, so
  /// `excusedBy` is 0 for an excused day: no person has that id, and the row's own
  /// reading of an excused day is "there is an id", which is all the app asks.
  TimesheetDay? toTimesheetDay(int employeeId) {
    final status = this.status;
    if (status == null) return null;
    return TimesheetDay(
      employeeId: employeeId,
      workDate: date,
      status: status,
      firstCheck: _moment(firstCheck, firstCheckNextDay),
      lastCheck: _moment(lastCheck, lastCheckNextDay),
      checkCount: checkCount,
      workedMinutes: workedMinutes,
      lateMinutes: lateMinutes,
      earlyMinutes: earlyMinutes,
      latePenalty: latePenalty,
      earlyPenalty: earlyPenalty,
      attendancePenalty: attendancePenalty,
      isFinal: isFinal,
      excusedBy: excused ? 0 : null,
      excuseReason: excuseReason,
      shifts: shifts,
      absentShifts: absentShifts,
      uncheckedShifts: uncheckedShifts,
    );
  }

  /// "08:03" on [date], or on the day after it.
  DateTime? _moment(String? clock, bool nextDay) {
    final time = ClockTime.tryParse(clock);
    if (time == null) return null;
    return time.on(
      DateTime(date.year, date.month, date.day + (nextDay ? 1 : 0)),
    );
  }
}

/// One person's row of the month's grid: who they are and a cell for each day.
class SheetPerson {
  SheetPerson({
    required this.employeeId,
    required this.employeeCode,
    required this.fullName,
    required this.cells,
    this.position,
    this.groupName,
  }) : _byDay = {for (final cell in cells) cell.date.day: cell};

  factory SheetPerson.fromJson(Map<String, dynamic> json) => SheetPerson(
    employeeId: asInt(json['employee_id']),
    employeeCode: asString(json['employee_code']),
    fullName: asString(json['full_name']),
    position: asStringOrNull(json['position']),
    groupName: asStringOrNull(json['group_name']),
    cells: asObjectList(json['cells']).map(SheetCell.fromJson).toList(),
  );

  final int employeeId;
  final String employeeCode;
  final String fullName;
  final String? position;

  /// The work group, as the page names it ("BIM"), or null.
  final String? groupName;

  /// A cell for every day of the month, in order.
  final List<SheetCell> cells;

  final Map<int, SheetCell> _byDay;

  /// The person's cell for [day], or null when it is not in this month.
  SheetCell? cellOn(DateTime day) {
    final cell = _byDay[day.day];
    if (cell == null ||
        cell.date.month != day.month ||
        cell.date.year != day.year) {
      return null;
    }
    return cell;
  }
}

/// The hours a policy asks for: "08:00" to "17:30", or its shifts.
class PolicyHours {
  const PolicyHours({required this.start, required this.end, this.shifts});

  factory PolicyHours.fromJson(Map<String, dynamic> json) => PolicyHours(
    start: asString(json['start_time']),
    end: asString(json['end_time']),
    shifts: ShiftSpan.listFrom(json['shifts']),
  );

  /// The day's start and end. With shifts they are the first shift's start and the
  /// last one's end, so a reader of the day's span still reads the day.
  final String start;
  final String end;

  /// The policy's shifts, or null for one that credits the span of the day.
  final List<ShiftSpan>? shifts;

  /// "08:00 - 17:30", with the plain hyphen the boards' en dash became (3.2.2), or
  /// "08:30 - 12:00, 13:00 - 17:00" for a policy with shifts (the web page's
  /// `hoursOf`).
  String get text {
    final spans = shifts;
    return spans == null ? '$start - $end' : shiftsText(spans);
  }

  @override
  bool operator ==(Object other) =>
      other is PolicyHours &&
      other.start == start &&
      other.end == end &&
      _sameShifts(other.shifts, shifts);

  @override
  int get hashCode =>
      Object.hash(start, end, shifts == null ? null : Object.hashAll(shifts!));

  static bool _sameShifts(List<ShiftSpan>? a, List<ShiftSpan>? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// `GET /reports/monthly` for the whole company: the grid the admin page draws, one
/// row for each person and one cell for each day.
///
/// The people are everybody who works there now and anybody who has a closed day in
/// the month, in the order the page lists them (group, then name). The server decides
/// all of it; this keeps what the by-day list and its detail read.
class CompanyMonth {
  const CompanyMonth({
    required this.month,
    required this.today,
    required this.people,
    required this.hours,
  });

  factory CompanyMonth.fromJson(Map<String, dynamic> json) {
    final year = asInt(json['year']);
    final month = asInt(json['month']);
    final policies = asObject(json['policies']);
    // The business day, from the server's own clock: the page's "today". An answer
    // without it (the server always sends it) is read as the phone's date, so that
    // the page still has a today and no day is taken for one to come.
    final sent = LocalTime.parse(json['today']);
    final now = DateTime.now();
    return CompanyMonth(
      month: DateTime(year, month),
      today: sent == null
          ? DateTime(now.year, now.month, now.day)
          : DateTime(sent.year, sent.month, sent.day),
      people: asObjectList(json['rows']).map(SheetPerson.fromJson).toList(),
      hours: {
        for (final entry in policies.entries)
          if (int.tryParse(entry.key) != null && entry.value is Map)
            int.parse(entry.key): PolicyHours.fromJson(
              (entry.value as Map).cast<String, dynamic>(),
            ),
      },
    );
  }

  /// The first day of the month.
  final DateTime month;

  /// The business day, as the server counts it: before the policy's day boundary a
  /// check still belongs to the day before.
  final DateTime today;
  final List<SheetPerson> people;

  /// The hours of each policy the month's cells refer to, by policy id.
  final Map<int, PolicyHours> hours;

  /// The number of days in the month.
  int get daysInMonth => DateTime(month.year, month.month + 1, 0).day;
}
