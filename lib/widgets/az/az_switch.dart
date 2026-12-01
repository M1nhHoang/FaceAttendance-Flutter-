import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_card.dart';

/// The on/off switch of boards 15 and 16: a 44 by 26 track, blue when on and grey
/// when off, with a white knob 20 across.
///
/// The control is drawn at that size but answers a tap in a box 52 wide and
/// [hitHeight] tall around it, as the boards' button does, so it is not a hard
/// target for a thumb. The box is 40 tall on its own (board 16) and 36 inside a
/// row of a card (board 15).
///
/// [semanticLabel] is what a screen reader calls it. When the switch sits in a row
/// that already says what it is for, put the row's text here too: a switch that
/// announces itself as just "on" does not say what is on.
class AzSwitch extends StatelessWidget {
  const AzSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.hitHeight = 40,
  });

  final bool value;

  /// Null disables the switch, drawn at half strength.
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  /// The height of the area that answers a tap.
  final double hitHeight;

  static const double trackWidth = 44;
  static const double trackHeight = 26;
  static const double knob = 20;
  static const double inset = 3;

  /// The width of the area that answers a tap.
  static const double hitWidth = 52;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;

    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: enabled ? () => onChanged!(!value) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => onChanged!(!value) : null,
          child: SizedBox(
            width: hitWidth,
            height: hitHeight,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                width: trackWidth,
                height: trackHeight,
                decoration: BoxDecoration(
                  color: value ? AppPalette.accent : AppPalette.lineStrong,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOut,
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(inset),
                    child: Container(
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        color: AppPalette.surface,
                        shape: BoxShape.circle,
                        boxShadow: AppPalette.knob,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of a titled card with a label on the left and a switch on the right:
/// "Cho phép đăng nhập trên ứng dụng".
///
/// The hairline above it and the 2 of padding are the boards'. The switch's own
/// 52 wide box carries 4 of empty space beside the track, which the row takes back
/// so that the track's edge lines up with the right edge of the values above it.
class AzSwitchRow extends StatelessWidget {
  const AzSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return AzCardRow(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppType.body.copyWith(color: AppPalette.ink3),
            ),
          ),
          const SizedBox(width: 12),
          Transform.translate(
            offset: const Offset(4, 0),
            child: AzSwitch(
              value: value,
              onChanged: onChanged,
              semanticLabel: label,
              hitHeight: 36,
            ),
          ),
        ],
      ),
    );
  }
}
