import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A time of day, with the small "+1" that a time on the next calendar day carries
/// ("03:58" for a check made on the morning after the work date).
///
/// The "+1" is a value and not a caption: it is a small part of its own at the top
/// right of the time, as the web page's `<sup>+1</sup>` is, and no words are added
/// to the time. The time keeps the size and the place it has without the mark.
///
/// By default the mark takes a little room of its own, after the time. [hang] puts
/// it outside the time's own box instead, to the right of the last digit, which takes
/// no room: a column of times that stop at the same edge (the admin's list) stays
/// level whether or not one of them has the mark, and a time is never made smaller
/// to make room for it.
class AzClock extends StatelessWidget {
  const AzClock(
    this.time, {
    super.key,
    this.nextDay = false,
    required this.style,
    this.hang = false,
    this.room,
  });

  /// "03:58".
  final String time;

  /// The check fell on the calendar day after the work date.
  final bool nextDay;

  /// The style of the time. The mark is drawn in the same face and colour.
  final TextStyle style;

  /// Lay the mark outside the time's box, to its right, and leave the time's width
  /// as it is.
  final bool hang;

  /// With [hang]: how much room there is to the right of the time for the mark to
  /// hang into (the padding of the line the time is in). The mark grows with the
  /// system's text size, as the text does, until a "+1" would be wider than this room
  /// leaves it; then it stays as large as fits. Without it the mark would be cut off
  /// by whatever clips the line, at 1.6 times the text size and over, where a "+1"
  /// that scaled with the text is 18 wide and the padding of a line is 14. Null: no
  /// limit.
  final double? room;

  /// The mark is 0.65 of the time and never under 9: smaller than that is not
  /// legible.
  static const double markScale = 0.65;
  static const double minMarkSize = 9;

  // How wide a "+1" is as a multiple of its font size (Inter, tabular figures, the
  // weights of a time: 1.21 as measured), with a little to spare; and the space that
  // is kept clear between a hung mark and the edge of its room.
  static const double _widthPerSize = 1.25;
  static const double _clearance = 1.5;

  // The face is Inter. Its ascent, descent and cap height as fractions of the font
  // size, which place the mark's top where the time's digits start.
  static const double _ascent = 0.96875;
  static const double _descent = 0.2412;
  static const double _capHeight = 0.7275;

  /// How far below the top of its line the digits of a text of [size] and
  /// line-height factor [height] begin.
  static double _digitTop(double size, double? height) {
    final content = (_ascent + _descent) * size;
    final line = height == null ? content : height * size;
    return (line - content) / 2 + (_ascent - _capHeight) * size;
  }

  /// The size of the mark for a time in [style].
  static double _markSize(TextStyle style) =>
      math.max(minMarkSize, (style.fontSize ?? 14) * markScale);

  /// The style of the mark: the time's face, weight and colour, at the mark's size,
  /// and a line as high as the size so that nothing is added above or below it.
  static TextStyle _markStyle(TextStyle style) =>
      style.copyWith(fontSize: _markSize(style), height: 1);

  /// The size the mark is drawn at, in logical pixels: its size scaled with the
  /// system's text size, as the text is, and, where it hangs into a [room] too small
  /// for that, the largest size that fits (never under its size at the usual text
  /// size).
  double _drawnMarkSize(TextScaler scaler, TextStyle style) {
    final scaled = scaler.scale(_markSize(style));
    final room = this.room;
    if (!hang || room == null) return scaled;
    final fits = (room - _clearance) / _widthPerSize;
    return math.max(_markSize(style), math.min(scaled, fits));
  }

  /// How far the bottom of the mark's box has to be above the baseline of the time it
  /// follows, for its digits to begin where the time's do: the time's digits are
  /// `capHeight * size` tall and the mark's `capHeight * markSize`, and the mark's box
  /// goes on below its own baseline by the part of its line that is under it.
  static double _markLift(TextStyle style) {
    final size = style.fontSize ?? 14;
    final markSize = _markSize(style);
    final content = (_ascent + _descent) * markSize;
    final baselineFromTop = (markSize - content) / 2 + _ascent * markSize;
    final below = markSize - baselineFromTop;
    return math.max(0, _capHeight * (size - markSize) - below);
  }

  @override
  Widget build(BuildContext context) {
    final clock = Text(time, maxLines: 1, softWrap: false, style: style);
    if (!nextDay) return clock;

    // Both sizes are scaled with the system's text size, as the text is. The mark's
    // own size is the size it is drawn at, so it is not scaled again.
    final scaler = MediaQuery.textScalerOf(context);
    final markSize = _drawnMarkSize(scaler, style);
    final mark = Transform.translate(
      offset: Offset(
        0,
        _digitTop(scaler.scale(style.fontSize ?? 14), style.height) -
            _digitTop(markSize, 1),
      ),
      child: Text(
        '+1',
        maxLines: 1,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: style.copyWith(fontSize: markSize, height: 1),
      ),
    );

    if (hang) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          clock,
          Positioned(
            top: 0,
            right: 0,
            child: FractionalTranslation(
              translation: const Offset(1, 0),
              child: mark,
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [clock, const SizedBox(width: 1), mark],
    );
  }

  /// The same mark as a piece of a line of text, for a time that is part of a
  /// sentence ("Ra · 03:58:00"): a small "+1" after it, with its digits as high as the
  /// time's.
  ///
  /// The span is placed by the baseline of the line ([PlaceholderAlignment
  /// .aboveBaseline] and [_markLift]) and not by its top, which a line with a line
  /// height puts below the space that the height adds above the letters. A line of text
  /// scales a widget span with the system's text size, as it scales its own letters
  /// (the span lays its child out smaller and paints it larger), so the child is told
  /// that the text is not scaled: a [Text] in it would otherwise be scaled twice, and a
  /// "+1" at 1.3 times would be as large as one at 1.7.
  static InlineSpan markSpan(TextStyle style) => WidgetSpan(
    alignment: PlaceholderAlignment.aboveBaseline,
    baseline: TextBaseline.alphabetic,
    child: MediaQuery.withNoTextScaling(
      child: Padding(
        padding: EdgeInsets.only(left: 1, bottom: _markLift(style)),
        child: Text(
          '+1',
          maxLines: 1,
          softWrap: false,
          style: _markStyle(style),
        ),
      ),
    ),
  );
}
