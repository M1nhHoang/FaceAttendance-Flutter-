import 'package:flutter/material.dart';

import '../api/api.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'az/az_chip.dart';

/// The verdict on one closed day.
///
/// Replaces the v1 badge, which read a single `is_violation` boolean off a
/// violation row. A v2 day is judged on three axes independently and can deviate
/// on more than one, so this shows a chip per axis rather than one summary — a
/// day that is both late and short would otherwise have to hide one of them.
///
/// Nothing here decides anything: [Penalty] is computed by the server on every
/// read, because excusing an earlier day changes the verdict on later ones.
class PenaltyBadges extends StatelessWidget {
  final TimesheetDay day;
  final bool compact;

  const PenaltyBadges({super.key, required this.day, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      // A violation and a spent allowance are the same fact with different
      // consequences, so they share a label and differ only in tone.
      if (day.latePenalty == Penalty.violation)
        _chip('Muộn ${day.lateMinutes}p', AzTone.danger, Icons.schedule)
      else if (day.latePenalty == Penalty.quota)
        _chip('Muộn ${day.lateMinutes}p', AzTone.warning, Icons.schedule),
      if (day.earlyPenalty == Penalty.violation)
        _chip('Sớm ${day.earlyMinutes}p', AzTone.danger, Icons.logout)
      else if (day.earlyPenalty == Penalty.quota)
        _chip('Sớm ${day.earlyMinutes}p', AzTone.warning, Icons.logout),
      if (day.attendancePenalty == Penalty.violation)
        _chip(day.status.label, AzTone.danger, Icons.error_outline),
      // An excusal overrides the record, so it is stated rather than implied by
      // the absence of a chip.
      if (day.isExcused) _chip('Được bỏ qua', AzTone.info, Icons.verified),
    ];

    // A day with nothing wrong gets no chip at all. It used to get a green
    // 'Đủ giờ', which is the loudest thing on a screen whose whole job is to
    // surface the days that are NOT fine: a month of clean days became a column
    // of green pills for the eye to wade through before finding the one that
    // matters. Absence is the clearer statement, and it costs no room.
    //
    // Still always a Wrap, empty or not: the v1 version early-returned a bare
    // chip here, so any spacing or alignment applied to the Wrap silently
    // skipped the most common row in the list.
    return Wrap(spacing: 6, runSpacing: 4, children: chips);
  }

  Widget _chip(String text, AzTone tone, IconData icon) {
    // `day.status.label` is the empty string for DayStatus.unknown -- the server
    // declining to characterise the day. AzChip renders nothing for an empty
    // label, so that stays silent instead of becoming a blank coloured pill.
    if (compact) {
      return _IconOnlyChip(tone: tone, icon: icon, semanticLabel: text);
    }
    return AzChip(label: text, tone: tone, icon: icon);
  }
}

/// The [PenaltyBadges] `compact` form: the icon alone, with the label it
/// replaced kept as the accessible name.
class _IconOnlyChip extends StatelessWidget {
  const _IconOnlyChip({
    required this.tone,
    required this.icon,
    required this.semanticLabel,
  });

  final AzTone tone;
  final IconData icon;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (semanticLabel.isEmpty) return const SizedBox.shrink();
    return Tooltip(
      message: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: tone.bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 14, color: tone.fg),
      ),
    );
  }
}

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
