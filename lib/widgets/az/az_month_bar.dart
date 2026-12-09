import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';
import 'az_icon_tile.dart';
import 'az_icons.dart';

/// The month a screen is showing, with an arrow to each side: "‹ Tháng 11/2026 ›".
///
/// The label is the caller's, so the widget does not know how a month is spelt
/// and does not decide whether next month exists. An arrow whose callback is null
/// is drawn dimmed and does nothing, which is how a screen says "this is the last
/// month there is".
class AzMonthBar extends StatelessWidget {
  const AzMonthBar({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.line),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AzIconTile(
            icon: AzIcons.chevronLeft,
            label: 'Tháng trước',
            style: AzIconTileStyle.plain,
            onPressed: onPrevious,
          ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.month,
            ),
          ),
          AzIconTile(
            icon: AzIcons.chevronRight,
            label: 'Tháng sau',
            style: AzIconTileStyle.plain,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// The month as a line of text with a chevron after it: "Tháng 11/2026 ⌄".
///
/// It is the tablet's way of choosing a month, and the phone's on the admin day
/// list: the text opens a picker where [AzMonthBar] steps one month at a time.
///
/// What is drawn is the text and the chevron, 20 tall, where the boards draw them,
/// and by default the button is no bigger than that. A 20 tall target is hard to hit
/// with a thumb, and on the admin list it is the only way to change the month, so a
/// page that has room can make the touch area bigger without drawing anything or
/// moving anything:
///
/// * [roomBelow] adds height under the label that also takes a touch. A page that
///   has a gap under the label gives that gap to the button and puts none of its own,
///   so that what is under the button stands where it did.
/// * [fullWidth] makes the touch area as wide as the button is given, the whole month
///   row, and not only as wide as the words.
/// * [minHeight] makes the touch area at least that tall with the label centred in
///   it: beside a button that is taller than the label, on the same row.
class AzMonthButton extends StatelessWidget {
  const AzMonthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.roomBelow = 0,
    this.fullWidth = false,
    this.minHeight = 0,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Height under the label that takes a touch and shows nothing.
  final double roomBelow;

  /// Take the whole width the button is given. It needs a width that is bounded.
  final bool fullWidth;

  /// The least height of the touch area, the label centred in it.
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // The tap is stated here because `excludeSemantics` drops the `InkWell`'s.
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.only(bottom: roomBelow),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Row(
              mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Text(label, style: AppType.month),
                const SizedBox(width: 4),
                const AzIcon(
                  AzIcons.chevronDown,
                  size: 16,
                  color: AppPalette.ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
