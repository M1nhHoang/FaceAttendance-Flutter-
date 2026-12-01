/// What the "Giờ ra" tile of a day that ends after midnight has to look like on every
/// window and at every text size, for the tests of the three screens that have it
/// (the employee's own days, the violations list and the admin's list of a day).
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/widgets/widgets.dart';

/// Expects the one "Giờ ra" tile on screen to hold [time] and the small "+1" of a
/// time on the day after the work date, whole.
///
/// The tile used to put words after the time, and cut them off, which is what this
/// is the test of. So the time must be a text of its own with nothing added to it,
/// on one line, at the size and the height of the arrival's time beside it
/// ([arrival]), as wide as that text measures at the system's text size [scale]
/// (that is, not made smaller to fit), and the mark and the time must both lie
/// inside the tile's own padding ([padding], 12 for the tile of a panel and 14 for
/// the large one under a tablet's calendar). The mark is smaller than the time, to
/// the right of its last digit and above its middle.
void expectNightTile(
  WidgetTester tester, {
  required String time,
  required String arrival,
  required double scale,
  double padding = 12,
}) {
  final tile = find.ancestor(
    of: find.text('Giờ ra'),
    matching: find.byType(AzTimeCell),
  );
  expect(tile, findsOneWidget, reason: 'there is one "Giờ ra" tile');
  final out = find.descendant(of: tile, matching: find.text(time));
  final mark = find.descendant(of: tile, matching: find.text('+1'));
  expect(out, findsOneWidget, reason: 'the time is a text of its own: "$time"');
  expect(mark, findsOneWidget, reason: 'the "+1" is a text of its own');

  // Not cut off: one line, and nothing of it beyond the tile's own padding.
  expect(tester.renderObject<RenderParagraph>(out).didExceedMaxLines, isFalse);
  final box = tester.getRect(tile);
  expect(tester.getRect(out).left, greaterThanOrEqualTo(box.left + padding - 0.5));
  expect(tester.getRect(mark).right, lessThanOrEqualTo(box.right - padding + 0.5));

  // Not made smaller to fit: as wide as the same text measures at this text size.
  final painter = TextPainter(
    text: TextSpan(text: time, style: tester.widget<Text>(out).style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(scale),
  )..layout();
  expect(tester.getRect(out).width, closeTo(painter.width, 0.5));

  // The size and the height of the arrival's time, which has no mark.
  final first = find.descendant(
    of: find.ancestor(of: find.text('Giờ vào'), matching: find.byType(AzTimeCell)),
    matching: find.text(arrival),
  );
  expect(first, findsOneWidget, reason: 'the arrival "$arrival" is in its tile');
  expect(
    tester.widget<Text>(out).style!.fontSize,
    tester.widget<Text>(first).style!.fontSize,
  );
  expect(tester.getRect(out).height, closeTo(tester.getRect(first).height, 0.5));
  // The mark does not make the line any taller.
  expect(
    tester.getSize(find.descendant(of: tile, matching: find.byType(FittedBox)).first).height,
    closeTo(tester.getSize(first).height, 0.5),
  );

  // The mark is a small part of its own, at the top right of the time: smaller than
  // it, both as drawn (the mark's style has the size it was scaled to, the time's has
  // the size before the text size is applied).
  expect(
    tester.widget<Text>(mark).style!.fontSize!,
    lessThan(tester.widget<Text>(out).style!.fontSize! * scale),
  );
  expect(
    tester.getTopLeft(mark).dx,
    greaterThanOrEqualTo(tester.getTopRight(out).dx - 0.5),
  );
  expect(tester.getCenter(mark).dy, lessThan(tester.getCenter(out).dy));

  // And nothing on the page says it in words.
  expect(find.textContaining('hôm sau'), findsNothing);
}
