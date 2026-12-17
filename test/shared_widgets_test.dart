import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The widgets the redesigned screens share, one test group each.
///
/// What is asserted is what the boards state: the heights, the widths a layout
/// gives to each column, which colour a tone is, what a missing value draws. How
/// they look next to the boards is a different check, made on the emulator.

const _phone = Size(390, 844);
const _tabletUpright = Size(834, 1194);
const _tabletSideways = Size(1194, 834);
const _a9Ratio = 213 / 160;
final _a9Upright = Size(800 / _a9Ratio, 1340 / _a9Ratio);
final _a9Sideways = Size(_a9Upright.height, _a9Upright.width);

void _setWindow(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
}

/// Puts [child] at the top left of a window of [window], under the app's theme.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size window = _phone,
}) async {
  _setWindow(tester, window);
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

Color? _textColor(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).style?.color;

FontWeight? _textWeight(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).style?.fontWeight;

void main() {
  group('AzSegmented', () {
    testWidgets(
      'is 44 tall, half the width each, and reports the tapped half',
      (tester) async {
        var chosen = 0;
        await _pump(
          tester,
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 358,
              child: AzSegmented(
                labels: const ['Lịch sử', 'Vi phạm'],
                selected: chosen,
                onChanged: (i) => setState(() => chosen = i),
              ),
            ),
          ),
        );

        expect(tester.getSize(find.byType(AzSegmented)), const Size(358, 44));
        // 358 less the 3 pixel track on both sides and the 2 between: 175 each.
        expect(
          tester.getSize(find.text('Lịch sử')).width,
          lessThanOrEqualTo(175),
        );

        expect(_textWeight(tester, find.text('Lịch sử')), FontWeight.w700);
        expect(_textWeight(tester, find.text('Vi phạm')), FontWeight.w500);

        await tester.tap(find.text('Vi phạm'));
        await tester.pump();
        expect(chosen, 1);
        expect(_textWeight(tester, find.text('Lịch sử')), FontWeight.w500);
        expect(_textWeight(tester, find.text('Vi phạm')), FontWeight.w700);
      },
    );
  });

  group('AzMonthBar', () {
    testWidgets('is 44 tall with the month between two arrows', (tester) async {
      var back = 0, forward = 0;
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzMonthBar(
            label: 'Tháng 11/2026',
            onPrevious: () => back++,
            onNext: () => forward++,
          ),
        ),
      );

      expect(tester.getSize(find.byType(AzMonthBar)), const Size(358, 44));
      // The label is in the middle of the bar.
      expect(
        tester.getCenter(find.text('Tháng 11/2026')).dx,
        closeTo(179, 0.5),
      );

      final arrows = find.byType(AzIconTile);
      expect(arrows, findsNWidgets(2));
      await tester.tap(arrows.first);
      await tester.tap(arrows.last);
      await tester.tap(arrows.last);
      expect(back, 1);
      expect(forward, 2);
    });

    testWidgets('an arrow with no callback does nothing', (tester) async {
      var forward = 0;
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzMonthBar(
            label: 'Tháng 12/2026',
            onPrevious: null,
            onNext: () => forward++,
          ),
        ),
      );
      await tester.tap(find.byType(AzIconTile).first);
      expect(forward, 0);
    });

    testWidgets('the month as a button', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        AzMonthButton(label: 'Tháng 11/2026', onPressed: () => taps++),
      );
      await tester.tap(find.text('Tháng 11/2026'));
      expect(taps, 1);
    });

    testWidgets('keeps to its words, unless it is told to take the width it is given', (
      tester,
    ) async {
      Widget button({required bool fullWidth}) => SizedBox(
        width: 358,
        // A parent that lets the button be as narrow as it likes.
        child: Align(
          alignment: Alignment.topLeft,
          child: AzMonthButton(
            label: 'Tháng 11/2026',
            onPressed: () {},
            fullWidth: fullWidth,
          ),
        ),
      );

      await _pump(tester, button(fullWidth: false));
      expect(
        tester.getSize(find.byType(AzMonthButton)).width,
        lessThan(250),
      );

      await _pump(tester, button(fullWidth: true));
      expect(tester.getSize(find.byType(AzMonthButton)).width, 358);
    });

    testWidgets('roomBelow is height under the label that takes a touch and draws nothing', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        AzMonthButton(
          label: 'Tháng 11/2026',
          roomBelow: 12,
          onPressed: () => taps++,
        ),
      );
      final button = tester.getRect(find.byType(AzMonthButton));
      final label = tester.getRect(find.text('Tháng 11/2026'));
      // The label has not moved: it is at the top, and the room is under it.
      expect(label.top, closeTo(button.top, 0.5));
      expect(button.height, closeTo(label.height + 12, 0.5));

      await tester.tapAt(Offset(label.left + 4, button.bottom - 2));
      expect(taps, 1);
    });

    // The arrows are `Semantics(excludeSemantics: true)` over an `InkWell`, which
    // drops the InkWell's own tap from what a screen reader (and uiautomator, which
    // finds a button by being "clickable") is told. Found on the emulator, where the
    // arrow of the employee's month could not be pressed by a tap that asked for a
    // clickable node.
    testWidgets('an arrow says it can be pressed, and a dimmed one that it cannot', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzMonthBar(
            label: 'Tháng 11/2026',
            onPrevious: () {},
            onNext: null,
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(AzIconTile).first),
        matchesSemantics(
          label: 'Tháng trước',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byType(AzIconTile).last),
        matchesSemantics(
          label: 'Tháng sau',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the month as a button says it can be pressed', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        AzMonthButton(label: 'Tháng 11/2026', onPressed: () {}),
      );
      expect(
        tester.getSemantics(find.byType(AzMonthButton)),
        matchesSemantics(
          label: 'Tháng 11/2026',
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('AzFilterChip', () {
    testWidgets('34 tall on a phone, 36 on a tablet', (tester) async {
      Widget chip() => AzFilterChip(
        label: 'Tất cả',
        count: 27,
        selected: true,
        onTap: () {},
      );
      await _pump(tester, chip());
      expect(tester.getSize(find.byType(AzFilterChip)).height, 34);
      await _pump(tester, chip(), window: _tabletUpright);
      expect(tester.getSize(find.byType(AzFilterChip)).height, 36);
    });

    testWidgets('shows its count after the label and reports a tap', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        AzFilterChip(
          label: 'Đi trễ',
          count: 3,
          selected: false,
          onTap: () => taps++,
        ),
      );
      expect(find.text('Đi trễ'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(
        tester.getCenter(find.text('3')).dx,
        greaterThan(tester.getCenter(find.text('Đi trễ')).dx),
      );
      await tester.tap(find.text('Đi trễ'));
      expect(taps, 1);
    });

    testWidgets('no count draws no number', (tester) async {
      await _pump(
        tester,
        AzFilterChip(label: 'Vắng', selected: false, onTap: () {}),
      );
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('selected is blue on blue, unselected is dark on white', (
      tester,
    ) async {
      await _pump(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AzFilterChip(label: 'Một', count: 1, selected: true, onTap: () {}),
            AzFilterChip(label: 'Hai', count: 2, selected: false, onTap: () {}),
          ],
        ),
      );
      expect(_textColor(tester, find.text('Một')), AppPalette.accentInk);
      expect(_textColor(tester, find.text('1')), AppPalette.accentInk);
      expect(_textColor(tester, find.text('Hai')), AppPalette.ink2);
      expect(_textColor(tester, find.text('2')), AppPalette.ink4);
    });

    testWidgets('a chip in a Wrap hugs its label instead of taking the line', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: Wrap(
            children: [
              AzFilterChip(label: 'Tất cả', selected: true, onTap: () {}),
            ],
          ),
        ),
      );
      expect(tester.getSize(find.byType(AzFilterChip)).width, lessThan(200));
    });

    testWidgets('a row of chips scrolls sideways past its edge', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzFilterChipRow(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (var i = 0; i < 8; i++)
                AzFilterChip(
                  label: 'Nhóm số $i',
                  count: i,
                  selected: i == 0,
                  onTap: () {},
                ),
            ],
          ),
        ),
      );
      final first = find.text('Nhóm số 0');
      expect(tester.getTopLeft(first).dx, greaterThan(16));
      final before = tester.getTopLeft(first).dx;
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-200, 0),
      );
      await tester.pump();
      expect(tester.getTopLeft(first).dx, lessThan(before));
      expect(tester.takeException(), isNull);
    });
  });

  group('AzTag', () {
    testWidgets('draws nothing for an empty label', (tester) async {
      await _pump(tester, const AzTag(''));
      expect(tester.getSize(find.byType(AzTag)), Size.zero);
    });

    testWidgets('is the label on 2 pixels of padding above and below', (
      tester,
    ) async {
      await _pump(tester, const AzTag('3 vi phạm', tone: AzTagTone.red));
      // A 12 on 18 line and 2 above and below.
      expect(tester.getSize(find.byType(AzTag)).height, 22);
    });

    testWidgets('compact is narrower by 4', (tester) async {
      await _pump(tester, const AzTag('NV0002'));
      final regular = tester.getSize(find.byType(AzTag)).width;
      await _pump(tester, const AzTag('NV0002', compact: true));
      expect(tester.getSize(find.byType(AzTag)).width, regular - 4);
    });

    testWidgets('each tone is its board colours', (tester) async {
      final expected = {
        AzTagTone.red: (AppPalette.dangerFill, AppPalette.danger),
        AzTagTone.yellow: (AppPalette.warnFill, AppPalette.warnInk),
        AzTagTone.amber: (AppPalette.warnSoft, AppPalette.warn),
        AzTagTone.green: (AppPalette.okSoft, AppPalette.ok),
        AzTagTone.blue: (AppPalette.accentSoft, AppPalette.accentInk),
        AzTagTone.gray: (AppPalette.fill, AppPalette.ink2),
      };
      for (final entry in expected.entries) {
        await _pump(tester, AzTag('Nhãn', tone: entry.key));
        final box = tester.widget<Container>(
          find.descendant(
            of: find.byType(AzTag),
            matching: find.byType(Container),
          ),
        );
        expect(
          (box.decoration as BoxDecoration).color,
          entry.value.$1,
          reason: '${entry.key} fill',
        );
        expect(
          _textColor(tester, find.text('Nhãn')),
          entry.value.$2,
          reason: '${entry.key} ink',
        );
      }
    });
  });

  group('AzCard, AzTitledCard and AzKeyValueRow', () {
    testWidgets('a key and its value, the value on the right', (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 358,
          child: AzKeyValueRow(label: 'Chức vụ', value: 'IT'),
        ),
      );
      expect(find.text('Chức vụ'), findsOneWidget);
      expect(find.text('IT'), findsOneWidget);
      expect(
        tester.getCenter(find.text('IT')).dx,
        greaterThan(tester.getCenter(find.text('Chức vụ')).dx),
      );
      expect(tester.widget<Text>(find.text('IT')).textAlign, TextAlign.end);
      // 9 above and below a 20 line, and the hairline above.
      expect(tester.getSize(find.byType(AzKeyValueRow)).height, 9 + 20 + 9 + 1);
    });

    testWidgets('a row with no value is not drawn, label and all', (
      tester,
    ) async {
      await _pump(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AzKeyValueRow(label: 'Email', value: null),
            AzKeyValueRow(label: 'Số điện thoại', value: ''),
          ],
        ),
      );
      expect(find.text('Email'), findsNothing);
      expect(find.text('Số điện thoại'), findsNothing);
      expect(tester.getSize(find.byType(Column)), Size.zero);
    });

    testWidgets('a titled card puts its button on the right of the title', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzTitledCard(
            title: 'Thông tin',
            trailing: AzActionButton(
              label: 'Sửa',
              icon: AzIcons.pencil,
              size: AzActionSize.compact,
              onPressed: () {},
            ),
            children: const [AzKeyValueRow(label: 'Nhóm', value: 'AZ')],
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('Sửa')).dx,
        greaterThan(tester.getCenter(find.text('Thông tin')).dx),
      );
      expect(
        tester.getCenter(find.text('Nhóm')).dy,
        greaterThan(tester.getCenter(find.text('Thông tin')).dy),
      );
      expect(tester.getSize(find.byType(AzTitledCard)).width, 358);
      expect(tester.takeException(), isNull);
    });
  });

  group('AzTimeCell', () {
    testWidgets(
      'a time that is not there leaves the tile its height and no mark',
      (tester) async {
        await _pump(
          tester,
          const SizedBox(
            width: 358,
            child: AzTimePair(
              first: AzTimeCell(label: 'Giờ vào', value: '08:03'),
              second: AzTimeCell(label: 'Giờ ra', value: null),
            ),
          ),
        );
        final cells = find.byType(AzTimeCell);
        expect(
          tester.getSize(cells.at(0)).height,
          tester.getSize(cells.at(1)).height,
        );
        // 10 + a 20 caption + a 28 time + 10 on a phone, and half of 358 less 5.
        expect(tester.getSize(cells.at(0)).height, 68);
        expect(
          tester.getSize(cells.at(0)).width,
          closeTo((358 - 10) / 2, 0.01),
        );
        for (final dash in ['—', '–', '-', '--', '...']) {
          expect(find.text(dash), findsNothing);
        }
        expect(find.text('08:03'), findsOneWidget);
      },
    );

    testWidgets('22 on 30 on a tablet', (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 400,
          child: AzTimeCell(label: 'Giờ vào', value: '08:03'),
        ),
        window: _tabletSideways,
      );
      expect(tester.getSize(find.byType(AzTimeCell)).height, 10 + 20 + 30 + 10);
    });

    testWidgets('the large cell has room under the time for a photograph', (
      tester,
    ) async {
      await _pump(
        tester,
        const SizedBox(
          width: 380,
          child: AzTimeCell(
            label: 'Giờ vào',
            value: '07:46',
            size: AzTimeCellSize.large,
            below: SizedBox(height: 56),
          ),
        ),
        window: _tabletUpright,
      );
      // 14 + a 16 caption + a 34 time + 12 + 56 + 14.
      expect(
        tester.getSize(find.byType(AzTimeCell)).height,
        14 + 16 + 34 + 12 + 56 + 14,
      );
    });

    testWidgets('a late time takes the amber colour it is given', (
      tester,
    ) async {
      await _pump(
        tester,
        const SizedBox(
          width: 300,
          child: AzTimeCell(
            label: 'Giờ ra',
            value: '16:53',
            valueColor: AppPalette.warn,
          ),
        ),
      );
      expect(_textColor(tester, find.text('16:53')), AppPalette.warn);
    });
  });

  group('AzFaceTile', () {
    testWidgets('is 64 square, ringed when asked', (tester) async {
      await _pump(tester, const AzFaceTile(ring: AppPalette.okRing));
      expect(tester.getSize(find.byType(AzFaceTile)), const Size(64, 64));
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(AzFaceTile),
          matching: find.byType(Container),
        ),
      );
      final ring = box.foregroundDecoration as BoxDecoration;
      expect((ring.border as Border).top.color, AppPalette.okRing);
      expect((ring.border as Border).top.width, 2);
    });

    testWidgets('no ring, no foreground', (tester) async {
      await _pump(tester, const AzFaceTile(size: 48, radius: 12));
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(AzFaceTile),
          matching: find.byType(Container),
        ),
      );
      expect(box.foregroundDecoration, isNull);
      expect(tester.getSize(find.byType(AzFaceTile)), const Size(48, 48));
    });

    testWidgets('a photograph replaces the outline', (tester) async {
      await _pump(
        tester,
        const AzFaceTile(
          child: SizedBox(key: Key('photo'), width: 64, height: 64),
        ),
      );
      expect(find.byKey(const Key('photo')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AzFaceTile),
          matching: find.byType(AzIcon),
        ),
        findsNothing,
      );
    });
  });

  group('AzActionButton', () {
    testWidgets('each size is the height its board has', (tester) async {
      final heights = {
        AzActionSize.compact: 34.0,
        AzActionSize.regular: 40.0,
        AzActionSize.large: 44.0,
        AzActionSize.dialog: 44.0,
        AzActionSize.block: 48.0,
        AzActionSize.hero: 50.0,
      };
      for (final entry in heights.entries) {
        await _pump(
          tester,
          AzActionButton(label: 'Nút', size: entry.key, onPressed: () {}),
        );
        expect(
          tester.getSize(find.byType(AzActionButton)).height,
          entry.value,
          reason: '${entry.key}',
        );
      }
    });

    testWidgets('a pair is as tall as a large one and has 10 at each side of its label, not 16', (
      tester,
    ) async {
      Future<Size> sizeOf(AzActionSize size) async {
        await _pump(
          tester,
          AzActionButton(label: 'Sửa giờ vào', size: size, onPressed: () {}),
        );
        return tester.getSize(find.byType(AzActionButton));
      }

      final large = await sizeOf(AzActionSize.large);
      final pair = await sizeOf(AzActionSize.pair);

      expect(pair.height, 44);
      expect(pair.height, large.height);
      // Six less at each side.
      expect(large.width - pair.width, closeTo(12, 0.01));
    });

    testWidgets('fires on a tap, and not when disabled or busy', (
      tester,
    ) async {
      var taps = 0;
      await _pump(
        tester,
        AzActionButton(label: 'Sửa', onPressed: () => taps++),
      );
      await tester.tap(find.text('Sửa'));
      expect(taps, 1);

      await _pump(tester, const AzActionButton(label: 'Sửa', onPressed: null));
      await tester.tap(find.text('Sửa'), warnIfMissed: false);
      expect(taps, 1);

      await _pump(
        tester,
        AzActionButton(label: 'Sửa', busy: true, onPressed: () => taps++),
      );
      await tester.tap(find.byType(AzActionButton), warnIfMissed: false);
      expect(taps, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('busy keeps the width the label gave it', (tester) async {
      await _pump(tester, AzActionButton(label: 'Cập nhật', onPressed: () {}));
      final idle = tester.getSize(find.byType(AzActionButton));
      await _pump(
        tester,
        AzActionButton(label: 'Cập nhật', busy: true, onPressed: () {}),
      );
      expect(tester.getSize(find.byType(AzActionButton)), idle);
    });

    // The label of a busy button is hidden under an opacity of 0, to keep its width,
    // and an opacity of 0 takes what it covers out of what a screen reader is told:
    // the export form and the forms of S5 were read as a button with no name while
    // they sent (builder S6, phase 2). Slice S11.
    testWidgets('busy keeps its name for a screen reader, and says it cannot be pressed', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        AzActionButton(
          label: 'Gửi',
          kind: AzActionKind.primary,
          busy: true,
          onPressed: () {},
        ),
      );
      final busy = find.bySemanticsLabel('Gửi');
      expect(busy, findsOneWidget);
      expect(
        tester.getSemantics(busy),
        isSemantics(
          label: 'Gửi',
          isButton: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );

      // Done sending: the same name, and it can be pressed again.
      await _pump(
        tester,
        AzActionButton(label: 'Gửi', kind: AzActionKind.primary, onPressed: () {}),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Gửi')),
        isSemantics(
          label: 'Gửi',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('expand fills the width it is given', (tester) async {
      await _pump(
        tester,
        SizedBox(
          width: 358,
          child: AzActionButton(
            label: 'Vô hiệu hoá',
            icon: AzIcons.ban,
            kind: AzActionKind.danger,
            size: AzActionSize.block,
            expand: true,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(AzActionButton)), const Size(358, 48));
    });

    testWidgets('the kinds are their board colours', (tester) async {
      final expected = {
        AzActionKind.outline: AppPalette.ink2,
        AzActionKind.accent: AppPalette.accentInk,
        AzActionKind.primary: AppPalette.surface,
        AzActionKind.danger: AppPalette.danger,
      };
      for (final entry in expected.entries) {
        await _pump(
          tester,
          AzActionButton(label: 'Nút', kind: entry.key, onPressed: () {}),
        );
        expect(
          _textColor(tester, find.text('Nút')),
          entry.value,
          reason: '${entry.key}',
        );
      }
    });
  });

  group('AzMasterDetail', () {
    Widget pair({List<bool>? seen, double? detailWidth}) => AzMasterDetail(
      detailWidth: detailWidth,
      masterBuilder: (context, twoPane) {
        seen?.add(twoPane);
        return const SizedBox(key: Key('master'), height: 50);
      },
      detailBuilder: (context) =>
          const SizedBox(key: Key('detail'), height: 80),
    );

    testWidgets('upright on the boards tablet: a 380 list and a 386 detail', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(width: 834, child: pair()),
        window: _tabletUpright,
      );
      expect(tester.getSize(find.byKey(const Key('master'))).width, 380);
      expect(tester.getSize(find.byKey(const Key('detail'))).width, 386);
      // 24 margin, then the list, 20, the detail, 24 margin.
      expect(tester.getTopLeft(find.byKey(const Key('master'))).dx, 24);
      expect(
        tester.getTopLeft(find.byKey(const Key('detail'))).dx,
        24 + 380 + 20,
      );
    });

    testWidgets('sideways, beside a rail: a 578 list and a 460 detail', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(width: 1194 - 88, child: pair()),
        window: _tabletSideways,
      );
      expect(tester.getSize(find.byKey(const Key('master'))).width, 578);
      expect(tester.getSize(find.byKey(const Key('detail'))).width, 460);
    });

    testWidgets('the office tablet upright has one column and says so', (
      tester,
    ) async {
      final seen = <bool>[];
      await _pump(
        tester,
        SizedBox(
          width: _a9Upright.width,
          child: pair(seen: seen),
        ),
        window: _a9Upright,
      );
      expect(find.byKey(const Key('master')), findsOneWidget);
      expect(find.byKey(const Key('detail')), findsNothing);
      expect(seen.last, isFalse);
    });

    testWidgets('the office tablet sideways has two', (tester) async {
      final seen = <bool>[];
      final sideways = Size(_a9Upright.height, _a9Upright.width);
      await _pump(
        tester,
        SizedBox(
          width: sideways.width - 88,
          child: pair(seen: seen),
        ),
        window: sideways,
      );
      expect(find.byKey(const Key('detail')), findsOneWidget);
      expect(seen.last, isTrue);
      // 918 - 48 - 20 - 460 = 390.
      expect(
        tester.getSize(find.byKey(const Key('master'))).width,
        closeTo(sideways.width - 88 - 48 - 20 - 460, 0.01),
      );
    });

    testWidgets('a phone turned sideways has one, however wide', (
      tester,
    ) async {
      final seen = <bool>[];
      await _pump(
        tester,
        SizedBox(width: 844, child: pair(seen: seen)),
        window: const Size(844, 390),
      );
      expect(find.byKey(const Key('detail')), findsNothing);
      expect(seen.last, isFalse);
    });

    testWidgets(
      '720 is the line, and the detail narrows to leave the list 300',
      (tester) async {
        await _pump(
          tester,
          SizedBox(width: 719, child: pair()),
          window: _tabletUpright,
        );
        expect(find.byKey(const Key('detail')), findsNothing);

        await _pump(
          tester,
          SizedBox(width: 720, child: pair()),
          window: _tabletUpright,
        );
        expect(find.byKey(const Key('detail')), findsOneWidget);
        // 720 - 48 - 20 = 652: 300 for the list, 352 for the detail.
        expect(tester.getSize(find.byKey(const Key('master'))).width, 300);
        expect(tester.getSize(find.byKey(const Key('detail'))).width, 352);
      },
    );

    testWidgets('the detail is as tall as its content, not the list', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(width: 834, child: pair()),
        window: _tabletUpright,
      );
      expect(tester.getSize(find.byKey(const Key('detail'))).height, 80);
    });

    testWidgets('one column is as wide as the area it is given', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(width: 600, child: pair()),
        window: _tabletSideways,
      );
      expect(find.byKey(const Key('detail')), findsNothing);
      expect(tester.getSize(find.byKey(const Key('master'))).width, 600);
    });

    group('keeps the list when the window turns', () {
      // A search box over a long list, as the roster is: the two things a list
      // holds that are lost when it is built again.
      Widget screen(List<bool> seen) => Scaffold(
        body: AzMasterDetail(
          masterBuilder: (context, twoPane) {
            seen.add(twoPane);
            return Column(
              children: [
                const TextField(key: Key('search')),
                Expanded(
                  child: ListView.builder(
                    key: const Key('list'),
                    itemCount: 300,
                    itemExtent: 48,
                    itemBuilder: (context, i) => Text('hàng $i'),
                  ),
                ),
              ],
            );
          },
          detailBuilder: (context) =>
              const SizedBox(key: Key('detail'), height: 80),
        ),
      );

      /// The list's own scroll view: the text field has one inside it too.
      double scrolled(WidgetTester tester) => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const Key('list')),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;

      Future<double> typeAndScroll(WidgetTester tester) async {
        await tester.enterText(find.byKey(const Key('search')), 'duc');
        await tester.drag(find.byKey(const Key('list')), const Offset(0, -500));
        await tester.pump();
        final before = scrolled(tester);
        expect(before, greaterThan(0));
        return before;
      }

      void expectKept(
        WidgetTester tester,
        double before, {
        required bool twoPane,
        required List<bool> seen,
        required String when,
      }) {
        expect(
          find.byKey(const Key('detail')),
          twoPane ? findsOneWidget : findsNothing,
          reason: when,
        );
        expect(seen.last, twoPane, reason: when);
        expect(
          scrolled(tester),
          closeTo(before, 0.01),
          reason: 'the list was built again $when and lost its scroll position',
        );
        expect(
          find.text('duc'),
          findsOneWidget,
          reason: 'the list was built again $when and lost what was typed',
        );
      }

      testWidgets('one column, two, and one again: the office tablet turned', (
        tester,
      ) async {
        final seen = <bool>[];
        _setWindow(tester, _a9Upright);
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.build(), home: screen(seen)),
        );
        expect(find.byKey(const Key('detail')), findsNothing);
        expect(seen.last, isFalse);
        final before = await typeAndScroll(tester);

        _setWindow(tester, _a9Sideways);
        await tester.pump();
        expectKept(
          tester,
          before,
          twoPane: true,
          seen: seen,
          when: 'turning to 1007 wide',
        );

        _setWindow(tester, _a9Upright);
        await tester.pump();
        expectKept(
          tester,
          before,
          twoPane: false,
          seen: seen,
          when: 'turning back to 601 wide',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('two columns, one, and two again: turned the other way', (
        tester,
      ) async {
        final seen = <bool>[];
        _setWindow(tester, _a9Sideways);
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.build(), home: screen(seen)),
        );
        expect(find.byKey(const Key('detail')), findsOneWidget);
        expect(seen.last, isTrue);
        final before = await typeAndScroll(tester);

        _setWindow(tester, _a9Upright);
        await tester.pump();
        expectKept(
          tester,
          before,
          twoPane: false,
          seen: seen,
          when: 'turning to 601 wide',
        );

        _setWindow(tester, _a9Sideways);
        await tester.pump();
        expectKept(
          tester,
          before,
          twoPane: true,
          seen: seen,
          when: 'turning back to 1007 wide',
        );
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('sheet and dialog', () {
    /// [bottomInset] is what the system keeps at the bottom (a gesture bar, three
    /// buttons) and [keyboard] the height of the keyboard when it is up.
    Future<void> openFromButton(
      WidgetTester tester,
      Size window, {
      bool? asDialog,
      double bottomInset = 0,
      double keyboard = 0,
    }) async {
      _setWindow(tester, window);
      tester.view.viewPadding = FakeViewPadding(bottom: bottomInset * 2);
      tester.view.padding = FakeViewPadding(
        bottom: keyboard > 0 ? 0 : bottomInset * 2,
      );
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAzSheetOrDialog<void>(
                  context: context,
                  asDialog: asDialog,
                  sheet: (context) => const Text('trong sheet'),
                  dialog: (context) => const AzDialogFrame(
                    title: 'Đặt lại mật khẩu',
                    subtitle: 'Hồ Lê Minh Hoàng',
                    body: Text('trong hộp thoại'),
                    actions: [Text('Huỷ'), Text('Cập nhật')],
                  ),
                ),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
    }

    testWidgets('a phone gets the sheet, at the bottom, edge to edge', (
      tester,
    ) async {
      await openFromButton(tester, _phone);
      expect(find.byType(AzSheetFrame), findsOneWidget);
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(find.text('trong sheet'), findsOneWidget);

      final sheet = tester.getRect(find.byType(AzSheetFrame));
      expect(sheet.bottom, 844);
      expect(sheet.width, 390);
      expect(sheet.left, 0);

      // The handle: 40 by 4, centred, 8 from the top.
      final handle = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 40 &&
            w.constraints?.maxHeight == 4,
      );
      expect(handle, findsOneWidget);
      expect(tester.getTopLeft(handle).dy, sheet.top + 8);
      expect(tester.getCenter(handle).dx, closeTo(195, 0.01));
    });

    // A sheet ends 24 under its last row, or as far as the system's own inset
    // when that is more. 0 and 24 give the board's 24 (a gesture bar is drawn
    // inside that strip); 34 is an iPhone's home indicator and 48 a three-button
    // bar, which are taller than the strip and are not added to it. It is the
    // bottom bar's rule (decision D19), and the boards' sheets (9 and 17).
    for (final entry in {
      0.0: 24.0,
      24.0: 24.0,
      34.0: 34.0,
      48.0: 48.0,
    }.entries) {
      testWidgets('a sheet ends ${entry.value} under its last row with '
          '${entry.key} of system inset', (tester) async {
        await openFromButton(tester, _phone, bottomInset: entry.key);
        final sheet = tester.getRect(find.byType(AzSheetFrame));
        final last = tester.getRect(find.text('trong sheet'));
        expect(sheet.bottom - last.bottom, closeTo(entry.value, 0.01));
      });
    }

    testWidgets('with the keyboard up the sheet rises by it and keeps the 24', (
      tester,
    ) async {
      await openFromButton(tester, _phone, bottomInset: 24, keyboard: 300);
      final sheet = tester.getRect(find.byType(AzSheetFrame));
      final last = tester.getRect(find.text('trong sheet'));
      expect(sheet.bottom - last.bottom, closeTo(24 + 300, 0.01));
    });

    testWidgets('every tablet gets the dialog, 440 wide, in the middle', (
      tester,
    ) async {
      for (final window in [_tabletUpright, _tabletSideways, _a9Upright]) {
        await openFromButton(tester, window);
        expect(find.byType(AzDialogFrame), findsOneWidget, reason: '$window');
        expect(find.byType(AzSheetFrame), findsNothing);
        final box = tester.getRect(find.byType(AzDialogFrame));
        expect(box.width, 440, reason: '$window');
        expect(box.center.dx, closeTo(window.width / 2, 0.01));
        expect(box.center.dy, closeTo(window.height / 2, 0.5));
        await tester.tap(find.byType(AzIconTile));
        await tester.pumpAndSettle();
        expect(find.byType(AzDialogFrame), findsNothing);
      }
    });

    testWidgets(
      'a tablet can be told to open the sheet, as a single column does',
      (tester) async {
        await openFromButton(tester, _a9Upright, asDialog: false);
        expect(find.byType(AzSheetFrame), findsOneWidget);
        expect(find.byType(AzDialogFrame), findsNothing);
        // The sheet is a reading column wide, not the whole screen.
        expect(
          tester.getSize(find.byType(AzSheetFrame)).width,
          closeTo(_a9Upright.width, 0.01),
        );
      },
    );

    testWidgets('a sheet on a wide window is no wider than a reading column', (
      tester,
    ) async {
      await openFromButton(tester, _tabletUpright, asDialog: false);
      final sheet = tester.getRect(find.byType(AzSheetFrame));
      expect(sheet.width, 640);
      expect(sheet.center.dx, closeTo(417, 0.01));
    });

    testWidgets('the dialog has a header, a body and a footer in that order', (
      tester,
    ) async {
      await openFromButton(tester, _tabletUpright);
      final title = tester.getCenter(find.text('Đặt lại mật khẩu')).dy;
      final subtitle = tester.getCenter(find.text('Hồ Lê Minh Hoàng')).dy;
      final body = tester.getCenter(find.text('trong hộp thoại')).dy;
      final footer = tester.getCenter(find.text('Cập nhật')).dy;
      expect(title, lessThan(subtitle));
      expect(subtitle, lessThan(body));
      expect(body, lessThan(footer));
      // The footer's buttons sit at the right.
      expect(
        tester.getCenter(find.text('Cập nhật')).dx,
        greaterThan(tester.getCenter(find.text('Huỷ')).dx),
      );
    });

    group('a dialog with a form in it, on a window the keyboard has taken', () {
      /// A dialog with a box to type in, opened as the form of "Sửa" opens it:
      /// told that it is a form ([compact]) and to keep its distance from the
      /// edges tight with the keyboard up ([tight]). [keyboard] is its height in
      /// dp, 0 for none. The window has the status bar's 24 at the top, and the
      /// footer's buttons are 44 high, as the real ones are: the numbers are
      /// those of the office tablet's own screen (601 dp high, a keyboard of 322).
      Future<void> openForm(
        WidgetTester tester, {
        required Size window,
        double keyboard = 0,
        bool compact = true,
        bool tight = true,
      }) async {
        _setWindow(tester, window);
        tester.view.padding = const FakeViewPadding(top: 24 * 2);
        tester.view.viewPadding = const FakeViewPadding(top: 24 * 2);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showAzDialog<void>(
                    context: context,
                    width: 560,
                    tightWithKeyboard: tight,
                    builder: (context) => AzDialogFrame(
                      title: 'Sửa thông tin',
                      subtitle: 'Hồ Lê Minh Hoàng',
                      compactWhenLow: compact,
                      body: Column(
                        children: [
                          for (final name in ['một', 'hai', 'ba', 'bốn'])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: TextField(
                                key: ValueKey(name),
                                decoration: InputDecoration(labelText: name),
                              ),
                            ),
                        ],
                      ),
                      actions: const [
                        SizedBox(height: 44, child: Center(child: Text('Huỷ'))),
                        SizedBox(height: 44, child: Center(child: Text('Lưu'))),
                      ],
                    ),
                  ),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('mở'));
        await tester.pumpAndSettle();
      }

      Finder subtitle() => find.descendant(
        of: find.byType(AzDialogFrame),
        matching: find.byWidgetPredicate(
          (w) => w is Text && w.data == 'Hồ Lê Minh Hoàng',
        ),
      );

      /// What the body shows of the dialog: the scroll view between the header
      /// and the footer.
      Rect viewport(WidgetTester tester) => tester.getRect(
        find
            .descendant(
              of: find.byType(AzDialogFrame),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
      );

      testWidgets('without the keyboard it is the board\'s dialog, whole', (
        tester,
      ) async {
        await openForm(tester, window: _a9Sideways);

        expect(subtitle(), findsOneWidget);
        // 20 over the header: the board's.
        final title = tester.getRect(find.text('Sửa thông tin'));
        final frame = tester.getRect(find.byType(AzDialogFrame));
        expect(title.top - frame.top, closeTo(20, 0.5));
        expect(tester.takeException(), isNull);
      });

      testWidgets('with the keyboard up the subtitle goes and the body keeps '
          'room for a box', (tester) async {
        await openForm(tester, window: _a9Sideways, keyboard: 322);

        expect(subtitle(), findsNothing);
        // A box with its label is 70 or so. Without this the body was left 31
        // (the next test), and the box was cut in half.
        expect(viewport(tester).height, greaterThan(100));
        expect(tester.takeException(), isNull);
      });

      testWidgets('not told that it is a form it is left as it was, with 31 '
          'for the body', (tester) async {
        await openForm(
          tester,
          window: _a9Sideways,
          keyboard: 322,
          compact: false,
          tight: false,
        );

        expect(subtitle(), findsOneWidget);
        expect(viewport(tester).height, lessThan(40));
      });

      testWidgets('a window with room for the keyboard is left alone', (
        tester,
      ) async {
        await openForm(tester, window: _tabletSideways, keyboard: 322);

        // 834 high, 24 of status bar, the keyboard 322 and 8 above and below:
        // 472 for the dialog, over the 360 that makes a window low.
        expect(subtitle(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('what is typed and the focus stay when the keyboard comes and '
          'goes', (tester) async {
        await openForm(tester, window: _a9Sideways);

        await tester.enterText(find.byKey(const ValueKey('hai')), 'abc');
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 322 * 2);
        await tester.pumpAndSettle();
        expect(subtitle(), findsNothing);
        expect(find.text('abc'), findsOneWidget);

        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        expect(subtitle(), findsOneWidget);
        expect(find.text('abc'), findsOneWidget);
        // The same box is still the one with the focus.
        final editable = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(const ValueKey('hai')),
            matching: find.byType(EditableText),
          ),
        );
        expect(editable.focusNode.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('AzPageHeader', () {
    testWidgets('64 tall on a phone, the title at 22', (tester) async {
      await _pump(
        tester,
        const SizedBox(width: 390, child: AzPageHeader(title: 'Lịch sử')),
      );
      expect(tester.getSize(find.byType(AzPageHeader)).height, 64);
      expect(tester.widget<Text>(find.text('Lịch sử')).style?.fontSize, 22);
    });

    testWidgets('76 tall on a tablet, the title at 24', (tester) async {
      await _pump(
        tester,
        const SizedBox(width: 834, child: AzPageHeader(title: 'Lịch sử')),
        window: _tabletUpright,
      );
      expect(tester.getSize(find.byType(AzPageHeader)).height, 76);
      expect(tester.widget<Text>(find.text('Lịch sử')).style?.fontSize, 24);
    });

    testWidgets('the actions are at the right edge and the title gives way', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(
          width: 390,
          child: AzPageHeader(
            title: 'Một tiêu đề rất dài rất dài rất dài rất dài rất dài',
            actions: [
              AzIconTile(
                icon: AzIcons.search,
                label: 'Tìm theo tên',
                onPressed: () {},
              ),
              AzIconTile(
                icon: AzIcons.download,
                label: 'Xuất Excel',
                onPressed: () {},
              ),
            ],
          ),
        ),
      );
      final tiles = find.byType(AzIconTile);
      expect(tester.getRect(tiles.last).right, 390 - 16);
      expect(tester.getRect(tiles.first).right, 390 - 16 - 40 - 8);
      expect(tester.takeException(), isNull);
    });
  });

  group('AzSearchField', () {
    testWidgets('is 40 tall, takes typing and has no border of its own', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var heard = '';
      await _pump(
        tester,
        SizedBox(
          width: 240,
          child: AzSearchField(
            controller: controller,
            hint: 'Tìm theo tên',
            onChanged: (text) => heard = text,
          ),
        ),
      );
      expect(tester.getSize(find.byType(AzSearchField)), const Size(240, 40));
      expect(find.text('Tìm theo tên'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'duc');
      expect(heard, 'duc');
      expect(controller.text, 'duc');
    });

    testWidgets('a touch outside lets the keyboard go, one on the box keeps it', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await _pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 240,
              child: AzSearchField(controller: controller, hint: 'Tìm theo tên'),
            ),
            const SizedBox(key: ValueKey('outside'), width: 240, height: 200),
          ],
        ),
      );
      bool focused() =>
          tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

      await tester.showKeyboard(find.byType(TextField));
      await tester.pump();
      expect(focused(), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      // The magnifier is the box's.
      await tester.tapAt(tester.getCenter(find.byType(AzIcon)));
      await tester.pump();
      expect(focused(), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      // A finger anywhere else, as on a phone.
      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('outside'))));
      await tester.pump();
      expect(focused(), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(controller.text, isEmpty);
    });
  });

  group('AzSwitch and AzSwitchRow', () {
    /// The track of a switch, found by its width.
    Finder track() => find.byWidgetPredicate(
      (w) =>
          w is AnimatedContainer &&
          w.constraints?.maxWidth == AzSwitch.trackWidth,
    );

    /// The white knob, found by its shape: the one round box.
    Rect knob(WidgetTester tester) => tester.getRect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );

    testWidgets(
      'a 44 by 26 track in a 52 by 40 box, the knob at the end it is on',
      (tester) async {
        var value = false;
        await _pump(
          tester,
          StatefulBuilder(
            builder: (context, setState) => AzSwitch(
              value: value,
              semanticLabel: 'Cho phép đăng nhập',
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        );
        expect(tester.getSize(find.byType(AzSwitch)), const Size(52, 40));
        final bounds = tester.getRect(track());
        expect(bounds.size, const Size(44, 26));
        // Off: the knob is 3 in from the left end of the track.
        expect(knob(tester).size, const Size(20, 20));
        expect(knob(tester).left - bounds.left, 3);

        await tester.tap(find.byType(AzSwitch));
        await tester.pumpAndSettle();
        expect(value, isTrue);
        // On: 3 in from the right end.
        expect(bounds.right - knob(tester).right, 3);
      },
    );

    testWidgets('on is the accent blue and off is the border grey', (
      tester,
    ) async {
      Color trackColor() =>
          (tester.widget<AnimatedContainer>(track()).decoration
                  as BoxDecoration)
              .color!;

      await _pump(
        tester,
        AzSwitch(value: true, semanticLabel: 'x', onChanged: (_) {}),
      );
      expect(trackColor(), AppPalette.accent);
      await _pump(
        tester,
        AzSwitch(value: false, semanticLabel: 'x', onChanged: (_) {}),
      );
      expect(trackColor(), AppPalette.lineStrong);
    });

    testWidgets(
      'a tap beside the track, inside the 52 by 40 box, still counts',
      (tester) async {
        var taps = 0;
        await _pump(
          tester,
          AzSwitch(value: false, semanticLabel: 'x', onChanged: (_) => taps++),
        );
        final box = tester.getRect(find.byType(AzSwitch));
        // 2 from the left edge of the box is outside the 44 wide track (4 in).
        await tester.tapAt(box.topLeft + const Offset(2, 20));
        expect(taps, 1);
      },
    );

    testWidgets('no callback means it does nothing', (tester) async {
      await _pump(
        tester,
        const AzSwitch(value: true, semanticLabel: 'x', onChanged: null),
      );
      await tester.tap(find.byType(AzSwitch));
      await tester.pumpAndSettle();
      expect(find.byType(AzSwitch), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says what it is for and whether it is on', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        AzSwitch(
          value: true,
          semanticLabel: 'Cho phép đăng nhập trên ứng dụng',
          onChanged: (_) {},
        ),
      );
      expect(
        tester.getSemantics(find.byType(AzSwitch)),
        matchesSemantics(
          label: 'Cho phép đăng nhập trên ứng dụng',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the row: label on the left, switch on the right, 41 tall', (
      tester,
    ) async {
      var value = true;
      // Wide enough for the label on one line even in the test font, which draws
      // every letter a full em wide (Inter is much narrower: on a phone the label
      // fits in 326).
      await _pump(
        tester,
        SizedBox(
          width: 700,
          child: StatefulBuilder(
            builder: (context, setState) => AzSwitchRow(
              label: 'Cho phép đăng nhập trên ứng dụng',
              value: value,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
        // A window wider than the row, so that the row really is 700 wide.
        window: _tabletUpright,
      );
      // The hairline, 2 above, the 36 tall box, 2 below.
      expect(tester.getSize(find.byType(AzSwitchRow)).height, 1 + 2 + 36 + 2);
      expect(
        tester.getCenter(find.byType(AzSwitch)).dx,
        greaterThan(
          tester.getCenter(find.text('Cho phép đăng nhập trên ứng dụng')).dx,
        ),
      );
      // The track ends at the right edge of the row, as a value above it does.
      expect(tester.getRect(track()).right, closeTo(700, 0.01));

      await tester.tap(find.byType(AzSwitch));
      await tester.pumpAndSettle();
      expect(value, isFalse);
    });
  });

  group('AzBackHeader and the back button', () {
    testWidgets(
      '64 tall, a 40 square arrow 12 from the edge, the title 4 after it',
      (tester) async {
        await _pump(
          tester,
          const SizedBox(
            width: 390,
            child: AzBackHeader(title: 'Hồ sơ nhân viên'),
          ),
        );
        expect(tester.getSize(find.byType(AzBackHeader)).height, 64);
        final button = tester.getRect(find.byType(AzIconTile));
        expect(button.size, const Size(40, 40));
        expect(button.left, 12);
        // 8 of padding above, then centred in the 56 that are left: the board's
        // header is a flex row with align-items: center.
        expect(button.top, 8 + (56 - 40) / 2);
        expect(tester.getTopLeft(find.text('Hồ sơ nhân viên')).dx, 12 + 40 + 4);
        expect(
          tester.widget<Text>(find.text('Hồ sơ nhân viên')).style?.fontSize,
          20,
        );
        // The icon is the board's 22.
        final icon = tester.getSize(
          find.descendant(
            of: find.byType(AzIconTile),
            matching: find.byType(AzIcon),
          ),
        );
        expect(icon, const Size(22, 22));
      },
    );

    testWidgets('the arrow goes back when no callback is given', (
      tester,
    ) async {
      _setWindow(tester, _phone);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: SafeArea(child: AzBackHeader(title: 'Trang con')),
                  ),
                ),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      expect(find.text('Trang con'), findsOneWidget);
      await tester.tap(find.byType(AzIconTile));
      await tester.pumpAndSettle();
      expect(find.text('Trang con'), findsNothing);
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets('its own callback replaces the pop', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        SizedBox(
          width: 390,
          child: AzBackHeader(title: 'Trang', onBack: () => taps++),
        ),
      );
      await tester.tap(find.byType(AzIconTile));
      expect(taps, 1);
    });

    testWidgets('a long title is cut, not pushed past the edge', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(
          width: 390,
          child: AzBackHeader(
            title:
                'Một tiêu đề rất dài rất dài rất dài rất dài rất dài rất dài',
            actions: [
              AzIconTile(icon: AzIcons.search, label: 'Tìm', onPressed: () {}),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(AzIconTile).last).right,
        lessThanOrEqualTo(390),
      );
    });
  });

  group('AzIconTile styles', () {
    testWidgets('each is the size and the icon the boards draw', (
      tester,
    ) async {
      final expected = {
        AzIconTileStyle.outlined: (40.0, 20.0),
        AzIconTileStyle.back: (40.0, 22.0),
        AzIconTileStyle.plain: (36.0, 18.0),
        AzIconTileStyle.filled: (36.0, 18.0),
      };
      for (final entry in expected.entries) {
        await _pump(
          tester,
          AzIconTile(
            icon: AzIcons.search,
            label: 'Tìm',
            style: entry.key,
            onPressed: () {},
          ),
        );
        expect(
          tester.getSize(find.byType(AzIconTile)),
          Size(entry.value.$1, entry.value.$1),
          reason: '${entry.key} box',
        );
        expect(
          tester.getSize(find.byType(AzIcon)),
          Size(entry.value.$2, entry.value.$2),
          reason: '${entry.key} icon',
        );
      }
    });
  });

  group('the palette', () {
    test('the six day kinds are the web tile colours', () {
      expect(DayKind.ok.colors.fill, const Color(0xFFF2F4F7));
      expect(DayKind.warn.colors.fill, const Color(0xFFFEF0C7));
      expect(DayKind.warn.colors.ink, const Color(0xFF93370D));
      expect(DayKind.miss.colors.fill, const Color(0xFFFFFAEB));
      expect(DayKind.miss.colors.border, const Color(0xFFF79009));
      expect(DayKind.miss.colors.dashed, isTrue);
      expect(DayKind.bad.colors.fill, const Color(0xFFFEE4E2));
      expect(DayKind.leave.colors.fill, const Color(0xFFDCFAE6));
      expect(DayKind.leave.colors.ink, const Color(0xFF067647));
      expect(DayKind.now.colors.border, const Color(0xFF84ADFF));
      expect(DayKind.values.where((k) => k.colors.dashed), [DayKind.miss]);
    });

    test('the page colour is the one the older palette already had', () {
      expect(AppPalette.page, AppColors.canvas);
    });
  });
}
