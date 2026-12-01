import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_system_bars.dart';
import 'az_nav.dart';

/// The frame of the signed-in app: the navigation and the place the current tab
/// is drawn.
///
/// What it chooses is [AppLayout]'s call. A phone and a tablet held upright get
/// a bar along the bottom; a tablet held sideways gets a rail down the left edge
/// and its content to the right of it. Turning a tablet switches between the two
/// without rebuilding [body], so a tab keeps its scroll position and what it has
/// loaded. That needs the body to keep one place in the tree, which is why it
/// sits under a keyed `Expanded` in a `Row` in both layouts rather than being
/// the Scaffold's body in one and a Row child in the other.
///
/// The body is laid out the way v1 laid it out, so no tab has to change for the
/// new frame:
///
/// * The Scaffold extends the body behind the bottom bar. The attendance tab's
///   photograph runs the full height of the window; with the bar overlapping it
///   the tab's own `MediaQuery.padding.bottom` is the bar's height, which is
///   what its button has to clear, and `AzPage` reads the same figure to lift a
///   floating action button above the bar.
/// * With the rail the bottom inset is only the system's own, and the left inset
///   (a camera cut-out) belongs to the rail, so the body is given none of it.
/// * The body is clipped to its own box. A `BackdropFilter` with no clip above
///   it is applied to the whole screen, and the attendance tab's background has
///   one: the first build of the rail, painted before the body, came out blurred
///   behind that tab (found on the HR tablet sideways, 2026-11-20). The bottom
///   bar was never hit because it is painted after the body. The clip keeps any
///   tab, now or later, from filtering or painting over the navigation.
///
/// The frame also says how the system's navigation bar is to be drawn under it:
/// transparent, with dark buttons ([AppSystemBars.navigation], decision D145).
/// Flutter takes that from the `AnnotatedRegion` at the middle of the system bar,
/// and every tab paints a region of its own over the whole window (for the status
/// bar), so the frame's is a strip along the bottom edge painted over everything
/// else, drawing nothing and taking no touch. Without it the bar kept the black that
/// a camera screen asks for after the screen had closed (Android 14 and earlier).
/// The region that lies around every screen (`AppSystemBars.region`) cannot do this
/// here, because the tabs' own regions are nearer the bar than it is.
class AzShellFrame extends StatelessWidget {
  const AzShellFrame({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
    required this.body,
  });

  final List<AzNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// What the selected destination shows. The caller keeps the tabs alive; the
  /// frame only gives them a place.
  final Widget body;

  static const Key bodyKey = ValueKey('az-shell-body');

  /// Lets a test find the strip that carries [AppSystemBars.navigation].
  static const Key systemBarKey = ValueKey('az-shell-system-bar');

  @override
  Widget build(BuildContext context) {
    final rail = AppLayout.of(context).usesRail;
    // As tall as the system's own bar, and never less than the last line of the
    // window, which is where Flutter looks when there is no bar (an Android that
    // does not draw the app under it).
    final barHeight = math.max(1.0, MediaQuery.viewPaddingOf(context).bottom);

    return Stack(
      fit: StackFit.expand,
      children: [
        _frame(rail),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: barHeight,
          child: const IgnorePointer(
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              key: systemBarKey,
              value: AppSystemBars.navigation,
              child: SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _frame(bool rail) {
    return Scaffold(
      backgroundColor: AppPalette.page,
      extendBody: true,
      bottomNavigationBar: rail
          ? null
          : AzBottomNav(
              items: items,
              currentIndex: currentIndex,
              onTap: onSelect,
            ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rail)
            AzNavRail(
              items: items,
              currentIndex: currentIndex,
              onTap: onSelect,
            ),
          Expanded(
            key: bodyKey,
            child: ClipRect(
              // A Builder, so the MediaQuery that is copied is the one the
              // Scaffold hands its body (with the bar's height as the bottom
              // padding), not the window's own from above the Scaffold.
              child: Builder(
                builder: (context) => MediaQuery.removePadding(
                  context: context,
                  removeLeft: rail,
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
