import 'dart:async';

import 'package:flutter/material.dart';

/// A once-per-second rebuild, scoped to just the thing that shows the time.
///
/// The v1 attendance screen put its `Timer.periodic` on the whole `State`, so
/// every tick re-ran the entire `build()` -- both network avatars, the check
/// list, the progress ring's `TweenAnimationBuilder` and every `MediaQuery`
/// read -- sixty times a minute, forever. Keeping the timer here means the
/// clock ticks and nothing else does.
///
/// It also stops itself when the surrounding [TickerMode] is disabled, which is
/// what the shell does to the tabs you are not looking at. An off-screen tab
/// that keeps calling `setState` is invisible, and so is the battery it costs.
class AzLiveClock extends StatefulWidget {
  const AzLiveClock({
    super.key,
    required this.builder,
    this.interval = const Duration(seconds: 1),
  });

  final Widget Function(BuildContext context, DateTime now) builder;
  final Duration interval;

  @override
  State<AzLiveClock> createState() => _AzLiveClockState();
}

class _AzLiveClockState extends State<AzLiveClock> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(TickerMode.valuesOf(context).enabled);
  }

  void _sync(bool enabled) {
    if (enabled && _timer == null) {
      // Re-read on resume: a tab that was hidden for ten minutes should not
      // paint a ten-minute-old time for up to a second before the first tick.
      _now = DateTime.now();
      _timer = Timer.periodic(widget.interval, (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
      });
    } else if (!enabled) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}
