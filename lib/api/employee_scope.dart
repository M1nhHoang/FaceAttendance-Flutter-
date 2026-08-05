/// Who a query is about.
///
/// Three routes -- `/checks`, `/timesheets`, `/timesheets/allowances` -- resolve
/// `?employee_id=` the same three ways: absent means the caller, `all` means
/// everyone (privileged callers only), and a number means that person. The server
/// shares one helper for it because each hand-rolled copy got it wrong
/// differently; this is the client half of the same idea, so no screen has to
/// remember that the literal string `all` is not a number.
class EmployeeScope {
  final int? _id;
  final bool _everyone;

  const EmployeeScope._(this._id, this._everyone);

  /// The signed-in caller. The parameter is omitted, which is what the server
  /// reads as "me" -- and it works without knowing your own id.
  static const EmployeeScope me = EmployeeScope._(null, false);

  /// The whole roster. Refused with 403 for an ordinary employee, so check
  /// `Session.instance.role.canSeeEveryone` before offering it.
  static const EmployeeScope everyone = EmployeeScope._(null, true);

  /// One person by database id -- not by `employee_code`, and not by login name.
  const EmployeeScope.of(int employeeId) : this._(employeeId, false);

  bool get isEveryone => _everyone;
  int? get employeeId => _id;

  /// The query value, or null to leave the parameter off entirely.
  String? get queryValue {
    if (_everyone) return 'all';
    return _id?.toString();
  }
}
