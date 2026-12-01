import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/theme/app_dimens.dart';
import 'package:flutter_application_1/theme/app_layout.dart';

/// The layout rule: which of phone, tablet upright and tablet sideways a window
/// is, and where the two-pane line falls.
///
/// The sizes are the ones the redesign is checked on. The two "design" tablets are
/// the boards' own (834 x 1194 and 1194 x 834). The "a9" pair is the Galaxy Tab A9
/// the HR office runs the app on: 800 x 1340 physical pixels at 213 dpi, that is
/// a device pixel ratio of 213 / 160, which makes it 600.9 x 1006.6 logical
/// pixels. Held upright it is 0.9 wider than the old 600 line, and these tests
/// are there to keep it a tablet if that margin shrinks.
const _a9Ratio = 213 / 160;
const _a9Upright = Size(800 / _a9Ratio, 1340 / _a9Ratio);
const _a9Sideways = Size(1340 / _a9Ratio, 800 / _a9Ratio);

void main() {
  group('AppLayout.formFactor', () {
    test('the boards phone, the emulator phone and a phone on its side', () {
      expect(const AppLayout(Size(390, 844)).formFactor, AppFormFactor.phone);
      expect(const AppLayout(Size(411, 914)).formFactor, AppFormFactor.phone);
      // 2340 x 1080 at 2.75: the Redmi Note 9 turned sideways. Wide, not tall.
      expect(
        AppLayout(const Size(2340, 1080) / 2.75).formFactor,
        AppFormFactor.phone,
      );
      expect(const AppLayout(Size(914, 411)).formFactor, AppFormFactor.phone);
    });

    test('the boards tablets, upright and sideways', () {
      expect(
        const AppLayout(Size(834, 1194)).formFactor,
        AppFormFactor.tabletPortrait,
      );
      expect(
        const AppLayout(Size(1194, 834)).formFactor,
        AppFormFactor.tabletLandscape,
      );
    });

    test('the Galaxy Tab A9, upright and sideways', () {
      expect(_a9Upright.width, closeTo(600.9, 0.05));
      expect(AppLayout(_a9Upright).formFactor, AppFormFactor.tabletPortrait);
      expect(AppLayout(_a9Sideways).formFactor, AppFormFactor.tabletLandscape);
    });

    test(
      'the office tablet stays a tablet when its density rounds the other way',
      () {
        // 214 dpi puts the same 800 pixels at 598.5. Under the old 600 line that
        // was a phone; the new line has to absorb a few steps of it.
        for (final dpi in [213, 214, 216, 220, 225]) {
          final ratio = dpi / 160;
          final upright = Size(800 / ratio, 1340 / ratio);
          final sideways = Size(1340 / ratio, 800 / ratio);
          expect(
            AppLayout(upright).isTablet,
            isTrue,
            reason: '$dpi dpi upright',
          );
          expect(
            AppLayout(sideways).isTablet,
            isTrue,
            reason: '$dpi dpi sideways',
          );
        }
      },
    );

    test(
      'Android 13 draws the app between the system bars, and a9 sideways is still a tablet',
      () {
        // The window loses the status bar (32 px) and the navigation bar (43 px) of
        // the 800 pixel height: 725 / 1.33125 = 544.6, above the 480 floor.
        final window = Size(1340 / _a9Ratio, (800 - 32 - 43) / _a9Ratio);
        expect(AppLayout(window).formFactor, AppFormFactor.tabletLandscape);
      },
    );

    test('a phone at the smallest display size is a phone below the line', () {
      expect(const AppLayout(Size(527, 1173)).formFactor, AppFormFactor.phone);
    });

    test('too short is not a tablet, however wide', () {
      expect(const AppLayout(Size(1280, 479)).isTablet, isFalse);
      expect(const AppLayout(Size(1280, 480)).isTablet, isTrue);
    });

    test('a square window counts as upright', () {
      expect(
        const AppLayout(Size(700, 700)).formFactor,
        AppFormFactor.tabletPortrait,
      );
    });
  });

  group('AppLayout decisions', () {
    test('only a tablet held sideways uses the rail', () {
      expect(const AppLayout(Size(390, 844)).usesRail, isFalse);
      expect(AppLayout(_a9Upright).usesRail, isFalse);
      expect(const AppLayout(Size(834, 1194)).usesRail, isFalse);
      expect(AppLayout(_a9Sideways).usesRail, isTrue);
      expect(const AppLayout(Size(1194, 834)).usesRail, isTrue);
    });

    test('every tablet opens forms as dialogs and no phone does', () {
      expect(const AppLayout(Size(390, 844)).usesDialogs, isFalse);
      expect(const AppLayout(Size(914, 411)).usesDialogs, isFalse);
      expect(AppLayout(_a9Upright).usesDialogs, isTrue);
      expect(AppLayout(_a9Sideways).usesDialogs, isTrue);
    });

    test('the page margin is 16 on a phone and 24 on a tablet', () {
      expect(const AppLayout(Size(390, 844)).gutter, 16);
      expect(const AppLayout(Size(834, 1194)).gutter, 24);
    });
  });

  group('two panes', () {
    test('the line is 720 on the width the pair is given', () {
      expect(AppBreakpoint.fitsTwoPanes(719.9), isFalse);
      expect(AppBreakpoint.fitsTwoPanes(720), isTrue);
    });

    test('the office tablet upright has one column, sideways it has two', () {
      expect(AppBreakpoint.fitsTwoPanes(_a9Upright.width), isFalse);
      // Sideways the rail takes 88 off the width.
      expect(AppBreakpoint.fitsTwoPanes(_a9Sideways.width - 88), isTrue);
    });

    test('the boards tablets have two columns in both orientations', () {
      expect(AppBreakpoint.fitsTwoPanes(834), isTrue);
      expect(AppBreakpoint.fitsTwoPanes(1194 - 88), isTrue);
    });

    test('a phone held upright is far short of the line', () {
      expect(AppBreakpoint.fitsTwoPanes(390), isFalse);
      expect(AppBreakpoint.fitsTwoPanes(411), isFalse);
    });

    test(
      'width is only half the rule, which is why a phone sideways needs the window kind too',
      () {
        // 914 clears 720, and a phone turned sideways is 914 wide. What keeps it
        // from getting two columns is that the window is not a tablet; AzMasterDetail
        // asks for both, and its own test covers it.
        expect(AppBreakpoint.fitsTwoPanes(914), isTrue);
        expect(const AppLayout(Size(914, 411)).isTablet, isFalse);
      },
    );
  });

  group('AppLayout.of', () {
    Future<AppLayout> ask(
      WidgetTester tester,
      Size physical,
      double ratio,
    ) async {
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = physical;
      addTearDown(tester.view.reset);

      late AppLayout answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              answer = AppLayout.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return answer;
    }

    testWidgets('reads the logical size of the window', (tester) async {
      final upright = await ask(tester, const Size(800, 1340), _a9Ratio);
      expect(upright.formFactor, AppFormFactor.tabletPortrait);
      final sideways = await ask(tester, const Size(1340, 800), _a9Ratio);
      expect(sideways.formFactor, AppFormFactor.tabletLandscape);
      final phone = await ask(tester, const Size(1080, 2400), 420 / 160);
      expect(phone.formFactor, AppFormFactor.phone);
    });

    testWidgets('agrees with AppBreakpoint.isTablet', (tester) async {
      late bool legacy;
      tester.view.devicePixelRatio = _a9Ratio;
      tester.view.physicalSize = const Size(800, 1340);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              legacy = AppBreakpoint.isTablet(context);
              expect(AppLayout.of(context).isTablet, legacy);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(legacy, isTrue);
    });
  });
}
