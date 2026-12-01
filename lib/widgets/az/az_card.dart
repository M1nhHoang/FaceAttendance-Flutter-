import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';

/// A white card with a hairline border and 16 radius: the surface every block of
/// content in the redesigned screens sits on.
class AzCard extends StatelessWidget {
  const AzCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = AppPalette.surface,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  /// Clip the content to the rounded corners. A list whose rows have their own
  /// background (a selected row) needs it; a card of text does not.
  final bool clip;

  static const double radius = 16;

  /// The hairline's width.
  static const double borderWidth = 1;

  @override
  Widget build(BuildContext context) {
    return Container(
      // The hairline is drawn over the content, and its width is added to the
      // padding here, which is the room it took as part of the decoration, so the
      // card is the size it was. Under the content (as a `BoxDecoration.border`) it
      // was covered at the rounded corners by a row with a background of its own:
      // the clip follows the outer edge of the border, and the row fills the box
      // inside it, up to the curve.
      padding: const EdgeInsets.all(borderWidth).add(padding),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppPalette.line, width: borderWidth),
      ),
      child: child,
    );
  }
}

/// A card with a title on the left and, optionally, one small button on the
/// right, then rows underneath: "Thông tin" with its "Sửa" button.
///
/// Rows are [AzCardRow]s, each of which draws the hairline above itself, so the
/// card needs no divider widgets and a row that is left out takes its hairline
/// with it.
class AzTitledCard extends StatelessWidget {
  const AzTitledCard({
    super.key,
    required this.title,
    this.trailing,
    this.children = const [],
  });

  final String title;

  /// Usually an `AzActionButton` of the compact size.
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AzCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.cardTitle,
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// One row of a card, with a hairline above it.
class AzCardRow extends StatelessWidget {
  const AzCardRow({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 9),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppPalette.lineSoft)),
      ),
      child: child,
    );
  }
}

/// A label on the left and its value on the right: "Chức vụ        IT".
///
/// A row with no value draws nothing at all, not the label with a dash or a
/// placeholder after it. That is the rule for every screen in the app: say what
/// is known, and leave out what is not.
class AzKeyValueRow extends StatelessWidget {
  const AzKeyValueRow({super.key, required this.label, required this.value});

  final String label;

  /// Null or empty omits the row.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final text = value;
    if (text == null || text.isEmpty) return const SizedBox.shrink();

    return AzCardRow(
      child: Row(
        children: [
          Text(label, style: AppType.body.copyWith(color: AppPalette.ink3)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.end,
              style: AppType.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
