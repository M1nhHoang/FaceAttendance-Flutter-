import 'package:flutter/material.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon_tile.dart';
import 'az_icons.dart';

/// The title row at the top of a redesigned page: the title on the left, controls
/// on the right.
///
/// On a phone it is 64 tall, the title at 22 with the buttons 40 square beside it
/// and 8 between them. On a tablet it is 76 tall with 24 either side, the title
/// at 24, and room for [beside]: the controls that sit next to the title, the
/// "Lịch sử / Vi phạm" switch on the history screen.
///
/// It does not know about the status bar. The page puts it under a `SafeArea`, or
/// the status bar's height above it.
///
/// It does not shrink what it is given either. The tablet arrangement (the switch
/// in [beside], a search box and a button in [actions]) is the boards' at 834 and
/// 1194 wide and needs about 720; at 601, the HR tablet upright, it overflows the
/// row. A page asks `AppLayout.hasRoomForTwoPanes` and, when the answer is no,
/// passes the phone's arrangement instead: icon buttons in [actions], the switch
/// on its own row under the header.
class AzPageHeader extends StatelessWidget {
  const AzPageHeader({
    super.key,
    required this.title,
    this.beside = const [],
    this.actions = const [],
  });

  final String title;

  /// Right after the title, tablet only in the boards. Each is given its own
  /// width by the caller.
  final List<Widget> beside;

  /// At the far right: icon buttons on a phone, a search box and a button on a
  /// tablet.
  final List<Widget> actions;

  static const double phoneHeight = 64;
  static const double tabletHeight = 76;

  @override
  Widget build(BuildContext context) {
    final tablet = AppLayout.of(context).isTablet;
    final gap = tablet ? 16.0 : 8.0;

    return Container(
      height: tablet ? tabletHeight : phoneHeight,
      padding: tablet
          ? const EdgeInsets.symmetric(horizontal: 24)
          : const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          // The title and what sits beside it share the room the actions leave.
          // The title is the part that gives way, so a long one is cut with an
          // ellipsis before it pushes a button off the screen.
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (tablet ? AppType.pageTitleTablet : AppType.pageTitle)
                            .copyWith(color: AppPalette.ink),
                  ),
                ),
                for (final widget in beside) ...[SizedBox(width: gap), widget],
              ],
            ),
          ),
          for (final widget in actions) ...[SizedBox(width: gap), widget],
        ],
      ),
    );
  }
}

/// The title row of a page opened from another one on a phone: a back arrow, then
/// the title ("Hồ sơ nhân viên", "Thêm nhân viên"), as boards 15, 16 and 17 draw it.
///
/// 64 tall with 8 above the 40 square button, 12 either side, 4 between the arrow
/// and the title, which is 20 on 28. On a tablet these pages are dialogs and carry
/// their own header (`AzDialogFrame`), so this is a phone widget.
///
/// Like [AzPageHeader] it does not know about the status bar.
class AzBackHeader extends StatelessWidget {
  const AzBackHeader({
    super.key,
    required this.title,
    this.onBack,
    this.actions = const [],
  });

  final String title;

  /// Null pops the route, which is what a back arrow does.
  final VoidCallback? onBack;

  /// At the far right, if the page has any.
  final List<Widget> actions;

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          AzIconTile(
            icon: AzIcons.arrowLeft,
            label: 'Quay lại',
            style: AzIconTileStyle.back,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.subPageTitle,
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}
