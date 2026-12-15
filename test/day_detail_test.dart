import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/check_photo_viewer.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The panel of one day, on its own: the picture each check's tile shows (decision
/// D146) and "Mở bản đồ" under a check's coordinates (decision D147), in the three
/// shapes the panel takes (a phone, a tablet held sideways, a tablet held upright).
///
/// What a tap on "Mở bản đồ" hands over is read from a stand-in for the platform side
/// of url_launcher, which says what it was asked to open and how, and answers as a
/// phone would that has an app for the address, has none, or refuses.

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

/// One check, as `GET /checks` sends it.
TimeCheck _check(
  int id,
  String loggedAt, {
  String source = 'station',
  bool photo = false,
  bool frame = false,
  double? lat,
  double? lng,
  double? accuracy,
  bool? mocked,
  String? location,
  bool? outside,
  int? distance,
  bool? noLocation,
}) => TimeCheck.fromJson({
  'id': id,
  'logged_at': loggedAt,
  'source': source,
  'device_id': source == 'station' ? 1 : null,
  'device_label': source == 'station' ? 'Máy chấm công tầng 3' : null,
  'device_location': location,
  'has_photo': photo,
  'has_frame': frame,
  'latitude': lat,
  'longitude': lng,
  'location_accuracy': accuracy,
  'location_mocked': mocked,
  'outside': outside,
  'distance_m': distance,
  'no_location': noLocation,
});

/// 19/11: in at 07:52, out at 17:35, closed, nothing wrong with it.
final DayFacts _facts = DayFacts(
  date: DateTime(2026, 11, 19),
  today: DateTime(2026, 11, 23),
  row: TimesheetDay.fromJson({
    'employee_id': 1,
    'work_date': '2026-11-19',
    'status': 'present',
    'first_check': '2026-11-19T07:52:10',
    'last_check': '2026-11-19T17:35:00',
    'check_count': 2,
    'worked_minutes': 583,
    'late_minutes': 0,
    'early_minutes': 0,
    'late_penalty': 'none',
    'early_penalty': 'none',
    'attendance_penalty': 'none',
    'first_source': 'mobile',
    'last_source': 'station',
    'is_final': true,
    'excused_by': null,
    'excuse_reason': null,
  }),
);

/// The arrival from a phone that kept its frame and sent its coordinates, and the
/// departure at a kiosk from before the frames were kept, with no coordinates.
final List<TimeCheck> _twoChecks = [
  _check(
    901,
    '2026-11-19T07:52:10',
    source: 'mobile',
    photo: true,
    frame: true,
    lat: 16.054512,
    lng: 108.202301,
    accuracy: 12,
  ),
  _check(902, '2026-11-19T17:35:00', photo: true),
];

const String _mapsUrl =
    'https://www.google.com/maps/search/?api=1&query=16.054512,108.202301';

Future<void> _show(
  WidgetTester tester, {
  required DayDetailStyle style,
  List<TimeCheck>? checks,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DayDetail(
            facts: _facts,
            checks: checks ?? _twoChecks,
            loading: false,
            error: null,
            onRetry: () {},
            style: style,
          ),
        ),
      ),
    ),
  );
}

/// The addresses of the pictures asked for so far, each once, in the order first seen.
List<String> _urlsAsked(WidgetTester tester, List<String> seen) {
  for (final image in tester.widgetList<Image>(find.byType(Image))) {
    final provider = image.image;
    if (provider is NetworkImage && !seen.contains(provider.url)) {
      seen.add(provider.url);
    }
  }
  return seen;
}

/// The address of a picture without the server in front of it: "/checks/901/frame".
String _route(String url) => url.substring(url.indexOf('/checks/'));

/// A stand-in for url_launcher's platform side: it keeps what it was asked to open and
/// answers [answer], or throws [error] the way Android does when no app takes it.
class _Launcher extends UrlLauncherPlatform {
  final List<(String, PreferredLaunchMode)> asked = [];
  bool answer = true;
  Object? error;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    asked.add((url, options.mode));
    final failure = error;
    if (failure != null) throw failure;
    return answer;
  }
}

_Launcher _standIn() {
  final original = UrlLauncherPlatform.instance;
  final launcher = _Launcher();
  UrlLauncherPlatform.instance = launcher;
  addTearDown(() => UrlLauncherPlatform.instance = original);
  return launcher;
}

Finder _link() => find.text('Mở bản đồ');

const String _failure = 'Không mở được bản đồ.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  group('the picture in a check\'s tile (D146)', () {
    for (final style in DayDetailStyle.values) {
      testWidgets('${style.name}: the whole frame when the check kept one, the face when it did not', (
        tester,
      ) async {
        await _show(tester, style: style);

        final first = _urlsAsked(tester, []).map(_route).toList();
        expect(first, containsAll(['/checks/901/frame', '/checks/902/photo']));
        // The face of the check that kept its frame is not asked for while the frame
        // is on its way.
        expect(first, isNot(contains('/checks/901/photo')));
        expect(first, hasLength(2));
      });

      testWidgets('${style.name}: the face of a check that kept a frame, when the frame cannot be read', (
        tester,
      ) async {
        await _show(tester, style: style);

        // The test's network answers no picture: the frame fails, and the face is
        // asked for in its place. The tile is still a tile and still opens.
        final seen = <String>[];
        _urlsAsked(tester, seen);
        for (var i = 0; i < 40 && !seen.any((u) => u.endsWith('/checks/901/photo')); i++) {
          await tester.pump(const Duration(milliseconds: 50));
          _urlsAsked(tester, seen);
        }
        final routes = seen.map(_route).toList();
        expect(routes.indexOf('/checks/901/frame'), lessThan(routes.indexOf('/checks/901/photo')));
        expect(routes.where((r) => r == '/checks/902/frame'), isEmpty);
      });

      testWidgets('${style.name}: the tile keeps its size, its corners and its ring, and the frame covers it', (
        tester,
      ) async {
        await _show(tester, style: style);

        final (size, radius) = switch (style) {
          DayDetailStyle.phone => (44.0, 12.0),
          DayDetailStyle.panel => (64.0, 14.0),
          DayDetailStyle.section => (56.0, 12.0),
        };
        final tiles = tester.widgetList<AzFaceTile>(find.byType(AzFaceTile)).toList();
        expect(tiles, hasLength(2));
        for (final tile in tiles) {
          expect(tile.size, size);
          expect(tile.radius, radius);
          expect(tile.ring, style == DayDetailStyle.phone ? isNull : AppPalette.okRing);
        }
        expect(
          tester.getSize(find.byType(AzFaceTile).first),
          Size(size, size),
        );

        final frame = tester.widgetList<Image>(find.byType(Image)).firstWhere(
          (image) =>
              image.image is NetworkImage &&
              (image.image as NetworkImage).url.endsWith('/checks/901/frame'),
        );
        expect(frame.fit, BoxFit.cover);
        expect(frame.width, size);
        expect(frame.height, size);
      });
    }

    testWidgets('a tap on the tile of a check with a frame still opens the large picture', (
      tester,
    ) async {
      await _show(tester, style: DayDetailStyle.panel);

      await tester.tap(
        find
            .ancestor(
              of: find.byType(AuthImage).first,
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckPhotoViewer), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CheckPhotoViewer),
          matching: find.textContaining('Vào · 07:52', findRichText: true),
        ),
        findsOneWidget,
      );
    });
  });

  group('"Mở bản đồ" (D147)', () {
    for (final style in DayDetailStyle.values) {
      testWidgets('${style.name}: under the coordinates of a check that has them, and nowhere else', (
        tester,
      ) async {
        await _show(
          tester,
          style: style,
          checks: [
            _twoChecks.first,
            // A phone's check with no fix, and one HR typed in: no link for either.
            _check(903, '2026-11-19T12:01:00', source: 'mobile'),
            _check(904, '2026-11-19T13:30:00', source: 'manual'),
            _twoChecks.last,
          ],
        );

        // The phone's check with no fix and the kiosk's that says nowhere it stands.
        expect(find.text('Chưa có vị trí'), findsNWidgets(2));
        expect(_link(), findsOneWidget);
        final coordinates = tester.getRect(
          find.text('16.05451, 108.20230 (± 12m)'),
        );
        final link = tester.getRect(_link());
        // The line right under the coordinates, at their left edge: what is between
        // them is the column's own gap and the 4 of the link's taller line.
        expect(link.left, coordinates.left);
        expect(link.top, greaterThanOrEqualTo(coordinates.bottom));
        expect(link.top - coordinates.bottom, lessThanOrEqualTo(2 + 4 + 0.5));
      });
    }

    testWidgets('a kiosk that sent its coordinates: the link follows the line of where it stands', (
      tester,
    ) async {
      await _show(
        tester,
        style: DayDetailStyle.panel,
        checks: [
          _check(
            905,
            '2026-11-19T07:52:10',
            location: 'Tầng 1, sảnh chính',
            lat: 16.0,
            lng: 108.0,
          ),
          _twoChecks.last,
        ],
      );

      expect(_link(), findsOneWidget);
      expect(
        tester.getRect(_link()).top,
        greaterThanOrEqualTo(tester.getRect(find.text('Tầng 1, sảnh chính')).bottom),
      );
    });

    testWidgets('the label of a mocked position comes after it', (tester) async {
      await _show(
        tester,
        style: DayDetailStyle.phone,
        checks: [
          _check(
            906,
            '2026-11-19T07:52:10',
            source: 'mobile',
            lat: 16.054512,
            lng: 108.202301,
            mocked: true,
          ),
          _twoChecks.last,
        ],
      );

      expect(
        tester.getRect(find.text('Vị trí giả')).top,
        greaterThanOrEqualTo(tester.getRect(_link()).bottom),
      );
    });

    testWidgets('a check outside the office says so, and how far, between the '
        'position and the link', (tester) async {
      await _show(
        tester,
        style: DayDetailStyle.phone,
        checks: [
          _check(
            907,
            '2026-11-19T07:52:10',
            source: 'mobile',
            lat: 16.03491,
            lng: 108.22134,
            outside: true,
            distance: 2980,
          ),
          _twoChecks.last,
        ],
      );

      expect(find.text('Ngoài phạm vi'), findsOneWidget);
      expect(find.text('Cách văn phòng 3 km'), findsOneWidget);
      final distance = tester.getRect(find.text('Cách văn phòng 3 km'));
      expect(
        distance.top,
        greaterThanOrEqualTo(tester.getRect(find.text('16.03491, 108.22134')).bottom),
      );
      expect(distance.bottom, lessThanOrEqualTo(tester.getRect(_link()).top));
      expect(find.text('Không có vị trí'), findsNothing);
    });

    testWidgets('a check sent without a position says so in its tag alone', (
      tester,
    ) async {
      await _show(
        tester,
        style: DayDetailStyle.phone,
        checks: [
          _check(908, '2026-11-19T07:52:10', source: 'mobile', noLocation: true),
          _twoChecks.last,
        ],
      );

      expect(find.text('Không có vị trí'), findsOneWidget);
      expect(find.text('Tắt định vị'), findsNothing);
      expect(find.text('Ngoài phạm vi'), findsNothing);
      // The tagged arrival leaves out the amber "Chưa có vị trí", which would
      // say the same thing twice. The kiosk's departure has no place either and
      // no tag, and keeps it: the one left is below the arrival's tag.
      expect(find.text('Chưa có vị trí'), findsOneWidget);
      expect(
        tester.getRect(find.text('Chưa có vị trí')).top,
        greaterThan(tester.getRect(find.text('Không có vị trí')).bottom),
      );
    });

    testWidgets('a check inside the office, or one the server did not mark, carries no label', (
      tester,
    ) async {
      await _show(
        tester,
        style: DayDetailStyle.phone,
        checks: [
          _check(
            909,
            '2026-11-19T07:52:10',
            source: 'mobile',
            lat: 16.054512,
            lng: 108.202301,
            outside: false,
            distance: 40,
          ),
          _check(910, '2026-11-19T17:35:00', source: 'mobile', noLocation: false),
        ],
      );

      expect(find.text('Ngoài phạm vi'), findsNothing);
      expect(find.text('Không có vị trí'), findsNothing);
      expect(find.textContaining('Cách văn phòng'), findsNothing);
    });

    testWidgets('is blue, of weight 500 and underlined, the web page\'s link', (tester) async {
      await _show(tester, style: DayDetailStyle.phone);

      final text = tester.widget<Text>(_link());
      expect(text.style?.color, AppPalette.accentInk);
      expect(text.style?.fontWeight, FontWeight.w500);
      expect(text.style?.decoration, TextDecoration.underline);
    });

    for (final style in DayDetailStyle.values) {
      testWidgets('${style.name}: a tap hands Google Maps at the point to another app', (
        tester,
      ) async {
        final launcher = _standIn();
        await _show(tester, style: style);

        await tester.tap(_link());
        await tester.pump();

        expect(launcher.asked, [(_mapsUrl, PreferredLaunchMode.externalApplication)]);
        expect(find.text(_failure), findsNothing);
      });
    }

    testWidgets('when no app takes the address: a short sentence under the link, which goes when it opens', (
      tester,
    ) async {
      final launcher = _standIn()..answer = false;
      await _show(tester, style: DayDetailStyle.phone);

      await tester.tap(_link());
      await tester.pump();

      expect(launcher.asked, hasLength(1));
      expect(find.text(_failure), findsOneWidget);
      expect(_failure, endsWith('.'));
      expect(
        tester.getRect(find.text(_failure)).top,
        greaterThanOrEqualTo(tester.getRect(_link()).bottom),
      );
      expect(tester.widget<Text>(find.text(_failure)).style?.color, AppPalette.dangerAlert);

      // Tried again, and this time an app takes it.
      launcher.answer = true;
      await tester.tap(_link());
      await tester.pump();

      expect(launcher.asked, hasLength(2));
      expect(find.text(_failure), findsNothing);
    });

    testWidgets('when Android says so with an exception (no app for the address): the same sentence', (
      tester,
    ) async {
      final launcher = _standIn()
        ..error = PlatformException(
          code: 'ACTIVITY_NOT_FOUND',
          message: 'No Activity found to handle intent { $_mapsUrl }',
        );
      await _show(tester, style: DayDetailStyle.panel);

      await tester.tap(_link());
      await tester.pump();

      expect(launcher.asked, hasLength(1));
      expect(find.text(_failure), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a second tap while the first is being handed over opens nothing more', (
      tester,
    ) async {
      final launcher = _SlowLauncher();
      final original = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = original);
      await _show(tester, style: DayDetailStyle.phone);

      await tester.tap(_link());
      await tester.pump();
      await tester.tap(_link());
      await tester.pump();
      expect(launcher.asked, 1);

      launcher.finish(true);
      await tester.pump();
      await tester.tap(_link());
      await tester.pump();
      expect(launcher.asked, 2);
      launcher.finish(true);
      await tester.pump();
    });

    testWidgets('a screen reader is told it is a link named "Mở bản đồ", with its address, that can be pressed', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final launcher = _standIn();
      await _show(tester, style: DayDetailStyle.phone);

      final link = find.bySemanticsLabel('Mở bản đồ');
      expect(link, findsOneWidget);
      final data = tester.getSemantics(link).getSemanticsData();
      expect(data.label, 'Mở bản đồ');
      expect(data.flagsCollection.isLink, isTrue);
      expect(data.flagsCollection.isButton, isFalse);
      expect(data.linkUrl, Uri.parse(_mapsUrl));
      expect(data.hasAction(SemanticsAction.tap), isTrue);

      // Pressed through the screen reader, it opens the same address.
      tester.semantics.tap(find.semantics.byLabel('Mở bản đồ'));
      await tester.pump();
      expect(launcher.asked, [(_mapsUrl, PreferredLaunchMode.externalApplication)]);
      handle.dispose();
    });

    testWidgets('the sentence of a failure is read out as it appears', (tester) async {
      final handle = tester.ensureSemantics();
      _standIn().answer = false;
      await _show(tester, style: DayDetailStyle.phone);

      await tester.tap(_link());
      await tester.pump();

      final sentence = find.bySemanticsLabel(_failure);
      expect(sentence, findsOneWidget);
      expect(
        tester.getSemantics(sentence).getSemanticsData().flagsCollection.isLiveRegion,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('at 360 dp with the text at 1.3 the link and the sentence are cut nowhere (TRACKING 5.1, point 3)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(360, 800) * 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      _standIn().answer = false;

      await _show(tester, style: DayDetailStyle.phone);
      await tester.tap(_link());
      await tester.pump();

      expect(find.text(_failure), findsOneWidget);
      for (final element in find.byType(RichText).evaluate()) {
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

  group('the Android manifest (D147)', () {
    test('declares a query for opening https addresses, which url_launcher asks for', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final queries = RegExp(r'<queries>([\s\S]*?)</queries>').firstMatch(manifest);
      expect(queries, isNotNull);
      final intents = RegExp(r'<intent>([\s\S]*?)</intent>')
          .allMatches(queries!.group(1)!)
          .map((m) => m.group(1)!)
          .toList();
      expect(
        intents.where(
          (intent) =>
              intent.contains('android:name="android.intent.action.VIEW"') &&
              intent.contains('android:scheme="https"'),
        ),
        hasLength(1),
      );
    });
  });
}

/// A launcher that answers only when [finish] is called, so a tap can land while the
/// one before it is still being handed over.
class _SlowLauncher extends UrlLauncherPlatform {
  int asked = 0;
  final List<Completer<bool>> _pending = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) {
    asked++;
    final answer = Completer<bool>();
    _pending.add(answer);
    return answer.future;
  }

  void finish(bool opened) => _pending.removeAt(0).complete(opened);
}
