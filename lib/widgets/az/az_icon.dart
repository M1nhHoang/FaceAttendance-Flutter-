import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import 'az_svg_path.dart';

/// A line icon: some SVG paths on a 24 x 24 grid.
///
/// The list is the redesign boards' own artwork -- see [AzIcons]. The paths are
/// parsed on first use and kept, so drawing the same icon twice costs one parse.
@immutable
class AzIconData {
  const AzIconData(this.paths);

  /// SVG path data, one string per stroke of the drawing. A circle or a
  /// rectangle in the artwork is written here as a closed path of arcs, so the
  /// parser has one kind of shape to read.
  final List<String> paths;

  /// The grid the paths are drawn on.
  static const double grid = 24;

  static final Map<AzIconData, Path> _parsed = {};

  /// All the paths as one [Path].
  Path get path => _parsed.putIfAbsent(this, () {
    final combined = Path();
    for (final data in paths) {
      combined.addPath(parseSvgPath(data), Offset.zero);
    }
    return combined;
  });
}

/// Draws an [AzIconData] with a round-capped stroke, the way the boards do.
///
/// [strokeWidth] is in grid units and scales with [size], as an SVG stroke does:
/// the navigation bar's 1.8 is 1.8 px at 24 and 1.65 px at 22. A glyph that sits
/// in a text row takes its colour from the surrounding [IconTheme] when none is
/// given, so it follows a button's label colour without being told it.
class AzIcon extends StatelessWidget {
  const AzIcon(
    this.data, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
    this.semanticLabel,
  });

  final AzIconData data;
  final double size;
  final Color? color;
  final double strokeWidth;

  /// What a screen reader says. Null for a glyph that only decorates a label
  /// next to it, which is nearly all of them.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? AppPalette.ink;
    final glyph = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AzIconPainter(data, resolved, strokeWidth),
        isComplex: false,
        willChange: false,
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: glyph);
    return Semantics(label: semanticLabel, image: true, child: glyph);
  }
}

class _AzIconPainter extends CustomPainter {
  const _AzIconPainter(this.data, this.color, this.strokeWidth);

  final AzIconData data;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / AzIconData.grid;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(
      data.path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AzIconPainter old) =>
      old.data != data || old.color != color || old.strokeWidth != strokeWidth;
}
