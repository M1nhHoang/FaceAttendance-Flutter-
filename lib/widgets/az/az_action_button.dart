import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';

/// What an [AzActionButton] looks like.
enum AzActionKind {
  /// White with a grey border: most buttons ("Sửa", "Sửa giờ vào", "Huỷ").
  outline,

  /// Tinted blue with a blue border: the action to take on a day, "Ghi nghỉ phép".
  accent,

  /// Solid blue: the one thing a page or a dialog is for ("Thêm nhân viên",
  /// "Cập nhật").
  primary,

  /// White with a red border and red text: "Vô hiệu hoá".
  danger,
}

/// How tall and how wide-set an [AzActionButton] is. Each is a size the boards
/// use; the name says where.
enum AzActionSize {
  /// 34 tall: the button in a card's title row, and a row of small actions.
  compact,

  /// 40 tall: a page header's button, "Thêm nhân viên" and "Xuất Excel".
  regular,

  /// 44 tall: the actions under a day's detail, in two columns.
  large,

  /// 44 tall with the larger label: the footer of a dialog.
  dialog,

  /// 48 tall: a button that is a line of its own, "Vô hiệu hoá".
  block,

  /// 50 tall with the largest label: the one button that ends a phone's page or
  /// sheet.
  hero,

  /// 44 tall, as [large], with 10 at each side of the label instead of 16: for two
  /// buttons side by side in a phone's sheet ("Sửa giờ vào" and "Sửa giờ ra"), which at
  /// 360 dp with the largest text size (1.3) have 156 dp each, and with 16 at each side
  /// leave a label of 102.6 dp 100 dp and cut it with "…".
  pair,
}

typedef _Metrics = ({
  double height,
  double radius,
  TextStyle text,
  double icon,
  double gap,
  double pad,
});

/// The rectangular button of the redesigned screens, in the four colourings and
/// six sizes the boards draw.
///
/// While [busy] it is disabled and a spinner covers the label, and it keeps the
/// width the label gave it so the layout around it does not jump when a form is
/// sent. A screen that lets someone press "Cập nhật" twice because the button
/// stayed live is the bug this exists to prevent.
class AzActionButton extends StatelessWidget {
  const AzActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = AzActionKind.outline,
    this.size = AzActionSize.regular,
    this.busy = false,
    this.expand = false,
  });

  final String label;

  /// Null disables the button, drawn at half strength.
  final VoidCallback? onPressed;
  final AzIconData? icon;
  final AzActionKind kind;
  final AzActionSize size;
  final bool busy;

  /// Fill the width it is given instead of hugging its label.
  final bool expand;

  _Metrics get _metrics => switch (size) {
    AzActionSize.compact => (
      height: 34,
      radius: 10,
      text: AppType.buttonSmall,
      icon: 16,
      gap: 6,
      pad: 12,
    ),
    // The outlined header button is weight 500 and the solid one 600: they are
    // two different buttons in the boards, and it shows.
    AzActionSize.regular => (
      height: 40,
      radius: 10,
      text: kind == AzActionKind.outline ? AppType.bodyMedium : AppType.button,
      icon: 18,
      gap: 8,
      pad: kind == AzActionKind.outline ? 14 : 16,
    ),
    AzActionSize.large => (
      height: 44,
      radius: 12,
      text: AppType.button,
      icon: 18,
      gap: 6,
      pad: 16,
    ),
    AzActionSize.dialog => (
      height: 44,
      radius: 12,
      text: AppType.buttonLarge,
      icon: 18,
      gap: 6,
      pad: kind == AzActionKind.primary ? 18 : 16,
    ),
    AzActionSize.block => (
      height: 48,
      radius: 12,
      text: AppType.buttonLarge,
      icon: 18,
      gap: 8,
      pad: 16,
    ),
    AzActionSize.hero => (
      height: 50,
      radius: 14,
      text: AppType.buttonHero,
      icon: 18,
      gap: 8,
      pad: 16,
    ),
    AzActionSize.pair => (
      height: 44,
      radius: 12,
      text: AppType.button,
      icon: 18,
      gap: 6,
      pad: 10,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final m = _metrics;
    final enabled = onPressed != null && !busy;

    final (Color fill, Color? border, Color ink) = switch (kind) {
      AzActionKind.outline => (
        AppPalette.surface,
        AppPalette.lineStrong,
        AppPalette.ink2,
      ),
      AzActionKind.accent => (
        AppPalette.accentSoft,
        AppPalette.accentLine,
        AppPalette.accentInk,
      ),
      AzActionKind.primary => (AppPalette.accent, null, AppPalette.surface),
      AzActionKind.danger => (
        AppPalette.surface,
        AppPalette.dangerLine,
        AppPalette.danger,
      ),
    };

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          AzIcon(icon!, size: m.icon, color: ink),
          SizedBox(width: m.gap),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: m.text.copyWith(color: ink),
          ),
        ),
      ],
    );

    final button = Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(m.radius),
          side: border == null ? BorderSide.none : BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            height: m.height,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: m.pad),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Hidden, not removed, so the width stays. An opacity of 0 also
                  // takes what it covers out of what a screen reader is told, and
                  // the label is the button's only name: kept, a busy button is
                  // still read as "Gửi", only no longer pressable.
                  Opacity(
                    opacity: busy ? 0 : 1,
                    alwaysIncludeSemantics: true,
                    child: content,
                  ),
                  if (busy)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final semantic = Semantics(button: true, enabled: enabled, child: button);
    return expand
        ? SizedBox(width: double.infinity, child: semantic)
        : semantic;
  }
}
