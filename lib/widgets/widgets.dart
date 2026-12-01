/// Everything a screen needs to draw itself in the AZ Vision design.
///
/// Screens import this one file. `formatMinutes` is re-exported from here as
/// well, so moving it would break three pages at once -- it stays put.
///
/// Two generations of widgets live here. The `az_*` files up to `az_layout` are
/// the original Figma set that the attendance tab, the settings tab, the kiosk
/// and the sign-in screen are built from. The rest -- icons, navigation, the
/// segmented control, chips, tags, cards, the sheet and the dialog -- are the
/// redesign's, for the history and staff screens, drawn from the boards in
/// `redesign-mobile/design/` with the palette in `app_palette.dart`.
library;

export '../theme/app_colors.dart';
export '../theme/app_dimens.dart';
export '../theme/app_layout.dart';
export '../theme/app_palette.dart';
export '../theme/app_type.dart';
export '../theme/app_typography.dart';
export 'auth_image.dart';
export 'camera_scene.dart';
export 'az/az_avatar.dart';
export 'az/az_background.dart';
export 'az/az_button.dart';
export 'az/az_chip.dart';
export 'az/az_field.dart';
export 'az/az_glass.dart';
export 'az/az_layout.dart';
export 'az/az_action_button.dart';
export 'az/az_card.dart';
export 'az/az_clock.dart';
export 'az/az_face_tile.dart';
export 'az/az_filter_chip.dart';
export 'az/az_icon.dart';
export 'az/az_icon_tile.dart';
export 'az/az_icons.dart';
export 'az/az_keep_focus.dart';
export 'az/az_master_detail.dart';
export 'az/az_month_bar.dart';
export 'az/az_nav.dart';
export 'az/az_page_header.dart';
export 'az/az_search_field.dart';
export 'az/az_segmented.dart';
export 'az/az_shell_frame.dart';
export 'az/az_sheet.dart';
export 'az/az_switch.dart';
export 'az/az_tag.dart';
export 'az/az_text_box.dart';
export 'az/az_time_cell.dart';
export 'group_picker.dart';
export 'penalty_badge.dart';
