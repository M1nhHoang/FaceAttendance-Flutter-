import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_dimens.dart';
import '../../theme/app_layout.dart';

/// A list with the detail of the chosen row beside it, when there is room, and
/// the list alone when there is not.
///
/// Whether there is room is decided on the width this widget is given, not on the
/// window: a tablet held sideways has the navigation rail down one edge, so the
/// area is 88 narrower than the window, and a screen opened from the shell and a
/// screen pushed over it would be measured differently if the window were what
/// counted. [AppBreakpoint.twoPaneMinWidth] is the line. The window must also be
/// a tablet, because a phone turned sideways is wide enough and not tall enough.
///
/// With two panes the detail is a column [detailWidth] wide on the right and the
/// list takes the rest, down to [minListWidth]; if the area is too narrow for
/// both at those widths the detail gives up some of its own. The boards make the
/// detail 386 wide on a tablet held upright and 460 held sideways, and that is
/// what [detailWidth] is when it is not given. With one pane [masterBuilder] is
/// told, so the rows it draws can open the detail as a sheet instead of
/// selecting it.
///
/// A screen whose board puts the detail UNDER the list on a tablet held upright
/// (the employee's month, board 13) passes `allowTwoPanes: false` there, and is
/// told it has one pane however wide the area is.
///
/// The detail is not stretched to the height of the list. It is as tall as its
/// content, as in the boards, so a short detail does not become a tall white box.
///
/// The list is built in the same place of the tree whether or not the detail is
/// beside it: always `Padding > Row > Expanded`, with the detail column added to
/// the row when there is room. That is what lets the list keep its scroll
/// position and whatever has been typed into it when the window crosses the
/// line, as the office tablet does when it is turned (601 wide upright, 919
/// beside the rail). Returning the list bare for one pane and inside a row for
/// two would build it again each time, and the roster would come back scrolled
/// to the top with an empty search box. For the same reason the list is given
/// the width of its column in both cases (all of the area, with one pane) and as
/// much height as the area has; it is not forced to fill that height.
class AzMasterDetail extends StatelessWidget {
  const AzMasterDetail({
    super.key,
    required this.masterBuilder,
    required this.detailBuilder,
    this.detailWidth,
    this.minListWidth = 300,
    this.gap = 20,
    this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 24),
    this.allowTwoPanes = true,
  });

  /// Builds the list. [twoPane] is true when the detail is on screen beside it.
  final Widget Function(BuildContext context, bool twoPane) masterBuilder;

  /// Builds the detail panel. Called only when there are two panes.
  final WidgetBuilder detailBuilder;

  /// Null takes the board's width for the way the tablet is held.
  final double? detailWidth;
  final double minListWidth;

  /// Between the two columns.
  final double gap;

  /// Around the pair when there are two panes. One pane is drawn without it, as
  /// the list's own padding is the caller's.
  final EdgeInsets padding;

  /// False keeps the list alone however much room there is. The answer can change
  /// with the window (a screen passes `layout.isLandscape`), and the list keeps its
  /// place in the tree when it does, as it does when the room changes.
  final bool allowTwoPanes;

  @override
  Widget build(BuildContext context) {
    // Two things have to hold. The area has to be wide enough, and the window has
    // to be a tablet: a phone turned sideways is 800 or more across and 400 tall,
    // and two columns in that height are the layout that once left a scrolled
    // roster looking empty (see `AppBreakpoint.tabletMinHeight`).
    final layout = AppLayout.of(context);
    final wanted = detailWidth ?? (layout.isLandscape ? 460.0 : 386.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoPane =
            allowTwoPanes &&
            layout.isTablet &&
            AppBreakpoint.fitsTwoPanes(constraints.maxWidth);
        final room = constraints.maxWidth - padding.horizontal - gap;

        // One tree for both cases, see the class comment: only the padding, and
        // the two children that follow the list, differ.
        return Padding(
          padding: twoPane ? padding : EdgeInsets.zero,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: masterBuilder(context, twoPane)),
              if (twoPane) ...[
                SizedBox(width: gap),
                SizedBox(
                  width: math.min(wanted, room - minListWidth),
                  child: detailBuilder(context),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
