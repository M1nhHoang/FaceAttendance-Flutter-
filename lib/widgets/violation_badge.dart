import 'package:flutter/material.dart';
import '../models/models.dart';

/// Badge widget to display violation status
class ViolationBadge extends StatelessWidget {
  final Violation? violation;
  final Attendance? attendance;
  final bool compact;

  const ViolationBadge({
    Key? key,
    this.violation,
    this.attendance,
    this.compact = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (violation != null) {
      return _buildFromViolation(violation!);
    } else if (attendance != null) {
      return _buildFromAttendance(attendance!);
    }
    return const SizedBox.shrink();
  }

  Widget _buildFromViolation(Violation violation) {
    if (!violation.isViolation && !violation.quotaUsed) {
      return const SizedBox.shrink();
    }

    final color = violation.isViolation ? Colors.red : Colors.orange;
    final icon = violation.isViolation ? Icons.warning : Icons.info;
    final text = violation.isViolation ? 'Vi phạm' : 'Sử dụng quota';

    return _buildBadge(
      color: color,
      icon: icon,
      text: compact ? '' : text,
    );
  }

  Widget _buildFromAttendance(Attendance attendance) {
    if (!(attendance.violationRecorded ?? false)) {
      return const SizedBox.shrink();
    }

    final isLate = attendance.isLate;
    final isEarly = attendance.isEarlyLeave;

    if (!isLate && !isEarly) {
      return const SizedBox.shrink();
    }

    final color = Colors.red;
    final icon = Icons.warning;
    final text = isLate ? 'Trễ ${attendance.lateMinutes}p' : 'Sớm ${attendance.earlyLeaveMinutes}p';

    return _buildBadge(
      color: color,
      icon: icon,
      text: compact ? '' : text,
    );
  }

  Widget _buildBadge({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    if (compact) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          if (text.isNotEmpty) ...[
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
}
