import '../../api/api.dart';

/// The company's month grids (`GET /reports/monthly?employee_id=all`) that the admin's
/// tab has read, kept so that its two halves read each month once (decision D100).
///
/// The day list reads the grid for the days of a month. The violations need the same
/// grid for what the route that lists them does not carry: who the people are, which
/// group they are in, and what the server scored each day at (the "Nửa ngày công" of a
/// day's panel). So the half that reads a month leaves it here and the other uses it,
/// and a month that neither has read is read once, by whichever asks first. No route is
/// added: this is the page's own.
///
/// What is kept is only as good as when it was read. Whoever uses it checks that it still
/// knows what it is needed for (`gridDescribes` in `company_violations.dart`), and asks
/// the server again when it does not, and a change made from the tab is always followed by
/// a new reading.
class CompanyMonthCache {
  CompanyMonthCache({this.keep = 6});

  /// How many months are kept: the ones a person steps through are few, and a grid is
  /// the largest answer of the app.
  final int keep;

  /// By the first day of the month, the one that was put away longest ago first.
  final Map<DateTime, CompanyMonth> _months = {};

  static DateTime _key(DateTime month) => DateTime(month.year, month.month);

  DateTime? _today;

  /// The grid of [month] as it was last read, or null when none has been.
  CompanyMonth? of(DateTime month) => _months[_key(month)];

  /// The business day on the server's clock as the grid put in last said it (decision
  /// D54), or null before any grid was put in. It is the month a half that is opened
  /// after the other one starts on, and not the phone's date, which can be a day away.
  DateTime? get today => _today;

  /// Leaves [grid] as what is known of its month.
  void put(CompanyMonth grid) {
    final key = _key(grid.month);
    // Taken out and put back, so that the order is the order of use.
    _months.remove(key);
    _months[key] = grid;
    _today = grid.today;
    while (_months.length > keep) {
      _months.remove(_months.keys.first);
    }
  }

  /// How many months are kept. Only for a test to look at.
  int get length => _months.length;
}
