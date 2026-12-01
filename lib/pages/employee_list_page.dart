import 'dart:ui' show FlutterView;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollDirection;
import 'package:flutter/services.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';
import '../utils/route_observer.dart';
import 'history/name_search.dart';
import 'staff/staff_add.dart';
import 'staff/staff_controls.dart';
import 'staff/staff_directory.dart';
import 'staff/staff_profile.dart';
import 'staff/staff_roster.dart';
import 'staff/staff_rows.dart';

/// The Nhân sự tab: everybody on the roster, in groups, with a search box, a row of
/// filter chips and, on a tablet that has the room, the profile of the person
/// chosen beside the list (boards 14 and 18). HR and admin.
///
/// The roster is read whole, once, and the search, the filter, the groups and the
/// counts on the chips are all worked out here (`staff/staff_roster.dart`):
/// `GET /employees` takes no search and no group, and the chips need to count
/// people the list is not showing. People who have left are read too, but are
/// shown only under their own chip.
///
/// Three arrangements, chosen by the window and never by a setting:
///
/// * A phone, and a tablet upright that is too narrow for two columns (the office
///   tablet, 601 across): the title, a search box, the chips, the list. A row opens
///   the profile as a page. The "+" floats over the list.
/// * A tablet with room (834 upright, 918 beside the rail): the search box and the
///   "Thêm nhân viên" button are in the title row. The list has the profile of the
///   person chosen beside it. Upright the chips run across both; sideways they sit
///   over the list alone, so the profile starts at their height.
///
/// This is the shell's "Nhân sự" tab, so it carries no navigation of its own and
/// is kept alive by the shell: what has been typed and the filter chosen stay when
/// the user comes back to it. It reads the roster again when it comes back into
/// sight, as the Lịch sử pages do (D28): when a page that covers the whole screen
/// is closed, which is how somebody added, or given a face, shows up; when the tab
/// is brought to the front again; and when the app returns from the background
/// (decision D99). A dialog or a sheet that closes over it covers nothing and has
/// changed nothing the list shows, so it reads nothing: what the profile changes in
/// one it says itself (decision D86).
///
/// The title, the search box and the chips stay where they are while the list
/// scrolls under them. When the window is too low for that (a phone held sideways:
/// the three leave the list less than [_EmployeeListPageState._minListRoom] above
/// the bar) the page is one scroll view, the three first and the rows after them,
/// so that the three scroll away with the rows and come back when the page is
/// pulled down (decision D73). The chip that is chosen is brought into the row of
/// chips if it is cut off at an edge of it (decision D74). The status bar has dark
/// glyphs whatever screen was open before (decision D76), and the "+" is left out
/// while the keyboard is up in a window that low (decision D79).
///
/// The profile (slice S8) changes people, and tells this page when it has: the
/// person it changed is shown as the server answered for them at once, the roster is
/// read again, and the profile, beside the list or as a page over it, is drawn from
/// the new reading (decision D86). A reading that fails leaves the person as they
/// were just saved and says so in a short notice.
class EmployeeListPage extends StatefulWidget {
  const EmployeeListPage({super.key, this.openEnrolment, this.addFaceScreen});

  /// The screen that enrols a face, in place of the camera's: a widget test has no
  /// camera plugin and hands in a stand-in. Null for the real one.
  final StaffScreenOpener? openEnrolment;

  /// The same, for the second step of adding somebody (slice S9).
  final StaffFaceScreen? addFaceScreen;

  @override
  State<EmployeeListPage> createState() => _EmployeeListPageState();
}

class _EmployeeListPageState extends State<EmployeeListPage>
    with RouteAware, WidgetsBindingObserver {
  /// The most the server sends in one answer (`limit` is capped at 1000 there).
  static const _pageSize = 1000;

  /// What a roster that arrived in a shape this code cannot read says.
  static const _unreadable = 'Không đọc được dữ liệu từ máy chủ.';

  /// What the notice says when a change was saved and the roster could not be read
  /// again after it.
  static const _notReadAgain = 'Không đọc lại được danh sách.';

  /// The least of the list that the title, the search box and the chips leave to
  /// be seen, with the bar that is laid over its foot taken off. With less (about
  /// two rows and a half), the page is one scroll view and they scroll away with
  /// the rows instead of standing over them. The same mark as the Lịch sử tab of
  /// the admin (D56): a guess, to be measured on a real phone.
  static const double _minListRoom = 160;

  /// How near the left edge of the row of chips the chosen chip may be before it
  /// is moved. At the right the row draws a fade over its last
  /// [AzFilterChipRow.fadeWidth] while more of the row lies beyond, and a chip
  /// under that counts as cut off too (when the row is at its end it has no fade
  /// and cannot move further, so the check changes nothing there).
  static const double _chipClearance = 8;

  final TextEditingController _search = TextEditingController();

  /// The text field of the search box, whichever box is on screen. A phone and
  /// the office tablet held upright have the box under the title, and a tablet
  /// with room has it in the title row: two widgets that take each other's place
  /// when the tablet is turned. One key for both lets the field move from the
  /// one to the other as it is, so that a person who was typing goes on typing
  /// (without it the field was made again, the keyboard stayed up and took no
  /// letters: seen on the emulator, 2026-11-25).
  final GlobalKey _searchField = GlobalKey(debugLabel: 'staff-search-field');

  /// The list's own, so that choosing another chip can start it from the top. It
  /// has a client only while the list stands under the header, in a window with
  /// room for that.
  final ScrollController _listScroll = ScrollController();

  /// The page's own scroll view. It has nothing to scroll while the header stands
  /// over the list; in a window too low for that it holds the header and the rows
  /// together (D73).
  final ScrollController _pageScroll = ScrollController();

  /// Whether the window is too low to leave the list its room, as the last layout
  /// found it. The layout is the only thing that knows (the header's height is
  /// measured there), and what needs it, the "+", is outside the scroll view, so
  /// it is told after the frame.
  bool _lowWindow = false;

  /// Whether the keyboard is up. The shell's Scaffold shrinks the page and hands
  /// it no `viewInsets` (it has taken them), so the page asks the window.
  bool _keyboardUp = false;
  FlutterView? _view;

  /// A key for each chip, to find the chosen one again in the row after the roster
  /// has been read anew. A filter is its own key: two are equal when they ask the
  /// same thing.
  final Map<StaffFilter, GlobalKey> _chipKeys = {};

  GlobalKey _chipKey(StaffFilter filter) => _chipKeys.putIfAbsent(
    filter,
    () => GlobalKey(debugLabel: 'staff-chip-$filter'),
  );

  /// The roster, once it has arrived. Null while it loads and after a failure; the
  /// two are told apart by [_error].
  StaffRoster? _roster;
  String? _error;

  /// The roster for the profile page a phone opens over this one, and the way for
  /// a profile to say it changed somebody (decision D86).
  late final StaffDirectory _directory = StaffDirectory(onChanged: _changed);

  /// How many times the roster has been asked for. A screen that was opened over the
  /// list and closes asks for it again (`didPopNext`), and so does the profile that
  /// opened it, a moment after: counting lets the first see that the second has
  /// already been made, and stand down.
  int _reads = 0;

  /// Whether this tab was on screen the last time it was asked. The shell keeps
  /// every tab alive and switches off the animations of the ones behind the current
  /// one, with a `TickerMode`, which is the one signal a kept tab gets when it comes
  /// back into view. A page that covers the whole screen switches the whole shell
  /// off in the same way, and a dialog or a sheet does not (decision D99).
  bool _shown = true;

  /// What [_reads] was when a page that covered the screen began to close, from
  /// then until the frame after it, and null at any other time. The tab coming
  /// back into view in that frame is the page closing seen from the other side,
  /// and the read that [didPopNext] has waiting answers for both.
  int? _readsAtClose;

  /// How many faces have been enrolled since the page was made. The photographs in
  /// the rows are at the same address after one, so the groups are given a new key
  /// each time, which makes the pictures again.
  int _photoEpoch = 0;

  StaffFilter _filter = StaffFilter.all;
  String _query = '';

  /// The person the user tapped. The profile beside the list is this person's
  /// while they are in the list, and the first person in it when they are not (the
  /// search has left them out, or nobody has been tapped yet).
  int? _selectedId;

  /// Only the latest read may paint. Each takes a number, and an answer carrying an
  /// older one is dropped.
  int _ticket = 0;

  /// The add screen is open (slice S9).
  bool _adding = false;

  /// The person added last (slice S9): their row is drawn as the chosen one in a
  /// single column too, where the open row is otherwise not marked, until another
  /// row is tapped (decision of the main session, 2026-11-28; D125). Beside a profile
  /// the chosen row is [_selectedId]'s, which is this person's as well.
  int? _addedId;

  /// The person whose row is to be brought into view once the roster read again after
  /// the add screen closed is in ([_add], [_revealPerson]), until it is. Null when there
  /// is none, and as soon as the user does something with the list meanwhile: scrolls
  /// it ([_onUserScroll]), taps a row ([_open]), changes the chip ([_choose]) or the
  /// search ([_onQuery]), or leaves the tab ([didChangeDependencies]). The list then
  /// stays where the user put it, and the row keeps its mark (decision of the main
  /// session, 2026-11-29, after bug 2 of the verifier; D125).
  int? _toReveal;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _view = View.maybeOf(context);
    _keyboardUp = _keyboardIsUp();
    final route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);

    final shown = TickerMode.valuesOf(context).enabled;
    final cameBack = shown && !_shown;
    // The tab left, for another one or for a page over it: the list stays where it is
    // ([_toReveal]). Only the change counts: the add screen still covers the list, and
    // the tab is not yet on, when the roster begins to be read again.
    if (_shown && !shown) _toReveal = null;
    _shown = shown;
    // Whatever is over it, a dialog or a sheet included. The animations are on only
    // where the list is in sight (a page that covers the screen switches them off),
    // so the tab is back, and a read put off until the dialog closes would never be
    // made: a dialog that closes reads nothing (decision D99).
    if (cameBack) _comeBack();
  }

  /// The tab is in front again after another one was, or after a page that covered
  /// the screen. Somebody may have been added, changed or given a face in the
  /// meantime, from this device or from another, and a list that does not show it
  /// is the opposite of what it is for (the same reason as the Lịch sử pages, D28).
  ///
  /// A page that is closing has its own read waiting ([didPopNext]), so this one
  /// stands down for it: the roster is read once for the close. A roster that has
  /// not arrived yet is on its way, and one that failed has its own button.
  void _comeBack() {
    if (_readsAtClose != null || _roster == null) return;
    _load(silent: true);
  }

  /// The app came back from the background while this tab is the one showing: read
  /// the roster again, the way coming back to the tab does (decision D99). An app
  /// left open overnight would otherwise go on showing yesterday's roster. A tab
  /// behind another, or behind a page that covers the screen, waits until it is
  /// shown again, which reads it then.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shown && _roster != null) {
      _load(silent: true);
    }
  }

  bool _keyboardIsUp() => (_view?.viewInsets.bottom ?? 0) > 0;

  @override
  void didChangeMetrics() {
    final up = _keyboardIsUp();
    if (up != _keyboardUp) setState(() => _keyboardUp = up);
  }

  /// A page opened over the shell has been closed, and the roster may have changed
  /// under it. This is the place to hear it and not the `await` after a `push`: the
  /// add screen replaces itself with the face screen, so that `push` is answered
  /// when the first of the two goes, and the person has no face yet. The observer
  /// speaks when the last one goes.
  ///
  /// Only a page that covers the whole screen is heard (decision D99). A dialog or a
  /// sheet leaves this tab on screen the whole time, so [_shown] still says so when
  /// its close is told, and nothing was changed behind it: what the profile changes
  /// in one, the form of "Sửa" or the question before a deactivation on a tablet, it
  /// says itself ([_changed]).
  ///
  /// A tab that is not the one on screen is left alone, and that is asked after
  /// the next frame and not now. A page that covers the whole screen puts the
  /// route under it, the shell and every tab with it, in a `TickerMode` that is
  /// off. The `Overlay` turns it on again when it is built for the frame after the
  /// pop, and the observer is told before that frame, so a question put at once is
  /// answered "off" by a tab that is on screen and the roster is not read. After
  /// the frame the answer is what the person sees: on for this tab, off for one the
  /// shell is keeping behind another. That frame is also the one in which the tab
  /// is seen coming back ([_comeBack]), which stands down for this read through
  /// [_readsAtClose].
  ///
  /// The camera screen of the profile, which covers the whole screen, closes when a
  /// face has been enrolled or the person goes back. It is followed, in the same turn
  /// of the event loop, by the profile asking for the roster itself, if the screen
  /// had nothing on its way to the server. That read began before the frame that
  /// this one waits for, so [_reads] has moved on, and this one stands down: the
  /// change is read once and not twice (decision D86). A screen left while a photo
  /// is still being made or sent is followed by the profile only when the server has
  /// answered, or when it is known that none will be sent, so this read comes first,
  /// and the profile's own after it.
  @override
  void didPopNext() {
    if (_shown) return;
    final readsAtPop = _reads;
    _readsAtClose = readsAtPop;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readsAtClose = null;
      if (!mounted || _roster == null) return;
      if (_reads != readsAtPop) return;
      if (TickerMode.valuesOf(context).enabled) _load(silent: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _search.dispose();
    _listScroll.dispose();
    _pageScroll.dispose();
    _directory.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------- loading

  /// Every person, those who have left included, page by page until the server
  /// says there are no more.
  Future<List<Employee>> _readEveryone() async {
    final everyone = <Employee>[];
    var offset = 0;
    while (true) {
      final page = await Api.employees.list(
        includeInactive: true,
        limit: _pageSize,
        offset: offset,
      );
      everyone.addAll(page.items);
      // An empty page ends it whatever `total` says: asking again from further on
      // cannot find anybody the server has just refused to send.
      if (page.items.isEmpty || !page.hasMore) return everyone;
      offset = page.nextOffset;
    }
  }

  /// Read the roster. A [silent] read is a refresh: it shows no spinner, keeps what
  /// is on screen while it runs and, if it fails, leaves it there.
  ///
  /// Answers false when the reading failed, and true when it was done, and when it
  /// was not wanted any more (the page is gone, or a later reading took over, which
  /// answers for itself).
  Future<bool> _load({bool silent = false}) async {
    final ticket = ++_ticket;
    _reads++;
    if (!silent && _error != null) setState(() => _error = null);

    try {
      final people = await _readEveryone();
      if (!mounted || ticket != _ticket) return true;
      _adopt(StaffRoster(people));
      return true;
    } on ApiException catch (error) {
      if (!mounted || ticket != _ticket) return true;
      // A refresh that failed has nothing to say here: the roster on screen is
      // still right as far as anybody knows. (A change that was just made says it
      // itself, see [_changed].)
      if (silent && _roster != null) return false;
      setState(() => _error = error.message);
      return false;
    } catch (error, stack) {
      // An answer this code could not read. Reported, so that it is not lost, and
      // shown as a failed load: a spinner that never ends is the worse outcome.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'staff list page',
        ),
      );
      if (!mounted || ticket != _ticket) return true;
      if (silent && _roster != null) return false;
      setState(() => _error = _unreadable);
      return false;
    }
  }

  /// Draws the page, and the profile page a phone has opened over it, from [roster].
  void _adopt(StaffRoster roster) {
    var fellBack = false;
    setState(() {
      _roster = roster;
      _error = null;
      // The chip the user was on can be gone: it counted the last person with no
      // face, and that person has been given one.
      if (!roster.offers(_filter)) {
        _filter = StaffFilter.all;
        fellBack = true;
      }
    });
    // After the page is drawn from it, so that a profile page that listens redraws
    // from the same reading.
    _directory.roster = roster;
    // The row of chips was left scrolled to the chip that is gone, which can be
    // far from "Tất cả".
    if (fellBack) _revealChip();
  }

  // ------------------------------------------------------------------- actions

  void _choose(StaffFilter filter) {
    if (filter == _filter) return;
    // A chip chosen: the list is the user's ([_toReveal]).
    _toReveal = null;
    setState(() => _filter = filter);
    // A different list starts from its top, not from wherever the last one was:
    // the list's own scroll view while it stands under the header, the page's
    // while the header and the rows are one.
    if (_listScroll.hasClients) _listScroll.jumpTo(0);
    if (_pageScroll.hasClients) _pageScroll.jumpTo(0);
    _revealChip();
  }

  /// Brings the chosen chip into the row of chips when it is cut off at an edge of
  /// it: a chip at the end of the row can be chosen by its sliver, and "Tất cả" is
  /// left out of sight when the row was scrolled to a chip that has since gone.
  /// A chip that is whole is left where it is, so choosing one of the chips in
  /// view does not move the row. A chip that has to move is put in the middle.
  ///
  /// It asks the row's own scroll position and not `Scrollable.ensureVisible`, which
  /// goes on up through every scroll view around the chip, the page's own among
  /// them (D73), and would scroll the page to put the chip in the middle of it.
  /// Asked after the frame, when the chip has the place the choice gave it.
  void _revealChip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chip = _chipKeys[_filter]?.currentContext;
      if (chip == null || !chip.mounted) return;
      final row = Scrollable.maybeOf(chip);
      final box = chip.findRenderObject();
      final view = row?.context.findRenderObject();
      if (row == null || box is! RenderBox || view is! RenderBox) return;
      if (!box.attached || !view.attached) return;

      final left = box.localToGlobal(Offset.zero, ancestor: view).dx;
      final right = left + box.size.width;
      if (left >= _chipClearance &&
          right <= view.size.width - AzFilterChipRow.fadeWidth) {
        return;
      }
      row.position.ensureVisible(
        box,
        alignment: 0.5,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// A row was tapped. Beside the list that chooses the person; without room for
  /// the profile beside it, the profile opens as a page (and is the choice too, so
  /// that turning the tablet leaves the same person open).
  void _open(Employee employee, {required bool twoPane}) {
    setState(() {
      _selectedId = employee.id;
      _addedId = null;
      // A row tapped: the list stays where it is ([_toReveal]).
      _toReveal = null;
    });
    if (twoPane) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StaffProfilePage(
          employee: employee,
          directory: _directory,
          openEnrolment: widget.openEnrolment,
        ),
      ),
    );
  }

  /// A profile changed somebody on the server (see [StaffChanged]): show them as
  /// the server answered, then read the roster again. The future completes when the
  /// new rows are in, or when a newer read has taken over. A change of a face also
  /// makes the photographs in the rows again.
  ///
  /// The person is shown before the reading, and kept if the reading fails: the
  /// change is on the server, and a profile that went back to what it was before
  /// would say that nothing was saved. The failure is said in a short notice.
  Future<void> _changed({bool photo = false, Employee? person}) async {
    if (!mounted) return;
    if (photo) setState(() => _photoEpoch++);
    if (person != null) {
      // The profile beside the list is the one that made the change, and it stays on
      // them. Nobody may have tapped a row: the column then shows the first person
      // because they are first, and a change of their group would put somebody else
      // there (seen on the emulator, 2026-11-26).
      _selectedId = person.id;
      _show(person);
    }
    final read = await _load(silent: true);
    if (read || !mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text(_notReadAgain)));
  }

  /// Puts [person], as the server has just answered for them, in the roster that is
  /// on screen in the place of the person they were. Nothing to do for somebody the
  /// roster does not hold.
  void _show(Employee person) {
    final current = _roster;
    final before = current?.byId(person.id);
    if (current == null || before == null) return;
    // What a change answers is the person's record, which does not say whether they
    // have a face; the roster did, and a change of the details leaves it as it was.
    final shown = person.faceEnrolled == null
        ? person.copyWith(faceEnrolled: before.faceEnrolled)
        : person;
    _adopt(current.withPerson(shown));
  }

  /// Adds somebody: the form, then the camera (slice S9, `staff/staff_add.dart`).
  ///
  /// The person is shown as soon as the server has made them ([_added]), and the roster
  /// is read again as soon as the screen that covers the list closes: the add page on a
  /// phone, the camera page that follows the dialog on a tablet. That is the read the
  /// closing makes ([didPopNext] stands down for it, as it does for a profile's), made
  /// here so that the row is brought into view once it is in (see below). A dialog that
  /// is closed reads nothing (decision D99). A face the server took is a change of a
  /// photograph, told as the profile tells one ([_changed] with `photo`), and that read
  /// is the read of the close. The notice says who was added (decision D125).
  ///
  /// The row is brought into view after that read ([_revealPerson]), and not before.
  /// [_added] puts the person at the end of their group, and the server lists a group
  /// by name: the read moves them up the group, and a row brought into view before it
  /// went with it, out of sight over the top of the list (verifier S9, phase 2, bug 1;
  /// seen on the emulator 2026-11-29: the read came 0.9 to 1.1 seconds after the
  /// list had been scrolled). A read that fails leaves the order of the screen, and the
  /// row is brought into view in it. A user who does something with the list while the
  /// read is on its way (scrolls it, taps a row, changes the chip or the search, leaves
  /// the tab) keeps the list where they put it, and it is not moved when the read comes
  /// ([_toReveal]; verifier S9, phase 2, bug 2).
  ///
  /// The notice and the free button come as soon as the camera is left, even when a
  /// photograph is still on its way ("Để sau" right after the shutter): that one is
  /// [StaffAdded.later], and the roster is read for it again when the server has taken
  /// it (decision of the main session, 2026-11-27).
  Future<void> _add() async {
    // A second tap before the first has covered the button would open a second form.
    if (_adding) return;
    _adding = true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    // Who was on the roster before the form opened: somebody else, whoever they are,
    // is not taken for the person this form may have created (see [_findAdded]).
    final known = _roster == null
        ? null
        : {for (final person in _roster!.people) person.id};
    final StaffAdded? added;
    try {
      added = await showStaffAdd(
        context,
        positions: _roster?.positions ?? const [],
        onCreated: _added,
        findCreated: (draft) => _findAdded(draft, known),
        faceScreen: widget.addFaceScreen,
      );
    } finally {
      _adding = false;
    }
    if (added == null || !mounted) return;
    // Where the "+" floats (no room for the profile beside the list), a notice would
    // stand right over it, 16 above the bar as the button is: this one stands over
    // the button instead, so that the button is free at once.
    final overThePlus = !AppLayout.of(context).hasRoomForTwoPanes;
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Đã thêm ${added.person.displayName}'),
        behavior: SnackBarBehavior.floating,
        margin: overThePlus
            ? const EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + StaffAddButton.size + 16,
              )
            : null,
      ),
    );
    // To be brought into view, unless the user does something with the list while
    // the roster is read ([_toReveal]).
    _toReveal = added.person.id;
    // The read of the close, then the row in the place the server gave it.
    if (added.face) {
      await _changed(photo: true);
    } else {
      await _load(silent: true);
    }
    if (!mounted) return;
    _revealPerson(added.person.id);
    if (added.face) return;
    final face = await added.later;
    if (face == true && mounted) await _changed(photo: true);
  }

  /// Brings the row of [id] into view in the list, once the roster has been read again
  /// after the add screen closed (decision of the main session, 2026-11-28; D125; see
  /// [_add] for why after the read). A person with no group is in the last group,
  /// under the fold of a phone, and was out of sight with only the notice to say they
  /// were there.
  ///
  /// The list builds its groups as they come into view, so a row far from what shows
  /// may not exist yet: the list then goes back to its top and moves down a screen at
  /// a time, a frame each, until the row is there (or the end of the list is reached,
  /// or [steps] screens have gone by), and then scrolls it to the middle
  /// ([_bringToMiddle]). The list is its own scroll view, or the page's in a window
  /// too low for that (D73). A tablet with room has the person's profile beside the
  /// list already ([_added]), and the list column is scrolled as well.
  ///
  /// Nothing is moved once the user has done something with the list since the add
  /// screen closed ([_toReveal] is then no longer [id]), at any step.
  void _revealPerson(int id, {int steps = 100, bool fromTop = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _toReveal != id) return;
      final row = _rowContext(id);
      if (row != null) {
        _bringToMiddle(row);
        return;
      }
      if (steps == 0) return;
      final scroll = _listScroll.hasClients ? _listScroll : _pageScroll;
      if (!scroll.hasClients) return;
      final position = scroll.position;
      if (!fromTop) {
        position.jumpTo(position.minScrollExtent);
      } else {
        if (position.pixels >= position.maxScrollExtent) return;
        position.jumpTo(
          (position.pixels + position.viewportDimension).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }
      _revealPerson(id, steps: steps - 1, fromTop: true);
    });
    // The callback needs a frame, and a jump to where the list already is (its top)
    // asks for none.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Scrolls [row] to the middle of what its list shows: the list's own scroll view,
  /// or the page's in a low window (D73), less what is laid over its foot, the bar and
  /// the "+" where it floats. That is the room the list leaves under its last row
  /// ([_listTail]), so a row near the end of a long list stops right above the "+",
  /// and none is left under it.
  void _bringToMiddle(BuildContext row) {
    final box = row.findRenderObject();
    final scrollable = Scrollable.maybeOf(row);
    final viewport = box == null ? null : RenderAbstractViewport.maybeOf(box);
    if (box == null ||
        !box.attached ||
        scrollable == null ||
        viewport == null) {
      return;
    }
    final position = scrollable.position;
    final covered =
        _listTail(twoPane: AppLayout.of(context).hasRoomForTwoPanes) +
        MediaQuery.paddingOf(context).bottom;
    final middle = viewport.getOffsetToReveal(box, 0.5).offset + covered / 2;
    position.animateTo(
      middle.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  /// The row of [id] where it is built on this page, or null.
  BuildContext? _rowContext(int id) {
    final key = ValueKey('staff-row-$id');
    Element? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget.key == key) {
        found = element;
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  /// The add screen does not know whether it created the person it sent ([draft]):
  /// read the roster again, so that they show up if it did, and answer them if they
  /// are on it now and were not when the form was opened ([known]). Null when they are
  /// not, when the roster cannot be read, and when there was no roster to compare with.
  Future<Employee?> _findAdded(StaffAddDraft draft, Set<int>? known) async {
    await _load(silent: true);
    final roster = _roster;
    if (!mounted || roster == null || known == null) return null;
    final found = [
      for (final person in roster.people)
        if (!known.contains(person.id) && draft.isPerson(person)) person,
    ];
    return found.length == 1 ? found.single : null;
  }

  /// The person the add screen has just created, shown at once with no face, before
  /// the roster is read again (decision D125). They become the person chosen, so that a
  /// tablet with room has their profile beside the list. When the chip or the search on
  /// screen would leave them out, the list goes back to everybody with nothing typed:
  /// the person who was just added is the one the user is looking for.
  void _added(Employee person) {
    if (!mounted) return;
    _selectedId = person.id;
    _addedId = person.id;
    final roster = _roster;
    // A roster that has not arrived yet is on its way, and will have them.
    if (roster == null) return;
    final next = roster.byId(person.id) == null
        ? StaffRoster([...roster.people, person])
        : roster.withPerson(person);
    final hidden = !next
        .view(_filter, _query)
        .any((group) => group.people.any((other) => other.id == person.id));
    if (hidden) {
      _filter = StaffFilter.all;
      _query = '';
      _search.clear();
    }
    _adopt(next);
    if (hidden) _revealChip();
  }

  // --------------------------------------------------------------------- views

  /// Who the profile beside the list is about.
  Employee? _shownIn(List<StaffGroup> groups) {
    Employee? first;
    for (final group in groups) {
      for (final person in group.people) {
        if (person.id == _selectedId) return person;
        first ??= person;
      }
    }
    return first;
  }

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);

    // Outside the SafeArea, so that the region reaches under the status bar: the
    // engine reads the style at the middle of the bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StaffStatusBar.dark,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The same question `AzMasterDetail` asks of the width it is given,
            // asked here of the same width, so the title row and the pair agree.
            final roomy =
                layout.isTablet &&
                AppBreakpoint.fitsTwoPanes(constraints.maxWidth);
            return _page(context, layout, roomy);
          },
        ),
      ),
    );
  }

  Widget _page(BuildContext context, AppLayout layout, bool roomy) {
    final gutter = layout.gutter;
    // Inside the shell this is the height of the bar laid over the body; out of it,
    // the system's own. The list runs under the bar, and ends clear of it.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Board 18 sideways: the chips are over the list alone.
    final chipsOverList = roomy && layout.isLandscape;
    final roster = _roster;

    // The title, the search box and the chips.
    final header = Column(
      key: const ValueKey('staff-header'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AzPageHeader(
          title: StaffText.title,
          actions: roomy
              ? [
                  SizedBox(
                    width: 240,
                    child: AzSearchField(
                      controller: _search,
                      hint: StaffText.searchHint,
                      onChanged: _onQuery,
                      fieldKey: _searchField,
                    ),
                  ),
                  AzActionButton(
                    label: StaffText.add,
                    icon: AzIcons.plus,
                    kind: AzActionKind.primary,
                    onPressed: _add,
                  ),
                ]
              : const [],
        ),
        // The three slots under the title keep their places whatever the
        // window is, so the list below them does too and keeps its scroll
        // position when a tablet is turned.
        roomy
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                child: StaffSearchBox(
                  controller: _search,
                  onChanged: _onQuery,
                  fieldKey: _searchField,
                ),
              ),
        roster == null || chipsOverList
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.only(top: roomy ? 0 : 12, bottom: 12),
                child: _chips(
                  roster,
                  // Upright on a tablet the chips sit inside the margins and are
                  // cut off at the right one; on a phone they run to the edge
                  // and scroll out under it.
                  outside: roomy
                      ? EdgeInsets.symmetric(horizontal: gutter)
                      : EdgeInsets.zero,
                  inside: roomy
                      ? EdgeInsets.zero
                      : EdgeInsets.symmetric(horizontal: gutter),
                ),
              ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // The page is one scroll view in every window, and the header is its first
        // sliver, so that turning a tablet or opening the keyboard does not make
        // the header again: it holds the search box. The header's own height is
        // read from the layout, and what follows it depends on the room it leaves.
        //
        // With room for the list ([_minListRoom] or more above the bar) the list
        // is the second sliver, given exactly what the header leaves: the two are
        // the window and the page has nothing to scroll, so the header stands where
        // it is and the list scrolls under it, in a scroll view of its own.
        //
        // Without that room the rows are the page's own slivers after the header,
        // so the header scrolls away with them and comes back when the page is
        // pulled down (D73). The pull that reads the roster again belongs to the
        // page's scroll view then, which is why there is a refresh indicator here
        // as well as on the list: each answers only for the scroll view directly
        // under it, and a page with nothing to scroll sends it nothing.
        RefreshIndicator(
          color: AppPalette.accent,
          backgroundColor: AppPalette.surface,
          onRefresh: () => _load(silent: true),
          child: NotificationListener<UserScrollNotification>(
            onNotification: _onUserScroll,
            child: CustomScrollView(
              controller: _pageScroll,
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final window = constraints.viewportMainAxisExtent;
                    final left = window - constraints.precedingScrollExtent;
                    // What a person sees of the list is what the header leaves of the
                    // window less the bar over its foot: the list runs under the bar.
                    // Two panes are never low: a tablet is 480 high at the least, and
                    // each pane scrolls on its own.
                    final low = !roomy && left - bottomInset < _minListRoom;
                    _noteLowWindow(low);
                    if (low && roster != null) {
                      return _rowsAsSlivers(
                        roster,
                        gutter: gutter,
                        bottomInset: bottomInset,
                      );
                    }
                    // Loading and failing have no rows to scroll with the header, so
                    // they stand in the room that is left, or in a window's height
                    // when there is none.
                    return SliverToBoxAdapter(
                      child: SizedBox(
                        height: low ? window : left,
                        child: _content(
                          roomy: roomy,
                          chipsOverList: chipsOverList,
                          gutter: gutter,
                          bottomInset: bottomInset,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        // In a window too low to leave the list its room the keyboard leaves the
        // page a strip, and the button over its corner lands on the search box.
        if (!roomy && !(_lowWindow && _keyboardUp))
          Positioned(
            right: gutter,
            bottom: bottomInset + 16,
            child: StaffAddButton(onPressed: _add),
          ),
      ],
    );
  }

  /// Said by the layout, which is where a window is found too low; heard after the
  /// frame, because the "+" it decides about is not under the layout's builder.
  void _noteLowWindow(bool low) {
    if (low == _lowWindow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lowWindow != low) setState(() => _lowWindow = low);
    });
  }

  void _onQuery(String text) {
    // The search changed: the list is the user's ([_toReveal]).
    _toReveal = null;
    setState(() => _query = text);
  }

  /// The user has begun to scroll the list: a drag or a fling, the only scrolling that
  /// sends a direction other than idle (the app's own `jumpTo` and `animateTo` do not).
  /// The list stays where they put it ([_toReveal]). Heard from the list's own scroll
  /// view, and from the page's, which holds the rows in a low window (D73); a
  /// notification of a scroll view inside them (the chips, the profile beside the list)
  /// has crossed a viewport on its way and is not the list's.
  bool _onUserScroll(UserScrollNotification notification) {
    if (notification.depth == 0 &&
        notification.direction != ScrollDirection.idle) {
      _toReveal = null;
    }
    return false;
  }

  Widget _chips(
    StaffRoster roster, {
    required EdgeInsets outside,
    required EdgeInsets inside,
  }) {
    return Padding(
      padding: outside,
      child: AzFilterChipRow(
        padding: inside,
        children: [
          for (final chip in roster.chips)
            AzFilterChip(
              key: _chipKey(chip.filter),
              label: chip.label,
              count: chip.count,
              selected: chip.filter == _filter,
              onTap: () => _choose(chip.filter),
            ),
        ],
      ),
    );
  }

  Widget _content({
    required bool roomy,
    required bool chipsOverList,
    required double gutter,
    required double bottomInset,
  }) {
    final roster = _roster;
    if (roster == null) {
      return _error == null
          ? const _Waiting()
          : _Failed(message: _error!, onRetry: _load);
    }

    final groups = roster.view(_filter, _query);
    final shown = roomy ? _shownIn(groups) : null;

    return AzMasterDetail(
      // Under the title and the chips the columns start at the margin and run to
      // the bottom of the page: the list's own bottom padding clears the bar.
      padding: EdgeInsets.symmetric(horizontal: gutter),
      masterBuilder: (context, twoPane) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          chipsOverList
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _chips(
                    roster,
                    outside: EdgeInsets.zero,
                    inside: EdgeInsets.zero,
                  ),
                )
              : const SizedBox.shrink(),
          Expanded(
            child: _list(
              groups,
              twoPane: twoPane,
              shown: shown,
              gutter: gutter,
              bottomInset: bottomInset,
            ),
          ),
        ],
      ),
      detailBuilder: (context) => shown == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              // One scroll position for each person: the next profile is read from
              // its top.
              key: ValueKey('staff-detail-${shown.id}'),
              padding: EdgeInsets.only(bottom: 24 + bottomInset),
              child: StaffProfile(
                key: ValueKey(shown.id),
                employee: shown,
                positions: roster.positions,
                openEnrolment: widget.openEnrolment,
                onChanged: _changed,
              ),
            ),
    );
  }

  Widget _list(
    List<StaffGroup> groups, {
    required bool twoPane,
    required Employee? shown,
    required double gutter,
    required double bottomInset,
  }) {
    // Side by side the pair has the margins. On its own the list has them itself.
    final side = twoPane ? 0.0 : gutter;
    final padding = EdgeInsets.fromLTRB(
      side,
      0,
      side,
      _listTail(twoPane: twoPane) + bottomInset,
    );

    return NotificationListener<UserScrollNotification>(
      onNotification: _onUserScroll,
      child: RefreshIndicator(
        color: AppPalette.accent,
        backgroundColor: AppPalette.surface,
        onRefresh: () => _load(silent: true),
        child: groups.isEmpty
            ? ListView(
                controller: _listScroll,
                // Pulling down still reads the roster again when there is nothing to
                // scroll.
                physics: const AlwaysScrollableScrollPhysics(),
                padding: padding,
                children: [_Message(_emptyText)],
              )
            : ListView.separated(
                controller: _listScroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: padding,
                itemCount: groups.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) => StaffGroupSection(
                  key: _sectionKey(groups[index]),
                  group: groups[index],
                  // The row that is open is drawn only where a profile is; alone, the
                  // list marks the person who was just added (D125).
                  selectedId: twoPane ? shown?.id : _addedId,
                  showChevron: !twoPane,
                  onTap: (employee) => _open(employee, twoPane: twoPane),
                ),
              ),
      ),
    );
  }

  /// The rows as slivers after the header, for a window too low to leave the list
  /// its room (D73): they are what the page's own scroll view scrolls, and there is
  /// no list scroll view of their own. One pane only: two never get here.
  Widget _rowsAsSlivers(
    StaffRoster roster, {
    required double gutter,
    required double bottomInset,
  }) {
    final groups = roster.view(_filter, _query);

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        gutter,
        0,
        gutter,
        _listTail(twoPane: false) + bottomInset,
      ),
      sliver: groups.isEmpty
          ? SliverToBoxAdapter(child: _Message(_emptyText))
          : SliverList.separated(
              itemCount: groups.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) => StaffGroupSection(
                key: _sectionKey(groups[index]),
                group: groups[index],
                selectedId: _addedId,
                showChevron: true,
                onTap: (employee) => _open(employee, twoPane: false),
              ),
            ),
    );
  }

  /// A group of the list is made again each time a face is enrolled (see
  /// [_photoEpoch]): its photographs are at the same address as before. Its place in
  /// the list does not change, so neither does the scroll position.
  Key _sectionKey(StaffGroup group) =>
      ValueKey('staff-group-$_photoEpoch-${group.title}');

  /// What is left below the last row, over the bar's own height. One pane: the last
  /// row can be scrolled clear of the "+" that floats over the list, which is 16
  /// above the bar, 56 across, and 16 more. Two panes have no "+".
  double _listTail({required bool twoPane}) =>
      twoPane ? 24 : 16 + StaffAddButton.size + 16;

  /// With nothing typed, nobody on the list means nobody is left to show: the
  /// roster is empty, or everybody on it has left. Once something is typed it is
  /// the search that found nobody.
  String get _emptyText => searchWords(_query).isEmpty
      ? 'Chưa có nhân viên nào'
      : 'Không tìm thấy nhân viên nào';
}

/// What stands where the list will be, while it loads.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: AppPalette.accent,
        ),
      ),
    );
  }
}

/// The roster could not be read: what the server said, and a way to ask again.
class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: AppPalette.ink3),
            ),
            AzActionButton(
              label: 'Thử lại',
              icon: AzIcons.refresh,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// A line where the list would be: nobody is on the roster, or the search and the
/// chip leave nobody.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppType.body.copyWith(color: AppPalette.ink3),
      ),
    );
  }
}
