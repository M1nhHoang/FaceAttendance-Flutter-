import 'package:flutter/foundation.dart';

import '../../api/models/employee.dart';
import 'staff_roster.dart';

/// What a profile says to the page that holds the roster when it has changed
/// something about somebody on the server: read the roster again. The future
/// completes when the new rows are in, so that a button can keep its spinner until
/// the person on screen is the changed one.
///
/// [person] is the person as the server now has them, when the change gave it back
/// (a saved edit, a person brought back, a person deactivated). The page shows that
/// at once and then reads the roster, so that a reading that fails leaves the
/// profile with what was just saved and not with what it was.
///
/// [photo] says the change was of somebody's face: the list draws the photographs
/// again, since the picture at the same address is another one now.
typedef StaffChanged = Future<void> Function({bool photo, Employee? person});

/// The roster as the list page holds it, shared with the profile page that a phone
/// opens over the list, and the way back to the list from it.
///
/// A profile is drawn from a person of the roster, and the roster is the list
/// page's. Beside the list (a tablet with room) the page draws the profile itself
/// from the current reading, so a change shows at once. A phone opens the profile
/// as a page of its own, which would keep the person it was opened with, so it
/// listens here instead and draws whoever the roster now says that person is.
class StaffDirectory extends ChangeNotifier {
  StaffDirectory({required StaffChanged onChanged}) : _onChanged = onChanged;

  final StaffChanged _onChanged;
  StaffRoster? _roster;

  /// The latest reading, or null before the first one arrives.
  StaffRoster? get roster => _roster;

  set roster(StaffRoster? value) {
    if (identical(value, _roster)) return;
    _roster = value;
    notifyListeners();
  }

  /// The person with this id in the latest reading, or null when there is none:
  /// nobody has read the roster yet, or the person is not on it.
  Employee? person(int id) => _roster?.byId(id);

  /// The positions the roster holds, for the form's position box: empty before the
  /// first reading.
  List<String> get positions => _roster?.positions ?? const [];

  /// Something about somebody was changed: read the roster again. See
  /// [StaffChanged].
  Future<void> changed({bool photo = false, Employee? person}) =>
      _onChanged(photo: photo, person: person);
}
