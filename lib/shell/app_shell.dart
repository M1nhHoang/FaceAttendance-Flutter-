import 'package:flutter/material.dart';

import '../api/api.dart';
import '../pages/checkin_page.dart';
import '../pages/employee_list_page.dart';
import '../pages/history/admin_history_page.dart';
import '../pages/history/employee_history_page.dart';
import '../pages/settings_page.dart';
import '../widgets/widgets.dart';

/// A destination of the shell, with what the navigation shows for it.
enum AppTab {
  checkin(AzNavItem(icon: AzIcons.checkCircle, label: 'Chấm công')),
  history(AzNavItem(icon: AzIcons.history, label: 'Lịch sử')),
  staff(AzNavItem(icon: AzIcons.users, label: 'Nhân sự')),
  settings(AzNavItem(icon: AzIcons.settings, label: 'Cài đặt'));

  const AppTab(this.item);

  final AzNavItem item;
}

/// The signed-in app: one navigation, one back stack, one instance of each tab.
///
/// v1 gave four screens a bottom bar of their own and had each one `push` the
/// next, so tapping around built a stack of duplicate screens -- every one with
/// its own one-second timer and its own `/me` + `/checks` round trip -- and the
/// back button walked you through the history of your own navigation. An
/// `IndexedStack` here means a tab is built once, keeps its scroll position,
/// and back leaves the app rather than unwinding it.
///
/// The navigation itself is [AzShellFrame]'s: a bar along the bottom on a phone
/// and on a tablet held upright, a rail down the left edge on a tablet held
/// sideways. This widget decides which tabs there are and keeps them alive.
///
/// The tab list is derived from the role rather than fixed at four with the
/// taps gated afterwards. That was how v1 ended up with an employee able to
/// highlight "Nhân sự" and have nothing happen: the index and the destination
/// were maintained in two places and drifted apart.
///
/// For the same reason the shell remembers which tab is open and which tabs
/// have been opened, and not at which position: the list changes length with
/// the role, and a position then names another tab. Someone promoted while on
/// "Cài đặt" stays on "Cài đặt", and someone demoted there does too.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = 0, this.bodyFor});

  /// The position, in the list the role gets, of the tab to open first. Only
  /// read once: from then on the shell follows the tab and not the position.
  final int initialTab;

  /// Replaces what each tab shows, so the frame and the role-to-tabs rule can be
  /// tested without the four real screens, each of which talks to the server.
  /// Production code leaves it null.
  @visibleForTesting
  final Widget Function(AppTab tab)? bodyFor;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// The tab on screen. A tab, not a position in [_tabs]: the list has one more
  /// or one fewer entry after a change of role, and the position of "Cài đặt"
  /// moves with it.
  late AppTab _tab = _tabs[widget.initialTab.clamp(0, _tabs.length - 1)];

  /// Tabs the user has opened at least once. See the note on the IndexedStack.
  late final Set<AppTab> _visited = {_tab};

  /// One global key per tab, so that a tab keeps its state, and its place in the
  /// tree, when a change of role moves it to another position. A local key is
  /// not enough: `IndexedStack` wraps each child in a `Visibility` of its own,
  /// without a key, and matches those by position, so a key on the tab inside is
  /// only ever compared with whatever now sits in the same slot.
  final Map<AppTab, GlobalKey> _keys = {
    for (final tab in AppTab.values) tab: GlobalKey(debugLabel: tab.name),
  };

  /// Snapshot of the privilege the tab list was built from.
  ///
  /// `/me` can come back with a different role than the stored session had --
  /// someone was promoted, or demoted, while the app was closed, or while they
  /// were already using it. A change of role changes [_tabs], and
  /// [_onRoleChanged] keeps [_tab] on a tab the new list still has.
  late bool _canManage = Session.instance.role.canManage;

  List<AppTab> get _tabs => [
    AppTab.checkin,
    AppTab.history,
    if (_canManage) AppTab.staff,
    AppTab.settings,
  ];

  Widget _bodyOf(AppTab tab) =>
      widget.bodyFor?.call(tab) ??
      switch (tab) {
        AppTab.checkin => const CheckinPage(),
        // An employee sees their own month as a calendar. Whoever may see the
        // company sees everybody's day, chosen from a month.
        AppTab.history =>
          Session.instance.role.canSeeEveryone
              ? const AdminHistoryPage()
              : const EmployeeHistoryPage(),
        AppTab.staff => const EmployeeListPage(),
        AppTab.settings => const SettingsPage(),
      };

  /// Called by a tab when it learns the role has changed -- [CheckinPage] does
  /// this after `/me` answers.
  void _onRoleChanged() {
    final canManage = Session.instance.role.canManage;
    if (canManage == _canManage || !mounted) return;
    setState(() {
      _canManage = canManage;
      final tabs = _tabs;
      // Whoever is on a tab the new role still has stays on it. The one tab that
      // can go is "Nhân sự", under a demotion; its user lands on the first tab.
      if (!tabs.contains(_tab)) _tab = tabs.first;
      // A tab the role no longer offers is unmounted, and forgetting it here
      // means it is built when it is next opened, not the moment it comes back.
      _visited
        ..retainWhere(tabs.contains)
        ..add(_tab);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    // Defensive: _tabs is recomputed on every build, and a role change that did
    // not come through _onRoleChanged could leave _tab on a tab that is gone.
    final current = tabs.contains(_tab) ? _tab : tabs.first;

    return AppShellScope(
      onRoleChanged: _onRoleChanged,
      child: AzShellFrame(
        items: [for (final tab in tabs) tab.item],
        currentIndex: tabs.indexOf(current),
        onSelect: (i) => setState(() {
          _tab = tabs[i];
          _visited.add(_tab);
        }),
        body: IndexedStack(
          index: tabs.indexOf(current),
          children: [
            for (final tab in tabs)
              // Built on first visit, kept alive afterwards. A plain
              // IndexedStack mounts every child immediately, which would fire
              // the roster query and the month timesheet query at sign-in for
              // tabs nobody has opened -- and on this app that is real work
              // over a phone connection. Once visited a tab stays mounted, so
              // it keeps its scroll position and does not refetch. The tab on
              // screen is always built, whatever the bookkeeping says: a blank
              // page under a highlighted tab is the one thing to rule out.
              if (tab == current || _visited.contains(tab))
                // Freezes animations and the live clock on the tabs you are
                // not looking at. Without it three screens animate at once.
                // Keyed by the tab (see _keys), so a change in who may see
                // "Nhân sự" moves each tab's state with the tab and not with
                // its position.
                TickerMode(
                  key: _keys[tab],
                  enabled: tab == current,
                  child: _bodyOf(tab),
                )
              else
                const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

/// Lets a tab tell the shell something that changes the shell itself.
///
/// Only role changes so far. A tab reaches this with
/// `AppShellScope.of(context)?.onRoleChanged()`; the null-aware call matters
/// because these pages are also pushed as ordinary routes from the kiosk and
/// deep-link paths, where there is no shell above them.
class AppShellScope extends InheritedWidget {
  const AppShellScope({
    super.key,
    required this.onRoleChanged,
    required super.child,
  });

  final VoidCallback onRoleChanged;

  /// Deliberately `getInheritedWidgetOfExactType`, not `dependOn...`: callers
  /// reach this from an async callback after a request completes, not from
  /// `build`, and registering a dependency from there would tie a rebuild to a
  /// widget that never notifies anyway.
  static AppShellScope? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppShellScope>();

  @override
  bool updateShouldNotify(AppShellScope oldWidget) => false;
}
