import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'check_photo_viewer.dart';
import 'check_text.dart';
import 'day_actions.dart';
import 'day_facts.dart';

/// How the panel of one day is laid out. One per board, because the three differ
/// in what they put where and not only in size.
enum DayDetailStyle {
  /// Under a phone's calendar (board 7): the date, then a row for each check, with
  /// a small photograph and an arrow that says in or out.
  phone,

  /// Beside the calendar on a tablet held sideways (board 13): the date, the two
  /// time tiles, then a row for each check with a larger photograph.
  panel,

  /// Under the calendar on a tablet held upright (board 13 upright): the date, then
  /// the two time tiles side by side, each with the photograph and the place of
  /// its check in it.
  section,
}

/// Whose day a panel is about, when it is not the signed-in person's own: the name
/// that heads it and the group that follows the date. An employee reading their own
/// month has no need of either, and gets the date as the title.
@immutable
class DayPerson {
  const DayPerson({required this.name, this.group});

  final String name;

  /// The name of the work group, as the list says it ("BIM"), or null for a person
  /// with none.
  final String? group;
}

/// What one day opens: its date and status, its arrival and departure, and every
/// check it has, with the photograph, the machine and the position of each.
///
/// The row for the day is the server's verdict and decides the times and the
/// words. The checks are the facts behind it, fetched on their own because the
/// photograph and the place of a check are not on the row. While they are on their
/// way the panel already shows everything the row says.
///
/// The panel is a card by default, as a column beside a list is. A sheet rising from
/// the bottom of a phone is a surface of its own and takes the content bare
/// ([framed] false), with the sheet's padding in place of the card's.
///
/// The photograph of a check can be tapped, to see it large (D108). HR and admin get
/// the buttons that change the day under the checks when they are given [actions]
/// (S5, D104): the employee's own page gives none.
class DayDetail extends StatelessWidget {
  const DayDetail({
    super.key,
    required this.facts,
    required this.checks,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.style,
    this.person,
    this.framed = true,
    this.headed = true,
    this.actions,
  });

  final DayFacts facts;

  /// The day's checks in time order, or null when they have not arrived.
  final List<TimeCheck>? checks;
  final bool loading;

  /// Why the checks could not be fetched, when they could not.
  final String? error;
  final VoidCallback onRetry;
  final DayDetailStyle style;

  /// Set when the day is somebody else's: the panel is then headed by the name, with
  /// the date and the group under it (boards 9 and 11).
  final DayPerson? person;

  /// Whether the panel draws its own card.
  final bool framed;

  /// Whether the panel starts with the date (or the name, and the date under it). The
  /// column that stands beside a person's days (board 12) has it above, in the days
  /// themselves, and so none.
  final bool headed;

  /// What to do for the buttons under the checks, or null for a panel that has none.
  final DayActions? actions;

  bool get _phone => style == DayDetailStyle.phone;

  @override
  Widget build(BuildContext context) {
    final list = checks;
    final roles = _roles(list);
    final changes = actions;
    // The buttons are for the people who may use them, and a panel with none has no gap
    // where they would have been.
    final hasButtons =
        changes != null &&
        !DayActionRules.signedIn().of(facts, changes.employeeId).isEmpty;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _phone ? 10 : 16,
      children: [
        if (headed)
          person != null
              ? _PersonHeading(person: person!, facts: facts)
              : _Heading(facts: facts, large: !_phone),
        // A day with no arrival (an absence, or today before the first check)
        // has no time for either tile. A line with no value is left out (3.2.1),
        // as the phone's panel leaves it out, rather than two empty tiles under
        // the status words (decision D32). A day that has an arrival and no
        // departure yet keeps both: the second tile stays empty, as in board 13.
        if (!_phone && facts.arrival != null) _timePair(list),
        if (error != null)
          _CheckError(message: error!, onRetry: onRetry)
        else if (list == null && loading && facts.hasChecks)
          const _Loading()
        else if (list != null)
          for (var i = 0; i < list.length; i++)
            // The tiles of a tablet held upright already show the arrival (of each
            // shift, on a day of shifts) and the departure, with their
            // photographs, so the rows under them are only the others.
            if (style != DayDetailStyle.section || !roles[i].inTile)
              _CheckRow(
                check: list[i],
                role: roles[i],
                workDate: facts.date,
                style: style,
              ),
        if (hasButtons) DayActionButtons(facts: facts, actions: changes),
      ],
    );
    if (!framed) return body;

    return AzCard(
      padding: _phone
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : const EdgeInsets.all(20),
      child: body,
    );
  }

  /// Whether the check at [i] is the departure of the day: the last of two or
  /// more, on a day that is final. While the day is open the last check may be
  /// lunch, and the page does not call it a departure either.
  bool _isDeparture(List<TimeCheck> list, int i) =>
      facts.departureState == DepartureState.known &&
      list.length > 1 &&
      i == list.length - 1;

  /// What each check of [list] was for the day, read the way the web page's timeline
  /// reads it: the first check is the arrival and the last of a closed day the
  /// departure; on a day of shifts, the check that started each shift is that shift's
  /// arrival (matched by its time to the shift's `arrival_at`), and the last check is
  /// the departure only when the departure is known: a return from lunch with no
  /// check-out after it is the afternoon's arrival and not a departure.
  List<_CheckRole> _roles(List<TimeCheck>? list) {
    if (list == null) return const [];
    return [
      for (var i = 0; i < list.length; i++) _roleOf(list, i),
    ];
  }

  _CheckRole _roleOf(List<TimeCheck> list, int i) {
    if (facts.hasShifts) {
      final shift = facts.shiftStartedAt(list[i].loggedAt);
      if (shift != null) {
        return _CheckRole(
          label: 'Vào ${shiftName(shift)}',
          side: CheckSide.arrival,
          shift: shift,
          // The late shift's arrival is amber, here as in its tile.
          flagged: facts.shiftLine(shift).strong,
        );
      }
    } else if (i == 0) {
      return _CheckRole(
        label: 'Vào',
        side: CheckSide.arrival,
        flagged: facts.flaggedLate,
      );
    }
    if (_isDeparture(list, i)) {
      return _CheckRole(
        label: 'Ra',
        side: CheckSide.departure,
        flagged: facts.flaggedEarly,
      );
    }
    return const _CheckRole(label: 'Lượt chấm công');
  }

  /// The check of [list] that started the shift at [index], or null.
  TimeCheck? _shiftCheck(List<TimeCheck>? list, int index) {
    if (list == null) return null;
    for (final check in list) {
      if (facts.shiftStartedAt(check.loggedAt) == index) return check;
    }
    return null;
  }

  /// "Giờ vào" and "Giờ ra": the two tiles under the date on a tablet. A day of
  /// shifts has three: "Vào ca sáng", "Vào ca chiều" and "Giờ ra". The server gives a
  /// policy exactly those two shifts (the evening is not built, 2026-12-10); a day
  /// with any other number keeps the two tiles rather than name one wrongly.
  Widget _timePair(List<TimeCheck>? list) {
    if (facts.hasShifts && facts.shiftFacts.length == 2) {
      return _shiftTimes(list);
    }
    final section = style == DayDetailStyle.section;
    final size = section ? AzTimeCellSize.large : AzTimeCellSize.compact;

    final state = facts.departureState;
    // A "?" is a departure the day should have and does not: amber when it counts
    // against the person, as on the web page, and plain on a day off.
    final departureText = switch (state) {
      DepartureState.known => facts.departure!.hm,
      DepartureState.unknown => '?',
      _ => null,
    };
    final departureNextDay =
        state == DepartureState.known && facts.departure!.nextDay;

    TimeCheck? atArrival;
    TimeCheck? atDeparture;
    if (list != null && list.isNotEmpty) {
      atArrival = list.first;
      if (_isDeparture(list, list.length - 1)) atDeparture = list.last;
    }

    return AzTimePair(
      gap: section ? 12 : 10,
      first: AzTimeCell(
        label: 'Giờ vào',
        value: facts.arrival?.hm,
        nextDay: facts.arrival?.nextDay ?? false,
        size: size,
        valueColor: facts.flaggedLate ? AppPalette.warn : AppPalette.ink,
        below: section && atArrival != null
            ? _PlaceBlock(check: atArrival, label: 'Vào', workDate: facts.date)
            : null,
      ),
      second: AzTimeCell(
        label: 'Giờ ra',
        value: departureText,
        nextDay: departureNextDay,
        size: size,
        valueColor: (facts.flaggedEarly || facts.flaggedMissing)
            ? AppPalette.warn
            : AppPalette.ink,
        below: section && atDeparture != null
            ? _PlaceBlock(check: atDeparture, label: 'Ra', workDate: facts.date)
            : null,
      ),
    );
  }

  /// The three tiles of a day of shifts: "Vào ca sáng", "Vào ca chiều" and "Giờ ra".
  ///
  /// A shift's tile says its line ([DayFacts.shiftLine]): the arrival, amber when the
  /// shift was started late; "Vắng" in red for a shift of a working day not worked;
  /// "?" in amber for one worked without its arrival check. A shift with nothing to
  /// say yet (the afternoon of a day still open) is left empty, as a departure that
  /// has not come is (3.2.2). Held upright, each tile has the photograph and the place
  /// of its check under the time, the photograph above the place: a third of the
  /// width leaves too little beside a photograph for the name of a machine.
  Widget _shiftTimes(List<TimeCheck>? list) {
    final section = style == DayDetailStyle.section;
    final size = section ? AzTimeCellSize.large : AzTimeCellSize.compact;

    Widget shiftCell(int index) {
      final line = facts.shiftLine(index);
      final check = _shiftCheck(list, index);
      final label = 'Vào ${shiftName(index)}';
      return AzTimeCell(
        label: label,
        value: line.kind == ShiftLineKind.none ? null : line.text,
        nextDay: line.nextDay,
        size: size,
        shrinkToFit: true,
        valueColor: !line.strong
            ? AppPalette.ink
            : (line.kind == ShiftLineKind.absent
                  ? AppPalette.danger
                  : AppPalette.warn),
        below: section && check != null
            ? _PlaceBlock(
                check: check,
                label: label,
                workDate: facts.date,
                stacked: true,
              )
            : null,
      );
    }

    final state = facts.departureState;
    TimeCheck? atDeparture;
    if (list != null && list.isNotEmpty && _isDeparture(list, list.length - 1)) {
      atDeparture = list.last;
    }
    return AzTimePair(
      gap: section ? 12 : 10,
      first: shiftCell(0),
      second: shiftCell(1),
      third: AzTimeCell(
        label: 'Giờ ra',
        value: switch (state) {
          DepartureState.known => facts.departure!.hm,
          DepartureState.unknown => '?',
          _ => null,
        },
        nextDay: state == DepartureState.known && facts.departure!.nextDay,
        size: size,
        shrinkToFit: true,
        valueColor: (facts.flaggedEarly || facts.flaggedMissing)
            ? AppPalette.warn
            : AppPalette.ink,
        below: section && atDeparture != null
            ? _PlaceBlock(
                check: atDeparture,
                label: 'Ra',
                workDate: facts.date,
                stacked: true,
              )
            : null,
      ),
    );
  }
}

/// What one check was for the day: the arrival (of a shift, on a day of shifts), the
/// departure, or neither, with the words a row says it in.
@immutable
class _CheckRole {
  const _CheckRole({
    required this.label,
    this.side,
    this.shift,
    this.flagged = false,
  });

  /// "Vào", "Vào ca sáng", "Vào ca chiều", "Ra" or "Lượt chấm công".
  final String label;

  /// Which end of the day, or of a shift, the check was; null for a check in between.
  final CheckSide? side;

  /// The shift the check started, by its position, on a day of shifts.
  final int? shift;

  /// The time made the day late (this shift late) or early: amber.
  final bool flagged;

  /// The tiles of a tablet held upright show this check already.
  bool get inTile => side != null;
}

/// The date, and the status words to the right of it.
class _Heading extends StatelessWidget {
  const _Heading({required this.facts, required this.large});

  final DayFacts facts;
  final bool large;

  static AzTagTone _tone(DayChipTone tone) => switch (tone) {
    DayChipTone.bad => AzTagTone.red,
    DayChipTone.warn => AzTagTone.yellow,
    DayChipTone.ok => AzTagTone.green,
    DayChipTone.neutral => AzTagTone.gray,
  };

  @override
  Widget build(BuildContext context) {
    final chips = facts.chips;
    final title = Text(
      facts.title,
      style: large ? AppType.detailTitle : AppType.month,
    );
    if (chips.isEmpty) return title;

    // The status words sit at the right of the date when they fit beside it. On a
    // narrow phone, or with a large system text size, they do not, and then they
    // take a line of their own under the date and wrap among themselves. A word is
    // never cut short with "…": "Về sớm 8 giờ 10 phút" with its minutes gone is a
    // different fact (decision D36). Words that wrap line up on the left: the inner
    // Wrap is as wide as its longest line, so `end` would push the shorter line to
    // the right of the longer one (seen on a 360 dp phone with the text at 1.3).
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        title,
        Wrap(
          alignment: WrapAlignment.start,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final chip in chips) AzTag(chip.label, tone: _tone(chip.tone)),
          ],
        ),
      ],
    );
  }
}

/// The head of somebody else's day: their name, then the date and their group on one
/// line (boards 9 and 11), then the status words under them.
///
/// The boards draw no status words here, because the list beside the panel does not
/// either. They are what says why a day is amber or why it is "Nghỉ phép", and the
/// web page's panel has them, so they follow the date line in the same tags as the
/// employee's own panel (decision D21).
class _PersonHeading extends StatelessWidget {
  const _PersonHeading({required this.person, required this.facts});

  final DayPerson person;
  final DayFacts facts;

  @override
  Widget build(BuildContext context) {
    final group = person.group?.trim();
    final sub = group == null || group.isEmpty
        ? facts.title
        : '${facts.title} · Nhóm $group';
    final chips = facts.chips;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(person.name, style: AppType.detailTitle),
        Text(sub, style: AppType.subtitle),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in chips)
                AzTag(chip.label, tone: _Heading._tone(chip.tone)),
            ],
          ),
        ],
      ],
    );
  }
}

/// One check: the photograph, what it is and when, which machine took it and
/// where. The machine and the position are two lines of their own.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.check,
    required this.role,
    required this.workDate,
    required this.style,
  });

  final TimeCheck check;

  /// What the check was for the day: its words ("Vào", "Vào ca chiều", "Ra",
  /// "Lượt chấm công") and whether its time made the day late or early.
  final _CheckRole role;
  final DateTime workDate;
  final DayDetailStyle style;

  String get label => role.label;
  bool get flagged => role.flagged;

  bool get _phone => style == DayDetailStyle.phone;

  @override
  Widget build(BuildContext context) {
    // "Vào 08:06" on a phone, "Vào · 08:06:00" on a tablet: the boards' own
    // wording, and the dot is one they keep.
    final title = _phone
        ? '$label ${check.timeShort}'
        : '$label · ${check.timeWithSeconds}';
    final titleStyle = AppType.bodyStrong.copyWith(
      color: flagged ? AppPalette.warn : AppPalette.ink,
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _phone ? 0 : 2,
      children: [
        // A check on the day after the work date has the small "+1" after its time,
        // as the tiles above have, and no words.
        Text.rich(
          TextSpan(
            text: title,
            children: [
              if (check.isNextDay(workDate)) AzClock.markSpan(titleStyle),
            ],
          ),
          style: titleStyle,
        ),
        _PlaceLines(
          check: check,
          gap: _phone ? 0 : 2,
          style: _phone
              ? AppType.caption.copyWith(color: AppPalette.ink3)
              : AppType.subtitle,
        ),
      ],
    );

    return Row(
      children: [
        _Face(check: check, style: style, label: label, workDate: workDate),
        const SizedBox(width: 12),
        Expanded(child: text),
        if (_phone && role.side != null) ...[
          const SizedBox(width: 8),
          AzIcon(
            role.side == CheckSide.arrival ? AzIcons.logIn : AzIcons.logOut,
            size: 20,
            color: AppPalette.ok,
          ),
        ],
      ],
    );
  }
}

/// The photograph of a check in its rounded square, or the outline of a person
/// when it has none.
///
/// The photograph is the whole frame the camera took, the room behind the person
/// included, when the check kept one, and the face cut out of it when it did not or
/// the frame cannot be read ([_picture], decision D146).
///
/// A ring says the picture is of a face the server recognised: green. A phone's
/// tile has none, as on the board, and a check nobody took a picture of (one HR
/// typed in) has no face to vouch for and so no ring either.
///
/// A tile that has a picture opens it large when it is tapped ([label] and
/// [workDate] say what the check is called over it, D108). One with none is not a
/// button.
class _Face extends StatelessWidget {
  const _Face({
    required this.check,
    required this.style,
    required this.label,
    required this.workDate,
  });

  final TimeCheck check;
  final DayDetailStyle style;

  /// "Vào", "Ra" or "Lượt chấm công".
  final String label;
  final DateTime workDate;

  static const String _semanticLabel = 'Ảnh khuôn mặt lúc chấm công';

  @override
  Widget build(BuildContext context) {
    final (size, radius, background) = switch (style) {
      DayDetailStyle.phone => (44.0, 12.0, AppPalette.fill),
      DayDetailStyle.panel => (64.0, 14.0, AppPalette.fill),
      DayDetailStyle.section => (56.0, 12.0, AppPalette.avatar),
    };
    final ringed = style != DayDetailStyle.phone && check.hasPhoto;

    final tile = AzFaceTile(
      size: size,
      radius: radius,
      background: background,
      ring: ringed ? AppPalette.okRing : null,
      // The phone's outline is 24, a little over half of its 44.
      iconSize: style == DayDetailStyle.phone ? 24 : null,
      semanticLabel: check.hasPhoto ? null : _semanticLabel,
      child: check.hasPhoto ? _picture(size) : null,
    );
    if (!check.hasPhoto) return tile;

    void open() =>
        showCheckPhoto(context, check: check, label: label, workDate: workDate);
    return Semantics(
      button: true,
      image: true,
      label: _semanticLabel,
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: tile,
      ),
    );
  }

  /// The picture of a check that kept one, [size] square. The whole frame first, when
  /// the check has it (`GET /checks/<id>/frame`), then the face cut out of it
  /// (`GET /checks/<id>/photo`): the order of the large picture (D108) and of the web
  /// page's two photos (server commit 17c12ca). A check from before 2026-08-07 kept
  /// only the face. The frame covers the square, as the web page's tile does
  /// (`object-fit: cover`): a phone's upright frame fills it and a kiosk's wide one
  /// shows its middle.
  Widget _picture(double size) {
    final face = AuthImage.check(check.id, size: size, circle: false);
    if (!check.hasFrame) return face;
    return AuthImage(
      url: Api.attendance.checkFrameUrl(check.id),
      size: size,
      circle: false,
      fit: BoxFit.cover,
      fallback: face,
    );
  }
}

/// The photograph and the place of a check, inside a "Giờ vào" tile on a tablet
/// held upright.
class _PlaceBlock extends StatelessWidget {
  const _PlaceBlock({
    required this.check,
    required this.label,
    required this.workDate,
    this.stacked = false,
  });

  final TimeCheck check;

  /// "Vào" for the arrival's tile, "Ra" for the departure's ("Vào ca sáng", "Vào ca
  /// chiều" on a day of shifts).
  final String label;
  final DateTime workDate;

  /// The photograph above the place and not beside it: a tile that is a third of the
  /// panel (a day of shifts) leaves the words too little room beside a photograph.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final face = _Face(
      check: check,
      style: DayDetailStyle.section,
      label: label,
      workDate: workDate,
    );
    final place = _PlaceLines(
      check: check,
      // 13 on 18; the machine is a notch darker and heavier than the page's
      // plain grey, as the board has it.
      style: AppType.dialogSubtitle,
      machineStyle: AppType.dialogSubtitle.copyWith(
        color: AppPalette.ink2,
        fontWeight: FontWeight.w500,
      ),
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [face, place],
      );
    }
    return Row(
      children: [
        face,
        const SizedBox(width: 12),
        Expanded(child: place),
      ],
    );
  }
}

/// The lines under a check's time: the machine, then the position, then how far
/// from the office a check made outside it was, then "Mở bản đồ" when the check has
/// coordinates ([_MapLink]), then (for HR and admin) what was written about the
/// check and who wrote it, each on a line of its own. The labels the web page puts
/// beside the time follow the position: "Ngoài phạm vi" for a check made outside
/// the office, "Không có vị trí" for a phone check sent without a position, and
/// "Vị trí giả" for a mocked position.
class _PlaceLines extends StatelessWidget {
  const _PlaceLines({
    required this.check,
    required this.style,
    this.machineStyle,
    this.gap = 2,
  });

  final TimeCheck check;

  /// The style of both lines. The position is amber when there is none.
  final TextStyle style;

  /// The machine's own style, when it differs from [style].
  final TextStyle? machineStyle;

  /// Between the lines: 2 on a tablet, none on a phone, whose two small lines are
  /// one block of text on the board.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final located = check.hasPlace;
    // Null for a check HR typed in that has no place: no second line at all.
    // Null too for a check tagged "Không có vị trí" below: the amber "Chưa có
    // vị trí" would say the same thing twice.
    final line = check.isNoLocation ? null : check.placeLine;
    final distance = check.distanceLine;
    final tags = [
      if (check.isOutside) 'Ngoài phạm vi',
      if (check.isNoLocation) 'Không có vị trí',
      if (check.hasMockedPosition) 'Vị trí giả',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: [
        Text(check.machineName, style: machineStyle ?? style),
        if (line != null)
          Text(
            line,
            style: style.copyWith(color: located ? null : AppPalette.warn),
          ),
        // Under the coordinates and above the link, the web page's order.
        if (distance != null) Text(distance, style: style),
        // Right under the coordinates, as the web page has it. A kiosk's check
        // prints where the kiosk stands instead of them, and its link opens the
        // coordinates the kiosk sent (decision D147).
        if (check.hasCoordinates) _MapLink(url: check.mapUrl!, style: style),
        if (tags.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final tag in tags)
                AzTag(tag, tone: AzTagTone.red, compact: true),
            ],
          ),
        // What HR wrote, then who entered it: the web page's order for a manual
        // check. Each is a value and not a caption, so it stays a line of its own.
        if (check.noteLine != null) Text(check.noteLine!, style: style),
        if (check.authorLine != null) Text(check.authorLine!, style: style),
      ],
    );
  }
}

/// "Mở bản đồ": opens [url] (Google Maps at a check's coordinates) in another app,
/// the Maps app when the phone has it and the browser when it does not (decision
/// D147). The web page's link of the same words, in its blue (`--accent-ink`, weight
/// 500), underlined as the page's link is.
///
/// A screen reader is told it is a link with that name and that address. The line has
/// 4 above and below it that a finger can land on, because a 16 high line on a phone is
/// a small thing to hit.
///
/// When no app takes the address, "Không mở được bản đồ." stands under the link until
/// it is tried again. It is a line of the panel and not a bar at the foot of the screen,
/// because on a phone the panel is often a sheet, and such a bar is drawn under it.
class _MapLink extends StatefulWidget {
  const _MapLink({required this.url, required this.style});

  final Uri url;

  /// The style of the lines around it, which the link takes in its own colour.
  final TextStyle style;

  static const String label = 'Mở bản đồ';
  static const String failure = 'Không mở được bản đồ.';

  @override
  State<_MapLink> createState() => _MapLinkState();
}

class _MapLinkState extends State<_MapLink> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _open() async {
    // A second tap while the first is still being handed over opens nothing more.
    if (_opening) return;
    _opening = true;
    var opened = false;
    try {
      opened = await launchUrl(
        widget.url,
        mode: LaunchMode.externalApplication,
      );
    } on Exception {
      // Android says that no app takes the address with an exception, not with
      // false, and a platform with no launcher at all throws one too.
      opened = false;
    } finally {
      _opening = false;
      if (mounted) setState(() => _failed = !opened);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = Semantics(
      link: true,
      linkUrl: widget.url,
      label: _MapLink.label,
      excludeSemantics: true,
      onTap: _open,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              _MapLink.label,
              style: widget.style.copyWith(
                color: AppPalette.accentInk,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.underline,
                decorationColor: AppPalette.accentInk,
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        link,
        // Read out as it appears, as a bar's words would be.
        if (_failed)
          Semantics(
            liveRegion: true,
            child: Text(
              _MapLink.failure,
              style: widget.style.copyWith(color: AppPalette.dangerAlert),
            ),
          ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _CheckError extends StatelessWidget {
  const _CheckError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: AppType.body.copyWith(color: AppPalette.ink3),
          ),
        ),
        const SizedBox(width: 8),
        AzActionButton(
          label: 'Thử lại',
          size: AzActionSize.compact,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
