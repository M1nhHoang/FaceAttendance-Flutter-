import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'attendance_changes.dart';
import 'company_month_cache.dart';
import 'day_actions.dart';
import 'day_detail.dart';
import 'day_detail_loader.dart';
import 'day_facts.dart';
import 'day_roster.dart';
import 'day_strip.dart';
import 'history_columns.dart';
import 'history_export.dart';
import 'history_states.dart';
import 'month_picker.dart';

/// The "Lịch sử" half of the admin's tab: everybody's attendance for one day, chosen
/// from the days of a month, and the detail of one person's day (boards 8, 9 and 11).
///
/// The month is the admin web page's own grid, read whole
/// (`GET /reports/monthly?employee_id=all`): a cell for every person and every day,
/// which is how the list can name the people who have not checked in and why the
/// page and the app cannot disagree. Changing the day asks the server for nothing.
/// Only the checks behind one person's day, with their photographs and places, are
/// fetched, when that day is opened.
///
/// The list does not decide anything. A time is amber, a row is "Vắng", a chip has a
/// number, because the server's cell says so (`day_facts.dart` reads a cell as the
/// page does). What the list adds is the choice of who is on it, in what order, and
/// how the chips and the search narrow it (`day_roster.dart`).
///
/// HR and admin change a day from the panel of a person's day: the buttons under its
/// checks (slice S5, `DayActions`). When one has changed something the month is read
/// again, here and in the half behind this one ([AttendanceChanges]), and a sheet that
/// is open shows the new answer.
class AdminDayView extends StatefulWidget {
  const AdminDayView({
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

  /// This half is the one on screen. A half that is not reads again when it is
  /// brought back, and not while it is out of sight.
  final bool active;

  final ScrollController masterScroll;
  final ScrollController detailScroll;

  /// The day is drawn as one column that does not scroll by itself, for the page to
  /// scroll with its own header (a window too low to pin the header). Only ever asked
  /// for where there is no room for two columns, so there is no detail beside the
  /// list and a tap on a person opens the sheet.
  final bool flowing;

  /// Where the page hears of a change made from either half. Null when nothing else is
  /// listening: this half then reads its own month again.
  final AttendanceChanges? changes;

  /// Where every month this half reads is left for the half behind it, which needs the
  /// same grid for the people and the scores of its days (decision D100). This half
  /// always reads for itself: what it shows is what the server said when it asked.
  final CompanyMonthCache? cache;

  /// What "now" is before the server has said, so a test can pin the month the page
  /// opens on. Production code leaves it null.
  final DateTime Function()? clock;

  /// Where this half says what it has on screen when the page's export button is
  /// pressed (slice S6): the day, its month, and the people of the list after its chip
  /// and its search.
  final ExportSceneSource? exportScene;

  @override
  State<AdminDayView> createState() => _AdminDayViewState();
}

class _AdminDayViewState extends State<AdminDayView>
    with WidgetsBindingObserver {
  /// The oldest month the picker reaches. The old pickers stopped at the same
  /// place, and nothing is older than the system.
  static final DateTime _earliest = DateTime(2023);

  late DateTime _month;

  /// The person moved to a month other than the current one. Until they do, the month
  /// is the one the server calls current, and it moves with the server's business
  /// day: an app left open over the end of a month opens the new month when it is
  /// read again.
  bool _monthChosen = false;
  CompanyMonth? _data;
  String? _error;
  bool _loadedOnce = false;

  /// Only the latest request may paint: two quick taps on the month move two months
  /// even though neither answer has landed yet.
  int _ticket = 0;

  /// The day on screen. Until the person chooses one it is the day the page picks
  /// (today, or the latest day of a past month that has anything on it), and a read
  /// again may move it.
  DateTime? _date;
  bool _dateChosen = false;

  DayFilter _filter = DayFilter.all;

  /// The person tapped last. It is only remembered: the column shows this person
  /// when the list has them, and the first line of the list when it does not, so that
  /// it is always about a person who can be seen. It survives a change of day, which
  /// is how one person is followed from day to day.
  int? _pickedId;

  /// Whether the page was showing this tab the last time it was asked, and whether
  /// something happened while it was not that calls for a new reading.
  bool _shown = true;
  bool _stale = false;

  /// Bumped when a month has been read, for a sheet that is open to follow it.
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.changes?.addListener(_onChanged);
    widget.exportScene?.attach(_exportScene);
    final now = dateOnly(_now());
    _month = DateTime(now.year, now.month);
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

  /// What the list has on screen, for the export (slice S6): the day and its month,
  /// the workbook of the day first, and the people the chip and the search leave. A
  /// day not read yet offers the month alone.
  ExportScene _exportScene() {
    final data = _data;
    final date = _date;
    final roster = data == null || date == null
        ? null
        : DayRoster.of(data, date);
    // The chip that has nobody on this day stands for everybody, as in [build].
    final kept = roster?.chips.any((chip) => chip.filter == _filter) ?? false;
    final filter = kept ? _filter : DayFilter.all;
    final shown = roster?.visible(filter, widget.query) ?? const <PersonDay>[];
    final everyone = roster?.people ?? const <PersonDay>[];
    return ExportScene(
      reports: roster == null
          ? const [ExportReport.month]
          : const [ExportReport.day, ExportReport.month],
      month: _month,
      day: roster?.date,
      shown: [for (final day in shown) day.employeeId],
      everyone: everyone.length,
      narrowed: shown.length < everyone.length,
      withRow: {
        for (final day in everyone)
          if (day.facts.hasRow) day.employeeId,
      },
    );
  }

  /// The app came back from the background: read the month again, as coming back to
  /// the tab does. An app left open overnight would otherwise go on calling
  /// yesterday "today".
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshWhenShown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasShown = _shown;
    _shown = TickerMode.valuesOf(context).enabled;
    // A tab that was behind another comes back after the person has been elsewhere,
    // on the attendance tab for one. A list of today that does not show the check
    // somebody just made is the opposite of what it is for.
    if (_shown && !wasShown) _refreshWhenShown();
  }

  @override
  void didUpdateWidget(AdminDayView old) {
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
  void _onChanged() => _refreshWhenShown();

  /// A day was changed from here: this half and the other read again. With a page that
  /// holds the news the page says it to both; without one this half reads alone.
  void _changed() {
    final changes = widget.changes;
    if (changes != null) {
      changes.changed();
    } else {
      _load(silent: true);
    }
  }

  /// What the buttons under a person's day need to know, and what to do afterwards.
  DayActions _actionsFor(PersonDay day) => DayActions(
    employeeId: day.employeeId,
    name: day.name,
    onChanged: _changed,
    clock: widget.clock,
  );

  // ------------------------------------------------------------------- loading

  /// Read a month: [month] when it is given, else the one on screen. A [silent] read
  /// is a refresh: it shows no spinner, keeps what is on screen while it runs and,
  /// if it fails, leaves it there.
  ///
  /// "Today" is the server's business day, and the month the page opens on is the
  /// one that day is in. The phone's date can be a day off from it: between midnight
  /// and the day boundary (04:00) the server still counts the day before, and a phone
  /// whose clock is a little fast says the same thing for longer. So when nobody has
  /// chosen a day or a month and the answer says today is in another month, the page
  /// reads that month instead ([followed] stops it doing so twice).
  Future<void> _load({
    bool silent = false,
    DateTime? month,
    bool followed = false,
  }) async {
    final ticket = ++_ticket;
    final target = month ?? _month;
    if (!silent) setState(() => _error = null);

    try {
      final data = await Api.reports.companyMonth(month: target);
      if (!mounted || ticket != _ticket) return;
      // Left for the violations, which read the same grid.
      widget.cache?.put(data);

      if (!followed && !_monthChosen && !_dateChosen) {
        final home = DateTime(data.today.year, data.today.month);
        if (home != target) {
          return _load(silent: silent, month: home, followed: true);
        }
      }

      setState(() {
        _month = target;
        _data = data;
        _error = null;
        _loadedOnce = true;
        final chosen = _date;
        // What the person chose stays chosen, if it is still in the month. What the
        // page chose for them is chosen again, on the new data: somebody who comes
        // back after midnight finds the new day open.
        if (!_dateChosen ||
            chosen == null ||
            chosen.year != target.year ||
            chosen.month != target.month) {
          _date = _defaultDay(data);
          _dateChosen = false;
        }
      });
      _revision.value++;
    } on ApiException catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loadedOnce = true;
        // A refresh that failed has nothing to say: the month on screen is still
        // right as far as anybody knows.
        if (!silent || _data == null) _error = error.message;
      });
    } catch (error, stack) {
      // An answer this code could not read. Reported, so that it is not lost, and
      // shown as a failed load: a spinner that never ends is the worse outcome.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'admin day list',
        ),
      );
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loadedOnce = true;
        if (!silent || _data == null) _error = _unreadable;
      });
    }
  }

  /// What a month that arrived in a shape this code cannot read says.
  static const _unreadable = 'Không đọc được dữ liệu từ máy chủ.';

  /// The day a month opens on: today when the month is the current one, otherwise
  /// the latest day that has anything on it for anybody, and failing that the last
  /// day of the month.
  DateTime _defaultDay(CompanyMonth data) {
    final today = dateOnly(data.today);
    if (today.year == data.month.year && today.month == data.month.month) {
      return today;
    }
    DateTime? latest;
    for (final person in data.people) {
      for (final cell in person.cells) {
        if (cell.hasRow && (latest == null || cell.date.isAfter(latest))) {
          latest = cell.date;
        }
      }
    }
    return latest ?? DateTime(data.month.year, data.month.month + 1, 0);
  }

  // ------------------------------------------------------------------- actions

  DateTime get _currentMonth {
    final today = dateOnly(_data?.today ?? _now());
    return DateTime(today.year, today.month);
  }

  void _setMonth(DateTime month) {
    final next = DateTime(month.year, month.month);
    if (next == _month) return;
    setState(() {
      _month = next;
      // A past month is the person's choice and stays; coming back to the current
      // one hands the choice back to the server's day.
      _monthChosen = next != _currentMonth;
      // The old month's days are not this month's, whatever they were doing.
      _data = null;
      _date = null;
      _dateChosen = false;
      _filter = DayFilter.all;
    });
    _load();
  }

  Future<void> _chooseMonth() async {
    final picked = await showMonthPicker(
      context,
      current: _month,
      earliest: _earliest,
      latest: _currentMonth,
    );
    if (picked != null && mounted) _setMonth(picked);
  }

  void _chooseDay(DateTime day) {
    setState(() {
      _date = day;
      _dateChosen = true;
    });
  }

  /// A chip's height: the filter button's, and the month button's touch beside it.
  static double _filterHeight(BuildContext context) =>
      AppLayout.of(context).isTablet
      ? AzFilterChip.tabletHeight
      : AzFilterChip.phoneHeight;

  /// The kinds the day can be filtered by, each with how many people it leaves: a
  /// sheet on a phone, a dialog on a tablet. Only the kinds that have somebody on
  /// this day are offered, as the chips were, and "Tất cả" always.
  Future<void> _chooseFilter(DayRoster roster, DayFilter current) async {
    const title = 'Lọc theo loại';
    Widget choices(BuildContext context) => _FilterChoices(
      chips: roster.chips,
      selected: current,
      onPick: (filter) => Navigator.of(context).pop(filter),
    );
    final picked = await showAzSheetOrDialog<DayFilter>(
      context: context,
      dialogWidth: 360,
      sheet: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(title, style: AppType.detailTitle),
          choices(context),
        ],
      ),
      dialog: (context) => AzDialogFrame(title: title, body: choices(context)),
    );
    if (picked != null && mounted) setState(() => _filter = picked);
  }

  void _openPerson(PersonDay day, PaneInfo pane) {
    setState(() => _pickedId = day.employeeId);
    if (pane.twoPane) return;
    final id = day.employeeId;
    final date = day.facts.date;
    // The sheet follows the month as it is read again: a time typed in or leave written
    // from it shows at once, and the person's day is the one the month now says.
    showAzSheet<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: _revision,
        builder: (context, _) {
          final data = _data;
          final now = data == null
              ? null
              : DayRoster.of(data, date).people
                    .where((person) => person.employeeId == id)
                    .firstOrNull;
          final shown = now ?? day;
          return DayDetailLoader(
            facts: shown.facts,
            scope: EmployeeScope.of(id),
            person: DayPerson(name: shown.name, group: shown.group),
            framed: false,
            readToken: data,
            actions: _actionsFor(shown),
          );
        },
      ),
    );
  }

  // --------------------------------------------------------------------- views

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final date = _date;
    final roster = data == null || date == null
        ? null
        : DayRoster.of(data, date);

    // A chip that has nobody on this day is not there, so the filter falls back to
    // everybody; it is remembered, and comes back on a day that has people for it.
    final filter =
        roster != null && roster.chips.any((chip) => chip.filter == _filter)
        ? _filter
        : DayFilter.all;
    final shown = roster?.visible(filter, widget.query) ?? const <PersonDay>[];
    final picked = shown.isEmpty
        ? null
        : shown.firstWhere(
            (day) => day.employeeId == _pickedId,
            orElse: () => shown.first,
          );

    return HistoryColumns(
      flowing: widget.flowing,
      masterScroll: widget.masterScroll,
      detailScroll: widget.detailScroll,
      onRefresh: () => _load(silent: true),
      controls: (context, pane) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The month, and on its right the filter (2026-12-08: one button in place
          // of the row of chips under the strip, which ran off a phone's screen).
          // The month's label stands where the boards draw it; beside the filter
          // it takes a touch as tall as the filter button, the label centred. While
          // there is no strip under it (the month is loading, or could not be read)
          // there is no filter either, and the button keeps to its label.
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pane.edge),
            child: Row(
              children: [
                AzMonthButton(
                  label: 'Tháng ${_month.month}/${_month.year}',
                  onPressed: _chooseMonth,
                  minHeight: roster == null ? 0 : _filterHeight(context),
                ),
                if (roster != null) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AzFilterButton(
                        label: filter == DayFilter.all ? null : filter.label,
                        count: filter == DayFilter.all
                            ? null
                            : roster.countOf(filter),
                        // A day with nobody on it has nothing to filter.
                        onPressed: roster.people.isEmpty
                            ? null
                            : () => _chooseFilter(roster, filter),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (data != null && date != null) ...[
            const SizedBox(height: 12),
            DayStrip(
              month: _month,
              today: data.today,
              selected: date,
              onSelect: _chooseDay,
              edge: pane.edge,
            ),
          ],
        ],
      ),
      list: (context, pane) {
        if (data == null || roster == null) {
          final error = _error;
          return error != null
              ? HistoryFailed(message: error, onRetry: _load)
              : const HistoryWaiting();
        }
        if (roster.people.isEmpty) {
          return HistoryEmpty(roster.dayOff ? 'Ngày nghỉ' : 'Không có dữ liệu');
        }
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: pane.edge),
          child: _DayTable(
            roster: roster,
            hours: roster.hoursText(data, shown),
            shown: shown,
            selectedId: pane.twoPane ? picked?.employeeId : null,
            searching: widget.query.trim().isNotEmpty,
            onTap: (day) => _openPerson(day, pane),
          ),
        );
      },
      detail: picked == null
          ? null
          : DayDetailLoader(
              facts: picked.facts,
              scope: EmployeeScope.of(picked.employeeId),
              person: DayPerson(name: picked.name, group: picked.group),
              // Every read of the month reads the checks again, so that a message
              // about a failed read does not outlive the read that has worked.
              readToken: data,
              active: widget.active,
              actions: _actionsFor(picked),
            ),
    );
  }
}

/// The white card of the day: its date and the hours, the heads of the three columns,
/// and a line for each person.
class _DayTable extends StatelessWidget {
  const _DayTable({
    required this.roster,
    required this.hours,
    required this.shown,
    required this.selectedId,
    required this.searching,
    required this.onTap,
  });

  final DayRoster roster;

  /// "08:00 - 17:30", or null when the people on the list do not share hours.
  final String? hours;
  final List<PersonDay> shown;
  final int? selectedId;

  /// Nobody was found by what was typed, as against the day having nobody.
  final bool searching;
  final ValueChanged<PersonDay> onTap;

  @override
  Widget build(BuildContext context) {
    // The time columns grow with the text size, as the text in them does.
    final column = MediaQuery.textScalerOf(context).scale(48);
    // A day somebody worked in shifts has a column for the afternoon's arrival,
    // between the arrival and the departure: "Vào", "Chiều", "Ra" (the workbook's
    // "Vào ca chiều", in the room a column of 48 has).
    final shifts = roster.withShifts;

    return AzCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppPalette.surface3,
              border: Border(bottom: BorderSide(color: AppPalette.line)),
            ),
            // A Wrap and not a Row: with a large text size the hours no longer fit
            // beside the date, and they drop to a line of their own instead of
            // running off the card.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 2,
              children: [
                Text(
                  shortDayTitle(roster.date),
                  style: AppType.bodyStrong.copyWith(fontSize: 13),
                ),
                if (hours != null)
                  Text(
                    'Giờ làm $hours',
                    style: AppType.body.copyWith(
                      fontSize: 13,
                      color: AppPalette.ink3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(child: Text('Nhân viên', style: _head)),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: column,
                    child: Text(
                      'Vào',
                      textAlign: TextAlign.right,
                      style: _head,
                    ),
                  ),
                  if (shifts) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: column,
                      child: Text(
                        'Chiều',
                        textAlign: TextAlign.right,
                        style: _head,
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  SizedBox(
                    width: column,
                    child: Text('Ra', textAlign: TextAlign.right, style: _head),
                  ),
                ],
              ),
            ),
          ),
          if (shown.isEmpty)
            HistoryEmpty(
              searching ? 'Không tìm thấy nhân viên nào' : 'Không có ai',
            )
          else
            for (var i = 0; i < shown.length; i++)
              _PersonLine(
                day: shown[i],
                first: i == 0,
                selected: shown[i].employeeId == selectedId,
                column: column,
                shifts: shifts,
                onTap: () => onTap(shown[i]),
              ),
        ],
      ),
    );
  }

  /// "Nhân viên", "Vào", "Ra": 12/16, weight 500, in the lighter grey.
  static final TextStyle _head = AppType.caption.copyWith(
    fontWeight: FontWeight.w500,
  );
}

/// One person of the day: the name and group on the left, the arrival and the
/// departure on the right.
///
/// The boards give a line 56 at least, 14 on each side and 8 above and below, a name
/// at 14 in weight 600 and a group at 12 under it, two columns 48 wide set 12 apart
/// and the times at 14 in weight 600, digits aligned.
class _PersonLine extends StatelessWidget {
  const _PersonLine({
    required this.day,
    required this.first,
    required this.selected,
    required this.column,
    required this.onTap,
    this.shifts = false,
  });

  final PersonDay day;
  final bool first;
  final bool selected;

  /// The width of the arrival column and of the departure column.
  final double column;
  final VoidCallback onTap;

  /// The list has the afternoon's column ([DayRoster.withShifts]).
  final bool shifts;

  static final TextStyle _time = AppType.timeRow;

  @override
  Widget build(BuildContext context) {
    final facts = day.facts;
    final group = day.groupLine;

    return Semantics(
      button: true,
      selected: selected,
      label: day.readOut,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? AppPalette.accentTint : AppPalette.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A name is not cut short: it is what the line is about.
                      Text(day.name, style: AppType.bodyStrong),
                      if (group != null) Text(group, style: AppType.caption),
                      // Where the day's phone checks were made, and what may
                      // have been faked, in the words of the day's panel. The
                      // times on the right keep their place.
                      if (facts.hasPlaceMark || facts.isSuspect)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (facts.isOutside)
                                const AzTag(
                                  'Ngoài phạm vi',
                                  tone: AzTagTone.red,
                                  compact: true,
                                ),
                              if (facts.isNoLocation)
                                const AzTag(
                                  'Không có vị trí',
                                  tone: AzTagTone.red,
                                  compact: true,
                                ),
                              for (final chip in facts.suspectChips)
                                AzTag(
                                  chip.label,
                                  tone: AzTagTone.yellow,
                                  compact: true,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (day.statusText != null)
                  // Nothing was recorded and the server has a word for the day:
                  // "Vắng", or "Nghỉ phép" when somebody has excused it. It takes
                  // the place of every time column.
                  SizedBox(
                    width: shifts ? column * 3 + 24 : column * 2 + 12,
                    child: Text(
                      day.statusText!,
                      textAlign: TextAlign.right,
                      style: _time.copyWith(
                        color: facts.isExcused
                            ? AppPalette.leaveInk
                            : AppPalette.danger,
                      ),
                    ),
                  )
                else if (facts.hasShifts) ...[
                  // A day of shifts: each shift's line, the web page's tile in
                  // columns, then the departure.
                  for (final index in const [0, 1]) ...[
                    if (index > 0) const SizedBox(width: 12),
                    _shiftColumn(index),
                  ],
                  const SizedBox(width: 12),
                  _TimeColumn(
                    width: column,
                    text: day.departureText,
                    nextDay: facts.departure?.nextDay ?? false,
                    colour: _colour(
                      late: facts.flaggedEarly || facts.flaggedMissing,
                    ),
                  ),
                ] else ...[
                  _TimeColumn(
                    width: column,
                    text: day.arrivalText,
                    nextDay: facts.arrival?.nextDay ?? false,
                    colour: _colour(late: facts.flaggedLate),
                  ),
                  // A day without shifts on a list that has the afternoon's
                  // column leaves it empty, as the workbook does.
                  if (shifts) ...[
                    const SizedBox(width: 12),
                    SizedBox(width: column),
                  ],
                  const SizedBox(width: 12),
                  _TimeColumn(
                    width: column,
                    text: day.departureText,
                    nextDay: facts.departure?.nextDay ?? false,
                    colour: _colour(
                      late: facts.flaggedEarly || facts.flaggedMissing,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Amber for the time that made the day late, early or short; green when the day
  /// was excused, as the calendar's tile is; plain otherwise.
  Color _colour({required bool late}) {
    if (late) return AppPalette.warn;
    if (day.facts.isExcused) return AppPalette.leaveInk;
    return AppPalette.ink;
  }

  /// The column of the shift at [index] on a day of shifts: its arrival, amber when
  /// the shift was started late; "Vắng" in red for a shift not worked; "?" in amber for
  /// one worked without its arrival check; "-" when there is nothing to say; empty for
  /// what a day still open has not come to yet.
  Widget _shiftColumn(int index) {
    final line = day.shiftLine(index);
    final colour = line == null || !line.strong
        ? _colour(late: false)
        : (line.kind == ShiftLineKind.absent
              ? AppPalette.danger
              : AppPalette.warn);
    return _TimeColumn(
      width: column,
      text: line?.text,
      nextDay: line?.nextDay ?? false,
      colour: colour,
    );
  }
}

/// A time of the day in its column, flush right, with the small "+1" the page puts
/// at the top right of one that fell on the next calendar day. Nothing at all when
/// there is no time: an unknown time is left empty and never filled in (3.2.2).
///
/// The "+1" hangs outside the column, to the right of the last digit, and takes no
/// room: the time is the size of every other time on the list, and the times of a
/// column stop at the same edge whether or not one of them has it. (The first
/// version made the whole "03:58+1" smaller to fit the 48, and the time with it.)
/// It hangs into the 14 that the line keeps clear on its right, and is made no larger
/// than that room holds at a large text size, where the card would cut it off.
class _TimeColumn extends StatelessWidget {
  const _TimeColumn({
    required this.width,
    required this.text,
    required this.nextDay,
    required this.colour,
  });

  final double width;
  final String? text;
  final bool nextDay;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final style = _PersonLine._time.copyWith(color: colour);
    return SizedBox(
      width: width,
      child: text == null
          ? null
          : Align(
              alignment: Alignment.centerRight,
              // Made smaller only where the column is too narrow for the time by
              // itself, which it is not at any text size the app allows.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: AzClock(
                  text!,
                  nextDay: nextDay,
                  style: style,
                  hang: true,
                  // The padding of a line (`_PersonLine`) on the side of the card.
                  room: 14,
                ),
              ),
            ),
    );
  }
}

/// The rows of the filter's sheet or dialog: each kind with how many people it
/// leaves, the one in force marked. A tap chooses it and closes.
///
/// The rows are the staff form's list of choices (`_ChoiceRow` in `staff_form.dart`)
/// with the count added on the right, in the chip's grey, so the two lists of
/// choices in the app read the same.
class _FilterChoices extends StatelessWidget {
  const _FilterChoices({
    required this.chips,
    required this.selected,
    required this.onPick,
  });

  final List<DayChipSpec> chips;
  final DayFilter selected;
  final ValueChanged<DayFilter> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, chip) in chips.indexed)
          _FilterRow(
            label: chip.label,
            count: chip.count,
            first: index == 0,
            chosen: chip.filter == selected,
            onTap: () => onPick(chip.filter),
          ),
      ],
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.label,
    required this.count,
    required this.first,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool first;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      label: '$label, $count người',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: chosen ? AppPalette.accentTint : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: chosen ? AppType.bodyStrong : AppType.field,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '$count',
                  style: AppType.chipCount.copyWith(
                    color: chosen ? AppPalette.accentInk : AppPalette.ink4,
                  ),
                ),
                const SizedBox(width: 12),
                // The tick's room is kept on every row, so the counts stand in
                // one column whichever row is chosen.
                SizedBox(
                  width: 20,
                  child: chosen
                      ? const AzIcon(
                          AzIcons.checkCircle,
                          size: 20,
                          color: AppPalette.accent,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
