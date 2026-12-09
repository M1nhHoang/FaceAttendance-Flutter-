import 'az_icon.dart';

/// The icons the redesign boards use, and no others.
///
/// Twenty-seven drawings, read out of the boards' SVG (`redesign-mobile/design/`)
/// rather than redrawn, and [chevronUp], which the boards make by turning a
/// chevron round. The paths are the boards' own. Each is drawn on a 24 x 24
/// grid with a round-capped stroke; the stroke width and the size are chosen where
/// the icon is used (the boards use 1.8 for navigation, 2 for buttons and 1.4 to
/// 1.6 for the person outline), see [AzIcon].
///
/// The boards' 28th drawing, the face-scan mark at the top of the navigation
/// rail, is not here: the rail shows the app's own icon instead (decision D18).
///
/// A new icon is added here by copying its `<path>`, `<circle>` and `<rect>`
/// elements from the board and writing circles and rectangles as arcs, as the
/// ones below are.
abstract final class AzIcons {
  /// A funnel: the button that filters a list ([AzFilterButton]). Not from the
  /// boards, which filtered with a row of chips; added on 2026-12-08, when the
  /// day list's chips gave way to one button.
  static const AzIconData filter = AzIconData(['M3 5h18l-7 8v6l-4 2v-8L3 5z']);

  /// Back, in the header of a page opened from another one.
  static const AzIconData arrowLeft = AzIconData([
    'M19 12H5',
    'M12 19l-7-7 7-7',
  ]);

  /// A person's outline: the placeholder inside a face photograph and an avatar.
  static const AzIconData user = AzIconData([
    'M8.2 8.6a3.8 3.8 0 1 0 7.6 0a3.8 3.8 0 1 0 -7.6 0z',
    'M4.8 20c1.1-3.7 3.8-5.6 7.2-5.6s6.1 1.9 7.2 5.6',
  ]);

  /// Số điện thoại.
  static const AzIconData phone = AzIconData([
    'M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1 1 .4 1.9.7 2.8a2 2 0 0 1-.5 2.1L8 9.9a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.5c.9.3 1.8.6 2.8.7a2 2 0 0 1 1.8 2z',
  ]);

  /// Email.
  static const AzIconData mail = AzIconData([
    'M5 5h14a2 2 0 0 1 2 2v10a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-10a2 2 0 0 1 2 -2z',
    'M3 7l9 6 9-6',
  ]);

  /// Chức vụ.
  static const AzIconData briefcase = AzIconData([
    'M5 7h14a2 2 0 0 1 2 2v9a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-9a2 2 0 0 1 2 -2z',
    'M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2',
  ]);

  /// Opens a menu or expands a row.
  static const AzIconData chevronDown = AzIconData(['M6 9l6 6 6-6']);

  /// Nhân sự.
  static const AzIconData users = AzIconData([
    'M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2',
    'M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0z',
    'M23 21v-2a4 4 0 0 0-3-3.9',
    'M16 3.1a4 4 0 0 1 0 7.8',
  ]);

  /// Vai trò.
  static const AzIconData shield = AzIconData([
    'M12 3 4.5 6v5.5c0 4.6 3.1 8.3 7.5 9.5 4.4-1.2 7.5-4.9 7.5-9.5V6z',
  ]);

  /// Tìm theo tên.
  static const AzIconData search = AzIconData([
    'M4 11a7 7 0 1 0 14 0a7 7 0 1 0 -14 0z',
    'M21 21l-4.3-4.3',
  ]);

  /// Next month.
  static const AzIconData chevronRight = AzIconData(['M9 18l6-6-6-6']);

  /// Thêm nhân viên.
  static const AzIconData plus = AzIconData(['M12 5v14', 'M5 12h14']);

  /// Chấm công, and "Đã đăng ký".
  static const AzIconData checkCircle = AzIconData([
    'M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0z',
    'M8 12.5l2.7 2.7L16 10',
  ]);

  /// Lịch sử.
  static const AzIconData history = AzIconData([
    'M3 12a9 9 0 1 0 3-6.7',
    'M3 4v4h4',
    'M12 8v4l3 2',
  ]);

  /// Cài đặt.
  static const AzIconData settings = AzIconData([
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z',
    'M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z',
  ]);

  /// Sửa.
  static const AzIconData pencil = AzIconData([
    'M12 20h9',
    'M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z',
  ]);

  /// Đăng ký lại, Tạo ngẫu nhiên.
  static const AzIconData refresh = AzIconData([
    'M21 12a9 9 0 1 1-9-9c2.5 0 4.9 1 6.7 2.7L21 8',
    'M21 3v5h-5',
  ]);

  /// Đặt lại mật khẩu.
  static const AzIconData key = AzIconData([
    'M3 15.5a4.5 4.5 0 1 0 9 0a4.5 4.5 0 1 0 -9 0z',
    'M10.7 12.3L21 2',
    'M16 7l3 3',
  ]);

  /// Vô hiệu hoá.
  static const AzIconData ban = AzIconData([
    'M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0z',
    'M5.6 5.6l12.8 12.8',
  ]);

  /// A password field.
  static const AzIconData lock = AzIconData([
    'M7 11h10a2 2 0 0 1 2 2v6a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-6a2 2 0 0 1 2 -2z',
    'M8 11V7a4 4 0 0 1 8 0v4',
  ]);

  /// Hiện mật khẩu.
  static const AzIconData eye = AzIconData([
    'M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z',
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z',
  ]);

  /// Sao chép.
  static const AzIconData copy = AzIconData([
    'M11 9h8a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-8a2 2 0 0 1 -2 -2v-8a2 2 0 0 1 2 -2z',
    'M5 15V5a2 2 0 0 1 2-2h10',
  ]);

  /// Xuất Excel.
  static const AzIconData download = AzIconData([
    'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4',
    'M7 10l5 5 5-5',
    'M12 15V3',
  ]);

  /// Sửa giờ vào, and a check in.
  static const AzIconData logIn = AzIconData([
    'M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4',
    'M10 17l5-5-5-5',
    'M15 12H3',
  ]);

  /// Sửa giờ ra.
  static const AzIconData logOut = AzIconData([
    'M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4',
    'M16 17l5-5-5-5',
    'M21 12H9',
  ]);

  /// Ghi nghỉ phép.
  static const AzIconData badgeCheck = AzIconData([
    'M12 2l2.4 2.2 3.2-.4.8 3.1 2.8 1.6-1.2 3 1.2 3-2.8 1.6-.8 3.1-3.2-.4L12 22l-2.4-2.2-3.2.4-.8-3.1-2.8-1.6 1.2-3-1.2-3 2.8-1.6.8-3.1 3.2.4z',
    'M8.5 12l2.3 2.3 4.7-4.6',
  ]);

  /// Previous month.
  static const AzIconData chevronLeft = AzIconData(['M15 18l-6-6 6-6']);

  /// Closes a dialog.
  static const AzIconData close = AzIconData(['M18 6L6 18', 'M6 6l12 12']);

  /// Collapses a row. The boards draw it as [chevronDown] turned half way round.
  static const AzIconData chevronUp = AzIconData(['M18 15l-6-6-6 6']);

  /// The arrow between two times of a day, "07:46 → 16:53": [arrowLeft] the other
  /// way round. A glyph in the text would be taken from whatever font the phone has,
  /// since the app's own face has no arrow, and would sit at another height.
  static const AzIconData arrowRight = AzIconData([
    'M5 12h14',
    'M12 5l7 7-7 7',
  ]);
}
