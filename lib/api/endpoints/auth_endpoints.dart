import '../../config/remembered_login.dart';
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

  /// Edit one's own contact details.
  ///
  /// Separate from [EmployeeEndpoints.update] because that route requires HR or
  /// admin, so an ordinary employee could not change their own e-mail address at
  /// all. Only name, e-mail and phone are accepted: position, team, group and
  /// role describe where someone sits in the organisation, which is HR's to
  /// decide. Sending one of those is ignored rather than refused.
  ///
  /// A null argument leaves the field alone; pass an empty string to clear an
  /// e-mail or a phone number. [fullName] cannot be cleared -- it is what every
  /// screen shows in place of the person -- and an empty one is a 400.
  Future<Employee> updateMe({
    String? fullName,
    String? email,
    String? phone,
  }) async {
    final envelope = await _client.patch(
      '/me',
      body: {
        if (fullName != null) 'full_name': fullName.trim(),
        if (email != null) 'email': email.trim(),
        if (phone != null) 'phone': phone.trim(),
      },
    );
    final employee = Employee.fromJson(envelope.object);
    // The session caches the employee for the header and the settings screen, so
    // without this the app keeps showing the old name until the next sign-in.
    await Session.instance.updateEmployee(employee);
    return employee;
  }

  /// Change one's own password, proving the current one first.
  ///
  /// The only route that verifies the old password. [EmployeeEndpoints.update]
  /// sets one without asking, which is right for an admin resetting an account
  /// somebody is locked out of and wrong for self-service.
  ///
  /// Neither password is trimmed: a leading or trailing space is a legitimate
  /// password character, and the person has to be able to sign in with exactly
  /// what they typed.
  ///
  /// The session survives -- the server issues no new token, because a password
  /// change alters none of the claims the current one carries. A wrong
  /// [currentPassword] is a 403, deliberately not a 401, so a mistyped old
  /// password does not throw the user back to the sign-in screen.
  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) => _client.post(
    '/me/password',
    body: {'current_password': currentPassword, 'new_password': newPassword},
  );

  /// Forget the session on this device.
  ///
  /// Local only -- there is no server-side revocation endpoint, and the token
  /// stays valid until it expires. Nothing is gained by pretending otherwise.
  ///
  /// It also withdraws "Ghi nhớ đăng nhập": the saved password is deleted and the
  /// app goes back to opening on the sign-in screen. Deliberately not done when a
  /// request comes back 401 -- that path clears the session directly, in
  /// `Api.bootstrap` -- because the two are different events. A 401 is a token
  /// that aged out under the same person, who ticked the box exactly so they
  /// would not have to type the password again. Signing out is somebody saying
  /// they are done with the device, and the next person to pick it up must not be
  /// one tap from their account.
  Future<void> logout() async {
    await RememberedLogin.instance.forgetPassword();
    await Session.instance.clear();
  }
}
