import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import 'az_icon.dart';
import 'az_icons.dart';

/// A face photograph in a rounded square, optionally ringed in a colour.
///
/// The ring says how the photograph relates to the person: green for a face that
/// matched or is registered, red for one that did not. It is drawn over the
/// picture, so it shows on a real photograph and not only on the placeholder. The
/// colour is a hint to the eye; the words next to the tile say the same thing.
///
/// With no [child] it draws the board's person outline on a grey square, which is
/// what a person with no photograph looks like. A real photograph is passed as
/// [child] (an `AuthImage`, sized to [size]); the tile clips it to its own shape.
class AzFaceTile extends StatelessWidget {
  const AzFaceTile({
    super.key,
    this.size = 64,
    this.radius = 14,
    this.circle = false,
    this.background = AppPalette.fill,
    this.ring,
    this.iconSize,
    this.iconStroke,
    this.child,
    this.semanticLabel,
  });

  final double size;

  /// Corner radius. The boards use 12 to 18 depending on the size.
  final double radius;

  /// A full circle, for the avatar in a list row.
  final bool circle;

  /// The square's own colour behind the outline: `fill` on a tile resting on
  /// white, `avatar` on a list row.
  final Color background;

  /// The colour of the 2 pixel ring, or null for none.
  final Color? ring;

  /// The outline's size; half the tile when null.
  final double? iconSize;

  /// The outline's stroke in grid units. The boards use 1.4 for the larger tiles
  /// and 1.6 for the smaller ones; null picks by size.
  final double? iconStroke;

  /// A photograph to draw instead of the outline.
  final Widget? child;

  final String? semanticLabel;

  static const double ringWidth = 2;

  @override
  Widget build(BuildContext context) {
    final shape = circle
        ? BorderRadius.circular(size)
        : BorderRadius.circular(radius);
    final glyph = iconSize ?? size / 2;
    final stroke = iconStroke ?? (size >= 56 ? 1.4 : 1.6);

    final tile = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: background, borderRadius: shape),
      foregroundDecoration: ring == null
          ? null
          : BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: ring!, width: ringWidth),
            ),
      child:
          child ??
          AzIcon(
            AzIcons.user,
            size: glyph,
            strokeWidth: stroke,
            color: AppPalette.ink5,
          ),
    );

    if (semanticLabel == null) return tile;
    return Semantics(label: semanticLabel, image: true, child: tile);
  }
}
