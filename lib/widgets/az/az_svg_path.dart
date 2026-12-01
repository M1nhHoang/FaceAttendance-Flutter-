import 'dart:ui';

/// Turns SVG path data -- the `d` attribute, "M3 12a9 9 0 1 0 3-6.7" -- into a
/// [Path] in the same coordinates.
///
/// The redesign boards draw their icons as SVG line art, and this app has no SVG
/// package. Material's icons are a different set: the history clock, the
/// settings gear and the users pair would each come out as a different shape from
/// the board, on the one element that appears on every screen. A path parser is
/// about a hundred lines and keeps the icons identical to the design.
///
/// Every command SVG defines for paths is understood, absolute and relative:
/// M L H V C S Q T A Z. Numbers can run together the way minified SVG writes them
/// ("1.7-.3", ".1.1", "0 0 1-2.8 2.8"), and the arc flags may have no separator
/// after them. Anything else throws a [FormatException] that names the position.
Path parseSvgPath(String data) {
  final reader = _Reader(data);
  final path = Path();

  var command = '';
  // The current point, and where the current sub-path began (what Z returns to).
  var x = 0.0, y = 0.0;
  var startX = 0.0, startY = 0.0;
  // The control point of the previous curve, which S and T reflect. It is only
  // meaningful straight after a curve of the matching kind.
  Offset? lastCubic;
  Offset? lastQuad;

  while (reader.hasMore) {
    final letter = reader.takeCommand();
    if (letter != null) {
      command = letter;
    } else if (command.isEmpty) {
      throw FormatException(
        'SVG path data must begin with a command',
        data,
        reader.position,
      );
    } else if (command == 'Z' || command == 'z') {
      throw FormatException(
        'A number cannot follow a close-path command',
        data,
        reader.position,
      );
    }

    final relative = command == command.toLowerCase();
    final dx = relative ? x : 0.0;
    final dy = relative ? y : 0.0;

    switch (command.toUpperCase()) {
      case 'M':
        {
          x = reader.number() + dx;
          y = reader.number() + dy;
          path.moveTo(x, y);
          startX = x;
          startY = y;
          // Further coordinate pairs after a move are line-tos, relative when
          // the move was.
          command = relative ? 'l' : 'L';
          lastCubic = lastQuad = null;
        }
      case 'L':
        {
          x = reader.number() + dx;
          y = reader.number() + dy;
          path.lineTo(x, y);
          lastCubic = lastQuad = null;
        }
      case 'H':
        {
          x = reader.number() + dx;
          path.lineTo(x, y);
          lastCubic = lastQuad = null;
        }
      case 'V':
        {
          y = reader.number() + dy;
          path.lineTo(x, y);
          lastCubic = lastQuad = null;
        }
      case 'C':
        {
          final x1 = reader.number() + dx, y1 = reader.number() + dy;
          final x2 = reader.number() + dx, y2 = reader.number() + dy;
          final ex = reader.number() + dx, ey = reader.number() + dy;
          path.cubicTo(x1, y1, x2, y2, ex, ey);
          lastCubic = Offset(x2, y2);
          lastQuad = null;
          x = ex;
          y = ey;
        }
      case 'S':
        {
          final previous = lastCubic;
          final x1 = previous == null ? x : 2 * x - previous.dx;
          final y1 = previous == null ? y : 2 * y - previous.dy;
          final x2 = reader.number() + dx, y2 = reader.number() + dy;
          final ex = reader.number() + dx, ey = reader.number() + dy;
          path.cubicTo(x1, y1, x2, y2, ex, ey);
          lastCubic = Offset(x2, y2);
          lastQuad = null;
          x = ex;
          y = ey;
        }
      case 'Q':
        {
          final x1 = reader.number() + dx, y1 = reader.number() + dy;
          final ex = reader.number() + dx, ey = reader.number() + dy;
          path.quadraticBezierTo(x1, y1, ex, ey);
          lastQuad = Offset(x1, y1);
          lastCubic = null;
          x = ex;
          y = ey;
        }
      case 'T':
        {
          final previous = lastQuad;
          final x1 = previous == null ? x : 2 * x - previous.dx;
          final y1 = previous == null ? y : 2 * y - previous.dy;
          final ex = reader.number() + dx, ey = reader.number() + dy;
          path.quadraticBezierTo(x1, y1, ex, ey);
          lastQuad = Offset(x1, y1);
          lastCubic = null;
          x = ex;
          y = ey;
        }
      case 'A':
        {
          final rx = reader.number(), ry = reader.number();
          final rotation = reader.number();
          final largeArc = reader.flag(), sweep = reader.flag();
          final ex = reader.number() + dx, ey = reader.number() + dy;
          // `clockwise` is SVG's sweep flag: 1 means the arc is drawn in the
          // direction of increasing angle, which on a y-down screen is clockwise.
          path.arcToPoint(
            Offset(ex, ey),
            radius: Radius.elliptical(rx.abs(), ry.abs()),
            rotation: rotation,
            largeArc: largeArc,
            clockwise: sweep,
          );
          lastCubic = lastQuad = null;
          x = ex;
          y = ey;
        }
      case 'Z':
        {
          path.close();
          x = startX;
          y = startY;
          lastCubic = lastQuad = null;
        }
      default:
        throw FormatException(
          'Unknown SVG path command "$command"',
          data,
          reader.position - 1,
        );
    }
  }
  return path;
}

/// A cursor over path data that reads one token at a time.
class _Reader {
  _Reader(this.text);

  final String text;
  int position = 0;

  static const String _commands = 'MmLlHhVvCcSsQqTtAaZz';

  // Digits with an optional fraction, or a bare fraction, then an optional
  // exponent. A sign belongs to the number that follows it, which is how
  // "1.7-.3" reads as two numbers.
  static final RegExp _number = RegExp(
    r'[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?',
  );

  /// Whether anything but separators is left to read.
  bool get hasMore {
    while (position < text.length) {
      final unit = text.codeUnitAt(position);
      final separator =
          unit == 0x20 ||
          unit == 0x2C ||
          unit == 0x09 ||
          unit == 0x0A ||
          unit == 0x0D;
      if (!separator) return true;
      position++;
    }
    return false;
  }

  /// Consumes a command letter if the next token is one.
  String? takeCommand() {
    final char = text[position];
    if (!_commands.contains(char)) return null;
    position++;
    return char;
  }

  double number() {
    if (!hasMore) {
      throw FormatException('SVG path data ended early', text, position);
    }
    final match = _number.matchAsPrefix(text, position);
    if (match == null) {
      throw FormatException('Expected a number', text, position);
    }
    position = match.end;
    var token = match.group(0)!;
    if (token.endsWith('.')) token = '${token}0';
    return double.parse(token);
  }

  /// An arc flag: a single `0` or `1`, which minified SVG does not separate from
  /// what follows it.
  bool flag() {
    if (!hasMore) {
      throw FormatException('SVG path data ended early', text, position);
    }
    final char = text[position];
    if (char != '0' && char != '1') {
      throw FormatException('Expected an arc flag, 0 or 1', text, position);
    }
    position++;
    return char == '1';
  }
}
