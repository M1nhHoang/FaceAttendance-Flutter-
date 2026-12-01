import 'package:flutter/foundation.dart';

/// "Something about somebody's day was changed from here": a check typed in, leave
/// written for a day or taken away.
///
/// The admin's Lịch sử tab has two halves that read the same facts differently (a
/// day's people, and a month's violations), and both are kept alive behind each other.
/// A change made in one is news to the other, and the page that holds both holds one of
/// these and gives it to each: whichever half made the change says so here, and each
/// reads again, the one that is behind the other when it is next shown.
class AttendanceChanges extends ChangeNotifier {
  int _count = 0;

  /// How many changes have been announced. Only for a test to look at.
  int get count => _count;

  /// Announces a change to everybody who listens, the announcer included.
  void changed() {
    _count++;
    notifyListeners();
  }
}
