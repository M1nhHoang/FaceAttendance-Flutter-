import 'package:flutter/material.dart';

import '../../api/api.dart';
import 'day_actions.dart';
import 'day_detail.dart';
import 'day_facts.dart';

/// The panel of one day that fetches its own checks, for a list that opens a
/// person's day in a column beside it or in a sheet over it.
///
/// [DayDetail] draws what it is given. The page of an employee's own month keeps
/// the checks of the chosen day itself, because the same day is also under the
/// calendar; a list has no such second place, and the two things it opens the day
/// into (a column that stays while the choice moves, a sheet that is made for one
/// day) both just want a day's panel. So the loading lives here: the panel asks for
/// the checks of the day it is given, drops them when it is given another day, and
/// reads them again, quietly, when the day it was given has changed under it (a
/// check was made since).
///
/// The day's row is the server's verdict and is already in [facts]. The checks are
/// the facts behind it, with the photographs and the places; while they are on their
/// way the panel shows everything the row says.
///
/// The checks are read again when the page that owns the panel has read its data
/// again ([readToken]), as the employee's own page does for the day under its calendar:
/// a message about a failed read must not outlive the read that has since worked.
class DayDetailLoader extends StatefulWidget {
  const DayDetailLoader({
    super.key,
    required this.facts,
    required this.scope,
    this.person,
    this.style = DayDetailStyle.panel,
    this.framed = true,
    this.headed = true,
    this.readToken,
    this.active = true,
    this.actions,
  });

  final DayFacts facts;

  /// Whose checks: [EmployeeScope.me] for an employee's own day, [EmployeeScope.of]
  /// for somebody else's (HR and admin only, the server refuses anyone else).
  final EmployeeScope scope;

  /// Set for somebody else's day, so that the name heads the panel.
  final DayPerson? person;
  final DayDetailStyle style;
  final bool framed;

  /// Whether the panel starts with the date (see [DayDetail.headed]).
  final bool headed;

  /// The buttons that change the day, and what to do when one has (S5): null for a
  /// panel that only looks. They are drawn by [DayDetail], which asks the signed-in
  /// person's role whether to.
  final DayActions? actions;

  /// Any object that is a new one each time the page has read its data again (the
  /// month it holds). When it changes, the checks are read again, quietly: what is on
  /// screen stays until the new ones arrive.
  final Object? readToken;

  /// The panel can be seen. One that cannot (the half of a tab that is behind the
  /// other, kept alive so that coming back is free) holds what it has and asks the
  /// server for nothing; whatever fell due while it was out of sight is read when it
  /// is shown again.
  final bool active;

  @override
  State<DayDetailLoader> createState() => _DayDetailLoaderState();
}

class _DayDetailLoaderState extends State<DayDetailLoader> {
  /// What a day that arrived in a shape this code cannot read says.
  static const _unreadable = 'Không đọc được dữ liệu từ máy chủ.';

  List<TimeCheck>? _checks;
  bool _loading = false;
  String? _error;

  /// Each request takes a number and only the latest may paint: a tap on another
  /// day while the first is in flight must not fill the new panel with the old day's
  /// photographs.
  int _ticket = 0;

  /// A read fell due while the panel could not be seen, and whether what it holds may
  /// stay on screen while that read runs (it may not, when the day itself changed).
  bool _owed = false;
  bool _owedKeepsOld = true;

  @override
  void initState() {
    super.initState();
    _owed = true;
    _owedKeepsOld = false;
    _readIfOwed();
  }

  @override
  void didUpdateWidget(DayDetailLoader old) {
    super.didUpdateWidget(old);
    final sameDay =
        old.scope.queryValue == widget.scope.queryValue &&
        old.facts.date == widget.facts.date;
    if (!sameDay) {
      // Another day, or another person: nothing held is about this one, and an
      // answer still on its way is about the old one.
      _ticket++;
      _checks = null;
      _loading = false;
      _error = null;
      _owed = true;
      _owedKeepsOld = false;
    } else if (old.facts.signature != widget.facts.signature ||
        !identical(old.readToken, widget.readToken)) {
      _owed = true;
    }
    _readIfOwed();
  }

  void _readIfOwed() {
    if (!_owed || !widget.active) return;
    final keepOld = _owedKeepsOld;
    _owed = false;
    _owedKeepsOld = true;
    _load(keepOld: keepOld);
  }

  @override
  void dispose() {
    _ticket++;
    super.dispose();
  }

  /// Ask for the day's checks. With [keepOld] the checks on screen stay there while
  /// the new ones are on their way, which is how a refresh looks.
  Future<void> _load({required bool keepOld}) async {
    final ticket = ++_ticket;
    if (!widget.facts.hasChecks) {
      // An absence, or a day with nothing recorded: there is nothing to wait for.
      setState(() {
        _checks = const [];
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      if (!keepOld) _checks = null;
      _loading = _checks == null;
      _error = null;
    });

    try {
      final summary = await Api.attendance.checks(
        scope: widget.scope,
        workDate: widget.facts.date,
      );
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _checks = summary.checks;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        // Checks already on screen from before are better than a message in their
        // place.
        if (_checks == null) _error = error.message;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'day detail',
        ),
      );
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        if (_checks == null) _error = _unreadable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DayDetail(
      facts: widget.facts,
      checks: _checks,
      loading: _loading,
      error: _error,
      onRetry: () => _load(keepOld: false),
      style: widget.style,
      person: widget.person,
      framed: widget.framed,
      headed: widget.headed,
      actions: widget.actions,
    );
  }
}
