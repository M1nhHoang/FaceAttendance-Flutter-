import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'day_detail.dart';
import 'day_facts.dart';
import 'employee_month.dart';
import 'employee_violations.dart';
import 'history_export.dart';
import 'history_export_form.dart';
import 'history_states.dart';
import 'month_calendar.dart';

/// The Lịch sử tab of an ordinary employee: their own month as a calendar
/// (boards 7 and 13).
///
/// The page shows the three numbers the server counts for the month, a tile for
/// every day it has a row for, and what the chosen day contains. Nothing on it is
/// worked out here: the colour of a tile, the words on it and the numbers above
/// the calendar are all readings of rows the server judged (`day_facts.dart`).
///
/// Three arrangements, chosen by the window and never by a setting:
///
/// * A phone: the calendar, then the chosen day under it, in one scrolling column.
/// * A tablet held upright: the same, with the day's two time tiles side by side.
/// * A tablet held sideways, where there is room: the calendar on the left and the
///   day on the right, each scrolling on its own.
///
/// "Vi phạm" is the other half of the switch at the top: the days of the same month
/// that the server counts as violations (`EmployeeViolations`). It is drawn from the
/// month this page already holds, so the two halves cannot disagree and switching
/// between them asks the server for nothing.
///
/// The button at the right of the header mails the month as a workbook, its grid or its
/// violations, to the person's own address (slice S6, `history_export_form.dart`).
class EmployeeHistoryPage extends StatefulWidget {
  const EmployeeHistoryPage({super.key, this.clock});

  /// What "now" is, so a test can pin the date the calendar calls today.
  /// Production code leaves it null.
  @visibleForTesting
  final DateTime Function()? clock;

  @override
  State<EmployeeHistoryPage> createState() => _EmployeeHistoryPageState();
}

class _EmployeeHistoryPageState extends State<EmployeeHistoryPage>
    with WidgetsBindingObserver {
  /// The oldest month the arrow goes back to. The old pickers stopped at the same
  /// place, and no row can be older than the system.
  static final DateTime _earliest = DateTime(2023);

  /// Dark icons on the page's light background, whatever page set the style last.
  static const SystemUiOverlayStyle _statusBar = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  /// Today, as the server counts it: the business day, which is the day before
  /// until the policy's day boundary (04:00 by default) has passed. The phone's own
  /// clock is only what the page uses until the first answer comes, and when an
  /// answer does not say.
  late DateTime _today;

  /// The first day of the month on screen.
  late DateTime _month;

  /// The person stepped to a month other than the current one. Until they do, the
  /// month is the one the server's today is in, and it moves with it: an app left
  /// open over the end of a month opens the new month when it reads again.
  bool _monthChosen = false;

  /// The month, once it has arrived. Null while it loads and after a failure; the
  /// two are told apart by [_error].
  EmployeeMonth? _data;
  String? _error;
  bool _loadedOnce = false;

  /// Only the latest request may paint. Each load takes a number, and a response
  /// with an older one is dropped: two quick taps on the arrow move two months
  /// even though neither answer has landed yet.
  int _loadTicket = 0;

  DateTime? _selected;

  /// The person tapped a day of this month. Until they do, the panel is on the day
  /// the page chose for them (the latest with a row), and a refresh may move it:
  /// somebody who checks in and comes back to this tab should find today open,
  /// not the day it happened to be on before they had one.
  bool _picked = false;
  List<TimeCheck>? _checks;
  bool _checksLoading = false;
  String? _checksError;
  int _checksTicket = 0;

  /// The tile that was tapped has the panel under it on a phone, and the panel can
  /// be off the bottom of a short window. Once the checks arrive and the panel has
  /// grown, it is scrolled into view again. That is owed once, to the tap that asked
  /// for it: changing the month, coming back to the tab and "Thử lại" read the
  /// checks again too, and must not scroll the person away from where they are.
  bool _revealOnArrival = false;
  final GlobalKey _detailKey = GlobalKey(debugLabel: 'day detail');

  int _tab = 0;
  bool _violationsOpened = false;

  /// The two scrolling areas of the calendar half: the calendar's, and the day's
  /// beside it on a tablet held sideways. The header above them is pinned, and what
  /// scrolls under it is cut off at its lower edge; the controllers say whether
  /// that is happening, so the header can draw its line only then. They are read,
  /// not listened for in a state of their own, so that a scrolling area that has
  /// gone (the day's, when the window narrows to one column) cannot leave a line
  /// behind.
  final ScrollController _masterScroll = ScrollController();
  final ScrollController _detailScroll = ScrollController();

  /// The same two areas of the violations half.
  final ScrollController _violationsScroll = ScrollController();
  final ScrollController _violationDetailScroll = ScrollController();

  /// Whether the shell was showing this tab the last time it was asked. The shell
  /// keeps every tab alive and switches off the animations of the others, which is
  /// the one signal a kept tab gets when it comes back into view.
  bool _shown = true;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _today = dateOnly(_now());
    _month = DateTime(_today.year, _today.month);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _masterScroll.dispose();
    _detailScroll.dispose();
    _violationsScroll.dispose();
    _violationDetailScroll.dispose();
    super.dispose();
  }

  /// The app came back from the background while this tab is the one showing: read
  /// the month again, the way coming back to the tab does (D28). An app left open
  /// overnight would otherwise go on calling yesterday "today", and a check made
  /// meanwhile would not be there. A tab behind another waits until it is shown
  /// again, which reads it then.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shown && _loadedOnce) {
      _load(silent: true);
    }
  }

  /// The half on screen has been scrolled, so its content passes under the header.
  bool get _scrolledUnder => [
    if (_tab == 0) ...[
      _masterScroll,
      _detailScroll,
    ] else ...[
      _violationsScroll,
      _violationDetailScroll,
    ],
  ].any((c) => c.hasClients && c.offset > 0.5);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    // A tab that was behind another comes back after the person has been on the
    // attendance tab. They may have checked in since, and a history that does not
    // show the check they just made is the opposite of what it is for.
    if (shown && !_shown && _loadedOnce) _load(silent: true);
    _shown = shown;
  }

  // ------------------------------------------------------------------- loading

  /// Load a month: [month] when it is given, else the one on screen. A [silent] load
  /// is a refresh: it shows no spinner, keeps what is on screen while it runs and, if
  /// it fails, leaves it there.
  ///
  /// The server's business day decides what is today, and so which month opens. The
  /// phone's date can be a day off from it (between midnight and the day boundary the
  /// server still counts the day before, and a phone with a fast clock says the same
  /// for longer), so when nobody has stepped to another month or tapped a day and the
  /// answer says today is in a different month, the page reads that month instead
  /// ([followed] stops it doing so twice).
  Future<void> _load({
    bool silent = false,
    DateTime? month,
    bool followed = false,
  }) async {
    final ticket = ++_loadTicket;
    final target = month ?? _month;
    if (!silent) setState(() => _error = null);

    try {
      final data = await EmployeeMonth.load(target);
      if (!mounted || ticket != _loadTicket) return;
      final today = data.serverToday ?? dateOnly(_now());

      if (!followed && !_monthChosen && !_picked) {
        final home = DateTime(today.year, today.month);
        if (home != target) {
          return _load(silent: silent, month: home, followed: true);
        }
      }

      var keepSelection = false;
      setState(() {
        _today = today;
        _month = target;
        _data = data;
        _error = null;
        _loadedOnce = true;
        final chosen = _selected;
        // What the person picked stays picked, if there is still something in
        // it. What the page picked for them is picked again, on the new data.
        keepSelection =
            _picked &&
            chosen != null &&
            data.factsFor(chosen, _today).isOpenable;
        if (!keepSelection) {
          final next = data.defaultSelection(_today);
          // The same day again is not a new one: its checks stay on screen while
          // they are read again.
          keepSelection = next != null && next == chosen;
          _selected = next;
          _picked = false;
          if (!keepSelection) {
            _checks = null;
            _checksError = null;
          }
        }
      });
      _loadChecks(keepOld: keepSelection);
    } on ApiException catch (error) {
      if (!mounted || ticket != _loadTicket) return;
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
          library: 'employee history page',
        ),
      );
      if (!mounted || ticket != _loadTicket) return;
      setState(() {
        _loadedOnce = true;
        if (!silent || _data == null) _error = _unreadable;
      });
    }
  }

  /// What a month that arrived in a shape this code cannot read says.
  static const _unreadable = 'Không đọc được dữ liệu từ máy chủ.';

  /// The checks of the chosen day, for the photographs and the places. A day with
  /// none to fetch (an absence, today before the first check) has an empty list at
  /// once.
  Future<void> _loadChecks({bool keepOld = false}) async {
    final day = _selected;
    final data = _data;
    if (day == null || data == null) return;

    final ticket = ++_checksTicket;
    if (!data.factsFor(day, _today).hasChecks) {
      // Nothing to wait for, so nothing is owed a scroll afterwards.
      _revealOnArrival = false;
      setState(() {
        _checks = const [];
        _checksLoading = false;
        _checksError = null;
      });
      return;
    }

    setState(() {
      if (!keepOld) _checks = null;
      _checksLoading = _checks == null;
      _checksError = null;
    });
    try {
      final summary = await Api.attendance.checks(
        scope: EmployeeScope.me,
        workDate: day,
      );
      if (!mounted || ticket != _checksTicket) return;
      setState(() {
        _checks = summary.checks;
        _checksLoading = false;
      });
      if (_revealOnArrival) {
        _revealOnArrival = false;
        _revealDetail();
      }
    } on ApiException catch (error) {
      if (!mounted || ticket != _checksTicket) return;
      _revealOnArrival = false;
      setState(() {
        _checksLoading = false;
        // Checks already on screen from before a refresh are better than a
        // message in their place.
        if (_checks == null) _checksError = error.message;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'employee history page',
        ),
      );
      if (!mounted || ticket != _checksTicket) return;
      _revealOnArrival = false;
      setState(() {
        _checksLoading = false;
        if (_checks == null) _checksError = _unreadable;
      });
    }
  }

  // ------------------------------------------------------------------- actions

  bool get _canGoBack => _month.isAfter(_earliest);
  bool get _canGoForward =>
      _month.isBefore(DateTime(_today.year, _today.month));

  void _stepMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      // A past month is the person's choice and stays; coming back to the current
      // one hands the choice back to the server's day.
      _monthChosen = _month != DateTime(_today.year, _today.month);
      // The old month's days are not this month's, whatever they were doing.
      _data = null;
      _selected = null;
      _picked = false;
      _checks = null;
      _checksError = null;
      _checksTicket++;
      // A tap on a day of the old month no longer owes the page a scroll.
      _revealOnArrival = false;
    });
    _load();
  }

  void _select(DateTime day) {
    if (_selected == day) {
      // Tapping the day the page opened on is still a choice.
      _picked = true;
      return;
    }
    setState(() {
      _selected = day;
      _picked = true;
      _checks = null;
      _checksError = null;
      _revealOnArrival = true;
    });
    _loadChecks();
    _revealDetail();
  }

  /// Scroll the panel into view when it sits under the calendar and the window is
  /// too short to show both. It moves no further than it has to, and does nothing
  /// when the panel is beside the calendar (it is not in the scrolling column
  /// then, so it has no key to find).
  ///
  /// A panel that is taller than the room under the header (three checks on a
  /// phone held sideways) cannot be shown whole. It is shown from its top then: its
  /// date says which day it is, and the rest is a scroll away. Aligned at its
  /// bottom, as a panel that fits is, it would have the date and the first check
  /// above the header.
  void _revealDetail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _detailKey.currentContext;
      if (!mounted || target == null) return;
      final box = target.findRenderObject();
      final room = Scrollable.maybeOf(target)?.position.viewportDimension;
      final tooTall =
          box is RenderBox &&
          box.hasSize &&
          room != null &&
          box.size.height > room;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: 0,
        alignmentPolicy: tooTall
            ? ScrollPositionAlignmentPolicy.explicit
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  void _setTab(int index) {
    setState(() {
      _tab = index;
      // The old violations list fetches when it is built, so it is built the first
      // time it is asked for and kept after that.
      if (index == 1) _violationsOpened = true;
    });
  }

  /// Opens the export (slice S6) for the month on screen: its grid from the calendar,
  /// its violations first from the other half. The server mails an employee their own
  /// record at their own address and nothing else, so there is nobody to choose.
  void _export() {
    showHistoryExport(
      context,
      ExportScene(
        reports: _tab == 1
            ? const [ExportReport.violations, ExportReport.month]
            : const [ExportReport.month],
        month: _month,
      ),
    );
  }

  // --------------------------------------------------------------------- views

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    final roomy = layout.hasRoomForTwoPanes;
    final gutter = layout.gutter;

    final switcher = AzSegmented(
      labels: const ['Lịch sử', 'Vi phạm'],
      selected: _tab,
      onChanged: _setTab,
    );

    final page = SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The header stays where it is while the calendar scrolls, and what
          // passes under it is cut off at its lower edge: half a month bar with
          // no line between it and the header looks like a drawing fault. So the
          // header draws a hairline there once something is under it (decision
          // D30). The line is painted over the header and takes no room.
          ListenableBuilder(
            listenable: Listenable.merge([
              _masterScroll,
              _detailScroll,
              _violationsScroll,
              _violationDetailScroll,
            ]),
            builder: (context, header) => DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _scrolledUnder
                        ? AppPalette.line
                        : Colors.transparent,
                  ),
                ),
              ),
              child: header,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The boards put the switch beside the title on a tablet, which
                // needs the width of a two-pane page. Where there is less (the HR
                // tablet held upright) it is a row of its own under the title, as
                // on a phone.
                AzPageHeader(
                  title: 'Lịch sử',
                  beside: roomy
                      ? [SizedBox(width: 280, child: switcher)]
                      : const [],
                  actions: [
                    // "Xuất Excel" written out on a tablet held sideways, the icon
                    // on a phone and upright (boards 7, 13 and 13 upright).
                    historyExportButton(
                      labelled: layout.usesRail && roomy,
                      onPressed: _export,
                    ),
                  ],
                ),
                if (!roomy)
                  Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                    child: switcher,
                  ),
                // The space between the switch and what is under it is the
                // header's, not padding of the scrolling area, so that the cut-off
                // falls 12 below the switch and not against it. A tablet with room
                // has the switch beside the title and no row for it to sit in.
                if (!roomy) const SizedBox(height: 12),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              sizing: StackFit.expand,
              children: [
                _calendarTab(layout),
                _violationsOpened
                    ? EmployeeViolations(
                        month: _month,
                        today: _today,
                        data: _data,
                        error: _error,
                        onPrevious: _canGoBack ? () => _stepMonth(-1) : null,
                        onNext: _canGoForward ? () => _stepMonth(1) : null,
                        onRetry: _load,
                        masterScroll: _violationsScroll,
                        detailScroll: _violationDetailScroll,
                        active: _tab == 1,
                      )
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );

    // Outside the safe area, because the engine reads the style from the middle of
    // the status bar itself. A page that does not set it takes whatever the last
    // page set (the face enrolment's light icons on this page's light background).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBar,
      child: page,
    );
  }

  Widget _calendarTab(AppLayout layout) {
    final scale = !layout.isTablet
        ? CalendarScale.phone
        : (layout.isLandscape ? CalendarScale.wide : CalendarScale.tall);

    // Inside the shell the bottom padding is the height of the bar laid over the
    // body, and out of it, the system's own. The scrolling area ends above it, so
    // that the last thing in it can be scrolled clear of the bar and a scroll to
    // reveal something aims at the edge a person can see.
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AzMasterDetail(
      // A tablet held upright has the day under the calendar, not beside it.
      allowTwoPanes: layout.isLandscape,
      // Board 13's panel. The calendar needs about 400 to hold seven columns of
      // times, so on a window that has less the panel gives way before it does.
      detailWidth: 420,
      minListWidth: 400,
      masterBuilder: (context, twoPane) => Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          controller: _masterScroll,
          // No top padding: the header ends with the 12 that used to be here.
          padding: twoPane
              ? EdgeInsets.zero
              : EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: _masterChildren(scale, twoPane),
          ),
        ),
      ),
      detailBuilder: (context) => Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          controller: _detailScroll,
          child: _selected == null || _data == null
              ? const SizedBox.shrink()
              : _detail(DayDetailStyle.panel),
        ),
      ),
    );
  }

  List<Widget> _masterChildren(CalendarScale scale, bool twoPane) {
    final data = _data;
    return [
      AzMonthBar(
        label: 'Tháng ${_month.month}/${_month.year}',
        onPrevious: _canGoBack ? () => _stepMonth(-1) : null,
        onNext: _canGoForward ? () => _stepMonth(1) : null,
      ),
      if (data == null)
        _error != null
            ? HistoryFailed(message: _error!, onRetry: _load)
            : const HistoryWaiting()
      else ...[
        AllowanceStats(
          sheet: data.sheet,
          violations: data.allowance.violations,
          gap: scale.statGap,
        ),
        MonthCalendar(
          days: data.days(_today),
          scale: scale,
          selected: _selected,
          onSelect: _select,
        ),
        if (!twoPane && _selected != null)
          KeyedSubtree(
            key: _detailKey,
            // The 12 below the panel are part of what is scrolled into view, so
            // that a panel brought up from under the bar ends clear of it and not
            // flush against it.
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _detail(
                scale == CalendarScale.phone
                    ? DayDetailStyle.phone
                    : DayDetailStyle.section,
              ),
            ),
          ),
      ],
    ];
  }

  Widget _detail(DayDetailStyle style) {
    return DayDetail(
      facts: _data!.factsFor(_selected!, _today),
      checks: _checks,
      loading: _checksLoading,
      error: _checksError,
      onRetry: _loadChecks,
      style: style,
    );
  }
}
