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
    BoxShadow(
      color: Color(0x0D0A0D12),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  /// A lifted card on a white page.
  static const List<BoxShadow> sm = [
    BoxShadow(
      color: Color(0x140A0D12),
      offset: Offset(0, 2),
      blurRadius: 8,
    ),
  ];

  /// The navigation bar, which has to separate from a photograph as well as
  /// from a white page.
  static const List<BoxShadow> nav = [
    BoxShadow(
      color: Color(0x1A000000),
      offset: Offset(0, -2),
      blurRadius: 12,
    ),
  ];
}

/// The single breakpoint. Above it the app lays out for a tablet -- wider
/// gutters, a capped content column, two columns where a list would otherwise
/// stretch to an unreadable line length.
abstract final class AppBreakpoint {
  static const double tablet = 600;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  /// Widest a form or a reading column is ever allowed to get. Past this,
  /// centring beats stretching.
  static const double maxContentWidth = 640;
}
