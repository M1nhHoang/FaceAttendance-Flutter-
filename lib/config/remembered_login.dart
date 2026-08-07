import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What "Ghi nhớ đăng nhập" keeps between runs.
///
/// Three values with three different lifetimes, read from three different
/// places, which is why they live here rather than inline on the sign-in screen:
///
/// * [enabled] -- read before the first frame, because it is what decides
///   whether the app opens on the shell or on the sign-in form.
/// * the login name -- ordinary preference data, and not a credential.
/// * the password -- the platform keystore, never [SharedPreferences]. That is
///   an XML file in the app's data directory, and a password sitting in it as
///   plain text is readable by anything that can reach the filesystem: a rooted
///   tablet, an `adb backup`, a recovery image.
///
/// The password survives a 401 and is dropped on an explicit sign-out. Those are
/// not the same event. A 401 means the token aged out and the person in front of
/// the device is the same person, who ticked the box precisely so they would not
/// have to type it again. Signing out is somebody saying they are done with the
/// device -- so the next person must not be one tap away from their session.
class RememberedLogin {
  RememberedLogin._();

  static final RememberedLogin instance = RememberedLogin._();

  static const _enabledKey = 'fa_remember_login';
  static const _nameKey = 'fa_remembered_login_name';
  static const _passwordKey = 'fa_remembered_password';

  /// On Android the package's own defaults are already the strong ones -- AES-GCM
  /// data under an RSA-OAEP wrapped key, API 23+ against this app's minSdk of 24
  /// -- so nothing is overridden here.
  static const FlutterSecureStorage _keystore = FlutterSecureStorage();

  bool _enabled = false;

  /// Whether the box was ticked at the last successful sign-in.
  ///
  /// A plain getter, not a future: `AppInitializer` picks the first screen from
  /// it and a `build` cannot await. [restore] is what fills it, and
  /// `Api.bootstrap` awaits that before the first frame.
  bool get enabled => _enabled;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? false;
  }

  /// The remembered name, or null. An empty string is treated as absent -- it
  /// would otherwise fill the box with nothing and still count as remembered.
  Future<String?> readName() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_nameKey);
    return (name == null || name.isEmpty) ? null : name;
  }

  /// The remembered password, or null.
  ///
  /// Never throws. A keystore entry can become unreadable through no fault of
  /// the user -- a restored backup, a changed screen lock, a reinstall -- and
  /// this is read while the first screen is being built. The cost of a miss is
  /// one password typed by hand; the cost of letting it throw is a sign-in
  /// screen that cannot open.
  Future<String?> readPassword() async {
    try {
      final password = await _keystore.read(key: _passwordKey);
      return (password == null || password.isEmpty) ? null : password;
    } catch (_) {
      return null;
    }
  }

  /// Remember this pair.
  ///
  /// Only ever called with credentials the server has just accepted: a sign-in
  /// response is the one point in the app where a password is known to be the
  /// right one, and storing an unverified guess would mean prefilling a value
  /// that can only fail.
  Future<void> save({required String name, required String password}) async {
    _enabled = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setString(_nameKey, name);
    await _writePassword(password);
  }

  /// The box was unticked. Withdraw everything, including a password stored by
  /// an earlier sign-in -- unticking has to be able to take back what ticking
  /// gave, or there would be no way to undo it short of reinstalling.
  Future<void> forget() async {
    _enabled = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_nameKey);
    await _writePassword(null);
  }

  /// An explicit sign-out: drop the password and stop skipping the sign-in
  /// screen, but keep the name.
  ///
  /// The name is not a credential, and keeping it means the ordinary case -- the
  /// same person signing back in on their own device -- still saves the typing.
  /// The box comes back unticked, which is the honest reading of what just
  /// happened: it is consent both to hold a password and to walk past the
  /// sign-in screen, and signing out withdraws that consent.
  Future<void> forgetPassword() async {
    _enabled = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await _writePassword(null);
  }

  /// Never allowed to fail the sign-in that just succeeded. The user is
  /// authenticated either way, and the only cost of a failed write is typing the
  /// password again next time -- a far better outcome than an error banner on a
  /// sign-in that actually worked.
  Future<void> _writePassword(String? password) async {
    try {
      if (password == null || password.isEmpty) {
        await _keystore.delete(key: _passwordKey);
      } else {
        await _keystore.write(key: _passwordKey, value: password);
      }
    } catch (_) {}
  }
}
