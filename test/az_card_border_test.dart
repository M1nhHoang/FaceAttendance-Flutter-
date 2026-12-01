import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/widgets/widgets.dart';

/// The hairline of a card is drawn over what is in it (decision D78). A row with a
/// background of its own, in a card that clips to its rounded corners, used to
/// cover the border where it curves, and the card lost its outline at the four
/// corners.
const _row = Color(0xFFFF0000);

/// A card in a box of 100 x 60, shot at four pixels to the dp so that a hairline
/// is four pixels wide and the middle of it is a whole colour.
Future<Color Function(double x, double y)> _shoot(
  WidgetTester tester, {
  required bool clip,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 100,
              height: 60,
              child: AzCard(
                padding: EdgeInsets.zero,
                clip: clip,
                child: const ColoredBox(color: _row, child: SizedBox.expand()),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 4)))!;
  final data = (await tester.runAsync(() => image.toByteData()))!;
  return (x, y) {
    final px = (x * 4).floor();
    final py = (y * 4).floor();
    final at = (py * image.width + px) * 4;
    return Color.fromARGB(
      data.getUint8(at + 3),
      data.getUint8(at),
      data.getUint8(at + 1),
      data.getUint8(at + 2),
    );
  };
}

bool _near(Color a, Color b) =>
    (a.r * 255 - b.r * 255).abs() < 4 &&
    (a.g * 255 - b.g * 255).abs() < 4 &&
    (a.b * 255 - b.b * 255).abs() < 4;

void main() {
  group('AzCard', () {
    testWidgets('a clipped card keeps its hairline at the rounded corners', (
      tester,
    ) async {
      final color = await _shoot(tester, clip: true);

      // The middle of the hairline, a quarter of the way round each corner: the
      // corner circles have a radius of 16 and the line runs 15.5 from the centre.
      const d = 16 - 15.5 * 0.70710678;
      for (final (x, y) in [
        (d, d),
        (100 - d, d),
        (d, 60 - d),
        (100 - d, 60 - d),
      ]) {
        expect(
          _near(color(x, y), AppPalette.line),
          isTrue,
          reason: 'the hairline at ($x, $y) is ${color(x, y)}',
        );
      }
      // And the straight parts, and the row inside, as before.
      expect(_near(color(50, 0.5), AppPalette.line), isTrue);
      expect(_near(color(0.5, 30), AppPalette.line), isTrue);
      expect(_near(color(50, 30), _row), isTrue);
      // Outside the curve nothing is drawn.
      expect(color(1, 1).a, 0);
    });

    testWidgets('a card that does not clip draws the same hairline', (
      tester,
    ) async {
      final color = await _shoot(tester, clip: false);

      expect(_near(color(50, 0.5), AppPalette.line), isTrue);
      expect(_near(color(99.5, 30), AppPalette.line), isTrue);
      expect(_near(color(50, 30), _row), isTrue);
    });

    testWidgets(
      'is the size it was: the content, the padding and the two hairlines',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: AzCard(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                    key: ValueKey('inside'),
                    width: 50,
                    height: 20,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          tester.getSize(find.byType(AzCard)),
          const Size(50 + 28 + 2, 20 + 28 + 2),
        );
        final inside = tester.getTopLeft(find.byKey(const ValueKey('inside')));
        final card = tester.getTopLeft(find.byType(AzCard));
        expect(inside - card, const Offset(15, 15));
      },
    );
  });
}
