import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/widgets/az/az_icon.dart';
import 'package:flutter_application_1/widgets/az/az_icons.dart';
import 'package:flutter_application_1/widgets/az/az_svg_path.dart';

/// The path parser behind every icon of the redesign, and the icons themselves.
///
/// A bounding box is the cheapest honest check that a path went where it was told
/// to: a missed sign or a flag read as a number moves a corner and the box shows
/// it.
Matcher _rect(double l, double t, double r, double b) => predicate<Rect>(
  (box) =>
      (box.left - l).abs() < 0.01 &&
      (box.top - t).abs() < 0.01 &&
      (box.right - r).abs() < 0.01 &&
      (box.bottom - b).abs() < 0.01,
  'is the rectangle ($l, $t, $r, $b)',
);

/// The box a path really covers, found by walking along it.
///
/// `Path.getBounds` is not that: it is taken from the control points, and the
/// conic curves an arc becomes have control points far outside the arc. The
/// history icon's arc stays inside 3 to 21 on both axes and `getBounds` reports
/// -2.4 to 25.3. The step is 0.005, so a corner can be missed by less than the
/// 0.01 the checks allow.
Rect _tight(Path path) {
  const step = 0.005;
  var left = double.infinity, top = double.infinity;
  var right = -double.infinity, bottom = -double.infinity;
  void take(Offset p) {
    left = math.min(left, p.dx);
    top = math.min(top, p.dy);
    right = math.max(right, p.dx);
    bottom = math.max(bottom, p.dy);
  }

  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += step) {
      take(metric.getTangentForOffset(d)!.position);
    }
    take(metric.getTangentForOffset(metric.length)!.position);
  }
  return left.isFinite ? Rect.fromLTRB(left, top, right, bottom) : Rect.zero;
}

Rect _bounds(String data) => _tight(parseSvgPath(data));

void main() {
  group('lines', () {
    test('absolute', () {
      expect(_bounds('M0 0L10 0L10 10z'), _rect(0, 0, 10, 10));
    });

    test('relative, and H and V in both cases', () {
      expect(_bounds('m1 1l2 0v3h-2z'), _rect(1, 1, 3, 4));
      expect(_bounds('M1 1H5V6h-1v-1'), _rect(1, 1, 5, 6));
    });

    test('numbers after a move are line-tos, relative when the move was', () {
      expect(_bounds('M0 0 5 5'), _rect(0, 0, 5, 5));
      expect(_bounds('m1 1 2 2 2 -1'), _rect(1, 1, 5, 3));
    });

    test('numbers that run together', () {
      // ".5.5" is 0.5 and 0.5; "-.5" follows "1.5" with no separator.
      expect(_bounds('M.5.5L1.5-.5'), _rect(0.5, -0.5, 1.5, 0.5));
    });

    test('commas and line breaks separate like spaces', () {
      expect(_bounds('M0,0\nL3,\t4'), _rect(0, 0, 3, 4));
    });

    test('close returns to the start of the sub-path', () {
      // After z the next relative move starts from (0, 0), not from (4, 4).
      expect(_bounds('M0 0L4 4zm1 0l1 0'), _rect(0, 0, 4, 4));
    });
  });

  group('curves', () {
    test('a cubic stays inside its control box', () {
      final box = _bounds('M0 0C0 10 10 10 10 0');
      expect(box.left, closeTo(0, 0.01));
      expect(box.right, closeTo(10, 0.01));
      expect(box.top, closeTo(0, 0.01));
      expect(box.bottom, lessThanOrEqualTo(10));
      expect(box.bottom, greaterThan(5));
    });

    test('a smooth cubic reflects the previous control point', () {
      // The second curve's first control point is the mirror of (5, 5) about the
      // join (5, 0), that is (5, -5): the shape rises as well as falls.
      final box = _bounds('M0 0C0 5 5 5 5 0S10 -5 10 0');
      expect(box.top, lessThan(-1));
      expect(box.bottom, greaterThan(1));
    });

    test('quadratics and their smooth form', () {
      final box = _bounds('M0 0Q5 10 10 0T20 0');
      expect(box.right, closeTo(20, 0.01));
      expect(box.bottom, greaterThan(2));
      expect(box.top, lessThan(-2));
    });
  });

  group('arcs', () {
    test('two half circles make a circle', () {
      // The boards' circle at (12, 12) with radius 9, as the icons write it.
      expect(
        _bounds('M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0z'),
        _rect(3, 3, 21, 21),
      );
    });

    test('the flags may run into the next number', () {
      // rx 5 ry 5 rotation 0 large 0 sweep 1, then "10 0": a half circle that
      // rises 5 above or falls 5 below its chord.
      final box = _bounds('M0 0a5 5 0 0110 0');
      expect(box.left, closeTo(0, 0.01));
      expect(box.right, closeTo(10, 0.01));
      expect(box.height, closeTo(5, 0.01));
    });

    test('the sweep flag picks the side', () {
      final clockwise = _bounds('M0 0a5 5 0 0 1 10 0');
      final counter = _bounds('M0 0a5 5 0 0 0 10 0');
      expect(clockwise.top, closeTo(-5, 0.01));
      expect(counter.bottom, closeTo(5, 0.01));
    });

    test('a radius too small is scaled up to reach, as SVG says', () {
      final box = _bounds('M0 0a1 1 0 0 1 10 0');
      expect(box.right, closeTo(10, 0.01));
      expect(box.height, closeTo(5, 0.01));
    });

    test('relative arcs', () {
      expect(_bounds('M5 5a2 2 0 0 1 4 0'), _rect(5, 3, 9, 5));
    });
  });

  group('bad data', () {
    test('an unknown command', () {
      expect(() => parseSvgPath('M0 0X1'), throwsFormatException);
    });

    test('a number missing', () {
      expect(() => parseSvgPath('M0'), throwsFormatException);
      expect(() => parseSvgPath('M0 0L5'), throwsFormatException);
    });

    test('no command at the start', () {
      expect(() => parseSvgPath('5 5'), throwsFormatException);
    });

    test('a number after a close', () {
      expect(() => parseSvgPath('M0 0z 5'), throwsFormatException);
    });

    test('a flag that is not 0 or 1', () {
      expect(() => parseSvgPath('M0 0a5 5 0 2 1 10 0'), throwsFormatException);
    });

    test('nothing at all is an empty path', () {
      expect(parseSvgPath('').getBounds(), Rect.zero);
      expect(parseSvgPath('  ').getBounds(), Rect.zero);
    });
  });

  group('the icons', () {
    final all = <String, AzIconData>{
      'arrowLeft': AzIcons.arrowLeft,
      'user': AzIcons.user,
      'phone': AzIcons.phone,
      'mail': AzIcons.mail,
      'briefcase': AzIcons.briefcase,
      'chevronDown': AzIcons.chevronDown,
      'chevronUp': AzIcons.chevronUp,
      'users': AzIcons.users,
      'shield': AzIcons.shield,
      'search': AzIcons.search,
      'chevronRight': AzIcons.chevronRight,
      'plus': AzIcons.plus,
      'checkCircle': AzIcons.checkCircle,
      'history': AzIcons.history,
      'settings': AzIcons.settings,
      'pencil': AzIcons.pencil,
      'refresh': AzIcons.refresh,
      'key': AzIcons.key,
      'ban': AzIcons.ban,
      'lock': AzIcons.lock,
      'eye': AzIcons.eye,
      'copy': AzIcons.copy,
      'download': AzIcons.download,
      'logIn': AzIcons.logIn,
      'logOut': AzIcons.logOut,
      'badgeCheck': AzIcons.badgeCheck,
      'chevronLeft': AzIcons.chevronLeft,
      'close': AzIcons.close,
    };

    test('there are twenty-eight', () => expect(all, hasLength(28)));

    for (final entry in all.entries) {
      test('${entry.key} parses and lies on the 24 grid', () {
        final box = _tight(entry.value.path);
        expect(box.isEmpty, isFalse);
        // A stroke may reach 1 past the box, but the drawing itself is on the grid.
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.top, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(24.01));
        expect(box.bottom, lessThanOrEqualTo(24.01));
      });
    }

    test('the navigation icons are the boards\' shapes', () {
      // check-circle: the circle spans 3 to 21 in both directions.
      final check = _tight(AzIcons.checkCircle.path);
      expect(check.left, closeTo(3, 0.01));
      expect(check.right, closeTo(21, 0.01));
      expect(check.top, closeTo(3, 0.01));
      expect(check.bottom, closeTo(21, 0.01));
      // settings: the gear reaches from 1.3 to 22.7 or so in x, and 2 to 22 in y.
      final gear = _tight(AzIcons.settings.path);
      expect(gear.top, closeTo(1, 1.1));
      expect(gear.bottom, closeTo(23, 1.1));
      // history: the arrow head at (3, 4) and the arc around (12, 12).
      final history = _tight(AzIcons.history.path);
      expect(history.left, closeTo(3, 0.01));
      expect(history.top, closeTo(3, 0.5));
    });

    test('a path is parsed once and shared', () {
      expect(identical(AzIcons.history.path, AzIcons.history.path), isTrue);
    });
  });
}
