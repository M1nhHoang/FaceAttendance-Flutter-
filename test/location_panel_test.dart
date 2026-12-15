import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/services/check_location.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/location_panel.dart';

/// The panel the check screens show while location is not ready (2026-12-10):
/// its words for each state on each platform, exactly as the user set them, and
/// the button under them.
void main() {
  const android = TargetPlatform.android;
  const iOS = TargetPlatform.iOS;

  group('the words, per state and platform', () {
    test('permission not granted and the system can still ask', () {
      for (final platform in [android, iOS]) {
        expect(
          locationPanelCopy(CheckLocationState.denied, platform),
          const LocationPanelCopy(
            'Ứng dụng chưa được cấp quyền vị trí.',
            'Cho phép',
          ),
        );
      }
    });

    test('permission refused for good, Android: the path in its settings', () {
      expect(
        locationPanelCopy(CheckLocationState.deniedForever, android),
        const LocationPanelCopy(
          'Bạn đang từ chối quyền vị trí cho ứng dụng này. Để chấm công, hãy vào '
              'Cài đặt → Ứng dụng → AZ Vision → Quyền → Vị trí và cho phép.',
          'Mở Cài đặt',
        ),
      );
    });

    test('permission refused, iOS: the path in its settings', () {
      expect(
        locationPanelCopy(CheckLocationState.deniedForever, iOS),
        const LocationPanelCopy(
          'Bạn đang từ chối quyền vị trí cho ứng dụng này. Để chấm công, hãy vào '
              'Cài đặt → Face Attendance → Vị trí và chọn Khi dùng ứng dụng.',
          'Mở Cài đặt',
        ),
      );
    });

    test('location off, Android: a button that switches it on', () {
      expect(
        locationPanelCopy(CheckLocationState.serviceOff, android),
        const LocationPanelCopy(
          'Định vị đang tắt. Hãy bật định vị để chấm công.',
          'Bật định vị',
        ),
      );
    });

    test('location off, iOS: the path, and no button (iOS cannot open it)', () {
      expect(
        locationPanelCopy(CheckLocationState.serviceOff, iOS),
        const LocationPanelCopy(
          'Định vị đang tắt. Để chấm công, hãy vào Cài đặt → Quyền riêng tư & '
              'Bảo mật → Dịch vụ định vị và bật lên.',
          null,
        ),
      );
    });

    test('Google Location Accuracy refused, Android', () {
      expect(
        locationPanelCopy(CheckLocationState.settingsRefused, android),
        const LocationPanelCopy(
          'Độ chính xác vị trí của Google đang tắt. Hãy bật để chấm công.',
          'Bật',
        ),
      );
    });

    test('nothing for a state that blocks nothing', () {
      for (final platform in [android, iOS]) {
        for (final state in [
          CheckLocationState.idle,
          CheckLocationState.ready,
          CheckLocationState.unknown,
        ]) {
          expect(locationPanelCopy(state, platform), isNull);
          expect(state.blocksChecks, isFalse);
        }
      }
    });

    test('every state that blocks has words, with no dash and a real arrow', () {
      for (final platform in [android, iOS]) {
        for (final state in CheckLocationState.values) {
          final copy = locationPanelCopy(state, platform);
          expect(copy != null, state.blocksChecks, reason: '$state $platform');
          if (copy == null) continue;
          final all = '${copy.message} ${copy.button ?? ''}';
          expect(all, isNot(contains('—')), reason: 'em dash');
          expect(all, isNot(contains('–')), reason: 'en dash');
          expect(all, isNot(contains('->')));
          if (all.contains('Cài đặt ')) expect(all, contains('→'));
          expect(copy.message, endsWith('.'));
        }
      }
    });
  });

  group('the panel', () {
    Future<void> pump(
      WidgetTester tester,
      LocationPanelCopy copy, {
      bool busy = false,
      VoidCallback? onPressed,
    }) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(390, 844) * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: LocationPanel(
                  copy: copy,
                  busy: busy,
                  onPressed: onPressed ?? () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('the message, and under it the one button', (tester) async {
      var taps = 0;
      await pump(
        tester,
        locationPanelCopy(CheckLocationState.serviceOff, android)!,
        onPressed: () => taps++,
      );
      final message = find.text('Định vị đang tắt. Hãy bật định vị để chấm công.');
      final button = find.text('Bật định vị');
      expect(message, findsOneWidget);
      expect(button, findsOneWidget);
      expect(
        tester.getRect(button).top,
        greaterThan(tester.getRect(message).bottom),
      );
      await tester.tap(button);
      expect(taps, 1);
    });

    testWidgets('a long message wraps whole, inside the panel', (tester) async {
      await pump(
        tester,
        locationPanelCopy(CheckLocationState.deniedForever, android)!,
      );
      expect(tester.takeException(), isNull);
      final text = tester.getRect(find.textContaining('Bạn đang từ chối'));
      final panel = tester.getRect(find.byType(LocationPanel));
      expect(text.left, greaterThanOrEqualTo(panel.left));
      expect(text.right, lessThanOrEqualTo(panel.right));
      expect(find.text('Mở Cài đặt'), findsOneWidget);
    });

    testWidgets('no button where there is nothing to press', (tester) async {
      await pump(tester, locationPanelCopy(CheckLocationState.serviceOff, iOS)!);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.textContaining('Dịch vụ định vị'), findsOneWidget);
    });

    testWidgets('busy while its dialog is up: a spinner, and no second tap',
        (tester) async {
      var taps = 0;
      await pump(
        tester,
        locationPanelCopy(CheckLocationState.settingsRefused, android)!,
        busy: true,
        onPressed: () => taps++,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Bật'), findsNothing);
      await tester.tap(find.byType(ElevatedButton));
      expect(taps, 0);
    });
  });
}
