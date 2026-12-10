import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';
import 'day_facts.dart';
import 'violations.dart';

/// The colour of an [AzTag] for the colour a day's words carry.
AzTagTone tagToneOf(DayChipTone tone) => switch (tone) {
  DayChipTone.bad => AzTagTone.red,
  DayChipTone.warn => AzTagTone.yellow,
  DayChipTone.ok => AzTagTone.green,
  DayChipTone.neutral => AzTagTone.gray,
};

/// One day of a list of violations: the date and what the day held on the left, the
/// words that make it a violation on the right.
///
/// The line of the employee's own list (S2) and of each person's days in the admin's
/// (S4). 14 either side and 10 above and below, the date at 14 in weight 600 and the
/// times at 12 under it, as board 10 draws the days of a person. Where the days stand
/// in a column of their own beside the list (board 12) the line is 12 in from the side
/// and the chosen one is a rounded strip, so those two are the caller's ([inset] and
/// [radius]).
class ViolationLine extends StatelessWidget {
  const ViolationLine({
    super.key,
    required this.day,
    required this.first,
    required this.selected,
    required this.onTap,
    this.inset = 14,
    this.radius = 0,
  });

  final ViolationDay day;

  /// The first line of its list has no hairline above it.
  final bool first;
  final bool selected;
  final VoidCallback onTap;

  /// The space between the side of the line and its words.
  final double inset;

  /// The corner radius of the line's own colour (the chosen one's).
  final double radius;

  @override
  Widget build(BuildContext context) {
    final times = day.timesLine;
    final tags = day.tags;
    // With no radius the line is drawn exactly as the first version of it was (S2).
    final shape = radius > 0 ? BorderRadius.circular(radius) : null;

    return Semantics(
      button: true,
      selected: selected,
      // The words of the line in one sentence, for a screen reader and for a test
      // that finds a line by what it says.
      label: [day.title, ?times, for (final tag in tags) tag.label].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? AppPalette.accentTint : AppPalette.surface,
        borderRadius: shape,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsets.symmetric(horizontal: inset, vertical: 10),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(day.title, style: AppType.bodyStrong),
                        if (day.facts.isAbsent && times != null)
                          Text(times, style: _timesStyle)
                        else if (day.clocks case final clocks?)
                          ViolationTimes(
                            arrival: clocks.arrival,
                            departure: clocks.departure,
                            style: _timesStyle,
                          ),
                        // A day of shifts: what its shifts add, on a line of its
                        // own, as the web page's calendar puts it under the day's
                        // two ends.
                        if (day.shiftNote case final note?)
                          ShiftNoteLine(note: note, style: _timesStyle),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // The tags are as wide as their words, up to 60 of the line, and
                  // wrap among themselves beyond that (a day that broke two rules on
                  // a narrow phone). A tag is never cut short: "Về sớm 8 giờ 10
                  // phút" with its minutes gone is a different fact.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in tags)
                          AzTag(tag.label, tone: tagToneOf(tag.tone)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The line under the date: 12/16 in the lighter grey, digits aligned.
  static final TextStyle _timesStyle = AppType.caption.copyWith(
    color: AppPalette.ink3,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// The line a day of shifts adds under its times: "Vắng chiều", "Chiều 13:24",
/// "Chiều ?" ([ShiftNote]), in the grey of the times above it. As for those, the tags
/// on the right say what broke a rule.
class ShiftNoteLine extends StatelessWidget {
  const ShiftNoteLine({super.key, required this.note, required this.style});

  final ShiftNote note;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final clock = note.clock;
    // Made smaller only where the room beside the tags is too small for it, as the
    // times above are.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: clock == null
          ? Text(note.text, style: style)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${note.text} ', style: style),
                AzClock(clock.hm, nextDay: clock.nextDay, style: style),
              ],
            ),
    );
  }
}

/// "07:46 → 16:53" under the date, or the arrival alone when the day has no
/// departure (D4).
///
/// The arrow is the app's own ([AzIcons.arrowRight]): the app's font has no arrow,
/// so a glyph came from whatever font the phone fell back on, thinner, lower than the
/// digits and a pixel taller than a line without it. The icon is centred on the line
/// of text and the line is as tall as the text. A time after midnight has the small
/// "+1" of [AzClock].
///
/// The line is made smaller only when the room beside the tags is too small for it,
/// which is so for a day that has a long tag and a time on the next day on the
/// narrowest phone at the largest text size. A row that is too wide for its room
/// would be cut off at the edge instead.
class ViolationTimes extends StatelessWidget {
  const ViolationTimes({
    super.key,
    required this.arrival,
    required this.departure,
    required this.style,
  });

  final DayClock arrival;
  final DayClock? departure;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final out = departure;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AzClock(arrival.hm, nextDay: arrival.nextDay, style: style),
          if (out != null) ...[
            const SizedBox(width: 4),
            AzIcon(
              AzIcons.arrowRight,
              size: 12,
              color: style.color,
              strokeWidth: 1.6,
            ),
            const SizedBox(width: 4),
            AzClock(out.hm, nextDay: out.nextDay, style: style),
          ],
        ],
      ),
    );
  }
}
