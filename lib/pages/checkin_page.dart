import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../api/api.dart';
import '../shell/app_shell.dart';
import '../widgets/az/az_live_clock.dart';
import '../widgets/widgets.dart';
import 'identification_page.dart';

/// The employee's own screen: who they are, and what today's record says.
///
/// Rebuilt around two facts of the v2 contract. First, a check has no direction,
/// so the paired Check-In / Check-Out buttons are gone -- there is one action and
/// the server decides at the end of the day which check was the arrival. Second,
/// today is never judged: `GET /checks` returns facts and no verdict, because the
/// day is not over. So nothing here says "late" or "left early"; that appears in
/// History once the day is closed.
class CheckinPage extends StatefulWidget {
  const CheckinPage({super.key});

  @override
  State<CheckinPage> createState() => _CheckinPageState();
}

class _CheckinPageState extends State<CheckinPage> {
  /// A time-shaped slot with nothing in it yet, and its short form. The design
  /// prints the absence rather than collapsing the row, so the card keeps its
  /// height from the first frame.
  static const String _noTime = '-- : -- : --';
  static const String _noValue = '--';

  /// The day target when no policy governs this person. Also the divisor's
  /// fallback: the server can legitimately send `min_worked_minutes: 0`, so the
  /// null and the zero are two different holes and both have to be plugged.
  static const int _fallbackTargetMinutes = 480;

  static const double _checkThumbSize = 32;

  /// One row of the check list: the thumbnail plus its symmetric padding.
  /// Nothing else in the row is taller -- an 18pt figure at 1.2 line height is
  /// 21.6, and the dense chips are shorter than that.
  static const double _checkRowHeight = _checkThumbSize + AppSpace.xs * 2;

  /// Everything in the card except the list: the clock block, the presence bar,
  /// the two day ends, the divider, the status line and the card's own padding.
  /// Measured at 338 on the tablet layout and rounded up, because the list is
  /// sized by subtracting this from the viewport -- so guessing high only costs
  /// a few pixels of list, while guessing low is the original defect back again.
  static const double _cardFixedHeight = 340;

  /// Never shrink the list below this, however short the screen. Under it the
  /// card is allowed to outgrow the viewport and the page scrolls, which is the
  /// right trade on a small handset: three visible checks beats a list too short
  /// to read.
  static const double _listMinHeight = _checkRowHeight * 3;

  /// The list takes whatever the card does not.
  ///
  /// It used to be a flat 350 on tablet, which is 8.75 rows and, more to the
  /// point, unrelated to the height actually available. On this tablet that made
  /// the card taller than its viewport, so the card's final row and rounded
  /// bottom edge were cut off exactly where the action button begins -- which
  /// read as the button being drawn over the list. Sizing it to 7 rows instead
  /// fixed the overlap but left the card 45pt short of the viewport, and the
  /// slack showed up as a gap above the button.
  ///
  /// Deriving it removes both failures at once, on any screen: the card ends up
  /// exactly as tall as the space it is given, so the only distance left between
  /// it and the button is the padding that is meant to be there. A row left half
  /// visible at the bottom is ordinary scroll affordance -- the defect was never
  /// a clipped row, it was a clipped card.
  static double _listHeightFor(double viewportHeight, {double extra = 0}) {
    final available =
        viewportHeight - AppSpace.xl * 2 - _cardFixedHeight - extra;
    return available < _listMinHeight ? _listMinHeight : available;
  }

  /// One more line of the rule under the status line: a person whose rule has shifts
  /// gets a line for each shift where everybody else gets one for the start. Measured
  /// with the rest of [_cardFixedHeight] and rounded up, for the same reason.
  static const double _ruleLineHeight = 18;

  /// What the card holds beyond [_cardFixedHeight] for the person's rule.
  double get _ruleExtra {
    final shifts = _day?.shifts;
    if (shifts == null || shifts.length < 2) return 0;
    return _ruleLineHeight * (shifts.length - 1);
  }

  /// Digits only -- Outfit carries no Vietnamese diacritics. The spaced
  /// separators are the design's, and are the shape [_noTime] stands in for.
  static final DateFormat _clockFormat = DateFormat('HH : mm : ss');
  static final DateFormat _timeFormat = DateFormat('HH:mm:ss');

  bool _isLocaleReady = false;

  Employee? _me;
  DaySummary? _day;
  bool _isLoading = true;
  String _errorMessage = '';

  final ScrollController _checkListController = ScrollController();

  @override
  void initState() {
    super.initState();

    // Only the long date needs this -- the clock and the check times are
    // pattern-only -- but a `DateFormat` asked for Vietnamese weekday names it
    // has not loaded throws, so nothing in the time block renders until it does.
    initializeDateFormatting('vi_VN').then((_) {
      if (!mounted) return;
      setState(() => _isLocaleReady = true);
    });

    _load();
  }

  @override
  void dispose() {
    _checkListController.dispose();
    super.dispose();
  }

  /// Identity and today's checks, in parallel.
  ///
  /// `/me` re-reads the account from the database, so a role change or a
  /// deactivation that happened while the app was closed is picked up here rather
  /// than being discovered later by a 403 on some other screen.
  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final results = await Future.wait([
        Api.auth.me(),
        Api.attendance.today(),
      ]);

      if (!mounted) return;
      setState(() {
        // Cast by position: the order of the `Future.wait` above is the only
        // thing that makes these hold, and getting it wrong throws at runtime.
        _me = results[0] as Employee;
        _day = results[1] as DaySummary;
        _isLoading = false;
      });

      // `/me` also refreshed the stored role, and the role decides how many tabs
      // the shell offers. Null-aware because this page is reachable as a plain
      // route too, with no shell above it.
      AppShellScope.of(context)?.onRoleChanged();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        // A 401 is already handled globally -- the API layer clears the session
        // and the app returns to the login screen -- so this only has to explain
        // the failures the user can act on.
        _errorMessage = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshDay() async {
    try {
      final day = await Api.attendance.today();
      if (!mounted) return;
      setState(() => _day = day);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    }
  }

  /// One action, no direction.
  Future<void> _onCheck() async {
    // Awaited, then refreshed: this is the only thing that puts a new check into
    // today's list, so a fire-and-forget push would leave the screen stale until
    // it was rebuilt from somewhere else.
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const IdentificationPage()),
    );
    await _refreshDay();
  }

  /// Minutes between the first and last check so far.
  ///
  /// A span, not a payable figure and not a verdict: the day is still running and
  /// a second check means the person stepped out, not that they finished.
  int get _minutesPresent => _day?.minutesSoFar ?? 0;

  int get _targetMinutes => _day?.minWorkedMinutes ?? _fallbackTargetMinutes;

  String get _presenceLabel => formatMinutes(_minutesPresent);

  double get _progress =>
      (_minutesPresent /
              (_targetMinutes == 0 ? _fallbackTargetMinutes : _targetMinutes))
          .clamp(0.0, 1.0);

  String _timeOnly(DateTime? moment) =>
      moment == null ? '--:--' : _timeFormat.format(moment);

  String _longDate(DateTime moment) => _isLocaleReady
      ? DateFormat('EEEE, dd/MM/yyyy', 'vi_VN').format(moment)
      : _noValue;

  static String _greeting(DateTime now) {
    final hour = now.hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  /// Dashes state an absence; they are not a reading, so they never take the ink
  /// a real figure does.
  static TextStyle _valueStyle(TextStyle base, bool present) =>
      present ? base : base.copyWith(color: AppColors.inkDisabled);

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;
    // The shell extends its body under the navigation bar, so the bottom inset
    // here is the bar's own height: what the action button has to clear.
    final insets = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The frosted header runs under the status bar, so its glyphs must be
      // dark. v1 got that from the background colour of a zero-height AppBar,
      // which silently overrode the SystemChrome call in its own initState;
      // both are gone and this is the single place that decides it now.
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: AzBackground(
          child: Column(
            children: [
              _header(isTablet, gutter, insets.top),
              Expanded(
                // The list is sized from this viewport, so the card ends up
                // exactly as tall as the space between the header and the
                // button. Without the measurement the card was either taller
                // than the viewport -- clipping its own bottom edge under the
                // button -- or shorter, leaving a gap that read as a mistake.
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      AppSpace.xl,
                      gutter,
                      AppSpace.xl,
                    ),
                    child: _capped(
                      _card(
                        isTablet,
                        _listHeightFor(
                          constraints.maxHeight,
                          extra: _ruleExtra,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                // A top gap, not zero. The scroll view above ends flush against
                // this button, so whatever the fold cut in half appeared to be
                // underneath it. The gap is what says "there is more list above,
                // scroll it" rather than "the button is covering something".
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  AppSpace.lg,
                  gutter,
                  insets.bottom + AppSpace.lg,
                ),
                // One button. There is nothing to pair it with: the first check
                // of the day is the arrival and the last is the departure, so
                // the app cannot know which this one will turn out to be.
                child: _capped(
                  AzButton(
                    label: 'Chấm công',
                    icon: Icons.center_focus_strong,
                    onPressed: _onCheck,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A tablet is wider than anything here is worth stretching to.
  Widget _capped(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: AppBreakpoint.maxContentWidth,
      ),
      child: child,
    ),
  );

  Widget _header(bool isTablet, double gutter, double topInset) {
    final subtitle = _me?.subtitle ?? '';

    return AzGlassPanel(
      // Square at the top: the panel runs to the edge of the screen and under
      // the status bar, so only the bottom corners are ever visible.
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(AppRadius.lg),
        bottomRight: Radius.circular(AppRadius.lg),
      ),
      padding: EdgeInsets.fromLTRB(
        gutter,
        topInset + AppSpace.lg,
        gutter,
        AppSpace.xl,
      ),
      child: _capped(
        Row(
          children: [
            // The enrolled face, from its own endpoint. v1 shipped a base64 copy
            // of it inside the user_info JSON.
            AzAvatar(
              employeeId: _me?.id,
              name: _me?.displayName ?? '',
              size: 64,
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A minute is fine-grained enough for a greeting that turns
                  // three times a day, and it rebuilds this line and nothing
                  // else -- v1 rebuilt the whole screen every second to do it.
                  AzLiveClock(
                    interval: const Duration(minutes: 1),
                    builder: (context, now) => Text(
                      _greeting(now),
                      style: AppText.scaled(AppText.label, isTablet),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    _me?.displayName ?? 'Đang tải ...',
                    style: AppText.scaled(AppText.headingMd, isTablet),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: AppText.scaled(AppText.meta, isTablet),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(bool isTablet, double listHeight) {
    return AzGlassPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Thời gian', style: AppText.scaled(AppText.label, isTablet)),
          const SizedBox(height: AppSpace.xs),
          // The only live region on the screen: a tick repaints the clock and
          // the date, and reaches neither the avatar, nor the presence bar, nor
          // the list. It also stops itself while this tab is not the visible one.
          AzLiveClock(
            builder: (context, now) => Column(
              children: [
                // Shrunk, never wrapped. At the 1.3x text scale main.dart
                // treats as supported, twelve glyphs at 40pt are wider than
                // the card on a small handset; a second line would grow the
                // card and shift everything under it. `scaleDown` only ever
                // shrinks, so the default scale renders at full size.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _isLocaleReady ? _clockFormat.format(now) : _noTime,
                    maxLines: 1,
                    softWrap: false,
                    style: _valueStyle(
                      AppText.scaled(AppText.clock, isTablet),
                      _isLocaleReady,
                    ),
                  ),
                ),
                Text(
                  _longDate(now),
                  textAlign: TextAlign.center,
                  style: _valueStyle(
                    AppText.scaled(AppText.meta, isTablet),
                    _isLocaleReady,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          _presence(isTablet),
          const SizedBox(height: AppSpace.xl),
          _dayEnds(isTablet),
          const Divider(color: AppColors.border, height: AppSpace.section),
          // Above the switch below, so it survives a failed background refresh
          // the way it always has.
          _statusLine(isTablet),
          const SizedBox(height: AppSpace.md),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(AppSpace.xxl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errorMessage.isNotEmpty)
            AzError(message: _errorMessage, onRetry: _load, compact: true)
          else
            _checkList(listHeight),
        ],
      ),
    );
  }

  /// The presence span against the policy target.
  ///
  /// The v1 ring made this the headline of the screen; it is a span and not a
  /// verdict, so it reads better as a bar under the clock than as the largest
  /// thing on the card.
  Widget _presence(bool isTablet) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Not "total working hours": that is decided when the day closes,
            // and this span includes any time spent away in the middle of it.
            Text(
              'Thời gian có mặt',
              style: AppText.scaled(AppText.label, isTablet),
            ),
            Text(
              _presenceLabel,
              style: AppText.scaled(AppText.figureSm, isTablet),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        TweenAnimationBuilder<double>(
          // Safe to animate now that the clock no longer rebuilds this: a tween
          // restarts whenever its end value changes, and the end value only
          // changes when the server sends new minutes.
          tween: Tween<double>(begin: 0, end: _progress),
          duration: const Duration(seconds: 2),
          builder: (context, value, _) => ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: value,
              minHeight: AppSpace.sm,
              color: AppColors.success,
              // Not AppColors.subtle: the panel is already that colour.
              backgroundColor: AppColors.border,
            ),
          ),
        ),
      ],
    );
  }

  /// The arrival and the latest check, read off the summary rather than off a
  /// row: a v2 check carries no direction. `lastCheck` stays null while there is
  /// only one check, which is the same fact the 'Chưa có lượt chấm ra' line
  /// states.
  ///
  /// The latest check is "Gần nhất", not "Ra" (the user's word, 2026-12-09):
  /// while the day is open it may be lunch or the early-afternoon check, and the
  /// departure is only known once the day closes. The web page and the Lịch sử
  /// tab call nothing a departure before then either.
  ///
  /// A person whose rule has shifts checks in at the start of each, so the arrival is
  /// one per shift, "Vào ca sáng" and "Vào ca chiều": the check the server took as the
  /// start of that shift so far (`shifts` of `GET /checks`), and nothing judged.
  /// "Gần nhất" stays the latest check, which is how the person sees that a check
  /// they have just made (going out for lunch, leaving) was recorded.
  Widget _dayEnds(bool isTablet) {
    final shifts = _day?.shifts;
    if (shifts != null && shifts.length >= 2) {
      return Row(
        children: [
          for (var i = 0; i < shifts.length; i++)
            Expanded(
              child: _dayEnd(
                shifts[i].arrival,
                'Vào ${shiftName(i)}',
                isTablet,
              ),
            ),
          Expanded(child: _dayEnd(_day?.lastCheck, 'Gần nhất', isTablet)),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: _dayEnd(_day?.firstCheck, 'Vào', isTablet)),
        Expanded(child: _dayEnd(_day?.lastCheck, 'Gần nhất', isTablet)),
      ],
    );
  }

  Widget _dayEnd(DateTime? moment, String caption, bool isTablet) {
    return Column(
      children: [
        // The same squeeze as the clock, in half the width: 'HH:mm:ss' at 24pt
        // outgrows its column once the text scale is raised, and it holds no
        // whitespace to break at, so it would overflow rather than wrap.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            moment == null ? _noValue : _timeOnly(moment),
            maxLines: 1,
            softWrap: false,
            style: _valueStyle(
              AppText.scaled(AppText.figure, isTablet),
              moment != null,
            ),
          ),
        ),
        Text(caption, style: AppText.scaled(AppText.caption, isTablet)),
      ],
    );
  }

  Widget _statusLine(bool isTablet) {
    final day = _day;
    if (day == null) return const SizedBox.shrink();

    final expected = day.expectedStart;
    // A rule with shifts is said shift by shift, a line each ("Ca sáng 08:30 -
    // 12:00"), as the web page lists a person's hours: two lines and not one joined
    // by a dot (3.2.4).
    final shifts = day.shifts;
    final ruleLines = shifts != null && shifts.length >= 2
        ? [
            for (var i = 0; i < shifts.length; i++)
              '${shiftLabel(i)} ${shifts[i].span.text}',
          ]
        : [
            if (expected != null)
              'Giờ vào theo quy định: ${expected.format()}',
          ];

    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
            // `day.status` is deliberately not shown. The server derives it from
            // the number of checks alone -- one is `working`, two or more is
            // `stepped_out` -- so anybody who passed the camera twice was told
            // they had left, whether or not they had. Counting arrivals and
            // departures alternately instead would be worse: v2 records no
            // direction precisely because a single stray check would then flip
            // the rest of the day, and the live data already carries five checks
            // inside seven minutes. What is left here is only what the checks
            // themselves prove.
            //
            // Stated as unknown, deliberately. One check means the departure was
            // never recorded; showing the arrival time twice would invent one.
            if (day.departureUnknown)
              const AzChip(
                label: 'Chưa có lượt chấm ra',
                tone: AzTone.warning,
                icon: Icons.pending_outlined,
              ),
          ],
        ),
        if (ruleLines.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          for (final line in ruleLines)
            Text(line, style: AppText.scaled(AppText.meta, isTablet)),
        ],
      ],
    );
  }

  /// The day's checks, earliest first. Replaces v1's list of alternating "Ca 1 /
  /// Ca 2" rows: a check has no direction, and with a rule of shifts the server says
  /// which check started which shift (see the item builder).
  Widget _checkList(double maxHeight) {
    final checks = _day?.checks ?? const <TimeCheck>[];

    if (checks.isEmpty) {
      return const AzEmpty(
        message: 'Hôm nay chưa có lượt chấm nào',
        icon: Icons.event_available_outlined,
        compact: true,
      );
    }

    return ConstrainedBox(
      // A ceiling, not a height: a day with two checks draws two rows and the
      // card is simply shorter, rather than padding itself out to the full
      // space with nothing in it.
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Scrollbar(
        controller: _checkListController,
        thumbVisibility: true,
        child: ListView.builder(
          controller: _checkListController,
          padding: EdgeInsets.zero,
          itemCount: checks.length,
          itemBuilder: (context, index) {
            final check = checks[index];
            // Which check was the arrival is a property of the day, not of the
            // row, so it is labelled from its position in server order. Only the
            // arrival carries a label: the latest check is not the departure
            // while the day is open (see [_dayEnds]), so it has none.
            //
            // With shifts the server says which check started each shift, and
            // each of those carries its shift's words; a check in between (going
            // out for lunch) has none.
            final day = _day;
            final String? arrival;
            if (day != null && day.hasShifts) {
              final shift = day.shiftStartedBy(check);
              arrival = shift == null ? null : 'Vào ${shiftName(shift)}';
            } else {
              arrival = index == 0 ? 'Vào' : null;
            }

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
              child: Row(
                children: [
                  if (check.hasPhoto)
                    AuthImage.check(check.id, size: _checkThumbSize)
                  else
                    const Icon(
                      Icons.face,
                      size: _checkThumbSize,
                      color: AppColors.inkDisabled,
                    ),
                  const SizedBox(width: AppSpace.sm),
                  Text(_timeOnly(check.loggedAt), style: AppText.figureSm),
                  const SizedBox(width: AppSpace.sm),
                  // The only elastic thing in the row: a narrow handset cannot
                  // fit 'Máy chấm công' at full size beside a time and a label.
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SourceChip(check.source),
                    ),
                  ),
                  if (arrival != null)
                    AzChip(label: arrival, tone: AzTone.success, dense: true),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
