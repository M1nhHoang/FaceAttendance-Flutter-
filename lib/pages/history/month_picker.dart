import 'package:flutter/material.dart';

import '../../widgets/widgets.dart';

/// Opens the month picker and answers with the month chosen, as the first day of it,
/// or null when it is closed with nothing chosen.
///
/// A sheet on a phone and a dialog on a tablet, as every choice in this redesign is.
/// The picker is the admin web page's (`drawMonthPicker` in `app.js`): a row with the
/// year and an arrow to each side, the twelve months in three columns, and a link to
/// this month. Written here and not taken from `showDatePicker`, which asks for a
/// day and draws its own English-speaking calendar.
///
/// A month before [earliest] or after [latest] is faint and cannot be chosen: there
/// is no history before the system, and none ahead of today.
Future<DateTime?> showMonthPicker(
  BuildContext context, {
  required DateTime current,
  required DateTime earliest,
  required DateTime latest,
}) {
  return showAzSheetOrDialog<DateTime>(
    context: context,
    dialogWidth: 360,
    sheet: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text('Chọn tháng', style: AppType.detailTitle),
        MonthPickerPanel(
          current: current,
          earliest: earliest,
          latest: latest,
          onPick: (month) => Navigator.of(context).pop(month),
        ),
      ],
    ),
    dialog: (context) => AzDialogFrame(
      title: 'Chọn tháng',
      body: MonthPickerPanel(
        current: current,
        earliest: earliest,
        latest: latest,
        onPick: (month) => Navigator.of(context).pop(month),
      ),
    ),
  );
}

/// The year, the twelve months and the link to this month.
class MonthPickerPanel extends StatefulWidget {
  const MonthPickerPanel({
    super.key,
    required this.current,
    required this.earliest,
    required this.latest,
    required this.onPick,
  });

  /// The month the page is on: filled in blue.
  final DateTime current;
  final DateTime earliest;

  /// The last month that can be chosen, which is also "this month".
  final DateTime latest;
  final ValueChanged<DateTime> onPick;

  @override
  State<MonthPickerPanel> createState() => _MonthPickerPanelState();
}

class _MonthPickerPanelState extends State<MonthPickerPanel> {
  /// The year the panel is showing, which is not the year of the month on the page:
  /// paging back a year and closing the panel must not move the page.
  late int _year = widget.current.year;

  bool _allowed(int month) {
    final at = DateTime(_year, month);
    return !at.isBefore(DateTime(widget.earliest.year, widget.earliest.month)) &&
        !at.isAfter(DateTime(widget.latest.year, widget.latest.month));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            AzIconTile(
              icon: AzIcons.chevronLeft,
              label: 'Năm trước',
              style: AzIconTileStyle.plain,
              onPressed: _year > widget.earliest.year
                  ? () => setState(() => _year--)
                  : null,
            ),
            Expanded(
              child: Text(
                '$_year',
                textAlign: TextAlign.center,
                style: AppType.bodyStrong,
              ),
            ),
            AzIconTile(
              icon: AzIcons.chevronRight,
              label: 'Năm sau',
              style: AzIconTileStyle.plain,
              onPressed: _year < widget.latest.year
                  ? () => setState(() => _year++)
                  : null,
            ),
          ],
        ),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          mainAxisExtent: 34,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var month = 1; month <= 12; month++)
              _MonthButton(
                month: month,
                chosen:
                    _year == widget.current.year &&
                    month == widget.current.month,
                now:
                    _year == widget.latest.year &&
                    month == widget.latest.month,
                enabled: _allowed(month),
                onTap: () => widget.onPick(DateTime(_year, month)),
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: AzActionButton(
            label: 'Tháng này',
            size: AzActionSize.compact,
            onPressed: () => widget.onPick(
              DateTime(widget.latest.year, widget.latest.month),
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthButton extends StatelessWidget {
  const _MonthButton({
    required this.month,
    required this.chosen,
    required this.now,
    required this.enabled,
    required this.onTap,
  });

  final int month;

  /// The month on the page: filled.
  final bool chosen;

  /// This month: outlined, so that it is never taken for the chosen one.
  final bool now;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = chosen
        ? Colors.white
        : (enabled ? AppPalette.ink2 : AppPalette.ink5);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: chosen,
      label: 'Tháng $month',
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: Material(
        color: chosen ? AppPalette.accent : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: chosen
                ? AppPalette.accent
                : (now ? AppPalette.accentLine : Colors.transparent),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Center(
            child: Text(
              'Tháng $month',
              style: AppType.bodyMedium.copyWith(fontSize: 13, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}
