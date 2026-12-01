import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Text styles of the Lịch sử and Nhân sự screens: Inter throughout, sizes and
/// line heights as the redesign boards write them.
///
/// [AppText] is the older set (Baloo Da 2 for headings) and stays with the screens
/// that still use it; see [AppPalette] for why the two are not mixed.
///
/// Every style that states a line height also asks for it to be split evenly above
/// and below the text. CSS does that and Flutter, by default, does not: with the
/// default a 28 px line puts the extra room mostly above the capitals, and a title
/// ends up a couple of pixels lower than the board has it.
abstract final class AppType {
  static const String _family = 'Inter';

  static TextStyle _style(
    double size,
    FontWeight weight, {
    required double line,
    Color color = AppPalette.ink,
    double? tracking,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: _family,
    fontSize: size,
    fontWeight: weight,
    height: line / size,
    leadingDistribution: TextLeadingDistribution.even,
    color: color,
    // Zero, not null: a null inherits the spacing Material's own text styles carry
    // (0.25 and more), and a line then runs wider than the board draws it.
    letterSpacing: tracking ?? 0,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  // ---------------------------------------------------------------- titles
  /// The page title on a phone: "Lịch sử", "Nhân sự". 22/28, -0.02em.
  static final TextStyle pageTitle = _style(
    22,
    FontWeight.w700,
    line: 28,
    tracking: -0.44,
  );

  /// The page title on a tablet. 24/32, -0.02em.
  static final TextStyle pageTitleTablet = _style(
    24,
    FontWeight.w700,
    line: 32,
    tracking: -0.48,
  );

  /// The title of a page opened from another one ("Hồ sơ nhân viên"). 20/28.
  static final TextStyle subPageTitle = _style(
    20,
    FontWeight.w700,
    line: 28,
    tracking: -0.2,
  );

  /// The title of a dialog on a tablet. 20/28.
  static final TextStyle dialogTitle = _style(20, FontWeight.w700, line: 28);

  /// The name at the top of a detail panel or a phone sheet. 18/26.
  static final TextStyle detailTitle = _style(18, FontWeight.w700, line: 26);

  /// The name on a profile card. 18/24.
  static final TextStyle profileName = _style(18, FontWeight.w700, line: 24);

  /// The title of a card: "Thông tin", "Khuôn mặt". 15/22.
  static final TextStyle cardTitle = _style(15, FontWeight.w700, line: 22);

  // ------------------------------------------------------------------ body
  /// Ordinary text. 14/20.
  static final TextStyle body = _style(14, FontWeight.w400, line: 20);

  static final TextStyle bodyMedium = _style(14, FontWeight.w500, line: 20);

  /// A person's name in a row, a date in a row. 14/20.
  static final TextStyle bodyStrong = _style(14, FontWeight.w600, line: 20);

  /// Text inside an input. 15/20.
  static final TextStyle field = _style(15, FontWeight.w400, line: 20);

  /// The label above an input: "Họ tên". 13/18, weight 500.
  static final TextStyle fieldLabel = _style(
    13,
    FontWeight.w500,
    line: 18,
    color: AppPalette.ink2,
  );

  /// A line under a title: the date and group under a name. 13/20, because the
  /// boards give it no line height of its own and the page's 20 applies.
  static final TextStyle subtitle = _style(
    13,
    FontWeight.w400,
    line: 20,
    color: AppPalette.ink3,
  );

  /// The line under a dialog's title, which does state its line height. 13/18.
  static final TextStyle dialogSubtitle = _style(
    13,
    FontWeight.w400,
    line: 18,
    color: AppPalette.ink3,
  );

  /// A caption under a person's name in a row: their team, their code. 12/16.
  static final TextStyle caption = _style(
    12,
    FontWeight.w400,
    line: 16,
    color: AppPalette.ink4,
  );

  /// The caption on a tile resting on white: "Giờ vào". 12/20, the page's line
  /// height again, in the darker grey.
  static final TextStyle tileCaption = _style(
    12,
    FontWeight.w400,
    line: 20,
    color: AppPalette.ink3,
  );

  // --------------------------------------------------------------- controls
  /// The label of a filter chip. 13, weight 600.
  static final TextStyle chip = _style(13, FontWeight.w600, line: 18);

  /// The count after a chip's label: the same size, weight 500.
  static final TextStyle chipCount = _style(13, FontWeight.w500, line: 18);

  /// A status tag. 12/18, weight 600.
  static final TextStyle tag = _style(12, FontWeight.w600, line: 18);

  /// A small button: "Sửa", "Đăng ký lại". 13, weight 600.
  static final TextStyle buttonSmall = _style(13, FontWeight.w600, line: 18);

  /// A regular button: "Sửa giờ vào", "Thêm nhân viên". 14, weight 600.
  static final TextStyle button = _style(14, FontWeight.w600, line: 20);

  /// A button in a dialog's footer, and a full width destructive button. 15.
  static final TextStyle buttonLarge = _style(15, FontWeight.w600, line: 20);

  /// A button that is the whole bottom of a phone page. 16.
  static final TextStyle buttonHero = _style(16, FontWeight.w600, line: 20);

  /// The unselected half of a segmented control. 14, weight 500.
  static final TextStyle segment = _style(
    14,
    FontWeight.w500,
    line: 20,
    color: AppPalette.ink3,
  );

  /// The selected half. 14, weight 700.
  static final TextStyle segmentSelected = _style(
    14,
    FontWeight.w700,
    line: 20,
  );

  /// A navigation label. 12/16, weight 500.
  static final TextStyle nav = _style(
    12,
    FontWeight.w500,
    line: 16,
    color: AppPalette.ink4,
  );

  /// The label of the selected navigation item. 12/16, weight 600.
  static final TextStyle navSelected = _style(
    12,
    FontWeight.w600,
    line: 16,
    color: AppPalette.accent,
  );

  /// The month in a month bar. 15, weight 600.
  static final TextStyle month = _style(15, FontWeight.w600, line: 20);

  // ----------------------------------------------------------------- times
  /// A check time in a row, digits aligned. 14, weight 600.
  static final TextStyle timeRow = _style(
    14,
    FontWeight.w600,
    line: 20,
    tabular: true,
  );

  /// The big time in a "Giờ vào" tile on a phone. 20/28.
  static final TextStyle timeValue = _style(
    20,
    FontWeight.w700,
    line: 28,
    tabular: true,
  );

  /// The big time in a "Giờ vào" tile on a tablet. 22/30.
  static final TextStyle timeValueTablet = _style(
    22,
    FontWeight.w700,
    line: 30,
    tabular: true,
  );

  /// The big time in the two tiles under a calendar on a portrait tablet. 26/34.
  static final TextStyle timeValueLarge = _style(
    26,
    FontWeight.w700,
    line: 34,
    tabular: true,
  );

  // -------------------------------------------------------------- calendar
  /// The initials of the weekdays above a month. 12/16, weight 500.
  static final TextStyle weekday = _style(
    12,
    FontWeight.w500,
    line: 16,
    color: AppPalette.ink4,
  );

  /// A count in a box above the calendar: "0/3". 18/24, weight 700.
  static final TextStyle statValue = _style(
    18,
    FontWeight.w700,
    line: 24,
    tabular: true,
  );

  /// What the count is: "Đi trễ đã dùng". 12/16, in the secondary grey.
  static final TextStyle statLabel = _style(
    12,
    FontWeight.w400,
    line: 16,
    color: AppPalette.ink3,
  );

  // A day tile is drawn at three sizes, one per board: a phone's (390 wide), a
  // tablet held sideways (1194) and one held upright (834). Each has the number
  // of the day, the times under it, and the number of a day with nothing in it,
  // which is the same size in a lighter weight and grey.

  /// The number on a phone's tile. 13/16, weight 700.
  static final TextStyle dayNumberPhone = _style(
    13,
    FontWeight.w700,
    line: 16,
    tabular: true,
  );

  /// A time on a phone's tile. 10/13, weight 500.
  static final TextStyle dayTimePhone = _style(
    10,
    FontWeight.w500,
    line: 13,
    tabular: true,
  );

  /// The number of a day with nothing in it on a phone. 13/16, weight 600.
  static final TextStyle dayQuietPhone = _style(
    13,
    FontWeight.w600,
    line: 16,
    color: AppPalette.ink5,
    tabular: true,
  );

  /// The number on a tile of a tablet held sideways. 14/18, weight 700.
  static final TextStyle dayNumberWide = _style(
    14,
    FontWeight.w700,
    line: 18,
    tabular: true,
  );

  /// A time on a tile of a tablet held sideways. 12/16, weight 500.
  static final TextStyle dayTimeWide = _style(
    12,
    FontWeight.w500,
    line: 16,
    tabular: true,
  );

  /// The number of a day with nothing in it on a tablet held sideways. 14/18,
  /// weight 600.
  static final TextStyle dayQuietWide = _style(
    14,
    FontWeight.w600,
    line: 18,
    color: AppPalette.ink5,
    tabular: true,
  );

  /// The number on a tile of a tablet held upright. 15/20, weight 700.
  static final TextStyle dayNumberTall = _style(
    15,
    FontWeight.w700,
    line: 20,
    tabular: true,
  );

  /// A time on a tile of a tablet held upright. 13/17, weight 500.
  static final TextStyle dayTimeTall = _style(
    13,
    FontWeight.w500,
    line: 17,
    tabular: true,
  );

  /// The number of a day with nothing in it on a tablet held upright. 15/20,
  /// weight 600.
  static final TextStyle dayQuietTall = _style(
    15,
    FontWeight.w600,
    line: 20,
    color: AppPalette.ink5,
    tabular: true,
  );
}
