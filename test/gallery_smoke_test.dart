import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/dev/widget_gallery.dart';

/// Every page of the widget gallery, at the six window sizes the redesign is
/// checked on, with nothing overflowing and nothing throwing.
///
/// The gallery lays the shared widgets out the way the boards do, so this is the
/// check that they hold together at 601 wide, the HR tablet held upright, where
/// the boards' tablet arrangement does not fit (the header's switch and search box
/// overflowed it by 135 before the pages learned to ask
/// `AppLayout.hasRoomForTwoPanes`). Overflow is a thrown error in a test, so no
/// assertion is needed beyond taking the exception.
///
/// The real fonts are loaded. The test font draws every letter a full em wide,
/// which overflows rows that fit with Inter, and a check that fails for a reason
/// the device does not have is worse than none.
const _pages = [
  'Khung điều hướng',
  'Đầu trang',
  'Chi tiết ngày',
  'Danh sách và chi tiết',
  'Giữ danh sách khi xoay',
  'Hồ sơ',
  'Hộp thoại và sheet',
  'Màu và biểu tượng',
];

class _Window {
  const _Window(this.name, this.width, this.height);

  final String name;
  final double width;
  final double height;
}

const _windows = [
  _Window('phone', 390, 844),
  _Window('phone sideways', 844, 390),
  _Window('tablet upright, boards size', 834, 1194),
  _Window('tablet sideways, boards size', 1194, 834),
  // 800 x 1340 at 213 dpi, which is 600.9 x 1006.6 logical.
  _Window('HR tablet upright', 600.9, 1006.6),
  _Window('HR tablet sideways', 1006.6, 600.9),
];

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }

  await load('Inter', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.ttf',
  ]);
  await load('BalooDa2', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/BalooDa2-$w.ttf',
  ]);
  await load('Outfit', [
    for (final w in [200, 400, 500, 600]) 'assets/fonts/Outfit-$w.ttf',
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  for (final window in _windows) {
    group('the gallery at ${window.name}', () {
      for (final page in _pages) {
        testWidgets(page, (tester) async {
          tester.view.devicePixelRatio = 2.0;
          tester.view.physicalSize = Size(window.width, window.height) * 2;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(const GalleryApp());
          // The list of pages is longer than a window 390 tall: bring the
          // button into view before tapping it, and check the page did open
          // (the home page is off stage behind it). A tap below the edge of
          // the window opens nothing, and the test used to pass on it.
          await tester.scrollUntilVisible(find.text(page), 80);
          await tester.pumpAndSettle();
          await tester.tap(find.text(page));
          await tester.pumpAndSettle();
          expect(
            find.text('Thư viện widget'),
            findsNothing,
            reason: '$page did not open at ${window.name}',
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '$page at ${window.name}',
          );

          // The page that opens a sheet or a dialog: open each and close it.
          for (final opener in const [
            'Đặt lại mật khẩu',
            'Đặt lại mật khẩu, bắt buộc sheet',
          ]) {
            if (page != 'Hộp thoại và sheet') break;
            await tester.ensureVisible(find.text(opener).first);
            await tester.pumpAndSettle();
            await tester.tap(find.text(opener).first);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '"$opener" at ${window.name}',
            );
            // The barrier is the part of the window the sheet or dialog does
            // not cover; a tap at the corner closes it.
            await tester.tapAt(const Offset(2, 2));
            await tester.pumpAndSettle();
          }
        });
      }
    });
  }
}
