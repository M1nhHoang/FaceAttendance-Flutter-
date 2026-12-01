import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/night_tile.dart';

/// The small "+1" that a time after midnight carries (`AzClock`), and the tile that
/// holds it (`AzTimeCell` with `nextDay`).
///
/// These tests load the app's own font, because what they measure is the width of
/// real digits: with the test font every glyph is a square as wide as it is tall, and
/// a time and its mark would never fit a tile the way they do on a phone.

const _phone = Size(390, 844);
const _narrowPhone = Size(360, 800);
const _tabletUpright = Size(834, 1194);

/// Inter's cap height as a fraction of the font size: the height of its digits.
const _capHeight = 0.7275;

Future<void> _loadFonts() async {
  final loader = FontLoader('Inter');
  for (final weight in [400, 500, 600, 700]) {
    loader.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  await loader.load();
}

/// Puts [child] at the top left of a window of [window], under the app's theme, with
/// the system's text at [scale].
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size window = _phone,
  double scale = 1.0,
}) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        backgroundColor: AppPalette.page,
        body: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );
}

/// Where the digits of the text [finder] begin, from the top of the window: the top of
/// its box, plus the distance down to the baseline (measured by laying the same text
/// out again), less the height of a digit. [scale] is how much the text is made larger
/// than the size in its style: the system's text size for a time, and 1 for a mark
/// that is drawn at the size it has already been scaled to.
double _digitsTop(WidgetTester tester, Finder finder, double scale) {
  final text = tester.widget<Text>(finder);
  // A line of text with a widget in it is a span: its own words are the first of it.
  final words = text.data ?? (text.textSpan! as TextSpan).text;
  final painter = TextPainter(
    text: TextSpan(text: words, style: text.style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(scale),
  )..layout();
  final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  return tester.getTopLeft(finder).dy +
      baseline -
      _capHeight * text.style!.fontSize! * scale;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  group('AzClock', () {
    final style = AppType.timeRow;

    testWidgets('a time on the day itself is the time and nothing more', (
      tester,
    ) async {
      await _pump(tester, AzClock('08:03', style: style));

      expect(find.text('08:03'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
      expect(
        tester.getSize(find.byType(AzClock)),
        tester.getSize(find.text('08:03')),
      );
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('the mark is a smaller text of its own, after the last digit and as high as the digits, at a text size of $scale', (
        tester,
      ) async {
        await _pump(
          tester,
          AzClock('03:58', nextDay: true, style: style),
          scale: scale,
        );
        final time = find.text('03:58');
        final mark = find.text('+1');
        expect(time, findsOneWidget);
        expect(mark, findsOneWidget);

        // 0.65 of the time's size, as large as the system's text size makes it, in
        // the time's face, weight and colour. (The mark is drawn at that size, so its
        // style says the size it has been scaled to and is not scaled again.)
        final timeStyle = tester.widget<Text>(time).style!;
        final markStyle = tester.widget<Text>(mark).style!;
        expect(
          markStyle.fontSize,
          closeTo(style.fontSize! * AzClock.markScale * scale, 0.01),
        );
        expect(
          tester.getRect(mark).height,
          closeTo(style.fontSize! * AzClock.markScale * scale, 0.2),
        );
        expect(markStyle.fontFamily, timeStyle.fontFamily);
        expect(markStyle.fontWeight, timeStyle.fontWeight);
        expect(markStyle.color, timeStyle.color);
        // The time is the size it has without the mark.
        expect(timeStyle.fontSize, style.fontSize);

        // Right after the last digit, with a hair of room.
        expect(
          tester.getTopLeft(mark).dx,
          closeTo(tester.getTopRight(time).dx + 1, 0.01),
        );
        // The top of its digits is the top of the time's digits.
        expect(
          _digitsTop(tester, mark, 1),
          closeTo(_digitsTop(tester, time, scale), 0.6),
        );
      });
    }

    testWidgets('the mark is never smaller than 9, however small the time is', (
      tester,
    ) async {
      final small = AppType.caption;
      await _pump(tester, AzClock('03:58', nextDay: true, style: small));

      // 0.65 of 12 is 7.8, which cannot be read.
      expect(
        tester.widget<Text>(find.text('+1')).style!.fontSize,
        AzClock.minMarkSize,
      );
    });

    for (final scale in [1.0, 1.3, 1.6, 2.0]) {
      testWidgets('hung into a room of 14, the mark grows with the text only as far as the room holds it, at a text size of $scale', (
        tester,
      ) async {
        await _pump(
          tester,
          AzClock('03:58', nextDay: true, hang: true, room: 14, style: style),
          scale: scale,
        );
        final time = find.text('03:58');
        final mark = find.text('+1');

        // The usual size at the usual text size, and no more than 10 after that:
        // (14 less the 1.5 that is kept clear) over how wide a "+1" is for its size.
        final expected = scale == 1.0 ? 9.1 : 10.0;
        expect(tester.getRect(mark).height, closeTo(expected, 0.2));
        // It lies in the room: its right edge is at least 1.5 short of the end of the
        // 14 that the time leaves it.
        expect(
          tester.getRect(mark).right - tester.getTopRight(time).dx,
          lessThanOrEqualTo(14 - 1.5 + 0.5),
        );
        expect(tester.getTopLeft(mark).dx, closeTo(tester.getTopRight(time).dx, 0.01));
      });
    }

    testWidgets('hung, the mark takes no room: the clock is as wide as the time alone', (
      tester,
    ) async {
      await _pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: 120,
              child: Align(
                alignment: Alignment.centerRight,
                child: AzClock('03:58', nextDay: true, hang: true, style: style),
              ),
            ),
            SizedBox(
              width: 120,
              child: Align(
                alignment: Alignment.centerRight,
                child: AzClock('17:10', style: style),
              ),
            ),
          ],
        ),
      );

      final night = find.text('03:58');
      final plain = find.text('17:10');
      // Both stop at the same edge, so a column of times stays level.
      expect(
        tester.getTopRight(night).dx,
        closeTo(tester.getTopRight(plain).dx, 0.01),
      );
      expect(
        tester.getSize(find.byType(AzClock).first),
        tester.getSize(night),
      );
      // The mark is outside it, to its right.
      expect(
        tester.getTopLeft(find.text('+1')).dx,
        closeTo(tester.getTopRight(night).dx, 0.01),
      );
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('as a piece of a line of text it ends the line, is a part of its size scaled once, and is as high as the digits, at a text size of $scale', (
        tester,
      ) async {
        final line = AppType.bodyStrong;
        await _pump(
          tester,
          Text.rich(
            TextSpan(text: 'Ra · 03:58:10', children: [AzClock.markSpan(line)]),
            style: line,
          ),
          scale: scale,
        );

        final text = find.textContaining('Ra · 03:58:10');
        final mark = find.text('+1');
        expect(text, findsOneWidget);
        expect(mark, findsOneWidget);
        expect(tester.getRect(mark).right, closeTo(tester.getRect(text).right, 1.5));
        // The mark is 0.65 of the line's size, as the text size makes it and no more:
        // a line of text scales a widget span itself, and a mark that scaled itself too
        // would be (scale squared) as large.
        expect(
          tester.getRect(mark).height,
          closeTo(line.fontSize! * AzClock.markScale * scale, 0.5),
        );
        // Its digits begin where the digits of the line begin.
        expect(
          _digitsTop(tester, mark, scale),
          closeTo(_digitsTop(tester, text, scale), 0.7),
        );
        expect(find.textContaining('hôm sau'), findsNothing);
      });
    }
  });

  group('AzTimeCell with a time after midnight', () {
    Widget pair({
      required AzTimeCellSize size,
      required double width,
      double gap = 10,
    }) => SizedBox(
      width: width,
      child: AzTimePair(
        gap: gap,
        first: AzTimeCell(label: 'Giờ vào', value: '18:30', size: size),
        second: AzTimeCell(
          label: 'Giờ ra',
          value: '03:58',
          nextDay: true,
          size: size,
        ),
      ),
    );

    for (final scale in [1.0, 1.3]) {
      testWidgets('the tile of the narrowest sheet, 155 wide on a phone of 360, holds "03:58" and its "+1" whole at a text size of $scale', (
        tester,
      ) async {
        // The sheet is 360 less 20 on each side, and the pair gives each tile
        // half of what is left after its gap.
        await _pump(
          tester,
          pair(size: AzTimeCellSize.compact, width: 320),
          window: _narrowPhone,
          scale: scale,
        );
        expect(tester.getSize(find.byType(AzTimeCell).last).width, closeTo(155, 0.01));

        expectNightTile(tester, time: '03:58', arrival: '18:30', scale: scale);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the large tile under a tablet\'s calendar holds it whole at the largest text size', (
      tester,
    ) async {
      await _pump(
        tester,
        pair(size: AzTimeCellSize.large, width: 380, gap: 12),
        window: _tabletUpright,
        scale: 1.3,
      );

      expectNightTile(
        tester,
        time: '03:58',
        arrival: '18:30',
        scale: 1.3,
        padding: 14,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tile that is far too narrow makes the time smaller, and does not cut it', (
      tester,
    ) async {
      await _pump(tester, pair(size: AzTimeCellSize.compact, width: 160));

      final tile = find.ancestor(
        of: find.text('Giờ ra'),
        matching: find.byType(AzTimeCell),
      );
      final time = find.descendant(of: tile, matching: find.text('03:58'));
      final mark = find.descendant(of: tile, matching: find.text('+1'));
      final painter = TextPainter(
        text: TextSpan(text: '03:58', style: tester.widget<Text>(time).style),
        textDirection: TextDirection.ltr,
      )..layout();

      expect(tester.getRect(time).width, lessThan(painter.width));
      // Whole, inside the tile's own padding.
      final box = tester.getRect(tile);
      expect(tester.getRect(time).left, greaterThanOrEqualTo(box.left + 12 - 0.5));
      expect(tester.getRect(mark).right, lessThanOrEqualTo(box.right - 12 + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the tile is as tall with the mark as without it', (tester) async {
      await _pump(
        tester,
        const Column(
          children: [
            SizedBox(
              width: 155,
              child: AzTimeCell(label: 'Giờ ra', value: '17:10'),
            ),
            SizedBox(
              width: 155,
              child: AzTimeCell(label: 'Giờ ra', value: '03:58', nextDay: true),
            ),
          ],
        ),
        scale: 1.3,
      );

      final cells = find.byType(AzTimeCell);
      expect(
        tester.getSize(cells.at(1)).height,
        closeTo(tester.getSize(cells.at(0)).height, 0.01),
      );
    });

    testWidgets('a mark with no time draws nothing: an unknown time is left empty', (
      tester,
    ) async {
      await _pump(
        tester,
        const SizedBox(
          width: 155,
          child: AzTimeCell(label: 'Giờ ra', value: null, nextDay: true),
        ),
      );

      expect(find.text('+1'), findsNothing);
    });
  });
}
