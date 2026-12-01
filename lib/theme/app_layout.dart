import 'package:flutter/widgets.dart';

import 'app_dimens.dart';

/// The three layouts the redesign draws, told apart by the size of the window.
enum AppFormFactor {
  /// A phone in either orientation. Bottom bar, one column, bottom sheets.
  phone,

  /// A tablet held upright. Bottom bar like the phone; a list and its detail
  /// side by side when [AppBreakpoint.twoPaneMinWidth] allows.
  tabletPortrait,

  /// A tablet held sideways. A navigation rail down the left edge, and a list
  /// and its detail side by side.
  tabletLandscape,
}

/// What kind of window the app is in, and what that means for the frame.
///
/// It reads the window's logical size and nothing else, so it can be built from a
/// bare [Size] in a test and gives the same answer the screens do. A widget that
/// is given less than the window (a body beside the rail, a column of a pair) asks
/// [AppBreakpoint.fitsTwoPanes] with its own constraints instead, as
/// `AzMasterDetail` does; [hasRoomForTwoPanes] is the same question put to the
/// whole window, for a page that decides its arrangement before it lays anything
/// out.
@immutable
class AppLayout {
  const AppLayout(this.size);

  /// The layout of the window [context] belongs to.
  factory AppLayout.of(BuildContext context) =>
      AppLayout(MediaQuery.sizeOf(context));

  final Size size;

  /// Wide and tall enough to be a tablet. A phone turned sideways is wide but
  /// not tall, and is not one; see [AppBreakpoint.tabletMinHeight].
  bool get isTablet => AppBreakpoint.isTabletSize(size);

  /// Held sideways. A square window counts as upright.
  bool get isLandscape => size.width > size.height;

  AppFormFactor get formFactor {
    if (!isTablet) return AppFormFactor.phone;
    return isLandscape
        ? AppFormFactor.tabletLandscape
        : AppFormFactor.tabletPortrait;
  }

  /// The frame puts its navigation in a column down the left edge instead of a
  /// bar along the bottom.
  bool get usesRail => formFactor == AppFormFactor.tabletLandscape;

  /// A form or a confirmation opens as a centred dialog rather than a sheet
  /// rising from the bottom. Every tablet, upright or sideways.
  bool get usesDialogs => isTablet;

  /// The side margin of a page.
  double get gutter => isTablet ? 24 : 16;

  /// How wide the navigation rail is, when there is one. The rail itself
  /// (`AzNavRail.width`) is this wide; it is here so that the layout can say how
  /// much of the window is left.
  static const double railWidth = 88;

  /// The width the content of a page gets: the window, less the rail.
  double get contentWidth => size.width - (usesRail ? railWidth : 0);

  /// Whether the boards' tablet arrangements fit: a list with its detail beside
  /// it, a title with the view switch and the search box on the same row.
  ///
  /// The boards draw them at 834 and 1194 wide. The HR tablet held upright is
  /// 601, which is a tablet (it has dialogs and the tablet type sizes) but cannot
  /// hold a 280 wide switch and a 240 wide search box on one row with the title:
  /// that overflowed by 135 on the first try. There the page uses the phone's
  /// arrangement, with the same widgets. The cut-off is
  /// [AppBreakpoint.twoPaneMinWidth] for headers as it is for panes, so that one
  /// number answers both.
  bool get hasRoomForTwoPanes =>
      isTablet && AppBreakpoint.fitsTwoPanes(contentWidth);

  @override
  bool operator ==(Object other) => other is AppLayout && other.size == size;

  @override
  int get hashCode => size.hashCode;

  @override
  String toString() => 'AppLayout($formFactor, $size)';
}
