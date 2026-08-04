import 'package:flutter/material.dart';

import '../api/api.dart';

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
      if (day.latePenalty == Penalty.violation)
        _chip('Muộn ${day.lateMinutes}p', Colors.red, Icons.schedule)
      else if (day.latePenalty == Penalty.quota)
        _chip('Muộn ${day.lateMinutes}p', Colors.orange, Icons.schedule),
      if (day.earlyPenalty == Penalty.violation)
        _chip('Sớm ${day.earlyMinutes}p', Colors.red, Icons.logout)
      else if (day.earlyPenalty == Penalty.quota)
        _chip('Sớm ${day.earlyMinutes}p', Colors.orange, Icons.logout),
      if (day.attendancePenalty == Penalty.violation)
        _chip(day.status.label, Colors.red, Icons.error_outline),
      // An excusal overrides the record, so it is stated rather than implied by
      // the absence of a chip.
      if (day.isExcused) _chip('Được bỏ qua', Colors.blue, Icons.verified),
    ];

    if (chips.isEmpty) {
      return _chip('Đủ giờ', Colors.green, Icons.check_circle_outline);
    }
    return Wrap(spacing: 6, runSpacing: 4, children: chips);
  }

  Widget _chip(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      );
}

/// Where a check came from, which is also how much it is trusted.
class SourceChip extends StatelessWidget {
  final CheckSource source;

  const SourceChip(this.source, {super.key});

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (source) {
      CheckSource.station => (Colors.green, Icons.sensor_door_outlined),
      CheckSource.mobile => (Colors.blue, Icons.phone_android),
      CheckSource.manual => (Colors.deepPurple, Icons.edit_note),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(source.label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

/// Minutes, or the fact that they are unknown.
///
/// `worked_minutes` is null when the departure was never recorded. Formatting
/// that as `00:00` would say the person worked nothing, which is the one thing
/// the record went out of its way not to claim.
String formatMinutes(int? minutes) {
  if (minutes == null) return 'chưa rõ';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return '${hours.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
}
