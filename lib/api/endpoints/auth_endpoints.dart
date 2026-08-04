import '../api_client.dart';
import '../models/employee.dart';
import '../session.dart';

/// `/login`, `/me`.
class AuthEndpoints {
  const AuthEndpoints(this._client);

  final ApiClient _client;

  /// Sign in and store the session.
  ///
  /// The response carries `employee.role`, which is what the app must use to
  /// decide what to offer -- v1 compared the typed username against the literal
  /// `"hradmin"` in fifteen places, so anyone who knew the string was HR.
  ///
  /// The FCM registration token rides along and becomes a `push_tokens` row for
  /// this device. Signing in on a second handset no longer stops the first from
  /// receiving anything.
  ///
  /// Login is deliberately slow and equally slow for an unknown account: the
  /// server always runs bcrypt, so a wrong name and a wrong password take the
  /// same time. Do not treat a ~250ms response as a problem to work around.
  Future<LoginResult> login({
    required String loginName,
    required String password,
  }) async {
    final envelope = await _client.post(
      '/login',
      // A rejected sign-in is a 401 as well, and it is not a session expiring:
      // firing the signed-out handler here would throw the user off the screen
      // they are typing into.
      signalUnauthorized: false,
      body: {
        'login_name': loginName.trim(),
        'password': password,
        if (Session.instance.pushToken != null)
          'push_token': Session.instance.pushToken,
        'platform': 'android',
      },
    );

    final result = LoginResult.fromJson(envelope.object);
    await Session.instance.save(result.token, result.employee);
    return result;
  }

  /// Who this token belongs to, re-read from the database.
  ///
  /// Worth calling at startup on a restored session: it is the only thing that
  /// tells the app the account was deactivated or its role changed while the app
  /// was closed. A 401 here means the stored token is no longer usable.
  Future<Employee> me() async {
    final employee = Employee.fromJson((await _client.get('/me')).object);
    await Session.instance.updateEmployee(employee);
    return employee;
  }

  /// Forget the session on this device.
  ///
  /// Local only -- there is no server-side revocation endpoint, and the token
  /// stays valid until it expires. Nothing is gained by pretending otherwise.
  Future<void> logout() => Session.instance.clear();
}
