import 'enums.dart';
import 'json_read.dart';

/// A person.
///
/// Two identifiers, kept apart on purpose. [id] is the database key and the only
/// thing any route accepts; [employeeCode] is the payroll reference HR types and
/// reads. v1 sent both under one JSON key named `employee_id`, and the real data
/// shows why that cannot hold: three separate accounts share the code `001`.
///
/// `GET /employees` returns a trimmed row to an ordinary employee -- id, code,
/// name, position, team, enrolment -- and the full record only to a privileged
/// caller. So [loginName], [role], [status], [email] and [phone] are null when
/// the caller was not entitled to them, which is different from the field being
/// empty. Use [isFullRecord] before showing a screen that needs them.
class Employee {
  final int id;
  final String employeeCode;
  final String fullName;
  final String? loginName;
  final Role? role;
  final EmployeeStatus? status;
  final String? email;
  final String? phone;
  final String? position;
  final String? team;
  final int? groupId;

  /// Present on roster rows only: whether this person has an enrolled face.
  /// Without it there is nothing to recognise, so nobody can clock them in.
  final bool? faceEnrolled;

  const Employee({
    required this.id,
    required this.employeeCode,
    required this.fullName,
    this.loginName,
    this.role,
    this.status,
    this.email,
    this.phone,
    this.position,
    this.team,
    this.groupId,
    this.faceEnrolled,
  });

  factory Employee.fromJson(Map<String, dynamic> json) => Employee(
        id: asInt(json['id']),
        employeeCode: asString(json['employee_code']),
        fullName: asString(json['full_name']),
        loginName: asStringOrNull(json['login_name']),
        role: json['role'] == null ? null : Role.parse(json['role']),
        status: json['status'] == null
            ? null
            : EmployeeStatus.parse(json['status']),
        email: asStringOrNull(json['email']),
        phone: asStringOrNull(json['phone']),
        position: asStringOrNull(json['position']),
        team: asStringOrNull(json['team']),
        groupId: asIntOrNull(json['group_id']),
        faceEnrolled: json['face_enrolled'] == null
            ? null
            : asBool(json['face_enrolled']),
      );

  /// Stored in [Session] so a restart does not force a sign-in. Only the fields
  /// `/login` returns are kept -- this is not a wire format the server reads.
  Map<String, dynamic> toJson() => {
        'id': id,
        'employee_code': employeeCode,
        'full_name': fullName,
        'login_name': loginName,
        'role': role?.wire,
        'status': status?.wire,
        'email': email,
        'phone': phone,
        'position': position,
        'team': team,
        'group_id': groupId,
        'face_enrolled': faceEnrolled,
      };

  /// Whether the privileged fields were included for this caller.
  bool get isFullRecord => role != null && status != null;

  bool get isActive => status == null || status == EmployeeStatus.active;

  /// What to show where v1 showed a login name: the person, not their account.
  String get displayName => fullName.isNotEmpty ? fullName : employeeCode;

  /// Team and position on one line, for a roster row subtitle.
  String get subtitle => [position, team].whereType<String>().join(' · ');

  Employee copyWith({bool? faceEnrolled}) => Employee(
        id: id,
        employeeCode: employeeCode,
        fullName: fullName,
        loginName: loginName,
        role: role,
        status: status,
        email: email,
        phone: phone,
        position: position,
        team: team,
        groupId: groupId,
        faceEnrolled: faceEnrolled ?? this.faceEnrolled,
      );
}

/// What `POST /login` returns: the token, and who it belongs to.
class LoginResult {
  final String token;
  final Employee employee;

  const LoginResult({required this.token, required this.employee});

  factory LoginResult.fromJson(Map<String, dynamic> json) => LoginResult(
        token: asString(json['token']),
        employee: Employee.fromJson(asObject(json['employee'])),
      );
}

/// What `POST /employees/<id>/face` reports.
///
/// [maskedEnrolled] false is not a failure: the server synthesises a masked
/// variant from the same frame and enrols the plain face alone when it cannot.
/// It also deletes any earlier masked row in that case, so recognition can never
/// keep matching the face this enrolment was correcting.
class FaceEnrolment {
  final int employeeId;
  final List<String> variants;
  final bool maskedEnrolled;
  final double? detScore;

  const FaceEnrolment({
    required this.employeeId,
    required this.variants,
    required this.maskedEnrolled,
    this.detScore,
  });

  factory FaceEnrolment.fromJson(Map<String, dynamic> json) => FaceEnrolment(
        employeeId: asInt(json['employee_id']),
        variants: (json['variants'] as List?)
                ?.map((v) => v.toString())
                .toList() ??
            const [],
        maskedEnrolled: asBool(json['masked_enrolled']),
        detScore: asDoubleOrNull(json['det_score']),
      );
}
