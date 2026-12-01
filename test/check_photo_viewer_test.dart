import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/check_photo_viewer.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The picture of a check, large (decision D108): what it is called over the picture,
/// which pictures it tries and in what order, that it is a page that does not cover the
/// ones under it (so closing it leaves them as they were), and that its words are cut
/// nowhere at 360 dp with the text at 1.3.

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

TimeCheck _check(
  int id,
  String loggedAt, {
  bool photo = true,
  bool frame = false,
}) => TimeCheck.fromJson({
  'id': id,
  'logged_at': loggedAt,
  'source': 'station',
  'device_id': 1,
  'device_label': 'Máy chấm công tầng 3',
  'device_location': null,
  'has_photo': photo,
  'has_frame': frame,
  'latitude': null,
  'longitude': null,
  'location_accuracy': null,
  'location_mocked': null,
});

final _workDay = DateTime(2026, 11, 3);

/// The button that closes the viewer.
Finder _close() =>
    find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Đóng');

Future<void> _show(
  WidgetTester tester,
  TimeCheck check, {
  String label = 'Vào',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: CheckPhotoViewer(check: check, label: label, workDate: _workDay),
    ),
  );
}

/// The addresses of the pictures the viewer has asked for so far, in the order it first
/// asked for each.
List<String> _urlsAsked(WidgetTester tester, List<String> seen) {
  for (final image in tester.widgetList<Image>(find.byType(Image))) {
    final provider = image.image;
    if (provider is NetworkImage && !seen.contains(provider.url)) {
      seen.add(provider.url);
    }
  }
  return seen;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  group('what the picture is called', () {
    testWidgets('the check and the minute it was made, over the picture', (
      tester,
    ) async {
      await _show(tester, _check(901, '2026-11-03T07:46:12'));

      expect(
        find.textContaining('Vào · 07:46', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('+1'), findsNothing);
    });

    testWidgets('a check made after midnight, which is still that day\'s, carries the small "+1"', (
      tester,
    ) async {
      await _show(tester, _check(902, '2026-11-04T03:58:10'), label: 'Ra');

      expect(
        find.textContaining('Ra · 03:58', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('has a button that closes it', (tester) async {
      await _show(tester, _check(901, '2026-11-03T07:46:12'));

      expect(_close(), findsOneWidget);
    });
  });

  group('the system bars over the black page (decision D145)', () {
    testWidgets('light icons in the status bar and light buttons in the navigation bar, which is transparent', (
      tester,
    ) async {
      final asked = <Map<Object?, Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
            asked.add(Map.of(call.arguments as Map));
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      // A page with dark buttons in the bar before the picture is opened.
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
      await tester.pump();

      await _show(tester, _check(901, '2026-11-03T07:46:12'));
      await tester.pump();

      expect(asked, isNotEmpty);
      expect(asked.last['statusBarIconBrightness'], 'Brightness.light');
      expect(asked.last['systemNavigationBarIconBrightness'], 'Brightness.light');
      expect(asked.last['systemNavigationBarColor'], 0);
    });
  });

  group('which pictures it tries', () {
    /// Lets the viewer try what it has to try, as the test's network answers none.
    Future<List<String>> tryAll(WidgetTester tester) async {
      final seen = <String>[];
      _urlsAsked(tester, seen);
      for (var i = 0; i < 40 && find.text('Không tải được ảnh.').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        _urlsAsked(tester, seen);
      }
      return seen;
    }

    testWidgets('the whole frame first, when the check kept one, then the face, then a sentence', (
      tester,
    ) async {
      await _show(tester, _check(901, '2026-11-03T07:46:12', frame: true));

      final seen = await tryAll(tester);

      expect(find.text('Không tải được ảnh.'), findsOneWidget);
      expect(seen, hasLength(2));
      expect(seen[0], endsWith('/checks/901/frame'));
      expect(seen[1], endsWith('/checks/901/photo'));
    });

    testWidgets('the face alone, when the check kept no frame (one from before the frames were kept)', (
      tester,
    ) async {
      await _show(tester, _check(902, '2026-11-03T16:53:30'));

      final seen = await tryAll(tester);

      expect(find.text('Không tải được ảnh.'), findsOneWidget);
      expect(seen, hasLength(1));
      expect(seen.single, endsWith('/checks/902/photo'));
    });
  });

  group('at 360 dp with the text at 1.3 (TRACKING 5.1, point 3)', () {
    testWidgets('the title of a check after midnight, with its small "+1", and the sentence that stands where the picture would be, are cut nowhere', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(360, 800) * 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _show(
        tester,
        _check(902, '2026-11-04T03:58:10'),
        label: 'Lượt chấm công',
      );
      for (var i = 0; i < 40 && find.text('Không tải được ảnh.').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Không tải được ảnh.'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      final texts = find.descendant(
        of: find.byType(CheckPhotoViewer),
        matching: find.byType(RichText),
      );
      expect(texts, findsWidgets);
      for (final element in texts.evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'cut: "${paragraph.text.toPlainText()}"',
        );
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('closing it leaves the pages under it as they were', () {
    testWidgets('the page under it is not turned off, so it does not take being shown again for coming back to a tab', (
      tester,
    ) async {
      final seen = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  _TickerProbe(seen),
                  TextButton(
                    onPressed: () => showCheckPhoto(
                      context,
                      check: _check(901, '2026-11-03T07:46:12'),
                      label: 'Vào',
                      workDate: _workDay,
                    ),
                    child: const Text('Mở ảnh'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(seen, [true]);

      await tester.tap(find.text('Mở ảnh'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsOneWidget);

      await tester.tap(_close());
      await tester.pumpAndSettle();
      expect(find.byType(CheckPhotoViewer), findsNothing);

      // An opaque page would have turned the tickers under it off and back on, which is
      // what a list reads as its tab coming back (and reads its month again for): the
      // probe would have seen [true, false, true].
      expect(seen, [true]);
    });

    testWidgets('and it is a page that covers: what is under it cannot be touched', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => taps++,
                    child: const Text('Dưới ảnh'),
                  ),
                  TextButton(
                    onPressed: () => showCheckPhoto(
                      context,
                      check: _check(901, '2026-11-03T07:46:12'),
                      label: 'Vào',
                      workDate: _workDay,
                    ),
                    child: const Text('Mở ảnh'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở ảnh'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dưới ảnh'), warnIfMissed: false);
      await tester.pump();

      expect(taps, 0);
    });
  });
}

/// Something that says what its tickers were, each time they changed: the signal the
/// admin's lists take for "the tab is shown again". What it saw is left in [seen].
class _TickerProbe extends StatefulWidget {
  const _TickerProbe(this.seen);

  final List<bool> seen;

  @override
  State<_TickerProbe> createState() => _TickerProbeState();
}

class _TickerProbeState extends State<_TickerProbe> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.seen.add(TickerMode.valuesOf(context).enabled);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
