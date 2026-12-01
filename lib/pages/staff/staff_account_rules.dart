import 'dart:convert' show utf8;
import 'dart:math' as math;

import '../../api/api_exception.dart';

// Nothing in this file touches Flutter, so that the rules can be run on their own, as
// those of `staff_rules.dart` are.

/// The rules a login name and a password have to meet before they are sent, in the
/// words the screen says them: short, plain, with a full stop (rule 3.2.6).
///
/// Two screens ask for them: adding somebody who may sign in to the app (slice S9,
/// decision D10) and setting somebody's password (slice S10). What the server does
/// with them, and why each rule is here:
///
/// * `POST /employees` takes `login_name` and `password` together or not at all. The
///   two columns are a pair in the database (`ck_employees_credential_pair`), and the
///   route checks neither against the other, so a name sent without a password, or a
///   password without a name, fails in the database and is answered with a 500. The
///   screen sends both or neither.
/// * `employees.login_name` is 50 characters. A longer one fails in the database, a
///   500 again. A name that is taken is a 409, which the screen says under the box
///   ([loginTakenBy]).
/// * The server's one rule for a password is at least [passwordMin] characters
///   (`MIN_PASSWORD_LENGTH`, which `POST /me/password` enforces and the app's own "Đổi
///   mật khẩu" says). `PATCH /employees/<id>` and `POST /employees` do not check it:
///   the same rule is held here, so that a password HR sets is one the person could
///   also have chosen for themselves.
/// * bcrypt refuses a password longer than 72 bytes (bcrypt 5.0.0, which the server
///   pins, raises instead of cutting it short), and the server answers that with a
///   500. A Vietnamese letter is two or three bytes, so the limit is on the bytes
///   ([passwordMaxBytes]) and not on the letters.
/// * A password that starts or ends with a space is refused, and not trimmed
///   (decision of the main session, 2026-11-27, after the verifier's first look). The
///   server keeps a password exactly as it is sent, spaces and all, but the sign-in
///   screen of the app trims what is typed in its password box before sending it
///   (`login_page.dart`, and the remembered sign-in too), so " abc123" could be set and
///   never used from the app. Trimming it here without a word would set a password
///   other than the one typed; saying so lets the person type the one they mean. A
///   space inside a password is a character like any other.
/// * An empty password is something `PATCH /employees/<id>` quietly ignores: it
///   answers 200 and changes nothing. The screen refuses it first.
abstract final class StaffAccountRules {
  /// `employees.login_name` is `String(50)`.
  static const int loginMax = 50;

  /// `MIN_PASSWORD_LENGTH` of `api/v1/auth_api.py`.
  static const int passwordMin = 6;

  /// bcrypt's limit, in bytes of UTF-8.
  static const int passwordMaxBytes = 72;

  static const String loginMissing = 'Nhập tên đăng nhập.';
  static const String loginTooLong = 'Tên đăng nhập quá dài.';
  static const String loginTaken = 'Tên đăng nhập này đã có người dùng.';
  static const String passwordMissing = 'Nhập mật khẩu.';
  static const String newPasswordMissing = 'Nhập mật khẩu mới.';
  static const String passwordTooShort =
      'Mật khẩu cần ít nhất $passwordMin ký tự.';
  static const String passwordTooLong = 'Mật khẩu quá dài.';
  static const String passwordSpaces =
      'Mật khẩu không được bắt đầu hay kết thúc bằng dấu cách.';
  static const String confirmMissing = 'Nhập lại mật khẩu mới.';
  static const String confirmMismatch = 'Hai mật khẩu không khớp.';

  /// A login name: there has to be one, and it has to fit its column. It is sent
  /// trimmed, as the server stores it and as the sign-in screen sends it.
  static String? loginName(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return loginMissing;
    if (text.runes.length > loginMax) return loginTooLong;
    return null;
  }

  /// A password: there has to be one, with no space (or other white space) at either
  /// end, of [passwordMin] characters at the least (as the server counts them, one for
  /// each code point) and [passwordMaxBytes] bytes at the most. [missing] is what an
  /// empty box is told: "Nhập mật khẩu." on the add screen, "Nhập mật khẩu mới." on
  /// the screen that sets a new one.
  ///
  /// The ends are judged by [String.trim], the very call the sign-in screen makes on
  /// what it sends: a password this lets through is sent by that screen unchanged.
  static String? password(String raw, {String missing = passwordMissing}) {
    if (raw.isEmpty) return missing;
    if (raw.trim() != raw) return passwordSpaces;
    if (raw.runes.length < passwordMin) return passwordTooShort;
    if (utf8.encode(raw).length > passwordMaxBytes) return passwordTooLong;
    return null;
  }

  /// The second box of a new password: it has to be typed, and it has to be the
  /// same as the first, letter for letter.
  static String? confirm(String password, String again) {
    if (again.isEmpty) return confirmMissing;
    if (again != password) return confirmMismatch;
    return null;
  }

  /// Whether [error] is the server saying the login name is taken: a 409 about
  /// `login_name`. Read on the server's own words and not on the translation (see
  /// `ApiException.rawMessage`). `POST /employees` answers a 409 about the employee
  /// code in the same way, but the screen never sends one.
  static bool loginTakenBy(ApiException error) =>
      error.isConflict && error.rawMessage.trimLeft().startsWith('login_name');
}

/// The letters a made-up password is drawn from: the small and capital letters and the
/// digits, less the ones that are read for one another when a password is read out or
/// copied by hand (0 and O, 1 and l and I).
const String staffPasswordAlphabet =
    'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// A password made up for somebody: [length] letters of [staffPasswordAlphabet], with
/// at least one small letter, one capital and one digit, from a secure source of
/// chance unless [random] is given (a test gives one, to know what comes out).
///
/// Ten letters of 56 is about 58 bits, which is far past guessing, and short enough to
/// read out to the person or type in from a note.
String staffRandomPassword({math.Random? random, int length = 10}) {
  assert(length >= 3, 'a password needs room for each kind of letter');
  final chance = random ?? math.Random.secure();
  while (true) {
    final letters = [
      for (var i = 0; i < length; i++)
        staffPasswordAlphabet[chance.nextInt(staffPasswordAlphabet.length)],
    ].join();
    final hasSmall = letters.contains(RegExp('[a-z]'));
    final hasCapital = letters.contains(RegExp('[A-Z]'));
    final hasDigit = letters.contains(RegExp('[0-9]'));
    if (hasSmall && hasCapital && hasDigit) return letters;
  }
}
