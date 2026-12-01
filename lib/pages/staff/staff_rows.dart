import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'staff_roster.dart';

/// The face in a row of the list: the enrolled photograph in a circle, or a
/// stand-in that says why there is none.
///
/// Three looks, as board 14 draws them. A person with a face has the photograph
/// (the grey disc with the person's outline is what shows until it arrives, and
/// when the server has no image to give, which is the case for some people who are
/// recognised nonetheless). A person with no enrolled face has a dashed ring round
/// the outline. A person who has left has a paler disc: their face rows were
/// removed when they were deactivated, so there is no photograph to ask for and
/// none is asked for.
class StaffAvatar extends StatelessWidget {
  const StaffAvatar({super.key, required this.employee, this.size = 40});

  final Employee employee;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!employee.isActive) {
      return AzFaceTile(
        size: size,
        circle: true,
        background: AppPalette.fill,
        child: _person(AppPalette.lineStrong, 22),
      );
    }

    // `== false` on purpose: null is a server that did not say, and a request for
    // the photograph is the way to find out.
    if (employee.faceEnrolled == false) {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: const _DashedRingPainter(
            color: AppPalette.lineStrong,
            width: 1.5,
          ),
          child: _person(AppPalette.ink5, 20),
        ),
      );
    }

    return AzFaceTile(
      size: size,
      circle: true,
      background: AppPalette.avatar,
      child: AuthImage.face(
        employee.id,
        size: size,
        // The tile clips the photograph to its own circle.
        circle: false,
        fallback: _person(AppPalette.ink5, 22),
      ),
    );
  }

  static Widget _person(Color color, double size) => Center(
    child: AzIcon(AzIcons.user, size: size, strokeWidth: 1.6, color: color),
  );
}

/// A ring of dashes, as a browser draws `border: 1.5px dashed` on a circle: each
/// dash three widths long and a gap two, the gap stretched a little so that a whole
/// number of dashes goes all the way round.
class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter({required this.color, required this.width});

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - width) / 2;
    final dash = width * 3;
    final count = math.max(
      1,
      (2 * math.pi * radius / (dash + width * 2)).round(),
    );
    final period = 2 * math.pi / count;
    final sweep = dash / radius;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color
      ..isAntiAlias = true;
    final bounds = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    for (var i = 0; i < count; i++) {
      canvas.drawArc(bounds, -math.pi / 2 + i * period, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) =>
      old.color != color || old.width != width;
}

/// Measures text the way the `Text` widgets of a row will draw it: in the style
/// they inherit, at the text size and weight the person has set on the phone.
///
/// A row cannot know where to put its tag from the width alone. The same 330 across
/// holds a name and a tag at the normal size and cannot at 1.3 times it, so the
/// row asks how many lines the name would take in the room the tag leaves.
class StaffTextRuler {
  const StaffTextRuler({
    required this.base,
    required this.scaler,
    required this.bold,
    required this.direction,
  });

  /// The ruler for the `Text` widgets built under [context].
  factory StaffTextRuler.of(BuildContext context) => StaffTextRuler(
    base: DefaultTextStyle.of(context).style,
    scaler: MediaQuery.textScalerOf(context),
    bold: MediaQuery.boldTextOf(context),
    direction: Directionality.of(context),
  );

  /// The style a `Text` starts from.
  final TextStyle base;
  final TextScaler scaler;

  /// The system's "bold text" setting, which `Text` applies to every style.
  final bool bold;
  final TextDirection direction;

  TextPainter _painter(String text, TextStyle style, {int? maxLines}) {
    var resolved = base.merge(style);
    if (bold) {
      resolved = resolved.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    return TextPainter(
      text: TextSpan(text: text, style: resolved),
      textDirection: direction,
      textScaler: scaler,
      maxLines: maxLines,
    );
  }

  /// How wide [text] is on one line.
  double width(String text, TextStyle style) {
    final painter = _painter(text, style, maxLines: 1)..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// How many lines [text] takes when it is given [width] across.
  int lines(String text, TextStyle style, double width) {
    final painter = _painter(text, style)..layout(maxWidth: width);
    final count = painter.computeLineMetrics().length;
    painter.dispose();
    return count;
  }
}

/// The small pill at the right of a row: "Đã vô hiệu hoá" for a person who has
/// left, "Chưa có khuôn mặt" for a person the server has no face for.
///
/// It is drawn here and not with `AzTag` because the pills of a row are not the
/// pills of a profile: board 14 sets the grey one in `#475467`, a shade lighter
/// than the `#344054` of the grey tags in a profile card, and `AzTag` has only the
/// second. The numbers are `AzTag`'s own (8 across, 2 above and below, the 12 on 18
/// type), so a pill can be measured before it is drawn, which the row does to
/// decide where it goes.
class StaffRowTag extends StatelessWidget {
  const StaffRowTag(
    this.label, {
    super.key,
    required this.fill,
    required this.ink,
  });

  /// A person who has left: the grey pill.
  const StaffRowTag.gone({Key? key})
    : this(
        'Đã vô hiệu hoá',
        key: key,
        fill: AppPalette.fill,
        ink: AppPalette.ink3,
      );

  /// A person with no enrolled face: the amber pill.
  const StaffRowTag.noFace({Key? key})
    : this(
        'Chưa có khuôn mặt',
        key: key,
        fill: AppPalette.warnSoft,
        ink: AppPalette.warn,
      );

  final String label;
  final Color fill;
  final Color ink;

  /// Between the edge of the pill and its label, on each side.
  static const double across = 8;

  /// How wide the pill is once drawn: its label on one line, and [across] on
  /// either side of it.
  double widthWith(StaffTextRuler ruler) =>
      ruler.width(label, AppType.tag) + 2 * across;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: across, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(9999),
      ),
      // No line limit and no ellipsis. Beside a name the pill is given room for
      // its label on one line (see `StaffRow`); under the name, at a text size
      // so large that even the whole width is short of that, the label takes a
      // second line and is not cut.
      child: Text(label, style: AppType.tag.copyWith(color: ink)),
    );
  }
}

/// One person in the list: the face, the name, "chức vụ · mã", and on the right
/// what needs saying about them (a person who has left, a person with no face) and
/// a chevron where the row opens a page.
///
/// 64 tall at the least, as the boards draw it. The name and the line under it are
/// never cut short: where the boards end a name with an ellipsis this row lets it
/// take another line, because a name is the one thing a roster must not shorten,
/// and the boards' names are all short ones. A person who has left is drawn paler,
/// and is still a row that can be opened.
///
/// The tag stands beside the name, as in board 14, only when the name still takes
/// one line and the line under it one in the room that is left. Otherwise the tag
/// goes under the line, where the name has the whole width. A name is not broken
/// in two to make room for a tag: the pill "Chưa có khuôn mặt" is about 130 wide,
/// which leaves a phone's name only about 100, and a list in which most names
/// were broken at random (and which is what the roster looks like while the
/// faces are being enrolled) is harder to scan than one whose tags all stand
/// under the line. The room depends on the text size the person has chosen as
/// much as on the width of the row, so it is measured and not guessed (decision
/// D63).
class StaffRow extends StatelessWidget {
  const StaffRow({
    super.key,
    required this.employee,
    required this.first,
    required this.selected,
    required this.showChevron,
    required this.onTap,
  });

  final Employee employee;

  /// The first of its card: the others have a hairline above them.
  final bool first;

  /// The row whose profile is open beside the list, or, in a single column, the
  /// person who was just added (decision D125).
  final bool selected;

  /// A chevron at the right: the row opens a page, and not a panel beside it.
  final bool showChevron;

  final VoidCallback onTap;

  static const double minHeight = 64;

  // The parts of a row, as board 14 sets them.
  static const double _face = 40;
  static const double _gap = 12;
  static const double _chevron = 18;

  /// The most lines a name may take beside the tag: one. Seen on a phone (2026-11-25):
  /// with two, "S7 Thu Nghiem" was broken after "Thu" to make room for the pill.
  static const int _nameLinesBeside = 1;

  @override
  Widget build(BuildContext context) {
    final inactive = !employee.isActive;
    final name = employee.displayName;
    final subtitle = staffSubtitle(employee);
    final tag = _tag(inactive);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppPalette.accentTint : AppPalette.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: minHeight),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppPalette.lineSoft)),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final beside =
                    tag != null &&
                    _tagFitsBeside(
                      StaffTextRuler.of(context),
                      constraints.maxWidth,
                      name,
                      subtitle,
                      tag,
                    );
                return Row(
                  children: [
                    StaffAvatar(employee: employee),
                    const SizedBox(width: _gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            style: AppType.bodyStrong.copyWith(
                              color: inactive
                                  ? AppPalette.ink4
                                  : AppPalette.ink,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              style: AppType.caption.copyWith(
                                color: inactive
                                    ? AppPalette.ink5
                                    : AppPalette.ink4,
                              ),
                            ),
                          if (tag != null && !beside) ...[
                            const SizedBox(height: 4),
                            tag,
                          ],
                        ],
                      ),
                    ),
                    if (tag != null && beside) ...[
                      const SizedBox(width: _gap),
                      tag,
                    ],
                    if (showChevron) ...[
                      const SizedBox(width: _gap),
                      const AzIcon(
                        AzIcons.chevronRight,
                        size: _chevron,
                        color: AppPalette.ink5,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Whether [tag] can stand beside the name and leave the name and the line under
  /// it whole, in a row [width] wide inside its padding. The room for the text is
  /// what the face, the gaps, the tag and the chevron leave of it.
  bool _tagFitsBeside(
    StaffTextRuler ruler,
    double width,
    String name,
    String subtitle,
    StaffRowTag tag,
  ) {
    final room =
        width -
        _face -
        _gap -
        _gap -
        tag.widthWith(ruler) -
        (showChevron ? _gap + _chevron : 0) -
        // A little to spare, for the rounding of the type.
        1;
    if (room <= 0) return false;
    if (ruler.lines(name, AppType.bodyStrong, room) > _nameLinesBeside) {
      return false;
    }
    return subtitle.isEmpty ||
        ruler.lines(subtitle, AppType.caption, room) <= 1;
  }

  /// What is worth saying about this person next to their name. A person who has
  /// left needs no second tag for their face: it was removed with the account, and
  /// "Đã vô hiệu hoá" already says so.
  StaffRowTag? _tag(bool inactive) {
    if (inactive) return const StaffRowTag.gone();
    if (employee.faceEnrolled == false) return const StaffRowTag.noFace();
    return null;
  }
}

/// A group of the list: its name and how many people are under it, then a white
/// card with a row for each of them.
class StaffGroupSection extends StatelessWidget {
  const StaffGroupSection({
    super.key,
    required this.group,
    required this.selectedId,
    required this.showChevron,
    required this.onTap,
  });

  final StaffGroup group;

  /// The person whose profile is open beside the list, or, in a single column, the
  /// person who was just added (decision D125), if there is one.
  final int? selectedId;
  final bool showChevron;
  final ValueChanged<Employee> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text.rich(
            TextSpan(
              text: '${group.title} ',
              children: [
                TextSpan(
                  text: '${group.count}',
                  style: AppType.chipCount.copyWith(color: AppPalette.ink5),
                ),
              ],
            ),
            style: AppType.chip.copyWith(color: AppPalette.ink3),
          ),
        ),
        const SizedBox(height: 8),
        AzCard(
          padding: EdgeInsets.zero,
          clip: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, person) in group.people.indexed)
                StaffRow(
                  key: ValueKey('staff-row-${person.id}'),
                  employee: person,
                  first: index == 0,
                  selected: person.id == selectedId,
                  showChevron: showChevron,
                  onTap: () => onTap(person),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
