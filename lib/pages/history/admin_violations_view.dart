import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'attendance_changes.dart';
import 'company_month_cache.dart';
import 'company_violations.dart';
import 'day_actions.dart';
import 'day_detail.dart';
import 'day_detail_loader.dart';
import 'day_facts.dart';
import 'history_columns.dart';
import 'history_export.dart';
import 'history_states.dart';
import 'violation_line.dart';
import 'violations.dart';

/// The "Vi phạm" half of the admin's tab: the people who broke a rule in a month, how
/// many days each did, and which days they were (boards 10, 12 and 12 upright;
/// decisions D100 to D103).
///
/// What a violation is and which days are one, the server says: the month is
/// `GET /timesheets/violations?employee_id=all`, the same days the violations workbook is
/// made of, and the names, the groups and the score of each day are the month's grid, the
/// one the day list reads (`company_violations.dart`, [CompanyMonthCache]). A person with
/// no violation is not here, and a day somebody has written leave for is not a violation.
/// The page narrows the list by the chip and by the search of the page's header, and adds
/// nothing.
///
/// Three arrangements, as for every list of this redesign (see [HistoryColumns]):
///
/// * On a phone, and on the office tablet held upright: a card for each person, with the
///   total on it and a button that opens it in place to show its days. Tapping a day
///   opens it in a sheet.
/// * Where there is room for two columns: the people, each one a line, and beside them
///   the person who is chosen with their days, and under those the chosen day itself,
///   with its checks and the buttons that change it.
///
/// HR and admin get the buttons of slice S5 under the checks of a day (`DayActions`).
/// When one has changed something, the page reads the month again and so does the half
/// behind this one ([AttendanceChanges]); a sheet that is open follows the new answer and
/// closes by itself when its day is not a violation any more.
class AdminViolationsView extends StatefulWidget {
  const AdminViolationsView({
    super.key,
    required this.query,
    required this.active,
    required this.masterScroll,
    required this.detailScroll,
    this.flowing = false,
    this.changes,
    this.cache,
    this.clock,
    this.exportScene,
  });

  /// What the page's search box says. Empty finds everybody.
  final String query;

  /// This half is the one on screen. A half that is not reads again when it is brought
  /// back, and not while it is out of sight.
  final bool active;

  final ScrollController masterScroll;
  final ScrollController detailScroll;

  /// One column that does not scroll by itself, for the page to scroll with its own
  /// header (a window too low to pin the header). Only asked for where there is no room
  /// for two columns, so a tap on a day opens the sheet.
  final bool flowing;

  /// Where the page hears of a change made from either half. Null when nothing else is
  /// listening: this half then reads its own month again.
  final AttendanceChanges? changes;

  /// The grids of the company's months that the day list has read, which this half uses
  /// and adds to (decision D100). Null: the view keeps its own.
  final CompanyMonthCache? cache;

  /// What "now" is, so a test can pin the month the view opens on. Production code
  /// leaves it null.
  final DateTime Function()? clock;

  /// Where this half says what it has on screen when the page's export button is
  /// pressed (slice S6): the month, the chip, and the people the chip and the search
  /// leave.
  final ExportSceneSource? exportScene;

  @override
  State<AdminViolationsView> createState() => _AdminViolationsViewState();
}

class _AdminViolationsViewState extends State<AdminViolationsView>
    with WidgetsBindingObserver {
  /// The oldest month the arrow goes back to: the same place as the day list's picker.
  static final DateTime _earliest = DateTime(2023);

  /// What a month that arrived in a shape this code cannot read says.
  static const _unreadable = 'Không đọc được dữ liệu từ máy chủ.';

  late DateTime _month;

  /// The person moved to a month other than the current one. Until they do, the month is
  /// the one the server's business day is in, and it moves with that day (decision D54,
  /// as the day list's does): an app left open over the end of a month opens the new
  /// month when it is read again.
  bool _monthChosen = false;

  /// The server's business day as the last answer said it. The phone's date can be a
  /// day away from it: between midnight and the hour a day starts the server still
  /// counts the day before.
  DateTime? _serverToday;

  CompanyViolations? _data;
  String? _error;
  bool _loadedOnce = false;

  /// Only the latest request may paint: two quick taps on the arrow move two months even
  /// though neither answer has landed yet.
  int _ticket = 0;

  ViolationFilter _filter = ViolationFilter.all;

  /// The person tapped last, and the day tapped last of theirs, in either arrangement: a
  /// line of the list or a day beside it with room for two columns, a card opened or a
  /// day tapped in one column. They are only remembered: the column shows this person
  /// when the list has them, and the first when it does not (another chip, a search, a
  /// month), and this day when the person has it and their first when not, so that it is
  /// always about a line that can be seen. A window that turns between the two (the HR
  /// tablet, 601 across and 1007) keeps them (decision D113).
  int? _pickedId;
  DateTime? _pickedDate;

  /// With one column: the people whose days are open. Until the person opens or closes
  /// one, the one that is open is the one chosen, and the first of the list when none is
  /// ([_openByDefault]), as board 10 draws it.
  final Set<int> _open = {};
  bool _touched = false;

  /// Bumped when a month has been read, for a sheet that is open to follow it.
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  /// The month grids, the page's when it gave them and this half's own when it did not.
  CompanyMonthCache? _ownCache;
  CompanyMonthCache get _cache =>
      widget.cache ?? (_ownCache ??= CompanyMonthCache());

  /// The next reading reads the month's grid from the server and does not take it from
  /// the cache: a day was changed (a score can change with it), or the person asked for the
  /// month to be read again. It is kept until a reading has started, so that a change made
  /// while this half is out of sight is not forgotten.
  bool _freshNext = false;

  /// Whether the page was showing this tab the last time it was asked, and whether
  /// something happened while it was not that calls for a new reading.
  bool _shown = true;
  bool _stale = false;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  /// The month the server's business day is in. Before any answer has said what that
  /// is, the day list's answer if it has one (the grids it read are in the cache), and
  /// failing that the phone's date.
  DateTime get _currentMonth {
    final today = dateOnly(_serverToday ?? _cache.today ?? _now());
    return DateTime(today.year, today.month);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.changes?.addListener(_onChanged);
    widget.exportScene?.attach(_exportScene);
    _month = _currentMonth;
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.changes?.removeListener(_onChanged);
    widget.exportScene?.detach(_exportScene);
    _revision.dispose();
    super.dispose();
  }

  /// What the list has on screen, for the export (slice S6): the month, the workbook of
  /// its violations first, and the people the chip and the search leave. The chip is
  /// the `kind` of the narrowed list's workbook, so that it holds the days on screen:
  /// "Vắng" and "Thiếu giờ ra" are the two halves of the route's `missing`, and have a
  /// `kind` each.
  ExportScene _exportScene() {
    final data = _data;
    final shown =
        data?.visible(_filter, widget.query) ?? const <PersonViolations>[];
    final everyone = data?.people.length ?? 0;
    return ExportScene(
      reports: const [ExportReport.violations, ExportReport.month],
      month: _month,
      shown: [for (final person in shown) person.employeeId],
      everyone: everyone,
      narrowed:
          data != null &&
          (_filter != ViolationFilter.all || shown.length < everyone),
      kind: switch (_filter) {
        ViolationFilter.all => null,
        ViolationFilter.late => 'late',
        ViolationFilter.early => 'early',
        ViolationFilter.absent => 'absent',
        ViolationFilter.missing => 'missing_check',
      },
    );
  }

  /// The app came back from the background: read the month again, as coming back to the
  /// tab does.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _comeBack();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasShown = _shown;
    _shown = TickerMode.valuesOf(context).enabled;
    if (_shown && !wasShown) _comeBack();
  }

  /// The app, or the tab, is back after some time away, and what was read may have gone
  /// out of date in a way a month of violations does not show: the server's day may have
  /// moved on (an app left open overnight would go on calling yesterday "today", and stay
  /// on a month that has ended, decision D54). That day is in the month's grid, which the
  /// day list reads again at such a time and this half read from the page's cache, so the
  /// grid is read again here too, and not taken from the cache.
  void _comeBack() {
    if (!_loadedOnce) return;
    _freshNext = true;
    _refreshWhenShown();
  }

  @override
  void didUpdateWidget(AdminViolationsView old) {
    super.didUpdateWidget(old);
    if (old.changes != widget.changes) {
      old.changes?.removeListener(_onChanged);
      widget.changes?.addListener(_onChanged);
    }
    if (old.exportScene != widget.exportScene) {
      old.exportScene?.detach(_exportScene);
      widget.exportScene?.attach(_exportScene);
    }
    if (widget.active && !old.active && _stale) _refreshWhenShown();
  }

  void _refreshWhenShown() {
    if (!_loadedOnce) return;
    if (!mounted || !widget.active || !_shown) {
      // Out of sight: read it when it is back.
      _stale = true;
      return;
    }
    _stale = false;
    _load(silent: true);
  }

  /// Somebody changed a day, here or in the half behind this one.
  void _onChanged() {
    _freshNext = true;
    _refreshWhenShown();
  }

  /// A day was changed from here: this half and the other read again. With a page that
  /// holds the news the page says it to both; without one this half reads alone.
  void _changed() {
    final changes = widget.changes;
    if (changes != null) {
      changes.changed();
    } else {
      _freshNext = true;
      _load(silent: true);
    }
  }

  // ------------------------------------------------------------------- loading

  /// Read a month: [month] when it is given, else the one on screen. A [silent] read is
  /// a refresh: it shows no spinner, keeps what is on screen while it runs and, if it
  /// fails, leaves it there. [fresh] reads the month's grid from the server (see
  /// [_freshNext]); without it the grid the day list read is used when it still
  /// describes every day, so that a month is read once.
  ///
  /// "Today" is the server's business day, and the month the page opens on is the one
  /// that day is in (decision D54, as the day list does it): when nobody has moved to
  /// another month and the answer says today is in another month than the one that was
  /// read, that month is read instead ([followed] stops it doing so twice). On the first
  /// of a month the new month has no closed day yet and the list is empty, which is
  /// right.
  Future<void> _load({
    bool silent = false,
    bool fresh = false,
    DateTime? month,
    bool followed = false,
  }) async {
    final ticket = ++_ticket;
    final target = month ?? _month;
    final askFresh = fresh || _freshNext;
    _freshNext = false;
    if (!silent) setState(() => _error = null);

    try {
      final data = await CompanyViolations.load(
        target,
        cache: _cache,
        fresh: askFresh,
      );
      if (!mounted || ticket != _ticket) return;
      _serverToday = data.today;
      if (!followed && !_monthChosen) {
        final home = DateTime(data.today.year, data.today.month);
        if (home != target) {
          return _load(
            silent: silent,
            fresh: askFresh,
            month: home,
            followed: true,
          );
        }
      }
      setState(() {
        _followPicks(_data, data);
        _month = target;
        _data = data;
        _error = null;
        _loadedOnce = true;
      });
      _revision.value++;
    } on ApiException catch (error) {
      if (!mounted || ticket != _ticket) return;
      // What was asked for and did not come is still to be asked for.
      _freshNext = _freshNext || askFresh;
      setState(() {
        _loadedOnce = true;
        // A refresh that failed has nothing to say: the month on screen is still right
        // as far as anybody knows.
        if (!silent || _data == null) _error = error.message;
      });
    } catch (error, stack) {
      // An answer this code could not read. Reported, so that it is not lost, and shown
      // as a failed load: a spinner that never ends is the worse outcome.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'admin violations',
        ),
      );
      if (!mounted || ticket != _ticket) return;
      _freshNext = _freshNext || askFresh;
      setState(() {
        _loadedOnce = true;
        if (!silent || _data == null) _error = _unreadable;
      });
    }
  }

  // ------------------------------------------------------------------- actions

  bool get _canGoBack => _month.isAfter(_earliest);
  bool get _canGoForward => _month.isBefore(_currentMonth);

  void _stepMonth(int delta) {
    setState(() {
      final next = DateTime(_month.year, _month.month + delta);
      // A past month is the person's choice and stays; coming back to the current one
      // hands the choice back to the server's day.
      _monthChosen = next != _currentMonth;
      _month = next;
      // The old month's people are not this month's, whatever they were doing.
      _data = null;
      _error = null;
      _pickedId = null;
      _pickedDate = null;
      _open.clear();
      _touched = false;
    });
    _load();
  }

  DayActions _actionsFor(PersonViolations person) => DayActions(
    employeeId: person.employeeId,
    name: person.name,
    onChanged: _changed,
    clock: widget.clock,
  );

  /// The card that is open before the person has opened or closed any: the one they chose
  /// (beside the list on a window that has room for two columns, or by a card they opened
  /// or a day they tapped before the window turned, decision D113), and the first of the
  /// list when they have chosen none, as board 10 draws it.
  PersonViolations? _openByDefault(List<PersonViolations> shown) {
    if (shown.isEmpty) return null;
    return shown.firstWhere(
      (person) => person.employeeId == _pickedId,
      orElse: () => shown.first,
    );
  }

  bool _isOpen(PersonViolations person, List<PersonViolations> shown) =>
      _touched
      ? _open.contains(person.employeeId)
      : _openByDefault(shown) == person;

  void _toggle(PersonViolations person, List<PersonViolations> shown) {
    setState(() {
      if (!_touched) {
        _touched = true;
        _open.clear();
        final first = _openByDefault(shown);
        if (first != null) _open.add(first.employeeId);
      }
      if (!_open.remove(person.employeeId)) {
        _open.add(person.employeeId);
        // The person that was opened is the one chosen: a window that turns to two
        // columns shows them beside the list.
        if (_pickedId != person.employeeId) {
          _pickedId = person.employeeId;
          _pickedDate = null;
        }
      }
    });
  }

  /// Beside the list a tap on a person chooses them, and their first day with them.
  void _pickPerson(PersonViolations person) {
    setState(() {
      _pickedId = person.employeeId;
      _pickedDate = null;
    });
  }

  /// When the day or the person the column beside the list shows is gone from the answer
  /// that has just come (a day that was given leave is not a violation any more, and a
  /// person with no day left is not on the list), the column moves to the neighbour
  /// instead of going back to the top of the list (decision D107): to the day after it
  /// among the person's days, or to the one before it when there is none after; and for
  /// a person, to the next one of the list, or the one before, with their first day.
  /// What was never chosen is not followed: the column shows the first of the list,
  /// which is the next one by itself when the first goes.
  void _followPicks(CompanyViolations? before, CompanyViolations after) {
    final id = _pickedId;
    if (before == null || id == null) return;
    final oldPerson = before.person(id);
    if (oldPerson == null) return;

    final listed = before.visible(_filter, widget.query);
    final stillListed = {
      for (final person in after.visible(_filter, widget.query))
        person.employeeId,
    };
    if (!stillListed.contains(id)) {
      final next = _neighbour(
        listed,
        listed.indexWhere((person) => person.employeeId == id),
        (person) => stillListed.contains(person.employeeId),
      );
      _pickedId = next?.employeeId;
      _pickedDate = null;
      return;
    }

    final date = _pickedDate;
    if (date == null) return;
    final remaining = {
      for (final day in after.person(id)!.daysFor(_filter)) day.facts.date,
    };
    if (remaining.contains(date)) return;
    final days = oldPerson.daysFor(_filter);
    final next = _neighbour(
      days,
      days.indexWhere((day) => day.facts.date == date),
      (day) => remaining.contains(day.facts.date),
    );
    _pickedDate = next?.facts.date;
  }

  /// The first element of [list] after [at] that [stays], or the nearest one before it
  /// when none after does; null when [at] is not in the list or nothing stays.
  static T? _neighbour<T>(List<T> list, int at, bool Function(T) stays) {
    if (at < 0) return null;
    for (var i = at + 1; i < list.length; i++) {
      if (stays(list[i])) return list[i];
    }
    for (var i = at - 1; i >= 0; i--) {
      if (stays(list[i])) return list[i];
    }
    return null;
  }

  /// A tap on a day chooses it and its person, whether the day is then drawn beside the
  /// list or in a sheet: a window that turns while the sheet is open, or after it was
  /// closed, shows that day beside the list (decision D113).
  void _openDay(PersonViolations person, ViolationDay day, PaneInfo pane) {
    setState(() {
      _pickedId = person.employeeId;
      _pickedDate = day.facts.date;
    });
    if (!pane.twoPane) _showSheet(person, day);
  }

  /// The day in a sheet. It follows the month as it is read again: what the person did
  /// there (a time typed in, leave written) shows at once, and when the day is not a
  /// violation any more the sheet is closed, because nothing is left in it to look at.
  void _showSheet(PersonViolations person, ViolationDay day) {
    final id = person.employeeId;
    final date = day.facts.date;
    var closing = false;
    showAzSheet<void>(
      context: context,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _revision,
        builder: (context, _) {
          final data = _data;
          final current = data?.person(id);
          final fresh = current?.dayOn(date);
          if (data != null && fresh == null && !closing) {
            closing = true;
            _closeRoute(sheetContext);
          }
          final shownPerson = current ?? person;
          final shownDay = fresh ?? day;
          return DayDetailLoader(
            facts: shownDay.facts,
            scope: EmployeeScope.of(id),
            person: DayPerson(name: shownPerson.name, group: shownPerson.group),
            framed: false,
            readToken: data,
            actions: _actionsFor(shownPerson),
          );
        },
      ),
    );
  }

  /// Closes the route [context] is in, wherever it stands in the stack: a form that is
  /// still on its way out over the sheet must not be the one that is closed.
  void _closeRoute(BuildContext context) {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route == null || !route.isActive) return;
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    });
  }

  // --------------------------------------------------------------------- views

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final shown =
        data?.visible(_filter, widget.query) ?? const <PersonViolations>[];
    final picked = shown.isEmpty
        ? null
        : shown.firstWhere(
            (person) => person.employeeId == _pickedId,
            orElse: () => shown.first,
          );
    final days = picked?.daysFor(_filter) ?? const <ViolationDay>[];
    final pickedDay = days.isEmpty
        ? null
        : days.firstWhere(
            (day) => day.facts.date == _pickedDate,
            orElse: () => days.first,
          );

    return HistoryColumns(
      flowing: widget.flowing,
      masterScroll: widget.masterScroll,
      detailScroll: widget.detailScroll,
      // Pulled down by the person: they want to see what the server has now.
      onRefresh: () => _load(silent: true, fresh: true),
      controls: (context, pane) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pane.edge),
            child: AzMonthBar(
              label: 'Tháng ${_month.month}/${_month.year}',
              onPrevious: _canGoBack ? () => _stepMonth(-1) : null,
              onNext: _canGoForward ? () => _stepMonth(1) : null,
            ),
          ),
          AzFilterChipRow(
            padding: EdgeInsets.symmetric(horizontal: pane.edge),
            children: [
              for (final filter in ViolationFilter.values)
                AzFilterChip(
                  label: filter.label,
                  selected: filter == _filter,
                  onTap: () => setState(() => _filter = filter),
                ),
            ],
          ),
        ],
      ),
      list: (context, pane) {
        if (data == null) {
          final error = _error;
          return error != null
              ? HistoryFailed(message: error, onRetry: () => _load(fresh: true))
              : const HistoryWaiting();
        }
        if (shown.isEmpty) {
          return HistoryEmpty(
            data.isEmpty || widget.query.trim().isEmpty
                ? 'Không có vi phạm'
                : 'Không tìm thấy nhân viên nào',
          );
        }
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: pane.edge),
          child: pane.twoPane
              ? _PeopleList(
                  people: shown,
                  filter: _filter,
                  selectedId: picked?.employeeId,
                  onTap: _pickPerson,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    for (final person in shown)
                      _PersonCard(
                        person: person,
                        filter: _filter,
                        open: _isOpen(person, shown),
                        onToggle: () => _toggle(person, shown),
                        onDay: (day) => _openDay(person, day, pane),
                      ),
                  ],
                ),
        );
      },
      detail: picked == null
          ? null
          : _PersonPanel(
              person: picked,
              month: _month,
              days: days,
              selected: pickedDay,
              onDay: (day) =>
                  _openDay(picked, day, const PaneInfo(edge: 0, twoPane: true)),
              detail: pickedDay == null
                  ? null
                  : DayDetailLoader(
                      facts: pickedDay.facts,
                      scope: EmployeeScope.of(picked.employeeId),
                      framed: false,
                      // The days above say whose day it is and which.
                      headed: false,
                      // Every read of the month reads the checks again, so that a
                      // message about a failed read does not outlive the read that
                      // has worked.
                      readToken: data,
                      active: widget.active,
                      actions: _actionsFor(picked),
                    ),
            ),
    );
  }
}

/// The total on a person's line, in the colour of its words.
class _TotalTag extends StatelessWidget {
  const _TotalTag(this.total);

  final ViolationTotal total;

  @override
  Widget build(BuildContext context) =>
      AzTag(total.text, tone: tagToneOf(total.tone));
}

/// A person with a violation, as one line of the list beside the column (board 12): the
/// name, the group under it, the total at the right. 60 tall at the least, 14 in from
/// each side and 10 above and below; the one that is chosen has the page's pale blue.
class _PeopleList extends StatelessWidget {
  const _PeopleList({
    required this.people,
    required this.filter,
    required this.selectedId,
    required this.onTap,
  });

  final List<PersonViolations> people;
  final ViolationFilter filter;
  final int? selectedId;
  final ValueChanged<PersonViolations> onTap;

  @override
  Widget build(BuildContext context) {
    return AzCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < people.length; i++)
            _PersonLine(
              person: people[i],
              total: people[i].totalFor(filter),
              first: i == 0,
              selected: people[i].employeeId == selectedId,
              onTap: () => onTap(people[i]),
            ),
        ],
      ),
    );
  }
}

class _PersonLine extends StatelessWidget {
  const _PersonLine({
    required this.person,
    required this.total,
    required this.first,
    required this.selected,
    required this.onTap,
  });

  final PersonViolations person;
  final ViolationTotal total;
  final bool first;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final group = person.groupLine;

    return Semantics(
      button: true,
      selected: selected,
      label: [person.name, ?group, total.text].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? AppPalette.accentTint : AppPalette.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: Row(
              children: [
                Expanded(child: _NameBlock(person: person)),
                const SizedBox(width: 12),
                _TotalTag(total),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A name with the group under it. A name is not cut short: it is what the line is
/// about.
class _NameBlock extends StatelessWidget {
  const _NameBlock({required this.person});

  final PersonViolations person;

  @override
  Widget build(BuildContext context) {
    final group = person.groupLine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(person.name, style: AppType.bodyStrong),
        if (group != null) Text(group, style: AppType.caption),
      ],
    );
  }
}

/// A person with a violation, as a card of a phone's list (board 10): the name, the group
/// under it, the total, and a round button at the right that opens the card to show the
/// person's days, each one a line that can be tapped.
class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.filter,
    required this.open,
    required this.onToggle,
    required this.onDay,
  });

  final PersonViolations person;
  final ViolationFilter filter;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<ViolationDay> onDay;

  @override
  Widget build(BuildContext context) {
    final total = person.totalFor(filter);
    final group = person.groupLine;

    return AzCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: [person.name, ?group, total.text].join(', '),
            excludeSemantics: true,
            onTap: onToggle,
            // A Material of its own, so that the touch is drawn over the card's white
            // and not under it.
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _NameBlock(person: person)),
                      const SizedBox(width: 12),
                      _TotalTag(total),
                      const SizedBox(width: 12),
                      // The button is a mark of the state, and the whole line is the
                      // button: 32 round, pale blue and up when it is open, grey and
                      // down when it is not.
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: open ? AppPalette.accentSoft : AppPalette.fill,
                        ),
                        child: Center(
                          child: AzIcon(
                            open ? AzIcons.chevronUp : AzIcons.chevronDown,
                            size: 18,
                            color: open
                                ? AppPalette.accentInk
                                : AppPalette.ink3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open)
            for (final day in person.daysFor(filter))
              // Each day has the hairline of the line above it, the first one too, which
              // is the one under the head of the card.
              ViolationLine(
                day: day,
                first: false,
                selected: false,
                onTap: () => onDay(day),
              ),
        ],
      ),
    );
  }
}

/// The column beside the list (board 12): the person's name, their group and the month,
/// their days, a line, and the chosen day itself.
class _PersonPanel extends StatelessWidget {
  const _PersonPanel({
    required this.person,
    required this.month,
    required this.days,
    required this.selected,
    required this.onDay,
    required this.detail,
  });

  final PersonViolations person;
  final DateTime month;

  /// The days the chip leaves, which are the ones listed.
  final List<ViolationDay> days;
  final ViolationDay? selected;
  final ValueChanged<ViolationDay> onDay;

  /// The chosen day's own panel, or null.
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    return AzCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(person.name, style: AppType.detailTitle),
              Text(person.subtitle(month), style: AppType.subtitle),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < days.length; i++)
                ViolationLine(
                  day: days[i],
                  first: i == 0,
                  selected: days[i] == selected,
                  inset: 12,
                  radius: 10,
                  onTap: () => onDay(days[i]),
                ),
            ],
          ),
          if (detail != null) ...[
            Container(height: 1, color: AppPalette.line),
            detail!,
          ],
        ],
      ),
    );
  }
}
