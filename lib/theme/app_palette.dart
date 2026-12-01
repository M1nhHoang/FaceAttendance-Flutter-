import 'package:flutter/material.dart';

/// The colours of the Lịch sử and Nhân sự screens.
///
/// Copied from the redesign boards (`redesign-mobile/design/*.dc.html`), which
/// were themselves drawn from the admin web, so every name here is the name of
/// the CSS variable in `web/admin/style.css` it came from: `--ink-3` is [ink3],
/// `--line` is [line], `--tile-bad` is the red of [DayKind.bad]. Keeping the two
/// spellings the same is what lets someone check the app against the web page
/// without a lookup table.
///
/// [AppColors] is the older Figma set. The attendance tab, the settings tab, the
/// kiosk and the sign-in screen still use it and must keep doing so; this file
/// adds colours next to it and changes none of them. A screen uses one set or the
/// other, never both -- the two blues, for instance, are different colours.
abstract final class AppPalette {
  // ------------------------------------------------------------------- ink
  /// Primary text.
  static const Color ink = Color(0xFF101828);

  /// Button labels and field labels.
  static const Color ink2 = Color(0xFF344054);

  /// Secondary text: the "Giờ vào" caption, a key in a key/value row.
  static const Color ink3 = Color(0xFF475467);

  /// Tertiary text: a team name under a person, an inactive navigation label.
  static const Color ink4 = Color(0xFF667085);

  /// A value that is not there, a future day, a disabled control.
  static const Color ink5 = Color(0xFF98A2B3);

  // ----------------------------------------------------------------- lines
  /// Card borders, the hairline above the bottom bar.
  static const Color line = Color(0xFFEAECF0);

  /// Input and button borders.
  static const Color lineStrong = Color(0xFFD0D5DD);

  /// Dividers inside a card, between two rows.
  static const Color lineSoft = Color(0xFFF2F4F7);

  // -------------------------------------------------------------- surfaces
  /// Page background. The same value as [AppColors.canvas].
  static const Color page = Color(0xFFF6F7F9);
  static const Color surface = Color(0xFFFFFFFF);

  /// A tile resting on a white card (the "Giờ vào" cell).
  static const Color surface2 = Color(0xFFF9FAFB);

  /// A table header.
  static const Color surface3 = Color(0xFFFCFCFD);

  /// Neutral fill: a grey tag, a close button, an on-time day tile.
  static const Color fill = Color(0xFFF2F4F7);

  /// The track a segmented control sits in.
  static const Color track = Color(0xFFEAECF0);

  /// An avatar with no photograph.
  static const Color avatar = Color(0xFFEEF2F6);

  /// The dim over everything while a sheet or dialog is open.
  static const Color scrim = Color(0x73101828);

  // ---------------------------------------------------------------- accent
  /// The primary colour: the active navigation label, the main button.
  static const Color accent = Color(0xFF2563EB);

  /// Accent used as text on a tinted background.
  static const Color accentInk = Color(0xFF1D4ED8);

  /// A selected chip, the active pill on the navigation rail.
  static const Color accentSoft = Color(0xFFEFF4FF);

  /// A selected row.
  static const Color accentTint = Color(0xFFF5F8FF);

  /// The border of a selected chip, today's tile.
  static const Color accentLine = Color(0xFF84ADFF);

  // ---------------------------------------------------------------- status
  /// Red text: a violation, the "Vô hiệu hoá" button.
  static const Color danger = Color(0xFFB42318);

  /// Red fill behind [danger] text: a violation tag, an absent day.
  static const Color dangerFill = Color(0xFFFEE4E2);

  /// The border of the destructive button.
  static const Color dangerLine = Color(0xFFFECDCA);

  /// The asterisk on a required field and the text of a field error.
  static const Color dangerAlert = Color(0xFFD92D20);

  /// The ring around a face photograph that did not match.
  static const Color dangerRing = Color(0xFFF04438);

  /// Amber text: a late time, "Chưa có vị trí", a tag for a missing face.
  static const Color warn = Color(0xFFB54708);

  /// The soft amber fill behind [warn].
  static const Color warnSoft = Color(0xFFFFFAEB);

  /// Yellow fill: a late or early day, a "Thiếu giờ ra" tag.
  static const Color warnFill = Color(0xFFFEF0C7);

  /// Text on [warnFill].
  static const Color warnInk = Color(0xFF93370D);

  /// The dashed border of a day with a missing check.
  static const Color warnLine = Color(0xFFF79009);

  /// Green text: "Đã đăng ký".
  static const Color ok = Color(0xFF027A48);

  /// The soft green fill behind [ok].
  static const Color okSoft = Color(0xFFECFDF3);

  /// The ring around a face photograph that matched.
  static const Color okRing = Color(0xFF12B76A);

  /// The green of a leave day (`--tile-leave`).
  static const Color leaveFill = Color(0xFFDCFAE6);

  /// Text on [leaveFill].
  static const Color leaveInk = Color(0xFF067647);

  // --------------------------------------------------------------- shadows
  /// What lifts the selected half of a segmented control.
  static const List<BoxShadow> segment = [
    BoxShadow(color: Color(0x1F101828), offset: Offset(0, 1), blurRadius: 3),
  ];

  /// The knob of a switch.
  static const List<BoxShadow> knob = [
    BoxShadow(color: Color(0x33101828), offset: Offset(0, 1), blurRadius: 2),
  ];

  /// A modal dialog on a tablet.
  static const List<BoxShadow> dialog = [
    BoxShadow(
      color: Color(0x4D101828),
      offset: Offset(0, 24),
      blurRadius: 48,
      spreadRadius: -12,
    ),
  ];
}

/// The kinds of day the calendar and the lists tell apart: the six the boards
/// name, and [open], which only the web page draws.
///
/// The names are the ones `dayKind` in `web/admin/app.js` returns, and the choice
/// of kind for a given server row is made the way that function makes it. The app
/// never decides a day is late or absent for itself; it reads what the server
/// already concluded, so the app and the web page cannot disagree.
enum DayKind {
  /// Đúng giờ.
  ok,

  /// Đi trễ or về sớm.
  warn,

  /// Thiếu giờ ra.
  miss,

  /// Vắng.
  bad,

  /// Nghỉ phép, whole or half a day.
  leave,

  /// Hôm nay chưa chấm công ra: today, not over yet.
  now,

  /// A day that has checks but no verdict and is not today: the closing job has
  /// not reached it yet, so nothing about it is decided. The web page's `.tile.open`.
  /// Not one of the six the boards name, because it only exists for the hours
  /// between a day ending and the job that closes it.
  open,
}

/// How a day tile of one [DayKind] is painted.
@immutable
class DayTileColors {
  const DayTileColors({
    required this.fill,
    required this.border,
    required this.ink,
    this.dashed = false,
  });

  final Color fill;
  final Color border;

  /// Colour of the day number and the times.
  final Color ink;

  /// A dashed border, which only a missing check has.
  final bool dashed;
}

extension DayKindColors on DayKind {
  /// Exactly the `--tile-*` variables and the `.tile.*` rules of the web page.
  DayTileColors get colors => switch (this) {
    DayKind.ok => const DayTileColors(
      fill: AppPalette.fill,
      border: AppPalette.fill,
      ink: AppPalette.ink2,
    ),
    DayKind.warn => const DayTileColors(
      fill: AppPalette.warnFill,
      border: AppPalette.warnFill,
      ink: AppPalette.warnInk,
    ),
    DayKind.miss => const DayTileColors(
      fill: AppPalette.warnSoft,
      border: AppPalette.warnLine,
      ink: AppPalette.warnInk,
      dashed: true,
    ),
    DayKind.bad => const DayTileColors(
      fill: AppPalette.dangerFill,
      border: AppPalette.dangerFill,
      ink: AppPalette.danger,
    ),
    DayKind.leave => const DayTileColors(
      fill: AppPalette.leaveFill,
      border: AppPalette.leaveFill,
      ink: AppPalette.leaveInk,
    ),
    DayKind.now => const DayTileColors(
      fill: AppPalette.surface,
      border: AppPalette.accentLine,
      ink: AppPalette.accentInk,
    ),
    DayKind.open => const DayTileColors(
      fill: AppPalette.surface2,
      border: AppPalette.lineStrong,
      ink: AppPalette.ink3,
    ),
  };
}
