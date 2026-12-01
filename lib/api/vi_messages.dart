/// Vietnamese for everything the server says out loud.
///
/// The API answers in English -- `{"ok": false, "error": "no face detected"}` --
/// and roughly twenty screens printed that string straight into the interface.
/// Nobody using this app reads English, so a failure arrived as a sentence the
/// person in front of the tablet could not act on.
///
/// Translating at the boundary rather than at each call site is what makes that
/// fixable at all: the alternative is twenty `switch`es that drift apart, and a
/// new server message silently appearing in English on whichever screen was
/// missed. [ApiException.message] and [CheckOutcome.reason] both come through
/// here, so a screen that shows either of them is already in Vietnamese and
/// needs no change.
///
/// A string that is not recognised is returned unchanged. That is deliberate:
/// swallowing it behind a generic "Đã xảy ra lỗi" would cost the one detail that
/// says what went wrong, and the server already carries a few messages that are
/// Vietnamese to begin with. Every message the server can currently produce is
/// covered below; anything appearing untranslated is new and wants adding here.
library;

/// Exact matches, keyed by the English the server sends.
///
/// Every translation is a sentence a person reads, so every one ends with a full
/// stop, as the app's own error sentences do ("Số điện thoại không hợp lệ.";
/// decision D144). A screen that puts words of its own after one of these closes it
/// with that stop and does not add a second.
const Map<String, String> _exact = {
  // Faces and checks -- the ones an ordinary employee meets.
  'no face detected': 'Không thấy khuôn mặt trong khung hình.',
  'face not recognised': 'Chưa nhận ra khuôn mặt này.',
  'no face enrolled for this account':
      'Tài khoản này chưa đăng ký khuôn mặt.',
  'the face does not match the signed-in account':
      'Khuôn mặt không khớp với tài khoản đang đăng nhập.',
  'an image file is required': 'Không gửi được ảnh, thử lại.',
  'no photo': 'Không có ảnh.',
  'no enrolled image': 'Chưa có ảnh khuôn mặt.',
  'account is not active': 'Tài khoản đã ngừng hoạt động.',
  // `services/identity.py` words the same condition differently at sign-in
  // than the auth decorator does mid-session. Both reach a screen.
  'account is inactive': 'Tài khoản đã ngừng hoạt động.',
  'authentication required': 'Vui lòng đăng nhập lại.',
  // The single most-hit error path in the app: a mistyped password. It was
  // reaching the sign-in screen in English.
  'incorrect username or password':
      'Tên đăng nhập hoặc mật khẩu không đúng.',
  // Every authenticated route answers this once a token ages out, and the
  // screens that show it are the ones that render before the global sign-out
  // handler has swapped them.
  'invalid or expired token': 'Phiên đăng nhập đã hết hạn.',
  'insufficient privileges': 'Bạn không có quyền thực hiện việc này.',
  'not found': 'Không tìm thấy.',
  'no such employee': 'Không tìm thấy nhân viên.',

  // Sign-in and passwords.
  'login_name and password are required':
      'Nhập tên đăng nhập và mật khẩu.',
  'current password is incorrect': 'Mật khẩu hiện tại không đúng.',
  'current_password and new_password are required':
      'Nhập mật khẩu hiện tại và mật khẩu mới.',
  'the new password is the same as the current one':
      'Mật khẩu mới trùng với mật khẩu cũ.',
  'only an admin may set another person\'s password':
      'Chỉ quản trị viên mới được đặt lại mật khẩu của người khác.',
  // Since server commit 932cc18 (it was a 500 before). The profile offers no password
  // to a person with no login name, so this is not met on the way the app goes.
  'this person has no login name to set a password for':
      'Người này chưa có tên đăng nhập.',

  // Roles and accounts.
  'only an admin may change a role':
      'Chỉ quản trị viên mới được đổi vai trò.',
  'only an admin may create an admin':
      'Chỉ quản trị viên mới được tạo tài khoản quản trị.',
  'only an admin may deactivate an admin':
      'Chỉ quản trị viên mới được vô hiệu hoá tài khoản quản trị.',
  'you cannot change your own role': 'Bạn không thể tự đổi vai trò của mình.',
  'you cannot deactivate your own account':
      'Bạn không thể tự vô hiệu hoá tài khoản của mình.',
  'full_name is required': 'Nhập họ tên.',
  'full_name cannot be empty': 'Họ tên không được để trống.',
  'name is required': 'Nhập tên.',
  'name cannot be empty': 'Tên không được để trống.',
  'phone is required': 'Nhập số điện thoại.',

  // Attendance edits, approvals, separation of duty.
  'a reason is required': 'Nhập lý do.',
  'you cannot record your own attendance':
      'Bạn không thể tự chấm công cho mình.',
  'you cannot excuse your own day; ask another approver':
      'Bạn không thể tự duyệt ngày của mình, nhờ người khác duyệt.',
  'you cannot alter the excusal on your own day':
      'Bạn không thể sửa phần duyệt trên ngày của chính mình.',
  'no timesheet for that employee and date':
      'Không có bảng công của nhân viên này vào ngày đó.',
  'no policy governs that employee on that date':
      'Chưa có quy định giờ giấc áp dụng cho nhân viên này vào ngày đó.',
  'employee_id and an ISO-8601 logged_at are required':
      'Cần chọn nhân viên và thời điểm chấm công.',
  'checks are per employee; give a numeric employee_id':
      'Cần chọn một nhân viên cụ thể.',
  'allowances are per employee; give a numeric employee_id':
      'Cần chọn một nhân viên cụ thể.',

  // Dates and ranges.
  'invalid date range': 'Khoảng thời gian không hợp lệ.',
  'invalid date range; use ?month=YYYY-MM or ?from=&to=':
      'Khoảng thời gian không hợp lệ.',
  'month must be YYYY-MM': 'Tháng phải có dạng YYYY-MM.',
  'work_date must be YYYY-MM-DD': 'Ngày phải có dạng YYYY-MM-DD.',
  'start_time must be before end_time':
      'Giờ bắt đầu phải trước giờ kết thúc.',

  // Groups, devices, stations.
  'group_id must be an integer or \'default\'':
      'Nhóm không hợp lệ.',
  'device_code is required': 'Nhập mã thiết bị.',
  'invalid station key': 'Khoá thiết bị không đúng.',
  'station access is not configured on this server':
      'Máy chủ chưa bật chế độ chấm công tại quầy.',
  'kind must be station or mobile': 'Loại chấm công không hợp lệ.',
  'variant must be \'normal\' or \'masked\'': 'Kiểu ảnh không hợp lệ.',

  // The client's own words, not the server's: a failure below HTTP, and an
  // answer that is not the API's (`ApiClient._describeTransportFailure`,
  // `_decode`). English like the rest, and printed by screens the same way; the
  // ones that carry an address or a detail are in the patterns below.
  'the server did not answer in time': 'Máy chủ không trả lời.',
  'the secure connection to the server was refused':
      'Không tạo được kết nối bảo mật tới máy chủ.',
  'request failed': 'Yêu cầu không thành công.',
  'could not load image': 'Không tải được ảnh.',
};

/// Patterns for the messages that carry a number or a name. Each ends with a full
/// stop, as the exact matches do (decision D144).
final List<(RegExp, String Function(RegExpMatch))> _patterns = [
  // Failures of the connection itself. The address and the detail the client
  // adds are left out: the person using the app cannot act on them.
  (
    RegExp(r'^cannot reach the server at .*$'),
    (m) => 'Không kết nối được tới máy chủ.',
  ),
  (
    RegExp(r'^the connection was interrupted: .*$'),
    (m) => 'Kết nối bị ngắt.',
  ),
  (
    RegExp(r'^unexpected response from the server.*$'),
    (m) => 'Không đọc được câu trả lời của máy chủ.',
  ),
  // The debounce. Not a failure -- the database absorbed a second check inside
  // the window -- so the wording reassures rather than warns.
  (
    RegExp(r'^a check was already recorded within (\d+) seconds?$'),
    (m) => 'Bạn vừa chấm công xong rồi.',
  ),
  // The manual correction HR makes by hand has its own wording for the same
  // 60-second window, in `add_manual_check` rather than `record_check`.
  (
    RegExp(r'^a check already exists within (\d+) seconds? of that time$'),
    (m) => 'Đã có lượt chấm công khác trong vòng ${m[1]} giây quanh giờ đó.',
  ),
  // A manual check for an instant that has not come. The route does not test for it:
  // the database refuses the row (`ck_time_logs_not_in_future`) and the route passes
  // that on as a 400 with the database's own sentence after the colon.
  (
    RegExp(
      r'^the database refused that check: .*ck_time_logs_not_in_future.*$',
    ),
    (m) => 'Giờ này chưa tới.',
  ),
  // Any other row the database refused for a manual check.
  (
    RegExp(r'^the database refused that check: .*$'),
    (m) => 'Không ghi được lượt chấm công.',
  ),
  // A manual check for somebody who has left, on a day after they did. The server's own
  // Vietnamese, with the date as the database writes it; the page writes dates the other
  // way round.
  (
    RegExp(
      r'^nhân viên đã nghỉ việc từ (\d{4})-(\d{2})-(\d{2}); '
      r'không thể chấm công cho ngày sau đó$',
    ),
    (m) =>
        'Nhân viên đã nghỉ việc từ ${m[3]}/${m[2]}/${m[1]}, '
        'không thể chấm công cho ngày sau đó.',
  ),
  (
    RegExp(r'^(\d+) faces detected; enrolment needs exactly one$'),
    (m) => 'Có ${m[1]} khuôn mặt trong khung hình, chỉ để một người.',
  ),
  (
    RegExp(r'^this face is already enrolled to (.+) \((.+)\), '
        r'matched at ([\d.]+)%$'),
    (m) => 'Khuôn mặt này đã được đăng ký cho ${m[1]} (${m[2]}), '
        'trùng khớp ${m[3]}%.',
  ),
  (
    RegExp(r'^employee_code (.+) already exists$'),
    (m) => 'Mã nhân viên ${m[1]} đã tồn tại.',
  ),
  (
    RegExp(r'^login_name (.+) already exists$'),
    (m) => 'Tên đăng nhập ${m[1]} đã tồn tại.',
  ),
  (
    RegExp(r'^group (.+) already exists$'),
    (m) => 'Nhóm ${m[1]} đã tồn tại.',
  ),
  (
    RegExp(r'^unknown group_id (\d+)$'),
    (m) => 'Nhóm không tồn tại.',
  ),
  (
    RegExp(r'^group_id must be an integer, got (.+)$'),
    (m) => 'Nhóm không hợp lệ.',
  ),
  (
    RegExp(r'^no employee (\d+)$'),
    (m) => 'Không tìm thấy nhân viên.',
  ),
  (
    RegExp(r'^(.+) is required$'),
    (m) => 'Thiếu thông tin bắt buộc: ${m[1]}.',
  ),
  (
    RegExp(r'^(.+) must be HH:MM$'),
    (m) => 'Giờ phải có dạng HH:MM.',
  ),
  (
    RegExp(r'^(.+) must be an integer$'),
    (m) => 'Giá trị phải là số nguyên.',
  ),
  (
    RegExp(r'^enrolment failed: .*$'),
    (m) => 'Đăng ký khuôn mặt không thành công, thử lại.',
  ),
  (
    RegExp(r'^a value is out of range: .*$'),
    (m) => 'Có giá trị nằm ngoài giới hạn cho phép.',
  ),
];

/// The Vietnamese for one server message.
String viMessage(String raw) {
  final trimmed = raw.trim();
  final exact = _exact[trimmed];
  if (exact != null) return exact;

  final lower = trimmed.toLowerCase();
  final exactLower = _exact[lower];
  if (exactLower != null) return exactLower;

  for (final (pattern, build) in _patterns) {
    final match = pattern.firstMatch(trimmed);
    if (match != null) return build(match);
  }
  return raw;
}

/// The one server message that means "stop trying".
///
/// Every other 422 at a camera is transient -- move, hold still, get more light
/// -- but an account with nothing enrolled cannot be recognised as itself no
/// matter how long its owner stands there, and only HR can put it right.
/// Matched on the raw English so the check does not depend on the translation
/// above staying word for word.
bool meansNoFaceEnrolled(String raw) =>
    raw.trim().toLowerCase() == 'no face enrolled for this account';
