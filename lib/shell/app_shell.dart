import 'package:flutter/material.dart';

import '../api/api.dart';
import '../pages/checkin_page.dart';
import '../pages/employee_list_page.dart';
import '../pages/logs_page.dart';
import '../pages/settings_page.dart';
import '../widgets/widgets.dart';

/// The signed-in app: one bottom bar, one back stack, one instance of each tab.
///
/// v1 gave four screens a bottom bar of their own and had each one `push` the
/// next, so tapping around built a stack of duplicate screens -- every one with
/// its own one-second timer and its own `/me` + `/checks` round trip -- and the
/// back button walked you through the history of your own navigation. An
/// `IndexedStack` here means a tab is built once, keeps its scroll position,
/// and back leaves the app rather than unwinding it.
///
/// The tab list is derived from the role rather than fixed at four with the
/// taps gated afterwards. That was how v1 ended up with an employee able to
/// highlight "Nhân sự" and have nothing happen: the index and the destination
/// were maintained in two places and drifted apart.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialTab;

  /// Tabs the user has opened at least once. See the note on the IndexedStack.
  late final Set<int> _visited = {widget.initialTab};

  /// Snapshot of the privilege the tab list was built from.
  ///
  /// `/me` can come back with a different role than the stored session had --
  /// someone was promoted, or demoted, while the app was closed. When that
  /// changes the number of tabs, [_index] can be pointing past the end of the
  /// new list, so it is clamped rather than left to throw on the next build.
  late bool _canManage = Session.instance.role.canManage;

  List<_Tab> get _tabs => [
    const _Tab(
      item: AzNavItem(
        icon: Icons.check_circle_outline,
        activeIcon: Icons.check_circle,
        label: 'Chấm công',
      ),
      body: CheckinPage(),
    ),
    const _Tab(
      item: AzNavItem(
        icon: Icons.history_outlined,
        activeIcon: Icons.history,
        label: 'Lịch sử',
      ),
      body: LogsPage(),
    ),
    if (_canManage)
      const _Tab(
        item: AzNavItem(
          icon: Icons.groups_outlined,
          activeIcon: Icons.groups,
          label: 'Nhân sự',
        ),
        body: EmployeeListPage(),
      ),
    const _Tab(
      item: AzNavItem(
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings,
        label: 'Cài đặt',
      ),
      body: SettingsPage(),
    ),
  ];

  /// Called by a tab when it learns the role has changed -- [CheckinPage] does
  /// this after `/me` answers.
  void _onRoleChanged() {
    final canManage = Session.instance.role.canManage;
    if (canManage == _canManage || !mounted) return;
    setState(() {
      _canManage = canManage;
      _index = _index.clamp(0, _tabs.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    // Defensive: _tabs is recomputed on every build and a role change between
    // frames could leave the old index dangling.
    final index = _index.clamp(0, tabs.length - 1);

    return AppShellScope(
      onRoleChanged: _onRoleChanged,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        // `extendBody` lets the attendance tab's photograph run under the
        // translucent bar instead of stopping at a hard white line.
        extendBody: true,
        body: IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < tabs.length; i++)
              // Built on first visit, kept alive afterwards. A plain
              // IndexedStack mounts every child immediately, which would fire
              // the roster query and the month timesheet query at sign-in for
              // tabs nobody has opened -- and on this app that is real work
              // over a phone connection. Once visited a tab stays mounted, so
              // it keeps its scroll position and does not refetch.
              if (_visited.contains(i))
                // Freezes animations and the live clock on the tabs you are
                // not looking at. Without it three screens animate at once.
                TickerMode(enabled: i == index, child: tabs[i].body)
              else
                const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: AzBottomNav(
          items: [for (final t in tabs) t.item],
          currentIndex: index,
          onTap: (i) => setState(() {
            _index = i;
            _visited.add(i);
          }),
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab({required this.item, required this.body});

  final AzNavItem item;
  final Widget body;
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
