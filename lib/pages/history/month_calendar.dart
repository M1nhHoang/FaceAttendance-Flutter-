import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'day_facts.dart';

/// The three sizes the month is drawn at, one per board: a phone (board 7, 390
/// wide), a tablet held sideways (board 13, 1194) and one held upright (board 13
/// upright, 834). The numbers are the boards' own, read off their markup.
enum CalendarScale {
  /// Centred text on a 50 tall tile, 4 between tiles.
  phone,

  /// Left-aligned text on a 70 tall tile, 6 between tiles.
  wide,

  /// Left-aligned text on a 76 tall tile, 6 between tiles.
  tall;

  bool get centered => this == phone;

  /// Between two tiles, across and down.
  double get gap => this == phone ? 4 : 6;

  /// Inside the white card that holds the weekdays and the tiles.
  double get cardPadding => this == phone ? 12 : 16;

  /// The least a tile is tall. A tile grows with the text size the person chose
  /// rather than cutting its last line off.
  double get tileHeight => switch (this) {
    CalendarScale.phone => 50,
    CalendarScale.wide => 70,
    CalendarScale.tall => 76,
  };

  double get radius => this == phone ? 10 : 12;

  /// Between the number and the times, and between the two times.
  double get lineGap => this == phone ? 1 : 2;

  /// The board's padding, plus the 1 of border the board's `box-sizing` counts
  /// inside it and Flutter's border does not.
  EdgeInsets get tilePadding => switch (this) {
    CalendarScale.phone => const EdgeInsets.fromLTRB(1, 5, 1, 1),
    CalendarScale.wide => const EdgeInsets.fromLTRB(9, 7, 9, 7),
    CalendarScale.tall => const EdgeInsets.fromLTRB(11, 9, 11, 9),
  };

  TextStyle get number => switch (this) {
    CalendarScale.phone => AppType.dayNumberPhone,
    CalendarScale.wide => AppType.dayNumberWide,
    CalendarScale.tall => AppType.dayNumberTall,
  };

  TextStyle get time => switch (this) {
    CalendarScale.phone => AppType.dayTimePhone,
    CalendarScale.wide => AppType.dayTimeWide,
    CalendarScale.tall => AppType.dayTimeTall,
  };

  /// The number of a day with nothing in it.
  TextStyle get quiet => switch (this) {
    CalendarScale.phone => AppType.dayQuietPhone,
    CalendarScale.wide => AppType.dayQuietWide,
    CalendarScale.tall => AppType.dayQuietTall,
  };

  /// The three boxes above the calendar are 8 apart on a phone, 10 on a tablet.
  double get statGap => this == phone ? 8 : 10;
}

/// A month laid out as a calendar, Monday first: the weekdays, then a tile for
/// every day, in weeks.
///
/// A day the server has a row for is a tile in one of the colours of
/// [DayKind], with its times. A day it has nothing for is a bare number, grey, and
/// does nothing when tapped. Today with nothing recorded is a tile too, outlined in
/// blue, because it can always be opened.
///
/// The widget does not know what a day means. [DayFacts] decides the colour and
/// the words from the server's row, and this draws them.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.days,
    required this.scale,
    required this.selected,
    required this.onSelect,
  });

  /// Every day of the month, in order. Never empty.
  final List<DayFacts> days;
  final CalendarScale scale;

  /// The day with the blue ring round it, or null.
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  static const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    // Monday is the first column: `DateTime.weekday` is 1 for Monday, so the days
    // before the 1st are its weekday less one.
    final lead = days.first.date.weekday - DateTime.monday;

    return AzCard(
      padding: EdgeInsets.all(scale.cardPadding),
      // A LayoutBuilder here, outside the rows: a week is an IntrinsicHeight, which
      // cannot ask one for its height.
      child: LayoutBuilder(
        builder: (context, constraints) {
          // A tablet held sideways beside the rail on a 600 tall window (the HR
          // tablet) has tiles about 52 wide. The board's 8 either side of a time
          // leaves it no room, so the tile gives some of its padding back.
          final tileWidth = (constraints.maxWidth - 6 * scale.gap) / 7;
          final tight = !scale.centered && tileWidth < 60;

          final cells = <Widget?>[
            for (var i = 0; i < lead; i++) null,
            for (final facts in days)
              _DayCell(
                // `day-3` is the 3rd, whatever the month: what a test finds a
                // tile by without reading its colours back off the screen.
                key: ValueKey('day-${facts.date.day}'),
                facts: facts,
                scale: scale,
                tight: tight,
                selected: selected != null && facts.date == selected,
                onTap: facts.isOpenable ? () => onSelect(facts.date) : null,
              ),
          ];
          while (cells.length % 7 != 0) {
            cells.add(null);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _row(
                gap: scale.gap,
                cells: [
                  for (final name in _weekdays)
                    Padding(
                      padding: EdgeInsets.only(left: scale.centered ? 0 : 8),
                      child: Text(
                        name,
                        textAlign: scale.centered
                            ? TextAlign.center
                            : TextAlign.left,
                        style: AppType.weekday,
                      ),
                    ),
                ],
                stretch: false,
              ),
              const SizedBox(height: 6),
              for (var start = 0; start < cells.length; start += 7) ...[
                if (start > 0) SizedBox(height: scale.gap),
                _row(gap: scale.gap, cells: cells.sublist(start, start + 7)),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Seven columns of equal width. The tiles of one week are as tall as the
  /// tallest of them, so a larger text size does not leave a week ragged.
  static Widget _row({
    required double gap,
    required List<Widget?> cells,
    bool stretch = true,
  }) {
    final row = Row(
      crossAxisAlignment: stretch
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: cells[i] ?? const SizedBox.shrink()),
        ],
      ],
    );
    return stretch ? IntrinsicHeight(child: row) : row;
  }
}

/// One day of the grid: a tile when it has something to say, a number when not.
class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.facts,
    required this.scale,
    required this.tight,
    required this.selected,
    required this.onTap,
  });

  final DayFacts facts;
  final CalendarScale scale;

  /// The tile is narrower than the board's, so its side padding is smaller.
  final bool tight;
  final bool selected;
  final VoidCallback? onTap;

  EdgeInsets get _padding =>
      tight ? scale.tilePadding.copyWith(left: 5, right: 5) : scale.tilePadding;

  /// A day with nothing in it has no border, so it does not take the 1 that a
  /// coloured tile's padding includes for its border: the number sits 1 higher and
  /// 1 further left than the same number on a tile. The boards: 4 above on a phone,
  /// 6 above and 8 beside on a tablet held sideways, 8 and 10 held upright.
  EdgeInsets get _barePadding => EdgeInsets.fromLTRB(
    math.max(0, _padding.left - 1),
    math.max(0, _padding.top - 1),
    _padding.right,
    _padding.bottom,
  );

  @override
  Widget build(BuildContext context) {
    final kind = facts.kind;
    if (kind == null) {
      return Container(
        constraints: BoxConstraints(minHeight: scale.tileHeight),
        padding: _barePadding,
        alignment: scale.centered ? Alignment.topCenter : Alignment.topLeft,
        child: Text('${facts.date.day}', style: scale.quiet),
      );
    }

    final colors = kind.colors;
    final radius = BorderRadius.circular(scale.radius);
    final lines = facts.tileLines;
    // The page makes a "Vắng" tile semi-bold (`.tile.bad`); the boards draw no
    // such tile, so the page's weight is used.
    final timeStyle = scale.time.copyWith(
      color: colors.ink,
      fontWeight: kind == DayKind.bad ? FontWeight.w600 : null,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: facts.semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        // The ring is a 2 pixel shadow with no blur and none of its own colour
        // showing: it is the web page's `box-shadow: 0 0 0 2px`, and it takes no
        // room, so a selected tile does not move its neighbours.
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: AppPalette.accent,
                    spreadRadius: 2,
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.fill,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: colors.dashed
                ? BorderSide.none
                : BorderSide(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            // The web page's folded corner: red (`.tile.offsite`) when a phone
            // check of the day was made outside the office or without a
            // position, yellow when a check may have been faked, which wins.
            // Drawn over the tile, it takes no room from the times; the tile's
            // rounded corner trims its tip. What it means is said in the day's
            // panel and read out with the tile.
            child: CustomPaint(
              foregroundPainter: switch (facts.cornerMark) {
                CornerMark.suspect => const _CornerMark(_CornerMark.suspect),
                CornerMark.place => const _CornerMark(_CornerMark.place),
                null => null,
              },
              child: CustomPaint(
                foregroundPainter: colors.dashed
                    ? _DashedBorder(color: colors.border, radius: scale.radius)
                    : null,
                child: Container(
                constraints: BoxConstraints(minHeight: scale.tileHeight),
                padding: _padding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: scale.centered
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  spacing: scale.lineGap,
                  children: [
                    Text(
                      '${facts.date.day}',
                      style: scale.number.copyWith(color: colors.ink),
                    ),
                    for (final line in lines)
                      _TileLine(
                        line: line,
                        style: timeStyle,
                        // A phone's tile has 1 of side padding, which is the
                        // border's own, so a time made smaller to fit would touch
                        // the edge. The time gets room of its own: at a normal text
                        // size it is far narrower than the tile and does not move.
                        margin: scale.centered
                            ? _phoneTimeMargin
                            : EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The corner of a tile: a triangle 12 on a side in the top right, the web
/// page's `.tile.offsite::after`. Red ([place], `--tile-offsite`) for a phone
/// check made outside the office or without a position; yellow ([suspect]) for
/// a check that may have been faked.
class _CornerMark extends CustomPainter {
  const _CornerMark(this.color);

  static const Color place = AppPalette.dangerAlert;
  static const Color suspect = AppPalette.warnLine;

  static const double side = 12;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width - side, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, side)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_CornerMark old) => old.color != color;
}

/// A time on a tile, with the small "+1" the web page puts after one that fell on
/// the next calendar day.
///
/// A time that is wider than its tile is made smaller to fit and never cut off: a
/// "07:5" is a wrong time, and a tile is only as wide as seven of them across a
/// phone allow, so a large system text size would otherwise clip every one.
class _TileLine extends StatelessWidget {
  const _TileLine({
    required this.line,
    required this.style,
    this.margin = EdgeInsets.zero,
  });

  final TileLine line;
  final TextStyle style;

  /// Kept clear on each side of the time, inside the room it may be scaled to.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: line.text,
            children: [
              if (line.nextDay)
                TextSpan(
                  text: '+1',
                  style: TextStyle(fontSize: (style.fontSize ?? 12) * 0.75),
                ),
            ],
          ),
          maxLines: 1,
          softWrap: false,
          style: style,
        ),
      ),
    );
  }
}

/// The room kept on each side of a time on a phone's tile. 3 and the tile's own 1
/// leave a time that has been made smaller to fit 4 from the edge of the tile, 3
/// from its border.
const EdgeInsets _phoneTimeMargin = EdgeInsets.symmetric(horizontal: 3);

/// A rounded rectangle drawn in dashes, which is how a day with a missing check
/// is outlined. Flutter has no dashed border, so the outline is walked along and
/// stroked in pieces: 3 on and 3 off, as a browser draws a one pixel dashed line.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const double _dash = 3;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    // Half a pixel in, so the 1 pixel stroke lies inside the tile like a CSS
    // border does.
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(0.5);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in (Path()..addRRect(outline)).computeMetrics()) {
      var at = 0.0;
      while (at < metric.length) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + _dash, metric.length)),
          paint,
        );
        at += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

/// How a count above the calendar is coloured: plain, amber when the allowance is
/// all spent, red when it is passed or one of the days was a violation.
enum StatTone { plain, amber, red }

/// The colour of "Đi trễ" or "Về sớm" for the month: `countTone` in `app.js`, the
/// page's own rule, so the two show the same.
///
/// Red when any of the days was a violation, or there are more than the allowance
/// (one day far beyond the grace window is a violation however few came before it);
/// amber when the count has reached the allowance exactly; plain otherwise, and
/// plain when no policy gives an allowance to compare with.
StatTone countTone(int count, int? quota, int violations) {
  if (violations > 0 || (quota != null && count > quota)) return StatTone.red;
  if (quota != null && count == quota) return StatTone.amber;
  return StatTone.plain;
}

/// The three boxes above the calendar: "0/3 Đi trễ đã dùng", "0/2 Về sớm đã
/// dùng", "3 Vi phạm".
///
/// The numbers are the admin page's. "Đi trễ" and "Về sớm" are what that page shows
/// for a person's month: every late (or early) day the server judged, over the
/// month's allowance, and coloured by [countTone]. Both come from
/// `GET /reports/monthly` ([MonthSheet]). The violations are the server's own count
/// from `GET /timesheets/allowances`, the same days the page totals as absent,
/// missing a check, and late or early past the allowance. The app adds nothing up,
/// and the violations are red once there is one, as on the board (decision D33).
class AllowanceStats extends StatelessWidget {
  const AllowanceStats({
    super.key,
    required this.sheet,
    required this.violations,
    required this.gap,
  });

  final MonthSheet sheet;
  final int violations;

  /// 8 between the boxes on a phone, 10 on a tablet.
  final double gap;

  /// "3/3", or "3" when no policy gives the month an allowance.
  static String _count(int count, int? quota) =>
      quota == null ? '$count' : '$count/$quota';

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatBox(
              value: _count(sheet.lateCount, sheet.lateQuota),
              label: 'Đi trễ đã dùng',
              tone: countTone(
                sheet.lateCount,
                sheet.lateQuota,
                sheet.lateViolations,
              ),
            ),
          ),
          SizedBox(width: gap),
          Expanded(
            child: _StatBox(
              value: _count(sheet.earlyCount, sheet.earlyQuota),
              label: 'Về sớm đã dùng',
              tone: countTone(
                sheet.earlyCount,
                sheet.earlyQuota,
                sheet.earlyViolations,
              ),
            ),
          ),
          SizedBox(width: gap),
          Expanded(
            child: _StatBox(
              value: '$violations',
              label: 'Vi phạm',
              tone: violations > 0 ? StatTone.red : StatTone.plain,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.value,
    required this.label,
    this.tone = StatTone.plain,
  });

  final String value;
  final String label;
  final StatTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppType.statValue.copyWith(
              color: switch (tone) {
                StatTone.plain => AppPalette.ink,
                StatTone.amber => AppPalette.warn,
                StatTone.red => AppPalette.danger,
              },
            ),
          ),
          Text(label, style: AppType.statLabel),
        ],
      ),
    );
  }
}
