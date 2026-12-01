import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import 'models/employee.dart';
import 'models/enums.dart';

/// The signed-in identity.
///
/// One place holds the token and the person it belongs to, because both come from
/// the same `/login` response and neither is useful alone. v1 kept a bare
/// `gUserLogin` string in a global and re-sent it as a query parameter on every
/// request, which meant the caller declared who it was on each call -- and the
/// role check was a comparison against the literal `"hradmin"`.
///
/// [role] here decides what the UI OFFERS. It never decides what is allowed: the
/// server re-reads `employees.role` from the database on every request, so hiding
/// a button is a courtesy and forging one changes nothing.
///
/// It tells those who listen when the person changes (a sign-in, an edit of the
/// signed-in person's own details from another tab, a sign-out), so that a screen
/// that was built before can say the new name: the tabs are kept alive by the
/// shell and are not built again.
class Session extends ChangeNotifier {
  Session._();

  static final Session instance = Session._();

  static const _tokenKey = 'fa_auth_token';
  static const _employeeKey = 'fa_auth_employee';

  String? _token;
  Employee? _employee;

  /// The FCM registration token, uploaded with the next sign-in.
  ///
  /// Set by whatever initialises Firebase Messaging. The server stores it in a
  /// `push_tokens` row per device, so signing in on a second handset no longer
  /// stops the first from receiving anything -- v1 kept one column on the user.
  String? pushToken;

  String? get token => _token;
  Employee? get employee => _employee;
  bool get isSignedIn => _token != null && _token!.isNotEmpty;

  /// The caller's own employee id, or null when signed out. This is the id every
  /// route means by `employee_id`; it is not the payroll `employee_code`.
  int? get employeeId => _employee?.id;

  /// Signed-out callers get the least privilege, so a screen that reads this
  /// before the restore completes hides privileged controls rather than showing
  /// them.
  Role get role => _employee?.role ?? Role.employee;

  /// Read the stored session at startup, before the first request.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    final stored = prefs.getString(_employeeKey);
    if (stored != null && stored.isNotEmpty) {
      try {
        _employee = Employee.fromJson(
          jsonDecode(stored) as Map<String, dynamic>,
        );
      } catch (_) {
        // A shape this build cannot read is not worth keeping. Dropping it forces
        // one sign-in; keeping it would fail later, somewhere less obvious.
        _employee = null;
        await prefs.remove(_employeeKey);
      }
    }
    notifyListeners();
  }

  Future<void> save(String token, Employee employee) async {
    _token = token;
    _employee = employee;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_employeeKey, jsonEncode(employee.toJson()));
  }

  /// Refresh the cached person without touching the token -- after `GET /me` or
  /// a profile edit.
  Future<void> updateEmployee(Employee employee) async {
    _employee = employee;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_employeeKey, jsonEncode(employee.toJson()));
  }

  Future<void> clear() async {
    _token = null;
    _employee = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_employeeKey);
  }

  /// The header every authenticated route reads.
  ///
  /// Header only. The query-string form v1 accepted is gone from the server: a
  /// token in a URL is written to every access log, proxy log and browser history
  /// it passes through, and it was accepted on the routes that return someone's
  /// photograph.
  Map<String, String> get authHeaders =>
      isSignedIn ? {'Authorization': 'Bearer $_token'} : const {};
}
