import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// `AzDialogFrame(scrollsHeader: true)` and `AzKeepFocusInView` (decision D124): the
/// frame of a dialog with boxes to type in, on the office tablet held sideways with its
/// keyboard up (601 dp high, a keyboard of 322), where a header and a footer that keep
/// their place leave the boxes less than one box.

/// The keyboard of the office tablet, in dp.
const double _keyboard = 322;

const _labels = ['Họ tên', 'Số điện thoại', 'Email', 'Tên đăng nhập', 'Mật khẩu'];

/// A window of [size] with the status bar's 24 at the top and a keyboard of [keyboard].
void _window(WidgetTester tester, Size size, {double keyboard = 0}) {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2;
  tester.view.padding = const FakeViewPadding(top: 24 * 2);
  tester.view.viewPadding = const FakeViewPadding(top: 24 * 2);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
  addTearDown(tester.view.reset);
}

void _keyboardTo(WidgetTester tester, double keyboard) {
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
}

/// Opens a dialog with five boxes, as the form of S9 opens its own: 560 wide, tight
/// with the keyboard, and [scrolls] for `scrollsHeader`.
Future<void> _open(
  WidgetTester tester, {
  required bool scrolls,
  Size size = officeSideways,
  double keyboard = 0,
}) async {
  _window(tester, size, keyboard: keyboard);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAzDialog<void>(
              context: context,
              width: 560,
              tightWithKeyboard: true,
              builder: (context) => AzDialogFrame(
                title: 'Thêm nhân viên',
                subtitle: 'Hồ Lê Minh Hoàng',
                scrollsHeader: scrolls,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    for (final label in _labels) AzTextBox(label: label),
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

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AzTextBox && w.label == label),
  matching: find.byType(TextField),
);

Finder _whole(String label) =>
    find.byWidgetPredicate((w) => w is AzTextBox && w.label == label);

/// What the part of the dialog that scrolls shows.
Rect _viewport(WidgetTester tester) => tester.getRect(
  find
      .descendant(
        of: find.byType(AzDialogFrame),
        matching: find.byType(SingleChildScrollView),
      )
      .first,
);

bool _within(Rect inner, Rect outer) =>
    inner.top >= outer.top - 0.5 && inner.bottom <= outer.bottom + 0.5;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);

  group('AzDialogFrame with scrollsHeader', () {
    testWidgets('with room it is the plain frame: the title, the boxes and the '
        'footer are where they were', (tester) async {
      Map<String, Rect> places() => {
        'title': tester.getRect(find.text('Thêm nhân viên')),
        'subtitle': tester.getRect(find.text('Hồ Lê Minh Hoàng')),
        'first box': tester.getRect(_whole('Họ tên')),
        'last box': tester.getRect(_whole('Mật khẩu')),
        'footer': tester.getRect(find.text('Lưu')),
        'dialog': tester.getRect(find.byType(AzDialogFrame)),
      };

      await _open(tester, scrolls: false, size: tabletUpright);
      final plain = places();
      await tester.pumpWidget(const SizedBox());

      await _open(tester, scrolls: true, size: tabletUpright);
      final scrolling = places();

      for (final key in plain.keys) {
        expect(scrolling[key], plain[key], reason: key);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('on the office tablet on its side with the keyboard up, the header '
        'scrolls with the boxes and they have the room the footer leaves', (
      tester,
    ) async {
      await _open(tester, scrolls: true, keyboard: _keyboard);

      // The header is in the part that scrolls.
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.text('Thêm nhân viên'),
        ),
        findsOneWidget,
      );
      // 601 high, less the status bar's 24, the keyboard's 322 and 8 above and below:
      // 239 for the dialog, of which the footer takes 77. A box with its label is 68.
      expect(_viewport(tester).height, greaterThan(150));
      expect(tester.takeException(), isNull);
    });

    testWidgets('in the same window the plain frame leaves the boxes the room under a '
        'header that stays: the header\'s height less', (tester) async {
      await _open(tester, scrolls: false, keyboard: _keyboard);
      final plain = _viewport(tester).height;
      await tester.pumpWidget(const SizedBox());

      await _open(tester, scrolls: true, keyboard: _keyboard);
      final scrolling = _viewport(tester).height;

      // The header is 20 + 28 + 18 + 16 and its hairline: 83.
      expect(scrolling - plain, closeTo(83, 2));
      // About 80 left the plain frame room for one box with its label and no more,
      // and none for the line of an error under it.
      expect(plain, lessThan(100));
    });

    testWidgets('the box that has the focus is brought back into view when the '
        'keyboard comes up', (tester) async {
      await _open(tester, scrolls: true);

      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();

      _keyboardTo(tester, _keyboard);
      // The dialog follows the keyboard a step a frame.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      final viewport = _viewport(tester);
      // The whole box: its label above the field, and the field.
      expect(_within(tester.getRect(_whole('Mật khẩu')), viewport), isTrue);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: _box('Mật khẩu'),
                matching: find.byType(EditableText),
              ),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
    });

    testWidgets('a frame that comes late does not leave the box under the fold', (
      tester,
    ) async {
      // The case of decision D118: a frame later than the quarter of a second after
      // which the window is looked at again. The box is put back by the scroll view
      // saying it has less room, which does not depend on a clock.
      await _open(tester, scrolls: true);
      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();

      _keyboardTo(tester, _keyboard);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(
        _within(tester.getRect(_whole('Mật khẩu')), _viewport(tester)),
        isTrue,
      );
    });

    testWidgets('a box taller than the room: the line typed in is what is shown', (
      tester,
    ) async {
      await _open(tester, scrolls: true);
      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();

      // A keyboard that leaves the part that scrolls less than a box with its label.
      _keyboardTo(tester, 458);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      final viewport = _viewport(tester);
      expect(viewport.height, lessThan(tester.getSize(_whole('Mật khẩu')).height));
      final line = tester.getRect(
        find.descendant(of: _box('Mật khẩu'), matching: find.byType(EditableText)),
      );
      expect(_within(line, viewport), isTrue, reason: '$line in $viewport');
    });

    testWidgets('a person who scrolls up to the header is not pulled back to the '
        'box', (tester) async {
      await _open(tester, scrolls: true, keyboard: _keyboard);
      await tester.ensureVisible(_box('Mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(_box('Mật khẩu'));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(
        _within(tester.getRect(find.text('Thêm nhân viên')), _viewport(tester)),
        isTrue,
      );
    });
  });

  group('AzKeepFocusInView', () {
    testWidgets('a box that has the focus outside it is left where it is', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      final outside = ScrollController();
      addTearDown(outside.dispose);
      await tester.pumpWidget(
        staffApp(
          Column(
            children: [
              // A scroll view of its own, outside the widget, 200 high.
              SizedBox(
                height: 200,
                child: SingleChildScrollView(
                  controller: outside,
                  child: const Column(
                    children: [
                      SizedBox(height: 150),
                      AzTextBox(label: 'Ngoài'),
                      SizedBox(height: 300),
                    ],
                  ),
                ),
              ),
              const Expanded(
                child: AzKeepFocusInView(
                  child: SingleChildScrollView(child: AzTextBox(label: 'Trong')),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tap(_box('Ngoài'));
      await tester.pumpAndSettle();
      // The line typed in is in view, the label above it is not.
      outside.jumpTo(160);
      await tester.pumpAndSettle();

      // The keyboard comes up: the widget looks again, for its own boxes only.
      tester.view.viewInsets = const FakeViewPadding(bottom: 100 * 2);
      await tester.pumpAndSettle();
      await tester.pump(AzKeepFocusInView.settle);
      await tester.pumpAndSettle();

      expect(outside.offset, 160);
    });
  });

  group('AzTextBox', () {
    testWidgets('corrections and suggestions are on unless they are turned off', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      await tester.pumpWidget(
        staffApp(
          const Column(
            children: [
              AzTextBox(label: 'Họ tên'),
              AzTextBox(
                label: 'Tên đăng nhập',
                autocorrect: false,
                enableSuggestions: false,
              ),
            ],
          ),
        ),
      );

      final name = tester.widget<TextField>(_box('Họ tên'));
      expect(name.autocorrect, isTrue);
      expect(name.enableSuggestions, isTrue);
      final login = tester.widget<TextField>(_box('Tên đăng nhập'));
      expect(login.autocorrect, isFalse);
      expect(login.enableSuggestions, isFalse);
    });
  });

  group('azRevealFirstError', () {
    testWidgets('brings the first box with an error into view, and only it', (
      tester,
    ) async {
      setWindow(tester, phoneWindow);
      late BuildContext form;
      await tester.pumpWidget(
        staffApp(
          SingleChildScrollView(
            child: Builder(
              builder: (context) {
                form = context;
                return Column(
                  spacing: 12,
                  children: [
                    for (var i = 0; i < 20; i++)
                      AzTextBox(
                        label: 'Ô $i',
                        errorText: i == 15 || i == 18 ? 'Sai.' : null,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      final viewport = tester.getRect(find.byType(SingleChildScrollView));
      // A box with its label is 68 and 12 apart: the 16th starts at 1200.
      expect(_within(tester.getRect(_whole('Ô 15')), viewport), isFalse);

      azRevealFirstError(form);
      await tester.pumpAndSettle();

      expect(_within(tester.getRect(_whole('Ô 15')), viewport), isTrue);
      // The least that shows it: it is at the foot, and the next one with an error is
      // still below.
      expect(_within(tester.getRect(_whole('Ô 18')), viewport), isFalse);
    });
  });
}
