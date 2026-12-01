import 'package:flutter/material.dart';

import '../api/api.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

// `PenaltyBadges`, the day's verdict as chips, was here until slice S11. Nothing has
// drawn it since the old Lịch sử page (`LogsPage`) was removed in S6: the new pages
// draw a day's words with `AzTag`. What is left is the attendance tab's.

/// Where a check came from, which is also how much it is trusted.
///
/// Deliberately not a chip: provenance is quiet metadata sitting next to loud
/// verdicts, and giving it the same weight would flatten that hierarchy.
class SourceChip extends StatelessWidget {
  final CheckSource source;

  const SourceChip(this.source, {super.key});

  @override
  Widget build(BuildContext context) {
    // No default arm on purpose: a fourth source added on the server should
    // fail to compile here rather than quietly render as something else.
    final (color, icon) = switch (source) {
      CheckSource.station => (AppColors.success, Icons.sensor_door_outlined),
      CheckSource.mobile => (AppColors.info, Icons.phone_android),
      CheckSource.manual => (AppColors.brand, Icons.edit_note),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          source.label,
          style: AppText.chip.copyWith(
            color: color,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

/// Minutes, or the fact that they are unknown.
///
/// `worked_minutes` is null when the departure was never recorded. Formatting
/// that as `00:00` would say the person worked nothing, which is the one thing
/// the record went out of its way not to claim.
///
/// Hours are not capped at 24: a 26-hour span is an anomaly worth seeing as
/// `26:00`, not wrapped to `02:00`.
String formatMinutes(int? minutes) {
  if (minutes == null) return 'chưa rõ';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return '${hours.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
}
