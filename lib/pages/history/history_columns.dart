import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';

/// What a part of the arrangement needs to know about the room it is in.
class PaneInfo {
  const PaneInfo({required this.edge, required this.twoPane});

  /// The margin the part keeps from each side of the screen: the page's gutter (16
  /// on a phone, 24 on a tablet) where the column is the whole width, and zero where
  /// a column of a pair already has one. A row of chips uses it as the padding
  /// inside its scroll, so that on a phone the chips run out under the edges of the
  /// screen with 16 before the first.
  final double edge;

  /// The detail is on screen beside the list, so a tap on a row selects it. Without
  /// it a tap opens the detail as a sheet.
  final bool twoPane;
}

/// Builds a part of the arrangement for the room it is given.
typedef PaneBuilder = Widget Function(BuildContext context, PaneInfo pane);

/// The arrangement the day list and the violations list share: some controls
/// (a month, chips), a list under them, and the detail of the chosen row.
///
/// Three arrangements, chosen by the window and never by a setting, as the boards
/// draw them:
///
/// * A phone, or a tablet with no room for two columns (the office tablet held
///   upright): one column that scrolls as a whole, controls first.
/// * A tablet held sideways: two columns, the detail on the right at the top. The
///   controls are the first thing in the left column and scroll away with it.
/// * A tablet held upright with room (834): the controls run across the whole width
///   above both columns, and the columns start under them. The detail therefore
///   stays where it is while the list scrolls, and the controls stay with it.
///
/// The tree is the same in all three, so a window that turns while a list is
/// scrolled keeps its place in it: the scrolling column is always the same widget in
/// the same position, and only what is in it, and whether a row of controls stands
/// above it, changes.
///
/// A fourth way, [flowing], is for a window too low to pin anything above the list:
/// the one column does not scroll by itself and is as tall as what is in it, and the
/// page it stands in scrolls it together with its own header.
class HistoryColumns extends StatefulWidget {
  const HistoryColumns({
    super.key,
    required this.controls,
    required this.list,
    required this.detail,
    required this.masterScroll,
    required this.detailScroll,
    this.onRefresh,
    this.detailWidth,
    this.minListWidth = 300,
    this.flowing = false,
  });

  /// The controls above the list.
  final PaneBuilder controls;

  /// The list itself.
  final PaneBuilder list;

  /// What the right column shows, or null when there is nothing to show (an empty
  /// list), which leaves the column empty.
  final Widget? detail;

  /// The scrolling column of the list, which the page watches to know when
  /// something has gone under its header. Not used where the controls stand above
  /// the columns: nothing passes under the header then, so the columns scroll with
  /// controllers of their own and the controls draw the line of their own cut.
  final ScrollController masterScroll;

  /// The scrolling column of the detail, on the same terms as [masterScroll].
  final ScrollController detailScroll;

  /// Reads the list again when it is pulled down at its top, or null for a list that
  /// has no such gesture.
  final Future<void> Function()? onRefresh;

  /// Null takes the boards' width for the way the tablet is held.
  final double? detailWidth;
  final double minListWidth;

  /// One column, controls first, that is as tall as its content and has no scrolling
  /// of its own: the page around it scrolls, and the header of the page goes with the
  /// list, so that it comes back when the list is pulled down. The caller asks for it
  /// only where one column is all there can be (a window with no room for two), and
  /// it has no detail beside it: a tap on a row opens the sheet. [masterScroll],
  /// [detailScroll], [detail] and [onRefresh] are not used.
  final bool flowing;

  @override
  State<HistoryColumns> createState() => _HistoryColumnsState();
}

class _HistoryColumnsState extends State<HistoryColumns> {
  /// What the two columns scroll with when the controls stand above them. Nothing
  /// passes under the page's header then (what scrolls is cut off at the controls),
  /// and the page draws its hairline only for what does, so the page's controllers
  /// are not the ones to give them. The controls draw the line of their own cut.
  final ScrollController _ownScroll = ScrollController();
  final ScrollController _ownDetailScroll = ScrollController();

  @override
  void dispose() {
    _ownScroll.dispose();
    _ownDetailScroll.dispose();
    super.dispose();
  }

  /// Either column has been scrolled, so its content passes under the controls.
  bool get _scrolledUnderControls =>
      [_ownScroll, _ownDetailScroll].any((c) => c.hasClients && c.offset > 0.5);

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    final gutter = layout.gutter;
    // Inside the shell the bottom padding is the height of the bar laid over the
    // body, and out of it, the system's own. The scrolling areas end above it, so
    // that the last thing in them can be scrolled clear of the bar.
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    if (widget.flowing) {
      final pane = PaneInfo(edge: gutter, twoPane: false);
      return Padding(
        // What the scrolling column's own padding and the inset would be: the last
        // thing can be scrolled clear of the bar.
        padding: EdgeInsets.only(bottom: 24 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            widget.controls(context, pane),
            widget.list(context, pane),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoPane =
            layout.isTablet && AppBreakpoint.fitsTwoPanes(constraints.maxWidth);
        // Held upright the controls span both columns, which start under them.
        final above = twoPane && !layout.isLandscape;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Always a child, so that the list below keeps its place in the tree
            // when the controls move into it.
            above
                ? ListenableBuilder(
                    listenable: Listenable.merge([
                      _ownScroll,
                      _ownDetailScroll,
                    ]),
                    // What scrolls in the columns is cut off at the lower edge of
                    // the controls, with nothing between them: half a row against
                    // the chips looks like a drawing fault. So the controls draw a
                    // hairline there once something is under them, as the page's
                    // header does for what passes under it (decision D30). The line
                    // is painted over the controls and takes no room.
                    builder: (context, controls) => DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: _scrolledUnderControls
                                ? AppPalette.line
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: controls,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                      child: widget.controls(
                        context,
                        const PaneInfo(edge: 0, twoPane: true),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
            Expanded(
              child: AzMasterDetail(
                detailWidth: widget.detailWidth,
                minListWidth: widget.minListWidth,
                masterBuilder: (context, twoPane) {
                  final pane = PaneInfo(
                    edge: twoPane ? 0 : gutter,
                    twoPane: twoPane,
                  );
                  final scroll = SingleChildScrollView(
                    controller: above ? _ownScroll : widget.masterScroll,
                    // Always scrollable, so that a list too short to scroll can
                    // still be pulled down to read it again.
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(bottom: twoPane ? 0 : 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        if (!above) widget.controls(context, pane),
                        widget.list(context, pane),
                      ],
                    ),
                  );
                  final refresh = widget.onRefresh;
                  return Padding(
                    padding: EdgeInsets.only(bottom: bottomInset),
                    child: refresh == null
                        ? scroll
                        : RefreshIndicator(
                            color: AppPalette.accent,
                            onRefresh: refresh,
                            child: scroll,
                          ),
                  );
                },
                detailBuilder: (context) => Padding(
                  padding: EdgeInsets.only(bottom: bottomInset),
                  child: SingleChildScrollView(
                    controller: above ? _ownDetailScroll : widget.detailScroll,
                    child: widget.detail ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
