import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/main.dart' show appBuilder;
import 'package:flutter_application_1/shell/app_shell.dart';
import 'package:flutter_application_1/theme/app_system_bars.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The navigation frame of the signed-in app, at the six window sizes the
/// redesign is checked on, for an employee (three destinations) and an admin
/// (four).
///
/// The real tabs are replaced by [_Probe], which records how often it was built
/// and what `MediaQuery` it was given: the four screens each talk to the server,
/// and what is being tested is the frame around them, not what they show.

/// The Galaxy Tab A9 the HR office runs the app on: 213 dpi.
const _a9Ratio = 213 / 160;

class _Window {
  const _Window(this.name, this.width, this.height, {required this.rail});

  final String name;
  final double width;
  final double height;

  /// Whether the frame should put its navigation down the left edge.
  final bool rail;

  @override
  String toString() => name;
}

const _windows = [
  _Window('phone, boards size', 390, 844, rail: false),
  _Window('phone turned sideways', 844, 390, rail: false),
  _Window('tablet upright, boards size', 834, 1194, rail: false),
  _Window('tablet sideways, boards size', 1194, 834, rail: true),
  _Window(
    'Galaxy Tab A9 upright',
    800 / _a9Ratio,
    1340 / _a9Ratio,
    rail: false,
  ),
  _Window(
    'Galaxy Tab A9 sideways',
    1340 / _a9Ratio,
    800 / _a9Ratio,
    rail: true,
  ),
];

const _phone = _Window('phone, boards size', 390, 844, rail: false);
const _phoneSideways = _Window('phone turned sideways', 844, 390, rail: false);
const _tabletUpright = _Window(
  'tablet upright, boards size',
  834,
  1194,
  rail: false,
);
const _tabletSideways = _Window(
  'tablet sideways, boards size',
  1194,
  834,
  rail: true,
);

void _setWindow(
  WidgetTester tester,
  _Window window, {
  double top = 0,
  double bottom = 0,
  double left = 0,
  double right = 0,
}) {
  const ratio = 2.0;
  tester.view.devicePixelRatio = ratio;
  tester.view.physicalSize = Size(window.width * ratio, window.height * ratio);
  final padding = FakeViewPadding(
    top: top * ratio,
    bottom: bottom * ratio,
    left: left * ratio,
    right: right * ratio,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}

Employee _employee(String role) => Employee.fromJson({
  'id': 1,
  'employee_code': 'NV001',
  'full_name': 'Người Dùng Thử',
  'role': role,
  'status': 'active',
});

Future<void> _signInAs(String role) =>
    Session.instance.save('test-token', _employee(role));

/// Stands in for a tab.
class _Probe extends StatefulWidget {
  const _Probe(this.tab);

  final AppTab tab;

  /// How many times each tab's state was created.
  static final Map<AppTab, int> created = {};

  /// The padding each tab saw at its last build.
  static final Map<AppTab, EdgeInsets> padding = {};

  static void reset() {
    created.clear();
    padding.clear();
  }

  static Key keyOf(AppTab tab) => ValueKey('probe-${tab.name}');

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    _Probe.created[widget.tab] = (_Probe.created[widget.tab] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) {
    _Probe.padding[widget.tab] = MediaQuery.paddingOf(context);
    return ColoredBox(
      key: _Probe.keyOf(widget.tab),
      color: AppPalette.page,
      child: ListView.builder(
        itemCount: 300,
        itemExtent: 48,
        itemBuilder: (context, i) => Text('${widget.tab.name} row $i'),
      ),
    );
  }
}

Future<void> _pumpShell(WidgetTester tester) async {
  _Probe.reset();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: AppShell(bodyFor: _Probe.new),
    ),
  );
  await tester.pump();
}

Finder get _bar => find.byType(AzBottomNav);
Finder get _rail => find.byType(AzNavRail);
Finder get _mark => find.byKey(AzNavRail.markKey);

List<String> _labels(WidgetTester tester, Finder nav) => tester
    .widgetList<Text>(find.descendant(of: nav, matching: find.byType(Text)))
    .map((t) => t.data!)
    .toList();

Future<void> _tapNav(WidgetTester tester, Finder nav, String label) async {
  await tester.tap(find.descendant(of: nav, matching: find.text(label)));
  await tester.pump();
}

/// What a tab does when `/me` answers with another role: the session learns the
/// role, then the shell is told.
///
/// The shell is reached from the frame and not from a tab, because `find` only
/// sees the tab the stack is showing, and which one that is depends on the test.
Future<void> _changeRole(WidgetTester tester, String role) async {
  await Session.instance.updateEmployee(_employee(role));
  AppShellScope.of(tester.element(find.byType(AzShellFrame)))!.onRoleChanged();
  await tester.pump();
}

/// The probe of [tab], if it is the tab on screen. `find` skips what the
/// `IndexedStack` is not showing, so a tab that is built but behind another is
/// not found, and nor is one that is not built at all.
Finder _onScreen(AppTab tab) => find.byKey(_Probe.keyOf(tab));

/// The probe of [tab] wherever it is, on screen or kept alive behind another.
Finder _built(AppTab tab) =>
    find.byKey(_Probe.keyOf(tab), skipOffstage: false);

Color? _labelColor(WidgetTester tester, Finder nav, String label) => tester
    .widget<Text>(find.descendant(of: nav, matching: find.text(label)))
    .style
    ?.color;

/// The tab's own list, so the rail's scroll view is never mistaken for it.
Finder _list(AppTab tab) => find.descendant(
  of: find.byKey(_Probe.keyOf(tab)),
  matching: find.byType(ListView),
);

double _scrolled(WidgetTester tester, AppTab tab) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(_Probe.keyOf(tab)),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('which navigation, and which destinations', () {
    for (final window in _windows) {
      for (final role in ['employee', 'admin']) {
        testWidgets('$window, $role', (tester) async {
          await _signInAs(role);
          _setWindow(tester, window, top: 24, bottom: 24);
          await _pumpShell(tester);

          final nav = window.rail ? _rail : _bar;
          expect(nav, findsOneWidget);
          expect(window.rail ? _bar : _rail, findsNothing);
          expect(
            _labels(tester, nav),
            role == 'admin'
                ? ['Chấm công', 'Lịch sử', 'Nhân sự', 'Cài đặt']
                : ['Chấm công', 'Lịch sử', 'Cài đặt'],
          );
          // The mark is the rail's and nobody else's.
          expect(_mark, window.rail ? findsOneWidget : findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('only the first tab is built until another is opened', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);
      expect(_Probe.created, {AppTab.checkin: 1});
    });
  });

  group('the bottom bar is the board bar', () {
    testWidgets('77 tall, edge to edge, four equal items', (tester) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      final bar = tester.getRect(_bar);
      expect(bar.left, 0);
      expect(bar.width, 390);
      expect(bar.bottom, 844);
      // The board: a 1 px hairline over 76.
      expect(bar.height, 77);

      final icons = find.descendant(of: _bar, matching: find.byType(AzIcon));
      expect(icons, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        final icon = tester.getRect(icons.at(i));
        expect(icon.size, const Size(24, 24));
        // Hairline 1 and padding 10 above the icon.
        expect(icon.top, bar.top + 11);
        // Items share the width equally; each icon is centred in its quarter.
        expect(icon.center.dx, closeTo(390 * (2 * i + 1) / 8, 0.01));
      }
    });

    testWidgets('three items are thirds', (tester) async {
      await _signInAs('employee');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      final icons = find.descendant(of: _bar, matching: find.byType(AzIcon));
      expect(icons, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(
          tester.getRect(icons.at(i)).center.dx,
          closeTo(390 * (2 * i + 1) / 6, 0.01),
        );
      }
    });

    testWidgets('the home indicator inset is the board\'s empty 24, up to 24', (
      tester,
    ) async {
      await _signInAs('admin');
      for (final entry in {
        0.0: 77.0,
        24.0: 77.0,
        34.0: 87.0,
        48.0: 101.0,
      }.entries) {
        _setWindow(tester, _phone, bottom: entry.key);
        await _pumpShell(tester);
        expect(
          tester.getSize(_bar).height,
          entry.value,
          reason: 'bottom inset ${entry.key}',
        );
        expect(
          tester.getSize(_bar).height,
          AzBottomNav.heightFor(bottomInset: entry.key),
        );
      }
    });

    testWidgets('the strip is edge to edge and its items keep to the safe area', (
      tester,
    ) async {
      await _signInAs('admin');
      // A phone on its side: a camera cut-out 44 wide at the left and the
      // three-button bar 48 wide at the right, both drawn over the app.
      _setWindow(tester, _phoneSideways, left: 44, right: 48);
      await _pumpShell(tester);

      // The white and the hairline run under the system's own bars...
      final bar = tester.getRect(_bar);
      expect(bar.left, 0);
      expect(bar.width, 844);
      // ...and the four items share what is left between them, so the first
      // and the last are not under a cut-out or a button.
      final icons = find.descendant(of: _bar, matching: find.byType(AzIcon));
      expect(icons, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        expect(
          tester.getRect(icons.at(i)).center.dx,
          closeTo(44 + (844 - 44 - 48) * (2 * i + 1) / 8, 0.01),
          reason: 'item $i',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a larger text size makes the bar taller and breaks nothing', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone, bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpShell(tester);

      // 12 * 1.3 = 15.6 of text on a 16/12 line is 20.8: 10 + 24 + 2 + 20.8 + 24.
      expect(
        tester.getSize(_bar).height,
        closeTo(
          AzBottomNav.heightFor(bottomInset: 24, labelHeight: 20.8),
          0.01,
        ),
      );
      expect(tester.getSize(_bar).height, greaterThan(77));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the selected label is the accent colour', (tester) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      expect(_labelColor(tester, _bar, 'Chấm công'), AppPalette.accent);
      expect(_labelColor(tester, _bar, 'Lịch sử'), AppPalette.ink4);
      await _tapNav(tester, _bar, 'Lịch sử');
      expect(_labelColor(tester, _bar, 'Chấm công'), AppPalette.ink4);
      expect(_labelColor(tester, _bar, 'Lịch sử'), AppPalette.accent);
    });
  });

  group('the rail is the board rail', () {
    testWidgets('88 wide, the mark and the pill where the board has them', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _tabletSideways);
      await _pumpShell(tester);

      final rail = tester.getRect(_rail);
      expect(rail.left, 0);
      expect(rail.top, 0);
      expect(rail.width, 88);
      expect(rail.height, 834);

      // The mark: 40 square at 20 from the top, centred in the 87 left of the
      // hairline.
      final mark = tester.getCenter(_mark);
      expect(mark.dx, closeTo(43.5, 0.01));
      expect(mark.dy, closeTo(40, 0.01));

      // Open "Lịch sử" so its pill is the filled one, then measure the pill:
      // 56 x 32 at 158 from the top (20 + 40 + 22 + one 64 item + 6 gap + 6).
      await _tapNav(tester, _rail, 'Lịch sử');
      final pill = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppPalette.accentSoft,
      );
      expect(pill, findsOneWidget);
      final rect = tester.getRect(pill);
      expect(rect.size, const Size(56, 32));
      expect(rect.top, closeTo(158, 0.01));
      expect(rect.center.dx, closeTo(43.5, 0.01));
    });

    testWidgets('starts below the status bar', (tester) async {
      await _signInAs('admin');
      _setWindow(tester, _tabletSideways, top: 24, bottom: 24);
      await _pumpShell(tester);

      expect(tester.getCenter(_mark).dy, closeTo(24 + 40, 0.01));
      expect(
        tester.getRect(_rail).top,
        0,
        reason: 'the rail itself is full height',
      );
    });

    testWidgets('leaves a camera cut-out to the rail and not to the tab', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _tabletSideways, left: 20);
      await _pumpShell(tester);

      expect(tester.getRect(_rail).width, 88 + 20);
      final probe = find.byKey(_Probe.keyOf(AppTab.checkin));
      expect(tester.getRect(probe).left, 88 + 20);
      expect(_Probe.padding[AppTab.checkin]!.left, 0);
    });

    testWidgets('the selected label is the darker blue of the board', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _tabletSideways);
      await _pumpShell(tester);

      expect(_labelColor(tester, _rail, 'Chấm công'), AppPalette.accentInk);
      expect(_labelColor(tester, _rail, 'Lịch sử'), AppPalette.ink4);
    });
  });

  group('what a tab is given', () {
    testWidgets('upright, the body runs behind the bar and is told its height', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone, top: 24, bottom: 24);
      await _pumpShell(tester);

      // The attendance tab's photograph is as tall as the window, and its button
      // clears what the tab reads as bottom padding. Both are what v1 gave it.
      final probe = tester.getRect(find.byKey(_Probe.keyOf(AppTab.checkin)));
      expect(probe.top, 0);
      expect(probe.height, 844);
      final seen = _Probe.padding[AppTab.checkin]!;
      expect(seen.bottom, 77);
      expect(seen.top, 24);
    });

    testWidgets('sideways, the body is the area right of the rail', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _tabletSideways, top: 24, bottom: 24);
      await _pumpShell(tester);

      final probe = tester.getRect(find.byKey(_Probe.keyOf(AppTab.checkin)));
      expect(probe.left, 88);
      expect(probe.right, 1194);
      expect(probe.top, 0);
      expect(probe.bottom, 834);
      final seen = _Probe.padding[AppTab.checkin]!;
      expect(seen.bottom, 24, reason: 'only the system inset, there is no bar');
      expect(seen.top, 24);
    });
  });

  group('a tab cannot filter or paint over the navigation', () {
    /// The colour of one pixel of the frame, drawn for real.
    ///
    /// A blur is only there in the picture the engine draws, not in the widget
    /// tree, so this renders the frame to an image. Every letter of the test
    /// font is a solid square the size of the type, which gives a pixel whose
    /// colour is known exactly: the colour of the text, or a mix with white once
    /// something has blurred it.
    Future<Color> pixelAt(
      WidgetTester tester,
      Key frame,
      Offset logicalPoint,
    ) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(frame),
      );
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      final data = (await tester.runAsync(() => image.toByteData()))!;
      final x = logicalPoint.dx.round(), y = logicalPoint.dy.round();
      final i = (y * image.width + x) * 4;
      return Color.fromARGB(
        data.getUint8(i + 3),
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
    }

    /// A tab body that does what the attendance tab's background does: a
    /// translucent wash under an unclipped blur.
    final washedBody = Stack(
      fit: StackFit.expand,
      children: [
        BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: const ColoredBox(color: Color(0x80916FFF)),
        ),
      ],
    );

    testWidgets('the rail beside a blurred body is as sharp as without one', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1194, 834);
      addTearDown(tester.view.reset);

      const frameKey = ValueKey('frame-under-test');
      await tester.pumpWidget(
        RepaintBoundary(
          key: frameKey,
          child: MaterialApp(
            theme: AppTheme.build(),
            home: AzShellFrame(
              items: const [
                AzNavItem(icon: AzIcons.checkCircle, label: 'Chấm công'),
                AzNavItem(icon: AzIcons.history, label: 'Lịch sử'),
                AzNavItem(icon: AzIcons.settings, label: 'Cài đặt'),
              ],
              currentIndex: 1,
              onSelect: (_) {},
              body: washedBody,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(AzNavRail), findsOneWidget);

      // The middle of the first letter of "Lịch sử", the selected label.
      final label = tester.getRect(
        find.descendant(
          of: find.byType(AzNavRail),
          matching: find.text('Lịch sử'),
        ),
      );
      final point = Offset(label.left + 6, label.center.dy);
      final ink = await pixelAt(tester, frameKey, point);
      expect(
        ink.toARGB32() & 0xFFFFFF,
        AppPalette.accentInk.toARGB32() & 0xFFFFFF,
        reason: 'the label of the rail is blurred by the body beside it',
      );

      // And the body itself is washed, so the test would have caught a blur.
      final wash = await pixelAt(tester, frameKey, const Offset(700, 400));
      expect(wash.toARGB32() & 0xFFFFFF, isNot(0xFFFFFF));
    });
  });

  group('tabs keep their state', () {
    testWidgets('each is built once however often it is opened', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      await _tapNav(tester, _bar, 'Lịch sử');
      expect(_Probe.created, {AppTab.checkin: 1, AppTab.history: 1});
      await _tapNav(tester, _bar, 'Cài đặt');
      await _tapNav(tester, _bar, 'Chấm công');
      await _tapNav(tester, _bar, 'Lịch sử');
      await _tapNav(tester, _bar, 'Nhân sự');
      await _tapNav(tester, _bar, 'Lịch sử');
      expect(_Probe.created, {
        AppTab.checkin: 1,
        AppTab.history: 1,
        AppTab.staff: 1,
        AppTab.settings: 1,
      });
    });

    testWidgets('the scroll position survives a visit to another tab', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      await _tapNav(tester, _bar, 'Lịch sử');
      await tester.drag(_list(AppTab.history), const Offset(0, -500));
      await tester.pump();
      final before = _scrolled(tester, AppTab.history);
      expect(before, greaterThan(0));

      await _tapNav(tester, _bar, 'Cài đặt');
      await _tapNav(tester, _bar, 'Lịch sử');
      expect(_scrolled(tester, AppTab.history), before);
    });

    testWidgets(
      'turning a tablet keeps every tab built and where it was scrolled',
      (tester) async {
        await _signInAs('admin');
        _setWindow(tester, _tabletUpright);
        await _pumpShell(tester);
        expect(_bar, findsOneWidget);

        await _tapNav(tester, _bar, 'Lịch sử');
        await tester.drag(_list(AppTab.history), const Offset(0, -500));
        await tester.pump();
        final before = _scrolled(tester, AppTab.history);
        expect(before, greaterThan(0));

        // Sideways: the bar becomes a rail, the same tab is still open.
        _setWindow(tester, _tabletSideways);
        await tester.pump();
        expect(_rail, findsOneWidget);
        expect(_bar, findsNothing);
        expect(_Probe.created, {AppTab.checkin: 1, AppTab.history: 1});
        expect(_scrolled(tester, AppTab.history), before);
        expect(find.byKey(_Probe.keyOf(AppTab.history)), findsOneWidget);

        // And back.
        _setWindow(tester, _tabletUpright);
        await tester.pump();
        expect(_bar, findsOneWidget);
        expect(_rail, findsNothing);
        expect(_Probe.created, {AppTab.checkin: 1, AppTab.history: 1});
        expect(_scrolled(tester, AppTab.history), before);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('the tab list follows the role', () {
    testWidgets('a promotion adds "Nhân sự" and a demotion takes it away', (
      tester,
    ) async {
      await _signInAs('employee');
      _setWindow(tester, _phone);
      await _pumpShell(tester);
      expect(_labels(tester, _bar), ['Chấm công', 'Lịch sử', 'Cài đặt']);

      // A tab tells the shell the role changed after `/me` answers.
      await Session.instance.updateEmployee(_employee('hr'));
      AppShellScope.of(
        tester.element(find.byKey(_Probe.keyOf(AppTab.checkin))),
      )!.onRoleChanged();
      await tester.pump();
      expect(_labels(tester, _bar), [
        'Chấm công',
        'Lịch sử',
        'Nhân sự',
        'Cài đặt',
      ]);

      await Session.instance.updateEmployee(_employee('employee'));
      AppShellScope.of(
        tester.element(find.byKey(_Probe.keyOf(AppTab.checkin))),
      )!.onRoleChanged();
      await tester.pump();
      expect(_labels(tester, _bar), ['Chấm công', 'Lịch sử', 'Cài đặt']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a manager is not offered "Nhân sự"', (tester) async {
      await _signInAs('manager');
      _setWindow(tester, _phone);
      await _pumpShell(tester);
      expect(_labels(tester, _bar), ['Chấm công', 'Lịch sử', 'Cài đặt']);
    });
  });

  group('a change of role does not move the user to another tab', () {
    /// Opens "Cài đặt", scrolls it, and returns how far.
    Future<double> openSettingsAndScroll(WidgetTester tester) async {
      await _tapNav(tester, _bar, 'Cài đặt');
      await tester.drag(_list(AppTab.settings), const Offset(0, -500));
      await tester.pump();
      final scrolled = _scrolled(tester, AppTab.settings);
      expect(scrolled, greaterThan(0));
      return scrolled;
    }

    testWidgets('a demotion while on "Cài đặt" stays on it, page and all', (
      tester,
    ) async {
      await _signInAs('admin');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      // "Nhân sự" is never opened, so only positions 0 and 3 have been visited.
      // Without "Nhân sự", "Cài đặt" is position 2. A shell that remembers
      // positions finds 2 unvisited: the bar says "Cài đặt" over a blank page.
      final before = await openSettingsAndScroll(tester);
      await _changeRole(tester, 'employee');

      expect(_labels(tester, _bar), ['Chấm công', 'Lịch sử', 'Cài đặt']);
      expect(_labelColor(tester, _bar, 'Cài đặt'), AppPalette.accent);
      expect(
        _onScreen(AppTab.settings),
        findsOneWidget,
        reason: 'the highlighted tab shows a blank page',
      );
      expect(_Probe.created, {AppTab.checkin: 1, AppTab.settings: 1});
      expect(_scrolled(tester, AppTab.settings), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a promotion while on "Cài đặt" stays on it, page and all', (
      tester,
    ) async {
      await _signInAs('employee');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      // "Cài đặt" is position 2 of 3, and position 2 of 4 is "Nhân sự".
      final before = await openSettingsAndScroll(tester);
      await _changeRole(tester, 'hr');

      expect(_labels(tester, _bar), [
        'Chấm công',
        'Lịch sử',
        'Nhân sự',
        'Cài đặt',
      ]);
      expect(_labelColor(tester, _bar, 'Cài đặt'), AppPalette.accent);
      expect(_labelColor(tester, _bar, 'Nhân sự'), AppPalette.ink4);
      expect(_onScreen(AppTab.settings), findsOneWidget);
      // "Nhân sự" was not opened by the change: it is not built.
      expect(_Probe.created, {AppTab.checkin: 1, AppTab.settings: 1});
      expect(_scrolled(tester, AppTab.settings), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a demotion while on "Nhân sự" lands on the first tab', (
      tester,
    ) async {
      await _signInAs('hr');
      _setWindow(tester, _phone);
      await _pumpShell(tester);

      await _tapNav(tester, _bar, 'Nhân sự');
      expect(_onScreen(AppTab.staff), findsOneWidget);

      await _changeRole(tester, 'employee');
      expect(_labels(tester, _bar), ['Chấm công', 'Lịch sử', 'Cài đặt']);
      expect(_labelColor(tester, _bar, 'Chấm công'), AppPalette.accent);
      expect(_onScreen(AppTab.checkin), findsOneWidget);
      expect(_built(AppTab.staff), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tab that went away comes back unbuilt, until it is opened', (
      tester,
    ) async {
      await _signInAs('hr');
      _setWindow(tester, _phone);
      await _pumpShell(tester);
      await _tapNav(tester, _bar, 'Nhân sự');
      expect(_Probe.created[AppTab.staff], 1);

      await _changeRole(tester, 'employee');
      await _changeRole(tester, 'hr');
      // Promoted again, "Nhân sự" is in the bar but nobody has opened it since:
      // it is not built behind the user's back (it would fetch the roster).
      expect(_labels(tester, _bar), [
        'Chấm công',
        'Lịch sử',
        'Nhân sự',
        'Cài đặt',
      ]);
      expect(_built(AppTab.staff), findsNothing);
      expect(_Probe.created[AppTab.staff], 1);

      await _tapNav(tester, _bar, 'Nhân sự');
      expect(_onScreen(AppTab.staff), findsOneWidget);
      expect(_Probe.created[AppTab.staff], 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('what a screen reader is told of the navigation (slice S11)', () {
    // Each item was a `Semantics` label over a `Text` of the same words, so TalkBack
    // read "Lịch sử Lịch sử" and uiautomator saw "Lịch sử\nLịch sử" (verifier S0b,
    // point 6). The item now says its label once, and still says it can be pressed.
    for (final window in [_phone, _tabletSideways]) {
      testWidgets('$window: each item is read once, as a button that can be pressed', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _signInAs('admin');
        _setWindow(tester, window, top: 24, bottom: 24);
        await _pumpShell(tester);

        for (final label in ['Chấm công', 'Lịch sử', 'Nhân sự', 'Cài đặt']) {
          final item = find.bySemanticsLabel(label);
          expect(item, findsOneWidget, reason: label);
          final node = tester.getSemantics(item);
          expect(node.label, label);
          expect(
            node,
            isSemantics(
              label: label,
              isButton: true,
              isSelected: label == 'Chấm công',
              hasTapAction: true,
            ),
            reason: label,
          );
        }
        handle.dispose();
      });

      testWidgets('$window: pressing an item through the screen reader opens its tab', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _signInAs('admin');
        _setWindow(tester, window, top: 24, bottom: 24);
        await _pumpShell(tester);

        tester.semantics.tap(find.semantics.byLabel('Lịch sử'));
        await tester.pump();

        expect(_onScreen(AppTab.history), findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Lịch sử')),
          isSemantics(isSelected: true),
        );
        handle.dispose();
      });
    }
  });

  group('the system navigation bar (decision D145)', () {
    // Android 13 drew its navigation bar black under every screen; Android 16 draws
    // it transparent. The app asks for a transparent bar with dark buttons from a
    // region around every screen (`appBuilder` in main.dart) and from the frame, so
    // that neither the black bar `MaterialApp` asks for nor a camera screen's
    // outlives its moment. Flutter takes the bar's style from the `AnnotatedRegion`
    // at the middle of the system bar, and every real tab paints a status-bar region
    // over its whole page, so these tabs do too.
    final asked = <Object?>[];

    void listen(WidgetTester tester) {
      asked.clear();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
            asked.add(Map.of(call.arguments as Map));
          } else if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            asked.add(call.arguments);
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
    }

    /// The last style the app asked for.
    Map<Object?, Object?> lastStyle() =>
        asked.whereType<Map<Object?, Object?>>().last;

    /// A black bar with light buttons is what was asked last, as a camera screen
    /// leaves it; asked twice, so the last call is made whatever the test before
    /// left behind.
    Future<void> afterACameraScreen(WidgetTester tester) async {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
      await tester.pump();
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await tester.pump();
      expect(lastStyle()['systemNavigationBarIconBrightness'], 'Brightness.light');
      asked.clear();
    }

    Future<void> pumpShellOfPages(WidgetTester tester) async {
      _Probe.reset();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: AppShell(
            bodyFor: (tab) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: const SystemUiOverlayStyle(
                statusBarColor: Color(0x00000000),
                statusBarIconBrightness: Brightness.dark,
                statusBarBrightness: Brightness.light,
              ),
              child: _Probe(tab),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    void expectTransparentWithDarkButtons(String why) {
      final style = lastStyle();
      expect(style['systemNavigationBarColor'], 0, reason: why);
      expect(style['systemNavigationBarIconBrightness'], 'Brightness.dark', reason: why);
    }

    for (final (window, bottom) in [
      (_phone, 24.0),
      (_phone, 0.0),
      (_tabletSideways, 24.0),
      (_tabletUpright, 32.0),
    ]) {
      testWidgets('$window, system inset $bottom: transparent with dark buttons, and the page keeps its status bar', (
        tester,
      ) async {
        listen(tester);
        await afterACameraScreen(tester);
        await _signInAs('admin');
        _setWindow(tester, window, top: 24, bottom: bottom);
        await pumpShellOfPages(tester);

        expect(asked, isNotEmpty);
        expectTransparentWithDarkButtons('the shell');
        expect(lastStyle()['statusBarIconBrightness'], 'Brightness.dark');
        expect(tester.takeException(), isNull);
      });
    }

    for (final window in [_phone, _tabletSideways]) {
      testWidgets('$window: a camera screen\'s black bar goes when the screen closes', (
        tester,
      ) async {
        listen(tester);
        // `SystemChrome` sends a style only when it differs from the last one sent, and
        // the test before this one may have left exactly the shell's: start from another.
        await afterACameraScreen(tester);
        await _signInAs('admin');
        _setWindow(tester, window, top: 24, bottom: 24);
        await pumpShellOfPages(tester);
        expectTransparentWithDarkButtons('the shell');

        // A screen like the check-in camera: opaque, black bar, light buttons.
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: Scaffold(body: SizedBox.expand()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(lastStyle()['systemNavigationBarIconBrightness'], 'Brightness.light');

        navigator.pop();
        await tester.pumpAndSettle();
        expectTransparentWithDarkButtons('back on the shell');
      });
    }

    testWidgets('the strip takes no touch: the bar under it is pressed', (tester) async {
      await _signInAs('admin');
      _setWindow(tester, _phone, bottom: 24);
      await _pumpShell(tester);

      // The middle of the system's inset, where the strip lies over the bar.
      await tester.tapAt(Offset(390 * 3 / 8, 844 - 12));
      await tester.pump();
      expect(_onScreen(AppTab.history), findsOneWidget);
      expect(find.byKey(AzShellFrame.systemBarKey), findsOneWidget);
    });

    testWidgets('at start, the app is drawn under the bars', (tester) async {
      listen(tester);

      AppSystemBars.apply();
      await tester.pump();

      expect(asked, contains('SystemUiMode.edgeToEdge'));
    });

    // The sign-in page, the server address and the kiosk's set-up are outside the
    // shell and ask for no style. `MaterialApp` asks for SystemUiOverlayStyle.dark,
    // a black bar, as it builds: on the Android 13 emulator the sign-in page kept
    // it until the app's region was added around every screen.
    testWidgets('a screen outside the shell with no style of its own: transparent with dark buttons', (
      tester,
    ) async {
      listen(tester);
      await afterACameraScreen(tester);
      _setWindow(tester, _phone, top: 24, bottom: 24);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: appBuilder,
          home: const Scaffold(body: Center(child: Text('Đăng nhập'))),
        ),
      );
      await tester.pump();

      expect(asked, isNotEmpty);
      expectTransparentWithDarkButtons('the region around every screen');
    });

    testWidgets('a screen with a style of its own keeps it under the region around every screen', (
      tester,
    ) async {
      listen(tester);
      await afterACameraScreen(tester);
      _setWindow(tester, _phone, top: 24, bottom: 24);
      // Light buttons on a transparent bar, as the large photograph asks: neither the
      // region's dark buttons nor MaterialApp's black bar.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: appBuilder,
          home: const AnnotatedRegion<SystemUiOverlayStyle>(
            value: AppSystemBars.navigationOnDark,
            child: Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();

      expect(lastStyle()['systemNavigationBarColor'], 0);
      expect(lastStyle()['systemNavigationBarIconBrightness'], 'Brightness.light');
    });

    testWidgets('the region around every screen keeps the text-size cap', (tester) async {
      _setWindow(tester, _phone, top: 24, bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late double scale;
      await tester.pumpWidget(
        MaterialApp(
          builder: appBuilder,
          home: Builder(
            builder: (context) {
              scale = MediaQuery.textScalerOf(context).scale(10) / 10;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      expect(scale, closeTo(1.3, 0.001));
    });
  });
}
