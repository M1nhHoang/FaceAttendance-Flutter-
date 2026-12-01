import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';
import 'day_facts.dart';

/// The days of a month in a row that scrolls sideways, with the chosen one filled in
/// blue (boards 8, 9 and 11).
///
/// A day that has not come yet is faint and does nothing: there is nothing to read
/// from it. Today is outlined in blue when it is not the chosen day, as the
/// calendar of an employee's month outlines it. The row fades out at an edge where
/// days are cut off by the screen, so that they read as "more this way" and not as
/// clipped, and only there: at the start of the month nothing is hidden on the left,
/// and a fade drawn anyway would sit over the first day. It scrolls to bring the
/// chosen day into view when the choice moves or the month changes.
///
/// A phone's day is 46 by 56 with 6 between, a tablet's 52 by 60 with 8, as the
/// boards draw them.
class DayStrip extends StatefulWidget {
  const DayStrip({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.onSelect,
    this.edge = 0,
  });

  /// The first day of the month.
  final DateTime month;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  /// Room before the first day and after the last, inside the scroll: on a phone the
  /// row runs to both edges of the screen and its days start 16 in.
  final double edge;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  final ScrollController _controller = ScrollController();

  /// Whether the strip has been placed once. The first placement jumps, so that the
  /// chosen day is in view when the page appears; later ones glide.
  bool _placed = false;

  /// Whether days are cut off at the left edge and at the right one. Both are false
  /// until the strip has been laid out and has told what it holds.
  bool _hiddenBefore = false;
  bool _hiddenAfter = false;

  static const List<String> _weekdays = [
    'T2',
    'T3',
    'T4',
    'T5',
    'T6',
    'T7',
    'CN',
  ];

  /// Read from the scroll where the days are cut off. The room the strip keeps before
  /// the first day and after the last ([DayStrip.edge]) is not days, so a strip that
  /// has only scrolled through it still shows every day it has at that end.
  void _trackEdges(ScrollMetrics metrics) {
    final before = metrics.pixels > widget.edge + 0.5;
    final after = metrics.pixels < metrics.maxScrollExtent - widget.edge - 0.5;
    if (before == _hiddenBefore && after == _hiddenAfter) return;
    setState(() {
      _hiddenBefore = before;
      _hiddenAfter = after;
    });
  }

  @override
  void initState() {
    super.initState();
    _scheduleReveal();
  }

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected || old.month != widget.month) {
      _scheduleReveal();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _tablet => AppLayout.of(context).isTablet;
  double get _tileWidth => _tablet ? 52 : 46;
  double get _gap => _tablet ? 8 : 6;

  int get _days => DateTime(widget.month.year, widget.month.month + 1, 0).day;

  /// Scroll so that the chosen day is in the middle of the row, or as near as the
  /// ends of the month allow.
  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chosen = widget.selected;
      if (!mounted || chosen == null || !_controller.hasClients) return;
      if (chosen.year != widget.month.year ||
          chosen.month != widget.month.month) {
        return;
      }
      final step = _tileWidth + _gap;
      final position = _controller.position;
      final target =
          widget.edge +
          (chosen.day - 1) * step -
          (position.viewportDimension - _tileWidth) / 2;
      final clamped = target.clamp(0.0, position.maxScrollExtent);
      if (!_placed) {
        _placed = true;
        _controller.jumpTo(clamped);
      } else {
        _controller.animateTo(
          clamped,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _stripDay(DateTime day, DateTime today, bool tablet) => _StripDay(
    key: ValueKey('strip-${day.day}'),
    day: day,
    weekday: _weekdays[day.weekday - 1],
    tablet: tablet,
    selected: widget.selected == day,
    isToday: day == today,
    // Nothing to read from a day that has not come.
    future: day.isAfter(today),
    onTap: () => widget.onSelect(day),
  );

  @override
  Widget build(BuildContext context) {
    final tablet = _tablet;
    // The boards' 56 and 60, or the room the two lines of a day need when the text
    // size is large: a fixed height would let the number run out of its tile.
    final scaler = MediaQuery.textScalerOf(context);
    final needed =
        scaler.scale(tablet ? 16 : 14) + scaler.scale(tablet ? 22 : 20) + 2 + 8;
    final base = tablet ? 60.0 : 56.0;
    final height = needed > base ? needed : base;
    final gap = _gap;
    final today = dateOnly(widget.today);

    return SizedBox(
      height: height,
      child: Stack(
        children: [
          // The metrics say what the strip holds as soon as it is laid out and when
          // that changes without a scroll (the window turns, the month changes); the
          // scroll says it as it moves.
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.depth == 0) _trackEdges(notification.metrics);
              return false;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0) _trackEdges(notification.metrics);
                return false;
              },
              // Every day of the month is built, not only the ones that show (a month
              // has 31 at most). A list that builds what shows has to guess how long
              // the rest is, and it guessed about 20 short: a strip that was moved to
              // the last day of a month stopped there, with the day cut by the edge
              // and the fade drawn over it. Here the length is known when the strip
              // is laid out.
              child: SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: widget.edge),
                child: Row(
                  spacing: gap,
                  children: [
                    for (var index = 0; index < _days; index++)
                      _stripDay(
                        DateTime(
                          widget.month.year,
                          widget.month.month,
                          index + 1,
                        ),
                        today,
                        tablet,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_hiddenBefore) _fade(left: true),
          if (_hiddenAfter) _fade(left: false),
        ],
      ),
    );
  }

  /// The strip's own edge, in the colour of the page behind it. 28 on a phone and
  /// 32 on a tablet.
  Widget _fade({required bool left}) {
    final width = _tablet ? 32.0 : 28.0;
    const page = AppPalette.page;
    return Positioned(
      key: ValueKey(left ? 'strip-fade-left' : 'strip-fade-right'),
      top: 0,
      bottom: 0,
      left: left ? 0 : null,
      right: left ? null : 0,
      width: width,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: [page, page.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

class _StripDay extends StatelessWidget {
  const _StripDay({
    super.key,
    required this.day,
    required this.weekday,
    required this.tablet,
    required this.selected,
    required this.isToday,
    required this.future,
    required this.onTap,
  });

  final DateTime day;
  final String weekday;
  final bool tablet;
  final bool selected;
  final bool isToday;
  final bool future;
  final VoidCallback onTap;

  static final TextStyle _phoneLabel = AppType.body.copyWith(
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w500,
  );
  static final TextStyle _tabletLabel = AppType.body.copyWith(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
  );
  static final TextStyle _phoneNumber = AppType.body.copyWith(
    fontSize: 16,
    height: 20 / 16,
    fontWeight: FontWeight.w700,
  );
  static final TextStyle _tabletNumber = AppType.body.copyWith(
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final fill = selected ? AppPalette.accent : AppPalette.surface;
    final border = selected
        ? AppPalette.accent
        : (isToday ? AppPalette.accentLine : AppPalette.line);
    final ink = selected
        ? Colors.white
        : (future
              ? AppPalette.ink5
              : (isToday ? AppPalette.accentInk : AppPalette.ink));
    final enabled = !future;

    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: shortDayTitle(day),
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: tablet ? 52 : 46,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                Text(
                  weekday,
                  style: (tablet ? _tabletLabel : _phoneLabel).copyWith(
                    // The boards' 85 per cent, on the page's own colours.
                    color: ink.withValues(alpha: 0.85 * ink.a),
                  ),
                ),
                Text(
                  '${day.day}',
                  style: (tablet ? _tabletNumber : _phoneNumber).copyWith(
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
