import 'package:flutter/foundation.dart' show immutable;

import '../../api/api.dart';
import '../../theme/app_palette.dart';

// What the employee's month says about one day, decided the way the admin web
// page decides it.
//
// Everything here is a reading of a row the server already judged. The app never
// counts lates, never decides a day was absent and never works out a day's
// credit: `web/admin/app.js` has `dayKind`, `departureOf`, `leaveText` and
// `dayChips`, and this file is the same rules over the same facts, so a day looks
// the same on the phone as it does on the page HR reads. Where the page's rule
// and a board disagree, the page wins.

/// The colour of a chip in the day panel. These are the web page's `chip` classes:
/// `bad` is red, `warn` amber, `ok` green and `neutral` the plain grey one.
enum DayChipTone { bad, warn, ok, neutral }

/// One short status word in the day panel: "Đi trễ 9 phút", "Nghỉ phép".
@immutable
class DayChip {
  const DayChip(this.label, this.tone);

  final String label;
  final DayChipTone tone;

  @override
  bool operator ==(Object other) =>
      other is DayChip && other.label == label && other.tone == tone;

  @override
  int get hashCode => Object.hash(label, tone);

  @override
  String toString() => 'DayChip($label, $tone)';
}

/// Which side of a day a check is: what it was made for.
enum CheckSide { arrival, departure }

/// The folded corner of a day's tile, the web page's: what a check of the day
/// says about itself. One corner per tile; [suspect] wins over [place].
enum CornerMark {
  /// Yellow: a check may have been faked (the app, the device, the position).
  suspect,

  /// Red: a phone check made outside the office, or without a position.
  place,
}

/// What a day's departure is, by the one rule every view of the web page shares
/// (`departureOf` in `app.js`).
enum DepartureState {
  /// The day is not final: today, or a past day the closing job has not reached.
  /// The latest check may be lunch, so nothing is shown as a departure.
  open,

  /// The day is final and has no last check: one check only. Printed as "?".
  unknown,

  /// The day is final and the last check is the departure.
  known,
}

/// A time of day as the page prints it.
///
/// [nextDay] is set when the check fell on the calendar day after the work date:
/// overtime past midnight belongs to the day it started. A bare "00:30" would read
/// as a time before the shift began, so the flag travels with the time, as it does
/// in the web page's `clockHtml` and `clockText`.
@immutable
class DayClock {
  const DayClock(this.hm, {this.nextDay = false});

  /// The time of [moment] on the work date [workDate].
  factory DayClock.of(DateTime moment, DateTime workDate) => DayClock(
    '${_two(moment.hour)}:${_two(moment.minute)}',
    nextDay: dateOnly(moment).isAfter(dateOnly(workDate)),
  );

  /// "08:06".
  final String hm;
  final bool nextDay;

  /// For a sentence that a screen reader reads: "00:30 hôm sau". It is not drawn
  /// anywhere: the page draws [hm] with a small "+1" after it when [nextDay]
  /// ([AzClock], decision D94), and "hôm sau" is what that mark means, said in words
  /// (decision D143). The web page's `clockText` writes the same words in brackets;
  /// read aloud, the brackets add nothing.
  String get text => nextDay ? '$hm hôm sau' : hm;

  @override
  bool operator ==(Object other) =>
      other is DayClock && other.hm == hm && other.nextDay == nextDay;

  @override
  int get hashCode => Object.hash(hm, nextDay);

  @override
  String toString() => 'DayClock($text)';
}

/// One line of text on a calendar tile under the day number.
@immutable
class TileLine {
  const TileLine(this.text, {this.nextDay = false});

  final String text;

  /// Drawn as a small "+1" after the time, the way the web page's tile does.
  final bool nextDay;

  @override
  bool operator ==(Object other) =>
      other is TileLine && other.text == text && other.nextDay == nextDay;

  @override
  int get hashCode => Object.hash(text, nextDay);

  @override
  String toString() => 'TileLine($text${nextDay ? ' +1' : ''})';
}

/// What a shift's line says, by the web page's `shiftLine` (and the workbook's
/// `shift_line`): its arrival, or why it has none.
enum ShiftLineKind {
  /// The shift was started by a check: its time.
  arrival,

  /// A shift of a working day that was not worked: "Vắng".
  absent,

  /// Worked without its own arrival check: "?".
  unchecked,

  /// Nothing to say yet: the day is still open, the shift comes after a departure
  /// that was never recorded, or it is not owed on a day off. "-".
  none,
}

/// One shift of a day as the tile, the list and the panel print it.
@immutable
class ShiftLine {
  const ShiftLine(this.kind, this.text, {this.clock, this.strong = false});

  final ShiftLineKind kind;

  /// "08:24", "Vắng", "?" or "-".
  final String text;

  /// The arrival, for a line that is one.
  final DayClock? clock;

  /// The line broke a rule on a final working day that nobody excused: a late
  /// arrival, a shift not worked, a shift worked without its arrival check. The web
  /// page draws it bold; the app draws it in the colour of the rule.
  final bool strong;

  /// The arrival fell on the calendar day after the work date.
  bool get nextDay => clock?.nextDay ?? false;

  @override
  bool operator ==(Object other) =>
      other is ShiftLine &&
      other.kind == kind &&
      other.text == text &&
      other.clock == clock &&
      other.strong == strong;

  @override
  int get hashCode => Object.hash(kind, text, clock, strong);

  @override
  String toString() => 'ShiftLine($kind, $text${strong ? ', strong' : ''})';
}

/// A calendar date with the time of day dropped, in the device's own zone.
DateTime dateOnly(DateTime moment) =>
    DateTime(moment.year, moment.month, moment.day);

String _two(int value) => value.toString().padLeft(2, '0');

/// "Thứ 5, 19/11": the day as a list names it, with no year (the month is above
/// the list). A Sunday is "Chủ Nhật, 22/11".
String shortDayTitle(DateTime day) =>
    '${LocalTime.weekdayVi(day)}, ${_two(day.day)}/${_two(day.month)}';

/// "9 phút", or "1 giờ 5 phút" from an hour up: `duration` in `app.js`.
String durationText(int minutes) {
  if (minutes < 60) return '$minutes phút';
  return '${minutes ~/ 60} giờ ${minutes % 60} phút';
}

/// One day of the month, with the server's row for it when there is one.
///
/// A day with no row is a day the server has nothing to say about: a weekend, a
/// day to come, a day nobody has closed that has no checks. It has a number and
/// nothing else, except today, which can always be opened.
@immutable
class DayFacts {
  const DayFacts({
    required this.date,
    required this.today,
    this.row,
    this.sheet,
    this.hours,
  });

  /// The day, as a date with no time of day.
  final DateTime date;

  /// Today, as a date with no time of day.
  final DateTime today;

  /// The server's row for the day, from `GET /timesheets`: a judged day, or an
  /// open one with its bare facts.
  final TimesheetDay? row;

  /// What the admin page's grid says about the day, from `GET /reports/monthly`:
  /// its credit and whether it is a day off. Null when that answer is not to hand
  /// (a test, or a day outside the month).
  final SheetDay? sheet;

  /// The hours of the policy that covers the person on this day, from the month's grid
  /// (`GET /reports/monthly`): "08:00" to "17:30". Only the admin's lists have them, for
  /// what a day with a single check is told apart by ([lonelyCheck]). Null when that
  /// answer is not to hand.
  final PolicyHours? hours;

  bool get hasRow => row != null;
  bool get isToday => date == today;

  /// A day nobody is expected on, as the server says. Unknown counts as a working
  /// day: the app does not guess a weekend from the calendar.
  bool get isDayOff => sheet?.dayOff ?? false;

  /// The server scored the day as half a day: the page's "Nửa ngày công".
  bool get isHalfDay => sheet?.isHalfDay ?? false;

  /// A phone check of the day was made outside the group's office, as the
  /// server measured it. Display only, as on the web page: no score changes.
  bool get isOutside => sheet?.outside ?? false;

  /// A phone check of the day was sent without a position.
  bool get isNoLocation => sheet?.noLocation ?? false;

  /// The day carries the web page's red corner: a check outside the office, or
  /// one without a position (`.offsite` in `style.css`).
  bool get hasPlaceMark => isOutside || isNoLocation;

  /// The server's sentence about those checks, one line each ("Chấm công ngoài
  /// phạm vi công ty"); empty when the day has no mark.
  String get locationNote => sheet?.locationNote ?? '';

  /// A check of the day may have been faked, as the server judged it: an app
  /// that is not the store's, a device that fails Google's integrity check, or
  /// a mocked position. Display only: no score changes.
  bool get isSuspect => sheet?.suspect ?? false;

  /// The server's sentences about what made the day [isSuspect], one a line.
  String get suspectNote => sheet?.suspectNote ?? '';

  /// The tile's corner, if any: yellow for a suspect day, which wins over the
  /// red of a check made outside the office or without a position.
  CornerMark? get cornerMark {
    if (isSuspect) return CornerMark.suspect;
    if (hasPlaceMark) return CornerMark.place;
    return null;
  }

  /// The labels a list of the day's people puts under a suspect person's name,
  /// the same as the day panel puts beside the check: one for each sentence of
  /// [suspectNote] in its order ("Ứng dụng không hợp lệ", "Thiết bị không hợp
  /// lệ", "Vị trí giả"), all yellow. A sentence this build does not know adds
  /// nothing, and a suspect day with none it knows says "Nghi gian lận".
  List<DayChip> get suspectChips {
    if (!isSuspect) return const [];
    final chips = <DayChip>[];
    for (final line in suspectNote.split('\n')) {
      final text = line.trim();
      final label = text.startsWith('Ứng dụng')
          ? 'Ứng dụng không hợp lệ'
          : text.startsWith('Thiết bị')
          ? 'Thiết bị không hợp lệ'
          : text.contains('giả vị trí')
          ? 'Vị trí giả'
          : null;
      if (label == null) continue;
      final chip = DayChip(label, DayChipTone.warn);
      if (!chips.contains(chip)) chips.add(chip);
    }
    return chips.isEmpty
        ? const [DayChip('Nghi gian lận', DayChipTone.warn)]
        : chips;
  }

  /// Whether a tap can open it. A day with a row has something to say, and today
  /// can be opened even when it is "Chưa chấm công". Today as a day off with no
  /// row has nothing to say, as on the page, where such a tile is not a button.
  bool get isOpenable => hasRow || (isToday && !isDayOff);

  /// What the checks fetched for this day depend on. A panel that holds the checks of
  /// a day reads them again when this changes, and not when only the object does:
  /// the page builds a new [DayFacts] every time it is asked.
  String get signature =>
      '${row?.checkCount}|${row?.firstCheck}|${row?.lastCheck}|${row?.isFinal}';

  bool get isFinal => row?.isFinal ?? false;
  bool get isExcused => row?.isExcused ?? false;
  bool get isAbsent => row?.status == DayStatus.absent;
  bool get isMissingCheck => row?.status == DayStatus.missingCheck;

  /// The day has checks the app can fetch the photographs and places of.
  bool get hasChecks {
    final r = row;
    return r != null && !isAbsent && r.checkCount > 0;
  }

  /// What the only check of a day is, for a day that has exactly one (decision D111):
  /// its arrival when it was made before the middle of the hours the person's policy
  /// asks for, its departure from the middle on. Null for a day with no check or with
  /// several, where the first is the arrival and the last the departure.
  ///
  /// With one check the server cannot say which side it is (v2 has no direction): the
  /// first check is the arrival and the last the departure, and a day with one has the
  /// same check as both. So the hour decides, the way a person reading the day would:
  /// 07:49 of 08:00 to 17:30 is somebody who arrived, 18:05 is somebody who left having
  /// forgotten to check in. Without the policy's hours, the usual 08:00 to 17:30 are
  /// used, as the form of a time does when it cannot read them. An overnight policy
  /// (22:00 to 06:00) has its middle at 02:00 of the morning after.
  CheckSide? get lonelyCheck {
    final r = row;
    final only = r?.firstCheck;
    if (r == null || only == null || r.checkCount != 1) return null;
    final start = ClockTime.tryParse(hours?.start) ?? const ClockTime(8, 0);
    final end = ClockTime.tryParse(hours?.end) ?? const ClockTime(17, 30);
    final from = start.minutesSinceMidnight;
    var to = end.minutesSinceMidnight;
    if (to <= from) to += 24 * 60;
    final at = only.difference(date).inMinutes;
    return at * 2 < from + to ? CheckSide.arrival : CheckSide.departure;
  }

  /// Which of the tile colours the day gets, or null for a day that is only a
  /// number.
  ///
  /// `dayKind` in `app.js`, with one difference: today with nothing recorded is
  /// `now` here, where the page draws a dashed "ghost" tile that is not one of
  /// the six the boards name. Today stays outlined in blue when it is a day off
  /// too: the outline says "this is today", and on a day off there is nothing
  /// more to say. A day with no row that is not today stays a bare number.
  ///
  /// A shift not worked is half an absence, so it takes the red of one; a shift
  /// worked without its arrival check is a missing check, as a missing departure is,
  /// and takes its dashed amber.
  DayKind? get kind {
    final r = row;
    if (r == null) return isToday ? DayKind.now : null;
    if (!r.isFinal) return isToday ? DayKind.now : DayKind.open;
    if (r.isExcused) return DayKind.leave;
    if (r.status == DayStatus.absent || r.absentShifts > 0) return DayKind.bad;
    if (r.status == DayStatus.missingCheck || r.uncheckedShifts > 0) {
      return DayKind.miss;
    }
    if (r.lateMinutes > 0 || r.earlyMinutes > 0) return DayKind.warn;
    return DayKind.ok;
  }

  // ------------------------------------------------------------------- shifts

  /// The day's shifts as the server read them, or none for a day judged without
  /// shifts.
  List<ShiftFact> get shiftFacts => row?.shifts ?? const [];

  /// The day was read against shifts: the web page's `hasShifts`. A whole day's
  /// absence has nothing to split, and stays one "Vắng".
  bool get hasShifts => shiftFacts.isNotEmpty && !isAbsent;

  /// Shifts of the day not worked, and worked without their arrival check, as the
  /// server counted them.
  int get absentShifts => row?.absentShifts ?? 0;
  int get uncheckedShifts => row?.uncheckedShifts ?? 0;

  /// The line of the shift at [index]: its arrival, "Vắng" for a shift of a working
  /// day not worked, "?" for one worked without its arrival check, "-" for one with
  /// nothing to say yet. The web page's `shiftLine`, word for word.
  ShiftLine shiftLine(int index) {
    final r = row;
    final facts = shiftFacts;
    if (r == null || index < 0 || index >= facts.length) {
      return const ShiftLine(ShiftLineKind.none, '');
    }
    final fact = facts[index];
    final dayOff = r.status == DayStatus.dayOff;
    final counts = r.isFinal && !isExcused && !dayOff;
    final arrival = fact.arrival;
    if (arrival != null) {
      final clock = DayClock.of(arrival, date);
      return ShiftLine(
        ShiftLineKind.arrival,
        clock.hm,
        clock: clock,
        strong: counts && fact.lateMinutes > 0,
      );
    }
    if (r.isFinal && !dayOff && fact.present == false) {
      return ShiftLine(ShiftLineKind.absent, 'Vắng', strong: counts);
    }
    if (r.isFinal && fact.assumed) {
      return ShiftLine(ShiftLineKind.unchecked, '?', strong: counts);
    }
    return const ShiftLine(ShiftLineKind.none, '-');
  }

  /// Every shift's line, in order.
  List<ShiftLine> get shiftLines => [
    for (var i = 0; i < shiftFacts.length; i++) shiftLine(i),
  ];

  /// The shift a check made at [moment] started, by its position in the day, or
  /// null when it started none. Matched to the second, as the web page matches a
  /// shift's `arrival_at` to the day's checks.
  int? shiftStartedAt(DateTime moment) {
    final facts = shiftFacts;
    for (var i = 0; i < facts.length; i++) {
      final arrival = facts[i].arrival;
      if (arrival != null && sameSecond(arrival, moment)) return i;
    }
    return null;
  }

  /// The first check of the day, when there is one.
  DayClock? get arrival {
    final first = row?.firstCheck;
    return first == null ? null : DayClock.of(first, date);
  }

  /// What the departure is, or null when the day has no arrival to depart from
  /// (an absence, or nothing recorded).
  DepartureState? get departureState {
    final r = row;
    if (r == null || r.firstCheck == null) return null;
    if (!r.isFinal) return DepartureState.open;
    if (r.lastCheck == null) return DepartureState.unknown;
    return DepartureState.known;
  }

  /// The departure, only when the day is final and has one.
  DayClock? get departure {
    if (departureState != DepartureState.known) return null;
    return DayClock.of(row!.lastCheck!, date);
  }

  /// The arrival counts as late: `flaggedLate`. An excused day is not late, and a
  /// day that is not final has no verdict at all.
  bool get flaggedLate => isFinal && !isExcused && (row?.lateMinutes ?? 0) > 0;

  /// The departure counts as early: `flaggedEarly`.
  bool get flaggedEarly =>
      isFinal && !isExcused && (row?.earlyMinutes ?? 0) > 0;

  /// The day is a missing check on a working day, which is the violation a "?"
  /// in amber means: `flaggedMissing`.
  bool get flaggedMissing => isFinal && !isExcused && isMissingCheck;

  /// What an excused day is called: a whole day off, or half of one when the
  /// person still checked in (3.2.5). Null when the day is not excused.
  String? get leaveLabel {
    if (!isExcused) return null;
    return isAbsent ? 'Nghỉ phép' : 'Nghỉ phép nửa buổi';
  }

  /// The lines under the number on the tile. An excused day keeps showing what
  /// happened (the times, or "Vắng") and only changes colour.
  ///
  /// The departure is "…" while the day is open, as the board draws today's tile,
  /// and "?" when the day is final and has none.
  ///
  /// A day of shifts has a line for each shift and then the departure, three lines
  /// for a morning and an afternoon: the web page's `tileTimes`. While it is open it
  /// shows the arrivals so far and no departure, as the page does: the latest check
  /// may be lunch.
  List<TileLine> get tileLines {
    if (row == null) return const [];
    if (isAbsent) return const [TileLine('Vắng')];
    if (hasShifts) return _shiftTileLines();
    final arrival = this.arrival;
    final state = departureState;
    if (arrival == null || state == null) return const [];
    return [
      TileLine(arrival.hm, nextDay: arrival.nextDay),
      switch (state) {
        DepartureState.open => const TileLine('…'),
        DepartureState.unknown => const TileLine('?'),
        DepartureState.known => TileLine(
          departure!.hm,
          nextDay: departure!.nextDay,
        ),
      },
    ];
  }

  List<TileLine> _shiftTileLines() {
    final lines = shiftLines;
    var shown = lines.length;
    // A day that is not over drops the shifts it has nothing for yet at the end:
    // the afternoon of a morning still at work is not "-", it has not come.
    if (!isFinal) {
      while (shown > 0 && lines[shown - 1].kind == ShiftLineKind.none) {
        shown--;
      }
    }
    return [
      for (final line in lines.take(shown))
        TileLine(line.text, nextDay: line.nextDay),
      switch (departureState) {
        DepartureState.known => TileLine(
          departure!.hm,
          nextDay: departure!.nextDay,
        ),
        DepartureState.unknown => const TileLine('?'),
        // Open: the latest check may be lunch, so nothing is a departure yet.
        _ => null,
      },
    ].nonNulls.toList();
  }

  /// "Đi trễ 9 phút": red when the server judged the lateness a violation, amber
  /// when it only spent one of the month's allowances. Null when the day has no
  /// lateness to report: not judged yet, absent, on leave, or on time.
  ///
  /// A day on leave is not late, and "Nghỉ phép nửa buổi" says why.
  ///
  /// The day's whole lateness, which on a day of shifts is the sum of its shifts':
  /// the words of a list of violations (`violation_chips` on the server). The day's
  /// own panel says it shift by shift ([lateChips]).
  DayChip? get lateChip {
    final r = row;
    if (r == null || !r.isFinal || isAbsent || isExcused || r.lateMinutes <= 0) {
      return null;
    }
    return DayChip(
      'Đi trễ ${durationText(r.lateMinutes)}',
      r.latePenalty.isViolation ? DayChipTone.bad : DayChipTone.warn,
    );
  }

  /// The lateness as the day's panel says it: shift by shift on a day of shifts,
  /// "Đi trễ ca sáng 10 phút" and "Đi trễ ca chiều 24 phút", every one in the colour
  /// of the day's verdict (the grace and the month's allowance apply to the day's
  /// total, the words say where it was). "Đi trễ 9 phút" on any other day. The web
  /// page's `dayChips`.
  List<DayChip> get lateChips {
    final whole = lateChip;
    if (whole == null) return const [];
    final shifts = shiftFacts;
    final late = [
      for (var i = 0; i < shifts.length; i++)
        if (shifts[i].lateMinutes > 0)
          DayChip(
            'Đi trễ ${shiftName(i)} ${durationText(shifts[i].lateMinutes)}',
            whole.tone,
          ),
    ];
    return late.isEmpty ? [whole] : late;
  }

  /// What each shift of the day broke, in order: "Vắng ca chiều" (red) for a shift
  /// not worked, "Thiếu lượt ca chiều" (amber) for one worked without its arrival
  /// check. Whatever the day was; [shiftChips] is what the day's panel shows of them.
  List<DayChip> get shiftWords {
    final shifts = shiftFacts;
    return [
      for (var i = 0; i < shifts.length; i++)
        if (shifts[i].present == false)
          DayChip('Vắng ${shiftName(i)}', DayChipTone.bad)
        else if (shifts[i].assumed)
          DayChip('Thiếu lượt ${shiftName(i)}', DayChipTone.warn),
    ];
  }

  /// [shiftWords] on a final working day that nobody excused: on a day of leave the
  /// leave says why, and nobody owes a shift on a day off.
  List<DayChip> get shiftChips {
    final r = row;
    if (r == null ||
        !r.isFinal ||
        isAbsent ||
        isExcused ||
        r.status == DayStatus.dayOff) {
      return const [];
    }
    return shiftWords;
  }

  /// "Về sớm 37 phút", on the same terms as [lateChip].
  DayChip? get earlyChip {
    final r = row;
    if (r == null ||
        !r.isFinal ||
        isAbsent ||
        isExcused ||
        r.earlyMinutes <= 0) {
      return null;
    }
    return DayChip(
      'Về sớm ${durationText(r.earlyMinutes)}',
      r.earlyPenalty.isViolation ? DayChipTone.bad : DayChipTone.warn,
    );
  }

  /// "Vắng", red until somebody has excused the day, and then plain.
  DayChip? get absentChip => isAbsent
      ? DayChip('Vắng', isExcused ? DayChipTone.neutral : DayChipTone.bad)
      : null;

  /// "Thiếu giờ ra": a working day with one check and no departure. Amber, as the
  /// page draws it, until somebody has excused the day.
  DayChip? get missingChip {
    final r = row;
    if (r == null || !r.isFinal || !isMissingCheck) return null;
    return DayChip(
      'Thiếu giờ ra',
      isExcused ? DayChipTone.neutral : DayChipTone.warn,
    );
  }

  /// The short status words of the day panel: `dayChips` in `app.js`.
  ///
  /// Three of the page's chips are left out: "Đúng giờ", "Đang trong ca" and
  /// "Chưa chốt". The boards draw no chip for an ordinary day or for today, and
  /// the tile colour already says as much (decision D21). Every other chip is the
  /// page's, "Nửa ngày công" included.
  ///
  /// A day of shifts says its lateness shift by shift ([lateChips]), and after the
  /// early leave what each shift broke ([shiftChips]): "Vắng ca chiều", "Thiếu lượt
  /// ca chiều". "Thiếu giờ ra" stays the word for a departure that was never
  /// recorded, on a day of shifts too (a return from lunch with no check-out after it).
  List<DayChip> get chips {
    final r = row;
    if (r == null) {
      // Not "Chưa chấm công" on a day off: nobody is expected to (the page does not
      // open such a day at all).
      return isToday && !isDayOff
          ? const [DayChip('Chưa chấm công', DayChipTone.neutral)]
          : const [];
    }

    // An excused day is no longer a violation: its facts keep a neutral chip.
    DayChipTone tone(DayChipTone t) => isExcused ? DayChipTone.neutral : t;

    final out = <DayChip>[];
    final absent = absentChip;
    if (absent != null) {
      out.add(absent);
    } else if (r.isFinal) {
      out.addAll(lateChips);
      final early = earlyChip;
      if (early != null) out.add(early);
      // A shift of a working day not worked, or worked without the check that
      // starts it. On a day of leave the leave says why.
      out.addAll(shiftChips);
      // The server scored the day as half a day. The page says so after the
      // lateness and the early leave, and the credit is the server's to give.
      if (isHalfDay) {
        out.add(DayChip('Nửa ngày công', tone(DayChipTone.warn)));
      }
      final missing = missingChip;
      if (missing != null) out.add(missing);
      if (r.status == DayStatus.dayOff) {
        out.add(const DayChip('Ngày nghỉ', DayChipTone.neutral));
      }
      // A single check on a day off: the departure is unknown, but no rule was
      // broken, so the chip is neutral.
      if (!isMissingCheck && departureState == DepartureState.unknown) {
        out.add(const DayChip('Chỉ 1 lượt chấm công', DayChipTone.neutral));
      }
    }
    final leave = leaveLabel;
    if (leave != null) out.add(DayChip(leave, DayChipTone.ok));
    // Last, as on the page: a day can be on time and still have a check made
    // away from the office, or without a position. Which check it was is on
    // its line in the list below.
    if (isOutside) out.add(const DayChip('Ngoài phạm vi', DayChipTone.bad));
    if (isNoLocation) {
      out.add(const DayChip('Không có vị trí', DayChipTone.bad));
    }
    return out;
  }

  /// "Ngày 12: vào 07:37, ra không có": what a screen reader says, and what a test
  /// finds a tile by. The words are the web page's `describeDay`.
  String get semanticLabel => 'Ngày ${date.day}: $description';

  /// The same sentence without the day in front of it, for a row that names whose
  /// day it is in its own words: "vào 07:37, ra không có". The server's sentences
  /// about the day's checks follow, as the page reads them out (`offsiteSpoken` in
  /// `app.js`): what may have been faked first, then where the checks were made,
  /// in the order the page's note under the corner lists them.
  String get description => _description + _notesSpoken;

  /// ", ứng dụng chấm công của người này ..., chấm công ngoài phạm vi công ty",
  /// or nothing.
  String get _notesSpoken {
    final lines = [
      ...suspectNote.split('\n'),
      ...locationNote.split('\n'),
    ].map((line) => line.trim()).where((line) => line.isNotEmpty);
    return lines
        .map((line) => ', ${line[0].toLowerCase()}${line.substring(1)}')
        .join();
  }

  String get _description {
    if (row == null) {
      return isToday ? 'hôm nay, chưa có lượt chấm công' : 'không có dữ liệu';
    }
    final leave = leaveLabel?.toLowerCase();
    if (isAbsent) {
      return 'vắng, không có lượt chấm công${leave == null ? '' : ', $leave'}';
    }
    final arrival = this.arrival;
    if (arrival == null) return 'không có lượt chấm công';

    final StringBuffer text;
    if (hasShifts) {
      // "vào ca sáng 08:24, vào ca chiều 13:24 (trễ), ra 17:33".
      final lines = shiftLines;
      final said = [
        for (var i = 0; i < lines.length; i++)
          switch (lines[i].kind) {
            ShiftLineKind.arrival =>
              'vào ${shiftName(i)} ${lines[i].clock!.text}'
                  '${lines[i].strong ? ' (trễ)' : ''}',
            ShiftLineKind.absent => 'vắng ${shiftName(i)}',
            ShiftLineKind.unchecked => 'thiếu lượt ${shiftName(i)}',
            ShiftLineKind.none => null,
          },
      ].nonNulls;
      text = StringBuffer(said.isEmpty ? 'chưa vào ca' : said.join(', '));
    } else {
      text = StringBuffer('vào ${arrival.text}');
      if (flaggedLate) text.write(' (trễ)');
    }
    switch (departureState ?? DepartureState.open) {
      case DepartureState.open:
        text.write(
          isToday ? ', chưa chấm công ra' : ', ngày chưa chốt, chưa biết giờ ra',
        );
      case DepartureState.unknown:
        text.write(', ra không có');
      case DepartureState.known:
        text.write(', ra ${departure!.text}');
        if (flaggedEarly) text.write(' (về sớm)');
    }
    if (leave != null) text.write(', $leave');
    return text.toString();
  }

  /// "Thứ 5, 19/11/2026": the title of the day panel.
  String get title =>
      '${LocalTime.weekdayVi(date)}, '
      '${_two(date.day)}/${_two(date.month)}/${date.year}';
}
