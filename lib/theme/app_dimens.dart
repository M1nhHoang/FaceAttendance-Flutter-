import 'package:flutter/widgets.dart';

/// Spacing, radii and the one breakpoint the app has.
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double section = 32;

  /// Horizontal page margin. The Figma phone frame is 375 wide with a 343 card,
  /// which is exactly this on each side.
  static const double gutter = 16;
  static const double gutterTablet = 40;
}

abstract final class AppRadius {
  /// Chips and small tags.
  static const double xs = 8;

  /// Inputs, list rows, secondary buttons.
  static const double md = 16;

  /// Inputs on the auth card and the primary buttons on the attendance screen.
  static const double lg = 24;

  /// Section cards on tablet.
  static const double xl = 32;

  /// The clock card.
  static const double xxl = 40;

  /// Bottom sheets and the top of the navigation bar.
  static const double sheet = 30;

  /// Fully round. Any value past half the height reads the same; the design
  /// file writes 91.48 and this is that, spelled honestly.
  static const double pill = 999;
}

abstract final class AppShadow {
  /// Figma "shadow-xs" -- what inputs and resting cards carry.
  static const List<BoxShadow> xs = [
    BoxShadow(color: Color(0x0D0A0D12), offset: Offset(0, 1), blurRadius: 2),
  ];

  /// A lifted card on a white page.
  static const List<BoxShadow> sm = [
    BoxShadow(color: Color(0x140A0D12), offset: Offset(0, 2), blurRadius: 8),
  ];

  /// The navigation bar, which has to separate from a photograph as well as
  /// from a white page.
  static const List<BoxShadow> nav = [
    BoxShadow(color: Color(0x1A000000), offset: Offset(0, -2), blurRadius: 12),
  ];
}

/// The breakpoints. At or above [tablet] by [tabletMinHeight] the app lays out for
/// a tablet -- wider gutters, a capped content column, a navigation rail down the
/// left edge when the screen is held sideways. Whether a list and its detail can
/// stand side by side is a separate question with its own number,
/// [twoPaneMinWidth].
///
/// `AppLayout` (in `app_layout.dart`) turns these into the three layouts the
/// redesign draws: phone, tablet upright, tablet sideways.
abstract final class AppBreakpoint {
  /// The narrowest window that is laid out as a tablet, in logical pixels.
  ///
  /// It was 600, and the tablet this app is run on at the office -- a Galaxy Tab
  /// A9, 800 physical pixels across at 213 dpi -- is 600.9 wide when held upright.
  /// That is 0.9 over the line. A device that reports 214 dpi, or a firmware that
  /// rounds the density another way, puts the same screen at 598 and turns the
  /// tablet into a phone: no rail, the phone's single column, and a bottom sheet
  /// where the design has a dialog.
  ///
  /// 560 leaves the tablet 40 to spare on that side. The other side has more room
  /// than it needs: the widest phone at its default display size is about 480
  /// across, so no phone is called a tablet. (A phone set to the smallest display
  /// size can reach 520 to 590; it then gets the tablet layout, which is a layout
  /// that works at that width and is what the person asked for by shrinking
  /// everything.)
  static const double tablet = 560;

  /// A tablet layout needs height to put a list in, not only width to spread it.
  ///
  /// Width on its own called a phone held sideways a tablet. This handset is
  /// 851x393 logical in landscape, so the width limit above passes on the long
  /// edge while barely 90 of those 393 pixels survive the title, the filter row
  /// and the nav bar. The roster then drew in two columns -- which halves the
  /// content height while the ListView carries its scroll offset across the
  /// relayout in raw pixels -- so anyone who had scrolled down landed in the
  /// padding past the last card and read it as the list having vanished.
  ///
  /// 480 sits above every phone in landscape (360-430) and below every tablet in
  /// either orientation (533 and up), so a real tablet keeps its layout in both.
  /// The Galaxy Tab A9 held sideways is 601 tall; with the system bars of
  /// Android 13, which the window does not draw under, it is still about 545.
  static const double tabletMinHeight = 480;

  /// Whether a window of this size is laid out as a tablet.
  static bool isTabletSize(Size size) =>
      size.width >= tablet && size.height >= tabletMinHeight;

  static bool isTablet(BuildContext context) =>
      isTabletSize(MediaQuery.sizeOf(context));

  /// The width a list and its detail panel need between them to stand side by
  /// side, measured on the area the pair is given (the window less the
  /// navigation rail, when there is one).
  ///
  /// The detail panel in the boards is 386 wide upright and 460 sideways, and a
  /// list needs about 300 to hold a name, a team and two times in a row. Add the
  /// 24 margin on both sides and the 20 between the two, and the least that works
  /// is 386 + 300 + 20 + 48 = 754; with the panel narrowed to 340 as the layout
  /// allows, 708. 720 is the round number between.
  ///
  /// The office tablet upright is 601 wide, so it does not clear this. It gets one
  /// column, and the detail opens the way it does on a phone. Held sideways it
  /// has 1006 - 88 = 918 for the pair and gets both.
  static const double twoPaneMinWidth = 720;

  /// Whether an area this wide has room for a list and its detail side by side.
  static bool fitsTwoPanes(double width) => width >= twoPaneMinWidth;

  /// Widest a form or a reading column is ever allowed to get. Past this,
  /// centring beats stretching.
  static const double maxContentWidth = 640;
}
