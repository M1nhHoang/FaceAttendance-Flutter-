import 'package:flutter/material.dart';
import '../models/models.dart';

/// Dialog to show violation notification
class ViolationNotificationDialog extends StatelessWidget {
  final String title;
  final String message;
  final Violation? violation;
  final VoidCallback? onClose;

  const ViolationNotificationDialog({
    Key? key,
    required this.title,
    required this.message,
    this.violation,
    this.onClose,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        padding: const EdgeInsets.all(24),
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: _getColor().withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _getIcon(),
                color: _getColor(),
                size: 32,
              ),
            ),
            const SizedBox(height: 16),

            // Title
            Text(
              title,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _getColor(),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),

            // Message
            Text(
              message,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),

            // Violation details
            if (violation != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    _buildDetailRow(
                      'Loại',
                      violation!.violationTypeDisplay,
                    ),
                    const SizedBox(height: 6),
                    _buildDetailRow(
                      'Chênh lệch',
                      violation!.deviationDisplay,
                    ),
                    const SizedBox(height: 6),
                    _buildDetailRow(
                      'Trạng thái',
                      violation!.statusDisplay,
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  onClose?.call();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _getColor(),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Đã hiểu',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getColor() {
    if (violation?.isViolation ?? false) {
      return Colors.red;
    } else if (violation?.quotaUsed ?? false) {
      return Colors.orange;
    }
    return Colors.blue;
  }

  IconData _getIcon() {
    if (violation?.isViolation ?? false) {
      return Icons.error;
    } else if (violation?.quotaUsed ?? false) {
      return Icons.info;
    }
    return Icons.check_circle;
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: Colors.black54,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  /// Static method to show the dialog
  static Future<void> show(
    BuildContext context, {
    required String title,
    required String message,
    Violation? violation,
    VoidCallback? onClose,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ViolationNotificationDialog(
        title: title,
        message: message,
        violation: violation,
        onClose: onClose,
      ),
    );
  }
}
