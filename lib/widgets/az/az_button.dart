import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_typography.dart';

enum AzButtonKind { primary, secondary, danger }

/// The pill button from the design, with the one thing every screen in this app
/// hand-rolled differently: a busy state.
///
/// While [busy] is true the button is disabled and shows a spinner *in place of
/// the label at the same width*, so a form does not jump when you submit it.
/// Screens that let the user press "save" twice because the button stayed live
/// is the bug this exists to prevent.
class AzButton extends StatelessWidget {
  const AzButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AzButtonKind.primary,
    this.icon,
    this.busy = false,
    this.expand = true,
  });

  const AzButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = true,
  }) : kind = AzButtonKind.secondary;

  const AzButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = true,
  }) : kind = AzButtonKind.danger;

  final String label;

  /// Null disables the button. [busy] disables it too, without the caller
  /// having to null this out and remember to put it back.
  final VoidCallback? onPressed;

  final AzButtonKind kind;
  final IconData? icon;
  final bool busy;

  /// False makes the button hug its label, for a dialog action or a pair of
  /// buttons sharing a row.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final style = switch (kind) {
      AzButtonKind.primary => AppTheme.primaryButtonStyle,
      AzButtonKind.secondary => AppTheme.secondaryButtonStyle,
      AzButtonKind.danger => AppTheme.dangerButtonStyle,
    };
    final onLabel = switch (kind) {
      AzButtonKind.secondary => AppColors.ink,
      _ => AppColors.onAction,
    };

    final child = busy
        ? SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: onLabel),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: AppSpace.sm),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.button.copyWith(color: onLabel),
                ),
              ),
            ],
          );

    final button = kind == AzButtonKind.secondary
        ? OutlinedButton(
            style: style,
            onPressed: busy ? null : onPressed,
            child: child,
          )
        : ElevatedButton(
            style: style,
            onPressed: busy ? null : onPressed,
            child: child,
          );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A quiet, tappable text link — "Quên mật khẩu?", "Thử lại".
class AzLink extends StatelessWidget {
  const AzLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = AppColors.accent,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs,
        ),
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: AppText.label.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// A round icon button on a glass or photographic surface, where a bare
/// `IconButton` would have no edge to sit against.
class AzCircleButton extends StatelessWidget {
  const AzCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.background = AppColors.surface,
    this.foreground = AppColors.ink,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  /// Required, not optional: these buttons are icon-only, so the tooltip is the
  /// only name the control has for a screen reader.
  final String tooltip;

  final Color background;
  final Color foreground;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: size,
            width: size,
            child: Icon(icon, size: size * 0.5, color: foreground),
          ),
        ),
      ),
    );
  }
}
