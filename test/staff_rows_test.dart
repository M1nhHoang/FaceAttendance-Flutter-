import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/staff/staff_controls.dart';
import 'package:flutter_application_1/pages/staff/staff_rows.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// One row of the Nhân sự list on its own: where its tag stands, whether the name
/// and the line under it are whole, and what the tag looks like.
///
/// The row decides where the tag goes by measuring the text, at the text size the
/// person has set on the phone. These tests set that size and the width, and look
/// at where things end up, because a name cut short by an ellipsis is not an error
/// anything reports.

Future<void> _loadFonts() async {
  final loader = FontLoader('Inter');
  for (final weight in [400, 500, 600, 700]) {
    loader.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  await loader.load();
}

Employee _person(
  int id,
  String name, {
  String? position,
  bool active = true,
  bool? face = true,
}) => Employee.fromJson({
  'id': id,
  'employee_code': 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'position': position,
  'team': 'AZ',
  'status': active ? 'active' : 'inactive',
  'role': 'employee',
  'face_enrolled': face,
});

/// A row [rowWidth] across, in the app's theme.
Widget _app(Employee person, {required double rowWidth}) {
  return MaterialApp(
    theme: AppTheme.build(),
    home: Scaffold(
      backgroundColor: AppPalette.page,
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: rowWidth,
          child: StaffRow(
            employee: person,
            first: true,
            selected: false,
            showChevron: true,
            onTap: () {},
          ),
        ),
      ),
    ),
  );
}

/// The row of a phone [page] wide: the list has 16 on each side of it, and 24 on a
/// tablet.
double _rowWidth(double page) => page < 560 ? page - 32 : page - 48;

/// The row of [person] on a window [page] wide, with the system's text at [scale].
Future<void> _pump(
  WidgetTester tester,
  Employee person, {
  double page = 390,
  double scale = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(_app(person, rowWidth: _rowWidth(page)));
  await tester.pump();
}

Finder _name(Employee person) => find.text(person.fullName);
Finder _caption(String text) => find.text(text);
Finder get _tag => find.byType(StaffRowTag);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  group('where the tag goes', () {
    testWidgets('beside a name that fits, as board 14 has it', (tester) async {
      final person = _person(30, 'Trần Văn An', position: 'IT', face: false);
      await _pump(tester, person);

      expect(_tag, findsOneWidget);
      // To the right of the name, and level with the two lines.
      expect(
        tester.getTopLeft(_tag).dx,
        greaterThanOrEqualTo(tester.getTopRight(_name(person)).dx),
      );
      final text = Rect.fromPoints(
        tester.getTopLeft(_name(person)),
        tester.getBottomRight(_caption('IT · NV0030')),
      );
      expect(tester.getCenter(_tag).dy, closeTo(text.center.dy, 1));
    });

    testWidgets('under the line at the text size of the verifier\'s finding', (
      tester,
    ) async {
      // The phone and the text size of the verifier's finding: 411 across, 1.3.
      final person = _person(
        32,
        'Đặng Nguyễn Khánh Quỳnh',
        position: 'IT',
        face: false,
      );
      await _pump(tester, person, page: 411, scale: 1.3);

      expect(
        tester.getTopLeft(_tag).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(_caption('IT · NV0032')).dy),
      );
      expect(tester.getTopLeft(_tag).dx, tester.getTopLeft(_name(person)).dx);
      expect(tester.widget<Text>(_name(person)).maxLines, isNull);
    });

    testWidgets(
      'under the line when the name would need two lines beside the tag',
      (tester) async {
        // Seen on a phone 390 across (2026-11-25): "S7 Thu Nghiem" was broken
        // after "Thu" to leave room for the pill, which is about 130 wide. The
        // name takes two lines in the 105 that are left, so the tag goes under.
        final person = _person(
          31,
          'Nguyễn Thị Thanh Phương',
          position: 'Kế toán',
          face: false,
        );
        await _pump(tester, person);

        // The name is on one line: 20 high, as the type sets it.
        expect(tester.getSize(_name(person)).height, closeTo(20, 0.01));
        expect(
          tester.getTopLeft(_tag).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(_caption('Kế toán · NV0031')).dy,
          ),
        );
        expect(tester.getTopLeft(_tag).dx, tester.getTopLeft(_name(person)).dx);
      },
    );

    testWidgets(
      'a name that fits has the tag beside it at the normal size and not at 1.3',
      (tester) async {
        final person = _person(32, 'Trần Văn An', position: 'IT', face: false);

        await _pump(tester, person, page: 411);
        expect(
          tester.getTopLeft(_tag).dx,
          greaterThan(tester.getTopRight(_name(person)).dx),
          reason: 'normal size: 126 left for a name 88 wide',
        );

        await _pump(tester, person, page: 411, scale: 1.3);
        expect(
          tester.getTopLeft(_tag).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(_caption('IT · NV0032')).dy,
          ),
          reason: '1.3 times: 93 left for a name 111 wide',
        );
        expect(tester.getSize(_name(person)).height, closeTo(26, 0.01));
      },
    );

    testWidgets('under the line when the line itself would need two', (
      tester,
    ) async {
      // A position as long as this one is a line of its own to the code at the
      // end of it; cut short, it would lose the code.
      final person = _person(
        33,
        'Đặng Nguyễn Khánh Quỳnh',
        position: 'Hành chính đào tạo',
        face: false,
      );
      await _pump(tester, person);

      final caption = _caption('Hành chính đào tạo · NV0033');
      expect(tester.getSize(caption).height, closeTo(16, 0.01));
      expect(
        tester.getTopLeft(_tag).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(caption).dy),
      );
    });

    testWidgets(
      'under the code when a person has no position and a long name',
      (tester) async {
        final person = _person(34, 'Nguyễn Thị Thanh Phương Anh', face: false);
        await _pump(tester, person, page: 360, scale: 1.6);

        expect(
          tester.getTopLeft(_tag).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(_caption('NV0034')).dy),
        );
      },
    );

    testWidgets('a row with no tag has nothing to place', (tester) async {
      await _pump(tester, _person(35, 'Trần Văn An', position: 'IT'));

      expect(_tag, findsNothing);
    });
  });

  group('the name and the line under it are never cut', () {
    // Everybody the sweep puts in a row: short names, long ones, one very long,
    // a position as long as a sentence, and a person with no position.
    final people = <(String, String?)>[
      ('Trần Văn An', 'IT'),
      ('Nguyễn Thị Thanh Phương', 'Kế toán'),
      ('Đặng Nguyễn Khánh Quỳnh', 'IT'),
      ('Đặng Nguyễn Khánh Quỳnh', 'Hành chính đào tạo'),
      ('Administrator 1', null),
      ('nguyễn văn tuấn', 'BIM'),
      (
        'Nguyễn Thị Như Ý Hoàng Thuỳ Dương Ngọc Anh',
        'Kỹ sư thiết kế kết cấu công trình',
      ),
    ];

    for (final inactive in [false, true]) {
      final who = inactive
          ? 'of a person who has left'
          : 'of a person with no face';
      testWidgets('a row $who, at four widths and four text sizes', (
        tester,
      ) async {
        var checked = 0;
        for (final (index, (name, position)) in people.indexed) {
          final person = _person(
            40 + index,
            name,
            position: position,
            active: !inactive,
            face: false,
          );
          final caption = [
            if (position != null) position,
            person.employeeCode,
          ].join(' · ');
          for (final page in [360.0, 390.0, 411.0, 601.0]) {
            for (final scale in [1.0, 1.3, 1.6, 2.0]) {
              await _pump(tester, person, page: page, scale: scale);
              final where = '"$name" at $page dp, text $scale';

              expect(tester.takeException(), isNull, reason: where);
              final row = tester.getRect(find.byType(StaffRow));
              final nameBox = tester.getRect(_name(person));
              final tagBox = tester.getRect(_tag);
              final captionBox = tester.getRect(_caption(caption));

              // Whole: no line limit, no ellipsis, and inside the row.
              final nameText = tester.widget<Text>(_name(person));
              expect(nameText.maxLines, isNull, reason: where);
              expect(
                nameText.overflow,
                isNot(TextOverflow.ellipsis),
                reason: where,
              );
              final tagText = tester.widget<Text>(
                find.descendant(of: _tag, matching: find.byType(Text)),
              );
              expect(tagText.maxLines, isNull, reason: where);
              expect(
                nameBox.right,
                lessThanOrEqualTo(row.right),
                reason: where,
              );
              expect(tagBox.right, lessThanOrEqualTo(row.right), reason: where);

              final beside = tagBox.left > nameBox.left + 1;
              if (beside) {
                // The room the row left for the text held the name in one line
                // and the line under it in one.
                expect(
                  nameBox.height,
                  lessThanOrEqualTo(20 * scale + 1),
                  reason: where,
                );
                expect(
                  captionBox.height,
                  lessThanOrEqualTo(16 * scale + 1),
                  reason: where,
                );
              } else {
                expect(
                  tagBox.top,
                  greaterThanOrEqualTo(captionBox.bottom - 0.5),
                  reason: where,
                );
                expect(tagBox.left, nameBox.left, reason: where);
              }
              checked++;
            }
          }
        }
        expect(checked, people.length * 16);
      });
    }
  });

  group('the tag', () {
    testWidgets('of a person who has left is grey, in #475467', (tester) async {
      await _pump(tester, _person(36, 'Lý Thanh Hằng', active: false));

      final tag = tester.widget<StaffRowTag>(_tag);
      expect(tag.label, 'Đã vô hiệu hoá');
      // Board 14: the text is #475467 on #f2f4f7, a shade lighter than the
      // #344054 the grey tags of a profile card use.
      expect(tag.ink, const Color(0xFF475467));
      expect(tag.fill, const Color(0xFFF2F4F7));
      final text = tester.widget<Text>(
        find.descendant(of: _tag, matching: find.byType(Text)),
      );
      expect(text.style?.color, const Color(0xFF475467));
      final box = tester.widget<Container>(
        find.descendant(of: _tag, matching: find.byType(Container)).first,
      );
      expect((box.decoration as BoxDecoration).color, const Color(0xFFF2F4F7));
    });

    testWidgets('of a person with no face is amber', (tester) async {
      await _pump(tester, _person(37, 'Trần Văn An', face: false));

      final tag = tester.widget<StaffRowTag>(_tag);
      expect(tag.label, 'Chưa có khuôn mặt');
      expect(tag.ink, const Color(0xFFB54708));
      expect(tag.fill, const Color(0xFFFFFAEB));
    });

    testWidgets('is 8 either side of its label and 2 above and below', (
      tester,
    ) async {
      await _pump(tester, _person(38, 'Trần Văn An', face: false));

      final label = tester.getSize(
        find.descendant(of: _tag, matching: find.byType(Text)),
      );
      final pill = tester.getSize(_tag);
      expect(pill.width, closeTo(label.width + 16, 0.01));
      expect(pill.height, closeTo(label.height + 4, 0.01));
    });

    testWidgets('is as wide as the row measures it before it is drawn', (
      tester,
    ) async {
      late double measured;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Material(
            child: Align(
              alignment: Alignment.topLeft,
              child: Builder(
                builder: (context) {
                  measured = const StaffRowTag.noFace().widthWith(
                    StaffTextRuler.of(context),
                  );
                  return const StaffRowTag.noFace();
                },
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(_tag).width, closeTo(measured, 0.5));
    });
  });

  group('the ruler', () {
    Future<StaffTextRuler> rulerAt(WidgetTester tester, double scale) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late StaffTextRuler ruler;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Material(
            child: Builder(
              builder: (context) {
                ruler = StaffTextRuler.of(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return ruler;
    }

    testWidgets('finds a text wider, and in more lines, at a larger text size', (
      tester,
    ) async {
      const text = 'Đặng Nguyễn Khánh Quỳnh';
      final normal = await rulerAt(tester, 1);
      final large = await rulerAt(tester, 2);

      // Twice the size is a little under twice the width: the type is laid out
      // in whole pixels at each size, so the ratio is not exact.
      expect(
        large.width(text, AppType.bodyStrong),
        greaterThan(1.8 * normal.width(text, AppType.bodyStrong)),
      );
      expect(normal.lines(text, AppType.bodyStrong, 400), 1);
      expect(normal.lines(text, AppType.bodyStrong, 150), 2);
      expect(
        large.lines(text, AppType.bodyStrong, 150),
        greaterThan(normal.lines(text, AppType.bodyStrong, 150)),
      );
    });
  });

  group('the "+" of the list', () {
    testWidgets('is drawn with the stroke the board gives it, 2.2', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Center(child: StaffAddButton(onPressed: () {})),
          ),
        ),
      );

      final plus = tester.widget<AzIcon>(
        find.descendant(
          of: find.byType(StaffAddButton),
          matching: find.byType(AzIcon),
        ),
      );
      expect(plus.strokeWidth, 2.2);
      expect(plus.size, 24);
      expect(tester.getSize(find.byType(StaffAddButton)), const Size(56, 56));
    });
  });
}
