/// Model for attendance violation records
class Violation {
  final int? id;
  final int userId;
  final int? attendanceId;
  final DateTime violationDate;
  final String violationType; // late_checkin, early_checkout, missing_checkout
  final int deviationMinutes;
  final bool isWithinGrace;
  final bool quotaUsed;
  final int quotaRemaining;
  final bool isViolation;
  final bool notificationSent;
  final String? notificationMessage;
  final DateTime? createdAt;

  // Extra fields for display
  String? userName;
  String? userDepartment;

  Violation({
    this.id,
    required this.userId,
    this.attendanceId,
    required this.violationDate,
    required this.violationType,
    this.deviationMinutes = 0,
    this.isWithinGrace = false,
    this.quotaUsed = false,
    this.quotaRemaining = 0,
    this.isViolation = false,
    this.notificationSent = false,
    this.notificationMessage,
    this.createdAt,
    this.userName,
    this.userDepartment,
  });

  factory Violation.fromJson(Map<String, dynamic> json) {
    // Auto-checkout logs have 'scheduled_checkout_time' instead of 'violation_type'
    final isAutoCheckout = json.containsKey('scheduled_checkout_time');
    
    return Violation(
      id: json['id'],
      userId: json['user_id'] ?? 0,
      attendanceId: json['attendance_id'],
      violationDate: json['violation_date'] != null
          ? DateTime.parse(json['violation_date'])
          : (json['created_at'] != null 
              ? DateTime.parse(json['created_at']).toLocal()
              : DateTime.now()),
      violationType: isAutoCheckout ? 'missing_checkout' : (json['violation_type'] ?? ''),
      deviationMinutes: json['deviation_minutes'] ?? 0,
      isWithinGrace: json['is_within_grace'] ?? false,
      quotaUsed: json['quota_used'] ?? false,
      quotaRemaining: json['quota_remaining'] ?? 0,
      isViolation: json['is_violation'] ?? false,
      notificationSent: json['notification_sent'] ?? false,
      notificationMessage: json['notification_message'],
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : null,
      userName: json['user_name'] ?? json['full_name'],
      userDepartment: json['user_department'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'attendance_id': attendanceId,
      'violation_date': violationDate.toIso8601String(),
      'violation_type': violationType,
      'deviation_minutes': deviationMinutes,
      'is_within_grace': isWithinGrace,
      'quota_used': quotaUsed,
      'quota_remaining': quotaRemaining,
      'is_violation': isViolation,
      'notification_sent': notificationSent,
      'notification_message': notificationMessage,
      'created_at': createdAt?.toIso8601String(),
      'user_name': userName,
      'user_department': userDepartment,
    };
  }

  String get violationTypeDisplay {
    switch (violationType) {
      case 'late_checkin':
        return 'Đi trễ';
      case 'early_checkout':
        return 'Về sớm';
      case 'missing_checkout':
        return 'Quên checkout';
      default:
        return violationType;
    }
  }

  String get statusDisplay {
    if (!isViolation && quotaUsed) {
      return 'Sử dụng quota';
    } else if (isViolation) {
      return 'Vi phạm';
    } else {
      return 'Đúng giờ';
    }
  }

  String get deviationDisplay {
    if (deviationMinutes == 0) return 'Đúng giờ';
    return '$deviationMinutes phút';
  }
}
