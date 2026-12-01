import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import 'az_icon.dart';

/// How an [AzIconTile] is drawn.
enum AzIconTileStyle {
  /// A white square with a hairline: the search and export buttons in a page
  /// header. 40 square, 20 icon.
  outlined,

  /// No background: the arrows of a month bar and the eye of a password field.
  /// 36 square, 18 icon.
  plain,

  /// A light grey square: the close button of a dialog. 36 square, 18 icon.
  filled,

  /// No background, the page's own ink: the back arrow at the left of a phone
  /// page's title (boards 15, 16, 17). 40 square, 22 icon.
  back,
}

/// A square button that holds one icon.
///
/// The icon alone says nothing to a screen reader, so [label] is required, and it
/// is the button's accessible name. It is not shown as text.
class AzIconTile extends StatelessWidget {
  const AzIconTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.style = AzIconTileStyle.outlined,
    this.color,
  });

  final AzIconData icon;
  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final AzIconTileStyle style;

  /// Overrides the icon colour the style chooses.
  final Color? color;

  double get _size => switch (style) {
    AzIconTileStyle.outlined || AzIconTileStyle.back => 40,
    AzIconTileStyle.plain || AzIconTileStyle.filled => 36,
  };

  double get _radius => switch (style) {
    AzIconTileStyle.outlined || AzIconTileStyle.back => 12,
    AzIconTileStyle.plain || AzIconTileStyle.filled => 10,
  };

  double get _iconSize => switch (style) {
    AzIconTileStyle.outlined => 20,
    AzIconTileStyle.back => 22,
    AzIconTileStyle.plain || AzIconTileStyle.filled => 18,
  };

  Color get _background => switch (style) {
    AzIconTileStyle.outlined => AppPalette.surface,
    AzIconTileStyle.plain || AzIconTileStyle.back => Colors.transparent,
    AzIconTileStyle.filled => AppPalette.fill,
  };

  Color get _ink => switch (style) {
    AzIconTileStyle.outlined => AppPalette.ink2,
    AzIconTileStyle.plain || AzIconTileStyle.filled => AppPalette.ink3,
    AzIconTileStyle.back => AppPalette.ink,
  };

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final ink = enabled ? (color ?? _ink) : AppPalette.ink5;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      // `excludeSemantics` drops what the `InkWell` below says about itself, its
      // tap included, so the tap is stated here. Without it a screen reader (and
      // uiautomator) sees a button that cannot be pressed.
      onTap: onPressed,
      child: Material(
        color: _background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius),
          side: style == AzIconTileStyle.outlined
              ? const BorderSide(color: AppPalette.line)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: _size,
            height: _size,
            child: Center(
              child: AzIcon(icon, size: _iconSize, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}
