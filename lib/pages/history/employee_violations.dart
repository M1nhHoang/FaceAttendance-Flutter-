import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'day_detail_loader.dart';
import 'employee_month.dart';
import 'history_columns.dart';
import 'history_states.dart';
import 'violation_line.dart';
import 'violations.dart';

/// The "Vi phạm" half of an employee's Lịch sử tab: the days of the month that the
/// server counts as violations, newest last, with a chip for each kind and the
/// detail of the chosen day (boards 10 and 12, drawn for one person and with no
/// person's name to open, decision D14).
///
/// The page owns the month and the request. This view only reads what the calendar
/// half already holds, so that the two halves cannot disagree about a month and the
/// switch between them costs nothing: the list is the days of [data] whose verdict
/// the server marked a violation, and the "Vi phạm" number above the calendar is the
/// server's count of the same days.
///
/// Three arrangements, as for every list of this redesign (see [HistoryColumns]): on
/// a phone a tap on a line opens the day in a sheet; where there is room it selects
/// the line and the day stands in a column on the right.
class EmployeeViolations extends StatefulWidget {
  const EmployeeViolations({
    super.key,
    required this.month,
    required this.today,
    required this.data,
    required this.error,
    required this.onPrevious,
    required this.onNext,
    required this.onRetry,
    required this.masterScroll,
    required this.detailScroll,
    this.active = true,
  });

  /// The first day of the month on screen.
  final DateTime month;
  final DateTime today;

  /// This half is the one on screen. The page keeps it alive behind the calendar so
  /// that switching back is free, and a half that cannot be seen asks the server for
  /// nothing: its day panel catches up when it is shown again.
  final bool active;

  /// The month once it has arrived, or null while it loads and after a failure.
  final EmployeeMonth? data;

  /// Why the month could not be loaded, when it could not.
  final String? error;

  /// Null where the arrow is dimmed: the first month and the current one.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onRetry;

  final ScrollController masterScroll;
  final ScrollController detailScroll;

  @override
  State<EmployeeViolations> createState() => _EmployeeViolationsState();
}

class _EmployeeViolationsState extends State<EmployeeViolations> {
  ViolationFilter _filter = ViolationFilter.all;

  /// The day the person tapped last. It is only remembered: what stands in the
  /// column is this day when the list shows it, and the first line when it does not
  /// (another chip, another month), so that the column is always about a line that
  /// can be seen.
  DateTime? _picked;

  void _open(ViolationDay day, PaneInfo pane) {
    setState(() => _picked = day.facts.date);
    if (pane.twoPane) return;
    showAzSheet<void>(
      context: context,
      builder: (context) => DayDetailLoader(
        facts: day.facts,
        scope: EmployeeScope.me,
        framed: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final days = data == null
        ? const <ViolationDay>[]
        : violationDaysOf(data, widget.today);
    final shown = [
      for (final day in days)
        if (day.matches(_filter)) day,
    ];
    final selected = shown.isEmpty
        ? null
        : shown.firstWhere(
            (day) => day.facts.date == _picked,
            orElse: () => shown.first,
          );

    return HistoryColumns(
      masterScroll: widget.masterScroll,
      detailScroll: widget.detailScroll,
      controls: (context, pane) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pane.edge),
            child: AzMonthBar(
              label: 'Tháng ${widget.month.month}/${widget.month.year}',
              onPrevious: widget.onPrevious,
              onNext: widget.onNext,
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
          final error = widget.error;
          return error != null
              ? HistoryFailed(message: error, onRetry: widget.onRetry)
              : const HistoryWaiting();
        }
        if (shown.isEmpty) return const HistoryEmpty('Không có vi phạm');
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: pane.edge),
          child: AzCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++)
                  ViolationLine(
                    day: shown[i],
                    first: i == 0,
                    selected: pane.twoPane && shown[i] == selected,
                    onTap: () => _open(shown[i], pane),
                  ),
              ],
            ),
          ),
        );
      },
      detail: selected == null
          ? null
          : DayDetailLoader(
              facts: selected.facts,
              scope: EmployeeScope.me,
              // Every read of the month reads the checks again, so that a message
              // about a failed read does not outlive the read that has worked.
              readToken: data,
              active: widget.active,
            ),
    );
  }
}
