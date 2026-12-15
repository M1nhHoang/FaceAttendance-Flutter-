import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/month_calendar.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

/// The web page's red corner on a day of the month (`.tile.offsite`, 2026-12-08): a
/// phone check of the day made outside the group's office, or sent without a
/// position. It is drawn over the tile, so the tile keeps its size.

final DateTime _today = DateTime(2026, 11, 23);

TimesheetDay _row(int day) => TimesheetDay.fromJson({
  'employee_id': 1,
  'work_date': '2026-11-${day.toString().padLeft(2, '0')}',
  'status': 'present',
  'first_check': '2026-11-${day.toString().padLeft(2, '0')}T07:52:00',
  'last_check': '2026-11-${day.toString().padLeft(2, '0')}T17:34:00',
  'check_count': 2,
  'worked_minutes': 582,
  'late_minutes': 0,
  'early_minutes': 0,
  'late_penalty': 'none',
  'early_penalty': 'none',
  'attendance_penalty': 'none',
  'is_final': true,
  'excused_by': null,
  'excuse_reason': null,
});

/// November 2026, with the 16th marked as [mark] says and the 17th worked plainly.
List<DayFacts> _month({bool outside = false, bool none = false}) => [
  for (var d = 1; d <= 30; d++)
    DayFacts(
      date: DateTime(2026, 11, d),
      today: _today,
      row: d == 16 || d == 17 ? _row(d) : null,
      sheet: SheetDay(
        date: DateTime(2026, 11, d),
        credit: d == 16 || d == 17 ? '1' : '',
        dayOff: DateTime(2026, 11, d).weekday >= DateTime.saturday,
        outside: d == 16 && outside,
        noLocation: d == 16 && none,
        locationNote: d == 16 && outside
            ? 'Chấm công ngoài phạm vi công ty'
            : d == 16 && none
            ? 'Chấm công không có vị trí'
            : '',
      ),
    ),
];

Future<void> _pump(WidgetTester tester, List<DayFacts> days) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = const Size(390, 844) * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: MonthCalendar(
            days: days,
            scale: CalendarScale.phone,
            selected: null,
            onSelect: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The painters that draw the corner, wherever they are.
Finder _corners() => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint &&
      widget.foregroundPainter.runtimeType.toString() == '_CornerMark',
);

/// The tile of a day, found by what a screen reader says for it.
Finder _tile(int day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      (widget.properties.label ?? '').startsWith('Ngày $day:'),
);

void main() {
  testWidgets('a day with a check outside the office has the corner, and only it', (
    tester,
  ) async {
    await _pump(tester, _month(outside: true));

    expect(_corners(), findsOneWidget);
    expect(
      find.descendant(of: _tile(16), matching: _corners()),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _tile(17), matching: _corners()),
      findsNothing,
    );
  });

  testWidgets('a day with a check sent without a position has it too', (tester) async {
    await _pump(tester, _month(none: true));

    expect(_corners(), findsOneWidget);
    expect(find.descendant(of: _tile(16), matching: _corners()), findsOneWidget);
    final label = tester.widget<Semantics>(_tile(16)).properties.label!;
    expect(label, endsWith(', chấm công không có vị trí'));
  });

  testWidgets('the corner takes no room: the tile is the size of a plain one', (
    tester,
  ) async {
    await _pump(tester, _month(outside: true));
    final marked = tester.getSize(_tile(16));
    final plain = tester.getSize(_tile(17));

    expect(marked, plain);
  });

  testWidgets('a month with no such check has no corner', (tester) async {
    await _pump(tester, _month());

    expect(_corners(), findsNothing);
  });

  testWidgets('a screen reader hears the sentence with the day', (tester) async {
    await _pump(tester, _month(outside: true));

    final label = tester.widget<Semantics>(_tile(16)).properties.label!;
    expect(label, endsWith(', chấm công ngoài phạm vi công ty'));
  });
}
