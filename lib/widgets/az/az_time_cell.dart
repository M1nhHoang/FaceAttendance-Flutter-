import 'package:flutter/material.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_clock.dart';

/// How large an [AzTimeCell] is drawn.
enum AzTimeCellSize {
  /// The cell in a phone's sheet and a tablet's side panel: 10 by 12 padding, the
  /// time at 20 on a phone and 22 on a tablet.
  compact,

  /// The cell under a portrait tablet's calendar: 14 padding, the time at 26, with
  /// room under it for the photograph and where it was taken.
  large,
}

/// One of the two tiles that read "Giờ vào" and "Giờ ra": a caption over a big
/// time on a pale grey square.
///
/// A time that is not there yet is drawn as nothing. The tile keeps its height, so
/// a pair side by side stay level, but it shows no dash and no placeholder word:
/// an unknown time is left empty, never filled in.
///
/// A time on the day after the work date is "03:58" with the small "+1" of
/// [AzClock] beside it ([nextDay]). Nothing is added to the words of the time: a
/// tile this narrow cannot hold a time with words after it, and it cut them.
///
/// [below] is for the large size: the photograph of that check and the place it
/// was made, which sit under the time inside the same tile.
class AzTimeCell extends StatelessWidget {
  const AzTimeCell({
    super.key,
    required this.label,
    required this.value,
    this.nextDay = false,
    this.size = AzTimeCellSize.compact,
    this.valueColor = AppPalette.ink,
    this.below,
    this.shrinkToFit = false,
  });

  /// The value is made smaller where the cell is too narrow for it, and never cut:
  /// for a cell that is a third of the panel's width (a day of shifts), which at the
  /// narrowest phone and the largest text size is narrower than a time.
  final bool shrinkToFit;

  final String label;

  /// "08:03", or null or empty when there is no such time.
  final String? value;

  /// The time is on the calendar day after the work date: the "+1" is drawn.
  final bool nextDay;
  final AzTimeCellSize size;

  /// Amber for a late arrival or an early leave.
  final Color valueColor;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final large = size == AzTimeCellSize.large;
    final tablet = AppLayout.of(context).isTablet;
    final base = large
        ? AppType.timeValueLarge
        : (tablet ? AppType.timeValueTablet : AppType.timeValue);
    final caption = large
        ? AppType.tileCaption.copyWith(height: 16 / 12)
        : AppType.tileCaption;
    final text = value;

    // No explicit width: a cell takes the width it is given (an `Expanded` in
    // a pair, a stretched column), and an explicit infinite one would make the
    // pair's intrinsic-height pass measure it at an infinite width.
    return Container(
      padding: large
          ? const EdgeInsets.all(14)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.surface2,
        borderRadius: BorderRadius.circular(large ? 14 : 12),
      ),
      child: Column(
        // As tall as its content. In a pair the cell is stretched by the pair
        // (see [AzTimePair]); alone it must not take every pixel it is offered.
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: caption),
          // An empty string still lays out one line of the right height; a
          // missing time does not collapse the tile.
          if (nextDay && text != null && text.isNotEmpty)
            // Made smaller only where the tile is too narrow for it, which at the
            // narrowest phone and the largest text size it is not.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AzClock(
                text,
                nextDay: true,
                style: base.copyWith(color: valueColor),
              ),
            )
          else if (shrinkToFit && text != null && text.isNotEmpty)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                maxLines: 1,
                style: base.copyWith(color: valueColor),
              ),
            )
          else
            Text(
              text == null || text.isEmpty ? ' ' : text,
              maxLines: 1,
              style: base.copyWith(color: valueColor),
            ),
          if (below != null) ...[const SizedBox(height: 12), below!],
        ],
      ),
    );
  }
}

/// "Giờ vào" and "Giờ ra" side by side, the same width each.
///
/// A day of shifts has three: "Vào ca sáng", "Vào ca chiều" and "Giờ ra" ([third]).
class AzTimePair extends StatelessWidget {
  const AzTimePair({
    super.key,
    required this.first,
    required this.second,
    this.third,
    this.gap = 10,
  });

  final Widget first;
  final Widget second;

  /// A third cell after [second], the same width as the other two.
  final Widget? third;

  /// 10 between compact cells, 12 between large ones.
  final double gap;

  @override
  Widget build(BuildContext context) {
    // Both tiles are as tall as the taller one, as the boards' two-column grid
    // makes them, so a check with a photograph beside one without does not leave
    // a short grey square next to a tall one.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: first),
          SizedBox(width: gap),
          Expanded(child: second),
          if (third != null) ...[
            SizedBox(width: gap),
            Expanded(child: third!),
          ],
        ],
      ),
    );
  }
}
