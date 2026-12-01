import '../../api/session.dart';
import 'staff_rules.dart';

/// The person signed in now, as the rules of the Nhân sự pages see them. A signed-out
/// app has the least privilege, which is nothing: no button of the profile is
/// offered to it. Read each time a profile or a form is built, so that a role that
/// changes while the app is open is the one the buttons follow.
StaffCaller staffCaller() => StaffCaller(
  role: Session.instance.role,
  id: Session.instance.employeeId,
);
