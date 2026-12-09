import 'package:flutter/material.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';
import 'az_icons.dart';

/// A pill that filters a list, with an optional count after its label: "Tất cả 27".
///
/// A phone's chip is 34 tall with 12 either side of the label, a tablet's 36 with
/// 14. It picks which from the window, so a screen puts the same widget in both
/// layouts. The count is the caller's: the number of rows the filter would leave,
/// as the server counted them, never one the app worked out.
class AzFilterChip extends StatelessWidget {
  const AzFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Null draws the chip without a number.
  final int? count;

  static const double phoneHeight = 34;
  static const double tabletHeight = 36;

  @override
  Widget build(BuildContext context) {
    final tablet = AppLayout.of(context).isTablet;
    final labelColor = selected ? AppPalette.accentInk : AppPalette.ink2;
    final countColor = selected ? AppPalette.accentInk : AppPalette.ink4;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppPalette.accentSoft : AppPalette.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppPalette.accentLine : AppPalette.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          // No `alignment` here: it would make the chip take all the width it
          // is offered, and in a `Wrap` or a bounded `Row` that is the whole
          // line. A fixed height with a centred Row inside is all it needs.
          child: Container(
            height: tablet ? tabletHeight : phoneHeight,
            padding: EdgeInsets.symmetric(horizontal: tablet ? 14 : 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: AppType.chip.copyWith(color: labelColor)),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: AppType.chipCount.copyWith(color: countColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of chips that scrolls sideways when they do not all fit, fading out at
/// the right edge so a cut-off chip reads as "more this way" and not as clipped.
///
/// The fade is there only while there are chips beyond the right edge. A row that
/// has been scrolled to its end, or that fits, has none, so the last chip is
/// drawn whole: under the fade its count went pale and its right border was lost.
/// Until the row has been measured (the frame it is built) the fade is drawn.
///
/// [padding] is the space before the first chip and after the last. On a phone the
/// row runs to both screen edges with 16 of padding inside it, so the chips scroll
/// out under the edge rather than being cut off a margin short of it; on a tablet
/// the row sits inside its column and has none.
class AzFilterChipRow extends StatefulWidget {
  const AzFilterChipRow({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.fadeColor = AppPalette.page,
  });

  final List<Widget> children;
  final EdgeInsets padding;

  /// The colour of the page behind the row, which the fade runs to.
  final Color fadeColor;

  static const double gap = 8;
  static const double fadeWidth = 32;

  /// The key of the fade, for a test that asks whether it is drawn.
  static const Key fadeKey = ValueKey('az-filter-chip-row-fade');

  @override
  State<AzFilterChipRow> createState() => _AzFilterChipRowState();
}

class _AzFilterChipRowState extends State<AzFilterChipRow> {
  /// Whether more of the row lies beyond its right edge.
  bool _beyond = true;

  /// Hears the row's own scrolling and the changes in its size (a window turned,
  /// chips that came or went), which send a different notification.
  bool _measure(ScrollMetrics metrics, int depth) {
    if (depth != 0 || metrics.axis != Axis.horizontal) return false;
    final beyond = metrics.extentAfter > 0.5;
    if (beyond != _beyond) setState(() => _beyond = beyond);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (note) => _measure(note.metrics, note.depth),
          child: NotificationListener<ScrollNotification>(
            onNotification: (note) => _measure(note.metrics, note.depth),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: widget.padding,
              child: Row(
                children: [
                  for (var i = 0; i < widget.children.length; i++) ...[
                    if (i > 0) const SizedBox(width: AzFilterChipRow.gap),
                    widget.children[i],
                  ],
                ],
              ),
            ),
          ),
        ),
        if (_beyond)
          Positioned(
            key: AzFilterChipRow.fadeKey,
            top: 0,
            bottom: 0,
            right: 0,
            width: AzFilterChipRow.fadeWidth,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    colors: [
                      widget.fadeColor,
                      widget.fadeColor.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The one control that filters a list in place of a row of chips: a funnel in a
/// round button, and, while a filter is on, the filter's name and count beside it
/// in the selected chip's colours, so that a list cut short says so.
///
/// It is as tall as a chip ([AzFilterChip.phoneHeight] or [AzFilterChip.tabletHeight])
/// and grows with its label; given less room than the label needs, the label is cut
/// short with "…" and the count stays whole. The choice itself is the caller's to
/// show, a sheet on a phone and a dialog on a tablet.
class AzFilterButton extends StatelessWidget {
  const AzFilterButton({
    super.key,
    required this.onPressed,
    this.label,
    this.count,
  });

  /// Null disables the button: a list with nobody in it has nothing to filter.
  final VoidCallback? onPressed;

  /// The filter that is on, or null when the list shows everybody.
  final String? label;

  /// How many rows the filter leaves, drawn after [label].
  final int? count;

  @override
  Widget build(BuildContext context) {
    final tablet = AppLayout.of(context).isTablet;
    final height = tablet ? AzFilterChip.tabletHeight : AzFilterChip.phoneHeight;
    final active = label != null;
    final enabled = onPressed != null;
    final ink = !enabled
        ? AppPalette.ink5
        : active
        ? AppPalette.accentInk
        : AppPalette.ink2;
    final spoken = active
        ? 'Lọc: $label${count == null ? '' : ', $count người'}'
        : 'Lọc danh sách';

    return Semantics(
      button: true,
      enabled: enabled,
      label: spoken,
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: active ? AppPalette.accentSoft : AppPalette.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: active ? AppPalette.accentLine : AppPalette.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          // Round while it is the funnel alone; a pill as wide as its words once
          // it says more. No `alignment` on the pill: a Container with one takes
          // all the width it is offered (see [AzFilterChip]), and the first build
          // drew a bar across the whole row.
          child: active
              ? Container(
                  height: height,
                  padding: EdgeInsets.symmetric(horizontal: tablet ? 14 : 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AzIcon(AzIcons.filter, size: 16, color: ink),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.chip.copyWith(color: ink),
                        ),
                      ),
                      if (count != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '$count',
                          style: AppType.chipCount.copyWith(color: ink),
                        ),
                      ],
                    ],
                  ),
                )
              : SizedBox(
                  width: height,
                  height: height,
                  child: Center(
                    child: AzIcon(AzIcons.filter, size: 16, color: ink),
                  ),
                ),
        ),
      ),
    );
  }
}
