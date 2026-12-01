import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/widgets/widgets.dart';

/// The fade over the right edge of a row of chips (decision D77): drawn only while
/// there are chips beyond that edge. A row at its end, or one that fits, has none,
/// so the last chip is drawn whole.
Widget _row(int chips, {double width = 358}) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        child: AzFilterChipRow(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (var i = 0; i < chips; i++)
              AzFilterChip(
                label: 'Nhóm số $i',
                count: i,
                selected: i == 0,
                onTap: () {},
              ),
          ],
        ),
      ),
    ),
  ),
);

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(AzFilterChipRow),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

void main() {
  group('the fade of a row of chips', () {
    testWidgets('is drawn while there are chips beyond the right edge', (
      tester,
    ) async {
      await tester.pumpWidget(_row(8));
      await tester.pumpAndSettle();

      expect(_position(tester).maxScrollExtent, greaterThan(0));
      expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);
      expect(
        tester.getSize(find.byKey(AzFilterChipRow.fadeKey)).width,
        AzFilterChipRow.fadeWidth,
      );
    });

    testWidgets('is gone when the row is scrolled to its end, and back after', (
      tester,
    ) async {
      await tester.pumpWidget(_row(8));
      await tester.pumpAndSettle();
      final position = _position(tester);

      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.byKey(AzFilterChipRow.fadeKey), findsNothing);

      position.jumpTo(position.maxScrollExtent - 40);
      await tester.pumpAndSettle();
      expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);

      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);
    });

    testWidgets('goes when a finger takes the row to its end', (tester) async {
      await tester.pumpWidget(_row(8));
      await tester.pumpAndSettle();

      await tester.fling(
        find.byType(AzFilterChipRow),
        const Offset(-3000, 0),
        3000,
      );
      await tester.pumpAndSettle();

      expect(_position(tester).extentAfter, 0);
      expect(find.byKey(AzFilterChipRow.fadeKey), findsNothing);
    });

    testWidgets('is not drawn when the chips fit', (tester) async {
      await tester.pumpWidget(_row(2, width: 700));
      await tester.pumpAndSettle();

      expect(_position(tester).maxScrollExtent, 0);
      expect(find.byKey(AzFilterChipRow.fadeKey), findsNothing);
    });

    testWidgets('follows the width the row is given', (tester) async {
      await tester.pumpWidget(_row(3, width: 700));
      await tester.pumpAndSettle();
      expect(find.byKey(AzFilterChipRow.fadeKey), findsNothing);

      // Narrower, the third chip is cut off and the fade is there.
      await tester.pumpWidget(_row(3, width: 360));
      await tester.pumpAndSettle();
      expect(_position(tester).maxScrollExtent, greaterThan(0));
      expect(find.byKey(AzFilterChipRow.fadeKey), findsOneWidget);
    });

    testWidgets('is never drawn at the left edge', (tester) async {
      await tester.pumpWidget(_row(8));
      await tester.pumpAndSettle();
      _position(tester).jumpTo(120);
      await tester.pumpAndSettle();

      // One fade only, at the right, whatever way the row is scrolled.
      final fade = tester.getRect(find.byKey(AzFilterChipRow.fadeKey));
      final row = tester.getRect(find.byType(AzFilterChipRow));
      expect(fade.right, row.right);
    });
  });
}
