/// Model for attendance records
class Attendance {
  final int? id;
  final int userId;
  final String? userName;
  final String? userDepartment;
  final DateTime? checkinTime;
  final DateTime? checkoutTime;
  final String? checkinLocation;
  final String? checkoutLocation;
  final double? checkinLatitude;
  final double? checkinLongitude;
  final double? checkoutLatitude;
  final double? checkoutLongitude;
  final String? checkinImage;
  final String? checkoutImage;
  
  // New fields for violation tracking
  final String? checkinStatus; // on_time, late, grace_period
  final String? checkoutStatus; // on_time, early, grace_period, missing, auto
  final int? lateMinutes;
  final int? earlyLeaveMinutes;
  final bool? isAutoCheckout;
  final bool? violationRecorded;
  
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Attendance({
    this.id,
    required this.userId,
    this.userName,
    this.userDepartment,
    this.checkinTime,
    this.checkoutTime,
    this.checkinLocation,
    this.checkoutLocation,
    this.checkinLatitude,
    this.checkinLongitude,
    this.checkoutLatitude,
    this.checkoutLongitude,
    this.checkinImage,
    this.checkoutImage,
    this.checkinStatus,
    this.checkoutStatus,
    this.lateMinutes,
    this.earlyLeaveMinutes,
    this.isAutoCheckout,
    this.violationRecorded,
    this.createdAt,
    this.updatedAt,
  });

  factory Attendance.fromJson(Map<String, dynamic> json) {
    return Attendance(
      id: json['id'],
      userId: json['user_id'] ?? 0,
      userName: json['user_name'],
      userDepartment: json['user_department'],
      checkinTime: json['checkin_time'] != null
          ? DateTime.parse(json['checkin_time'])
          : null,
      checkoutTime: json['checkout_time'] != null
          ? DateTime.parse(json['checkout_time'])
          : null,
      checkinLocation: json['checkin_location'],
      checkoutLocation: json['checkout_location'],
      checkinLatitude: json['checkin_latitude']?.toDouble(),
      checkinLongitude: json['checkin_longitude']?.toDouble(),
      checkoutLatitude: json['checkout_latitude']?.toDouble(),
      checkoutLongitude: json['checkout_longitude']?.toDouble(),
      checkinImage: json['checkin_image'],
      checkoutImage: json['checkout_image'],
      checkinStatus: json['checkin_status'],
      checkoutStatus: json['checkout_status'],
      lateMinutes: json['late_minutes'],
      earlyLeaveMinutes: json['early_leave_minutes'],
      isAutoCheckout: json['is_auto_checkout'],
      violationRecorded: json['violation_recorded'],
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
      'user_id': userId,
      'user_name': userName,
      'user_department': userDepartment,
      'checkin_time': checkinTime?.toIso8601String(),
      'checkout_time': checkoutTime?.toIso8601String(),
      'checkin_location': checkinLocation,
      'checkout_location': checkoutLocation,
      'checkin_latitude': checkinLatitude,
      'checkin_longitude': checkinLongitude,
      'checkout_latitude': checkoutLatitude,
      'checkout_longitude': checkoutLongitude,
      'checkin_image': checkinImage,
      'checkout_image': checkoutImage,
      'checkin_status': checkinStatus,
      'checkout_status': checkoutStatus,
      'late_minutes': lateMinutes,
      'early_leave_minutes': earlyLeaveMinutes,
      'is_auto_checkout': isAutoCheckout,
      'violation_recorded': violationRecorded,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  String get checkinStatusDisplay {
    switch (checkinStatus) {
      case 'on_time':
        return 'Đúng giờ';
      case 'late':
        return 'Trễ';
      case 'grace_period':
        return 'Trong thời gian cho phép';
      default:
        return checkinStatus ?? '';
    }
  }

  String get checkoutStatusDisplay {
    switch (checkoutStatus) {
      case 'on_time':
        return 'Đúng giờ';
      case 'early':
        return 'Sớm';
      case 'grace_period':
        return 'Trong thời gian cho phép';
      case 'missing':
        return 'Quên checkout';
      case 'auto':
        return 'Tự động checkout';
      default:
        return checkoutStatus ?? '';
    }
  }

  bool get hasViolation => violationRecorded ?? false;
  bool get isLate => checkinStatus == 'late';
  bool get isEarlyLeave => checkoutStatus == 'early';
}
