import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';

/// One destination of the navigation bar or rail.
///
/// There is one icon, not an outline and a filled one: the boards draw the same
/// line art for the selected and the unselected item and change its colour.
class AzNavItem {
  const AzNavItem({required this.icon, required this.label});

  final AzIconData icon;
  final String label;
}

/// The bottom bar of a phone and of a tablet held upright, as boards 7 to 20
/// draw it: a white strip with a hairline on top, the icon over its label, the
/// selected item in the accent colour.
///
/// It takes its items as a list and reports the index *into that list*. The v1
/// bars hard-coded four items and then gated the taps, so an employee could
/// highlight a tab that did nothing; building the list per role instead means the
/// index and the destination cannot drift apart.
///
/// The board is 76 tall under the hairline and has 24 of empty space below the
/// labels, which is room for the home indicator. On a phone whose gesture area is
/// that tall the two coincide and the bar is exactly the board's 77. A taller
/// inset (the three-button bar is 48) makes the bar taller by the difference, so
/// a label never sits under a system control.
///
/// The strip itself, its white and its hairline, runs edge to edge. Its items
/// stay inside the system's insets at the sides: a phone turned sideways has the
/// three-button bar or a camera cut-out down one edge, and on Android 15 and later
/// the app is drawn under it, so the first or the last item would otherwise sit
/// beneath a system control. This is the same rule as the rail's, which leaves
/// the left inset to itself.
class AzBottomNav extends StatelessWidget {
  const AzBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<AzNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// The board's `height: 76px`.
  static const double contentHeight = 76;

  /// The hairline above the bar.
  static const double hairline = 1;

  /// From the top of the bar to the icon, the board's `padding-top: 10px`.
  static const double topPadding = 10;

  static const double iconSize = 24;

  /// Between the icon and the label.
  static const double iconGap = 2;

  /// The label's line height in the board: 12 on 16.
  static const double labelLine = 16;

  /// The bar's whole height, hairline included, for a window with this much
  /// system inset below it and a label line this tall (which grows with the
  /// text-size setting).
  static double heightFor({
    required double bottomInset,
    double labelHeight = labelLine,
  }) =>
      hairline +
      math.max(
        contentHeight,
        topPadding + iconSize + iconGap + labelHeight + bottomInset,
      );

  @override
  Widget build(BuildContext context) {
    // What the system draws over: the home indicator or the three buttons below
    // (without it the labels sit under them), a bar or a cut-out at the sides.
    final inset = MediaQuery.viewPaddingOf(context);
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(12) * labelLine / 12;

    return Material(
      color: AppPalette.surface,
      child: Container(
        height: heightFor(bottomInset: inset.bottom, labelHeight: labelHeight),
        padding: EdgeInsets.only(left: inset.left, right: inset.right),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppPalette.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: _BarItem(
                  item: items[i],
                  selected: i == currentIndex,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AzNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppPalette.accent : AppPalette.ink4;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      // The label under the icon says the same words, and without this a screen
      // reader read both: "Lịch sử Lịch sử". `excludeSemantics` also drops the tap
      // the `InkWell` below states, so the tap is stated here (as [AzIconTile]
      // does), or a screen reader and uiautomator see a button that cannot be
      // pressed.
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: AzBottomNav.topPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AzIcon(
                  item.icon,
                  size: AzBottomNav.iconSize,
                  strokeWidth: 1.8,
                  color: color,
                ),
                const SizedBox(height: AzBottomNav.iconGap),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: selected ? AppType.navSelected : AppType.nav,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The navigation of a tablet held sideways: a column down the left edge with
/// the product mark at the top, as boards 11, 12, 13 and 18 to 20 draw it.
///
/// The selected item sits on a tinted pill behind its icon, and its label is the
/// darker blue of the board (`#1d4ed8`), not the bottom bar's `#2563eb`.
///
/// The mark is the app's own icon, the AZ Vision triangle on its dark tile, not
/// the face-scan outline the boards draw there (decision D18). It is decoration
/// and takes no taps.
class AzNavRail extends StatelessWidget {
  const AzNavRail({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<AzNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Width of the rail, its right hairline included.
  static const double width = AppLayout.railWidth;

  /// Space above the mark and below the last item.
  static const double edgePadding = 20;

  static const double markSize = 40;

  /// The picture of the mark, in `assets/brand/`. Five files of the same artwork
  /// share this name: the one here is 40 px, and `1.5x/`, `2.0x/`, `3.0x/` and
  /// `4.0x/` beside it are 60, 80, 120 and 160, each cut from the 256 px original
  /// for exactly 40 logical pixels at its own ratio. Flutter takes the file whose
  /// ratio is nearest the device's, rounding towards the larger one past the
  /// midpoint, so the picture is shrunk by up to a sixth or, between 2.0 and 2.5
  /// and between 1.0 and 1.25, stretched by up to a quarter. Every density the
  /// app is checked on lands on a file of its own or the one above it: the HR
  /// tablet (213 dpi, 1.33x) takes the 1.5x file, a 420 dpi phone (2.625x) the 3.0x.
  static const String markAsset = 'assets/brand/app_mark.png';

  /// Lets a test find the mark.
  static const Key markKey = ValueKey('az-nav-mark');

  /// Distance from the mark to the first item: the board's 16 of margin under
  /// the mark and 6 of gap between flex children.
  static const double markGap = 22;

  /// Between two items.
  static const double itemGap = 6;

  @override
  Widget build(BuildContext context) {
    // The rail runs the full height of the window, under the status bar on a
    // device that draws there, so its contents start below the inset.
    final inset = MediaQuery.viewPaddingOf(context);

    return Material(
      color: AppPalette.surface,
      child: Container(
        width: width + inset.left,
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: AppPalette.line)),
        ),
        padding: EdgeInsets.only(
          left: inset.left,
          top: inset.top + edgePadding,
          bottom: inset.bottom + edgePadding,
        ),
        // A rail that cannot fit scrolls rather than overflowing. It fits on
        // every window a tablet layout is chosen for (at least 480 tall), so
        // this only matters with the text size at its largest.
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _Mark()),
              const SizedBox(height: markGap),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: itemGap),
                _RailItem(
                  item: items[i],
                  selected: i == currentIndex,
                  onTap: () => onTap(i),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      // No clip and no background of its own: the picture is a dark tile with
      // its corners already rounded and transparent outside them, so a clip
      // would only cut the antialiased edge a second time.
      child: Image.asset(
        AzNavRail.markAsset,
        key: AzNavRail.markKey,
        width: AzNavRail.markSize,
        height: AzNavRail.markSize,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        // The file is bundled, so this is a packaging mistake and not something
        // a user can cause. The rail still has to hold its shape, so it keeps the
        // 40 x 40 box, in the tile's own colour, instead of showing a broken-image
        // glyph; a test loads every variant of the file, which is what would fail.
        errorBuilder: (context, error, stack) => const SizedBox(
          width: AzNavRail.markSize,
          height: AzNavRail.markSize,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xFF060B21),
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AzNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppPalette.accentInk : AppPalette.ink4;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      // One reading of the label, and the tap stated here: see [_BarItem].
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppPalette.accentSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AzIcon(
                  item.icon,
                  size: 22,
                  strokeWidth: 1.8,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: (selected ? AppType.navSelected : AppType.nav).copyWith(
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
