/// Model for attendance rules configuration
class AttendanceRule {
  final int? id;
  final String startTime; // Format: "HH:mm"
  final String endTime; // Format: "HH:mm"
  final int lateGraceMinutes;
  final int earlyLeaveGraceMinutes;
  final int allowedLateTimesPerMonth;
  final int allowedEarlyLeavePerMonth;
  final int autoCheckoutOffsetMinutes;
  final String notificationChannel; // App / SMS / Email
  final String workingDays; // e.g., "Mon,Tue,Wed,Thu,Fri"
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  AttendanceRule({
    this.id,
    required this.startTime,
    required this.endTime,
    required this.lateGraceMinutes,
    required this.earlyLeaveGraceMinutes,
    required this.allowedLateTimesPerMonth,
    required this.allowedEarlyLeavePerMonth,
    required this.autoCheckoutOffsetMinutes,
    required this.notificationChannel,
    required this.workingDays,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory AttendanceRule.fromJson(Map<String, dynamic> json) {
    return AttendanceRule(
      id: json['id'],
      startTime: json['start_time'] ?? '',
      endTime: json['end_time'] ?? '',
      lateGraceMinutes: json['late_grace_minutes'] ?? 0,
      earlyLeaveGraceMinutes: json['early_leave_grace_minutes'] ?? 0,
      allowedLateTimesPerMonth: json['allowed_late_times_per_month'] ?? 0,
      allowedEarlyLeavePerMonth: json['allowed_early_leave_per_month'] ?? 0,
      autoCheckoutOffsetMinutes: json['auto_checkout_offset_minutes'] ?? 60,
      notificationChannel: json['notification_channel'] ?? 'App',
      workingDays: json['working_days'] ?? 'Mon,Tue,Wed,Thu,Fri',
      isActive: json['is_active'] ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'start_time': startTime,
      'end_time': endTime,
      'late_grace_minutes': lateGraceMinutes,
      'early_leave_grace_minutes': earlyLeaveGraceMinutes,
      'allowed_late_times_per_month': allowedLateTimesPerMonth,
      'allowed_early_leave_per_month': allowedEarlyLeavePerMonth,
      'auto_checkout_offset_minutes': autoCheckoutOffsetMinutes,
      'notification_channel': notificationChannel,
      'working_days': workingDays,
      'is_active': isActive,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  AttendanceRule copyWith({
    int? id,
    String? startTime,
    String? endTime,
    int? lateGraceMinutes,
    int? earlyLeaveGraceMinutes,
    int? allowedLateTimesPerMonth,
    int? allowedEarlyLeavePerMonth,
    int? autoCheckoutOffsetMinutes,
    String? notificationChannel,
    String? workingDays,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AttendanceRule(
      id: id ?? this.id,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      lateGraceMinutes: lateGraceMinutes ?? this.lateGraceMinutes,
      earlyLeaveGraceMinutes: earlyLeaveGraceMinutes ?? this.earlyLeaveGraceMinutes,
      allowedLateTimesPerMonth: allowedLateTimesPerMonth ?? this.allowedLateTimesPerMonth,
      allowedEarlyLeavePerMonth: allowedEarlyLeavePerMonth ?? this.allowedEarlyLeavePerMonth,
      autoCheckoutOffsetMinutes: autoCheckoutOffsetMinutes ?? this.autoCheckoutOffsetMinutes,
      notificationChannel: notificationChannel ?? this.notificationChannel,
      workingDays: workingDays ?? this.workingDays,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  List<String> get workingDaysList => workingDays.split(',');
}
