import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_typography.dart';

/// The semantic weight of a status chip. The colour is chosen from this rather
/// than passed in, so "violation" is the same red everywhere and nobody has to
/// remember which of `Colors.red` / `#FF383C` / `Colors.redAccent` this screen
/// happened to use.
enum AzTone { neutral, info, success, warning, danger, unknown }

extension AzToneColors on AzTone {
  Color get fg => switch (this) {
    AzTone.neutral => AppColors.inkMuted,
    AzTone.info => AppColors.info,
    AzTone.success => AppColors.success,
    AzTone.warning => AppColors.warning,
    AzTone.danger => AppColors.danger,
    AzTone.unknown => AppColors.unknown,
  };

  Color get bg => switch (this) {
    AzTone.neutral => AppColors.subtle,
    AzTone.info => AppColors.infoSoft,
    AzTone.success => AppColors.successSoft,
    AzTone.warning => AppColors.warningSoft,
    AzTone.danger => AppColors.dangerSoft,
    AzTone.unknown => AppColors.unknownSoft,
  };
}

/// A small status pill: tinted background, coloured label, optional icon.
///
/// Never renders when [label] is empty. The v2 enums deliberately give
/// `PresenceStatus.unknown` and `DayStatus.unknown` an empty label — the server
/// declining to characterise a day — and an empty chip is a coloured blob that
/// says nothing. Callers can pass the label straight through without guarding.
class AzChip extends StatelessWidget {
  const AzChip({
    super.key,
    required this.label,
    this.tone = AzTone.neutral,
    this.icon,
    this.dense = false,
  });

  final String label;
  final AzTone tone;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : AppSpace.sm,
        vertical: dense ? 2 : AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: tone.fg),
            const SizedBox(width: 4),
          ],
          Text(label, style: AppText.chip.copyWith(color: tone.fg)),
        ],
      ),
    );
  }
}

/// A label/value pair for a summary strip — "Đi muộn / 3 lần".
class AzStat extends StatelessWidget {
  const AzStat({
    super.key,
    required this.label,
    required this.value,
    this.tone = AzTone.neutral,
  });

  final String label;
  final String value;
  final AzTone tone;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppText.figureSm.copyWith(
            color: tone == AzTone.neutral ? AppColors.ink : tone.fg,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: AppText.meta, maxLines: 2),
      ],
    );
  }
}
