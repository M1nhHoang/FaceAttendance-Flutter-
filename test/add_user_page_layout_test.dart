import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/add_users_page.dart';
import 'package:flutter_application_1/pages/staff/staff_add.dart';
import 'package:flutter_application_1/pages/staff/staff_enrolment.dart';
import 'package:flutter_application_1/utils/camera_lifecycle.dart'
    show resetCameraInitializeLimit;
import 'package:flutter_application_1/utils/camera_queue.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'staff_test_support.dart';

/// The enrolment screen (`AddUserPage`): the second step of adding somebody (slice S9)
/// and the same screen opened from a profile (slice S8). The preview and the panel fill
/// the screen, so that the shutter, the button that leaves and the gallery button are
/// on screen without scrolling, whatever the size of the camera's frame (decision
/// D140). In a window of [AddUserPage.lowHeight] and over they stand as they did on the
/// emulators, the preview 7 of 11 of the height and the panel 4; in a lower window the
/// preview takes what the panel leaves (decision D139).

/// A camera plugin with one front camera, which opens at once and sends no frames:
/// enough for the screen to draw its live layout, which is what is measured here.
class _Camera extends CameraPlatform {
  _Camera(this.frame);

  /// The frame as the plugin gives it, the sensor's landscape (a screen held upright
  /// turns it).
  final Size frame;

  int _next = 1;
  final Map<int, StreamController<CameraInitializedEvent>> _opened = {};

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: '1',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    ),
  ];

  @override
  Future<int> createCamera(
    CameraDescription cameraDescription,
    ResolutionPreset? resolutionPreset, {
    bool enableAudio = false,
  }) async {
    final id = _next++;
    _opened[id] = StreamController<CameraInitializedEvent>.broadcast();
    return id;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _opened[cameraId]!.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream<DeviceOrientationChangedEvent>.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) {
    scheduleMicrotask(
      () => _opened[cameraId]!.add(
        CameraInitializedEvent(
          cameraId,
          frame.width,
          frame.height,
          ExposureMode.auto,
          true,
          FocusMode.auto,
          true,
        ),
      ),
    );
    return Future<void>.value();
  }

  /// No frames, and a cancel that answers, as the real plugin's does: without one,
  /// `stopImageStream` waits for the real event loop, which `tester.pump` never turns.
  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) => StreamController<CameraImageData>(onCancel: () async {}).stream;

  @override
  Widget buildPreview(int cameraId) => Texture(textureId: cameraId);

  @override
  Future<void> dispose(int cameraId) async {}
}

const _detector = MethodChannel('google_mlkit_face_detector');

/// The frames: what a phone's camera sends at `ResolutionPreset.medium`, what the HR
/// tablet's sends, and a small one like the emulators'. Held upright, the screen shows
/// them 720, 640 and 320 high.
const _frames = {
  '720 x 480': Size(720, 480),
  '640 x 480': Size(640, 480),
  '320 x 240, as on the emulators': Size(320, 240),
};

/// A small phone held upright, and a common one (the Redmi Note 9 of the tests).
const _smallPhone = Size(360, 640);
const _commonPhone = Size(393, 851);

/// A phone held upright: the status bar (24) and the gesture bar (24). In physical
/// pixels, at the ratio of 2 of [setWindow].
const _phoneBars = FakeViewPadding(top: 48, bottom: 48);

/// A phone held sideways: the status bar, the gesture bar at the side.
const _phoneSidewaysBars = FakeViewPadding(top: 48);

/// The office tablet: the status bar (24) and its row of three buttons (48).
const _tabletBars = FakeViewPadding(top: 48, bottom: 96);

/// Nobody's face yet, so that the avatar asks the server for nothing.
Employee _person() =>
    Employee.fromJson(staffRow(30, 'Phạm Mới Vào', face: false));

Finder _inScreen(Finder finder) =>
    find.descendant(of: find.byType(AddUserPage), matching: finder);

Finder _shutter() => find.byIcon(Icons.camera_alt_outlined);

Finder _gallery() => find.byIcon(Icons.photo_library_outlined);

/// The dark ground the camera's picture is drawn in: the whole of the preview's room.
Finder _preview() => find
    .ancestor(
      of: find.byType(Texture),
      matching: find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == AppColors.ink,
      ),
    )
    .first;

/// The first line of the panel: the avatar, the name and the code.
Finder _identity() =>
    find.ancestor(of: find.byType(AzAvatar), matching: find.byType(Row)).first;

/// The panel's scroll view, the only one of the screen.
Finder _scrollView() => _inScreen(find.byType(SingleChildScrollView));

ScrollPosition _scrollOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _scrollView(), matching: find.byType(Scrollable)),
    )
    .position;

/// The second step, with "Để sau", or the screen a profile opens, with "Huỷ".
({Widget screen, String leave}) _screen({required bool step}) => step
    ? (
        screen: StaffAddFaceStep(
          employee: _person(),
          progress: EnrolmentProgress(),
        ),
        leave: 'Để sau',
      )
    : (screen: AddUserPage(_person()), leave: 'Huỷ');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStaffFonts);
  setUp(resetCameraInitializeLimit);
  tearDown(resetCameraInitializeLimit);

  // `CameraController.startImageStream` asserts Android or iOS; the variant sets and
  // restores the target platform inside each test.
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  /// Opens [screen] in a window of [size] with the system's [bars], a camera that
  /// sends [frame], and the largest text when [bigText], and waits for the live
  /// preview.
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    FakeViewPadding bars = FakeViewPadding.zero,
    Size frame = const Size(640, 480),
    bool bigText = false,
  }) async {
    final plugin = CameraPlatform.instance;
    final queue = CameraQueue.instance;
    addTearDown(() {
      CameraPlatform.instance = plugin;
      CameraQueue.instance = queue;
    });
    CameraPlatform.instance = _Camera(frame);
    // Made in the test, so that what is chained on it runs as the test pumps.
    CameraQueue.instance = CameraQueue();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _detector,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _detector,
        null,
      ),
    );
    setWindow(tester, size);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    if (bigText) growText(tester);
    await tester.pumpWidget(staffApp(screen));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(Texture), findsOneWidget, reason: 'the camera is live');
  }

  /// Takes the screen away, and lets the camera be put back on the queue.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
  }

  /// [finder] is drawn whole in a window of [size], and a tap at its middle reaches
  /// it.
  void expectInSight(WidgetTester tester, Finder finder, Size size) {
    expect(finder.hitTestable(), findsOneWidget);
    final rect = tester.getRect(finder);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(size.height + 0.5));
  }

  /// The shutter, the button that leaves ([leave]) and the gallery button are whole
  /// in a window of [size] and a tap reaches each, and the screen has nothing to
  /// scroll: none of them has to be scrolled to.
  void expectControlsInSight(WidgetTester tester, String leave, Size size) {
    expectInSight(tester, _shutter(), size);
    expectInSight(tester, find.text(leave), size);
    expectInSight(tester, _gallery(), size);
    expect(_scrollView(), findsOneWidget);
    expect(_scrollOf(tester).maxScrollExtent, closeTo(0, 0.01));
  }

  /// The preview fills the top of the screen, and the panel's content starts right
  /// under it, at the panel's padding: the content stands at the top of the panel.
  void expectStacked(WidgetTester tester) {
    final page = tester.getRect(find.byType(AddUserPage));
    final preview = tester.getRect(_preview());
    expect(preview.top, closeTo(page.top, 0.5));
    expect(
      preview.height,
      greaterThanOrEqualTo(AddUserPage.lowPreviewMin - 0.5),
    );
    expect(
      tester.getRect(_identity()).top,
      closeTo(preview.bottom + AppSpace.lg, 0.5),
    );
  }

  /// The layout that was checked on the emulators, where the camera's frame was small:
  /// the preview 7 of 11 of the screen's height, the panel the other 4 (the shares of
  /// the stack this screen always had).
  void expectTheCheckedStack(WidgetTester tester) {
    final page = tester.getSize(find.byType(AddUserPage)).height;
    expect(tester.getSize(_preview()).height, closeTo(page * 7 / 11, 0.5));
  }

  group('whatever the size of the camera\'s frame (D140)', () {
    for (final MapEntry(key: frameName, value: frame) in _frames.entries) {
      for (final step in [true, false]) {
        final name = step ? 'the second step' : 'the screen of a profile';

        testWidgets('$name, a frame of $frameName, a phone 360 x 640 at the largest '
            'text: the shutter, the button that leaves and the gallery button are on '
            'screen, with nothing to scroll', (tester) async {
          final (:screen, :leave) = _screen(step: step);
          await open(
            tester,
            screen,
            size: _smallPhone,
            bars: _phoneBars,
            frame: frame,
            bigText: true,
          );

          expectControlsInSight(tester, leave, _smallPhone);
          expectStacked(tester);
          expect(cutText(tester, find.byType(AddUserPage)), isEmpty);
          expect(tester.takeException(), isNull);

          await close(tester);
        }, variant: android);

        testWidgets('$name, a frame of $frameName, a phone 393 x 851: the layout '
            'checked on the emulators, and the three controls on screen', (
          tester,
        ) async {
          final (:screen, :leave) = _screen(step: step);
          await open(
            tester,
            screen,
            size: _commonPhone,
            bars: _phoneBars,
            frame: frame,
          );

          expectControlsInSight(tester, leave, _commonPhone);
          expectStacked(tester);
          expectTheCheckedStack(tester);
          expect(tester.takeException(), isNull);

          await close(tester);
        }, variant: android);

        testWidgets('$name, a frame of $frameName, the office tablet upright: the '
            'layout checked on the emulators, and the three controls on screen', (
          tester,
        ) async {
          final (:screen, :leave) = _screen(step: step);
          await open(
            tester,
            screen,
            size: officeUpright,
            bars: _tabletBars,
            frame: frame,
          );

          expectControlsInSight(tester, leave, officeUpright);
          expectStacked(tester);
          expectTheCheckedStack(tester);
          expect(tester.takeException(), isNull);

          await close(tester);
        }, variant: android);
      }
    }
  });

  group('a low window (D139)', () {
    for (final step in [true, false]) {
      testWidgets('${step ? 'the second step' : 'the screen of a profile'} on the '
          'office tablet held sideways: the preview takes what the panel leaves, and '
          'the three controls are on screen with nothing to scroll', (tester) async {
        final (:screen, :leave) = _screen(step: step);
        await open(tester, screen, size: officeSideways, bars: _tabletBars);

        expectControlsInSight(tester, leave, officeSideways);
        expectStacked(tester);
        expect(
          tester.getSize(_preview()).height,
          greaterThan(AddUserPage.lowPreviewMin),
        );
        expect(tester.takeException(), isNull);

        await close(tester);
      }, variant: android);
    }

    testWidgets('a window so low that the panel does not fit over the least of the '
        'preview (the second step on a phone held sideways, at the largest text): the '
        'preview keeps 96, and the panel scrolls from its foot, the three controls in '
        'sight', (tester) async {
      // 390 less the status bar, the title and the steps leaves the camera about 255,
      // and the panel is about 200 at this text size.
      final (:screen, :leave) = _screen(step: true);
      await open(
        tester,
        screen,
        size: phoneSideways,
        bars: _phoneSidewaysBars,
        bigText: true,
      );

      expect(
        tester.getSize(_preview()).height,
        closeTo(AddUserPage.lowPreviewMin, 0.5),
      );
      expect(tester.widget<SingleChildScrollView>(_scrollView()).reverse, isTrue);
      final scroll = _scrollOf(tester);
      expect(scroll.maxScrollExtent, greaterThan(0));
      // Reversed: where it starts is its foot.
      expect(scroll.pixels, 0);
      expectInSight(tester, _shutter(), phoneSideways);
      expectInSight(tester, find.text(leave), phoneSideways);
      expectInSight(tester, _gallery(), phoneSideways);
      expect(tester.takeException(), isNull);

      await close(tester);
    }, variant: android);
  });

  group('the line between the two, at 640', () {
    // On a tablet 834 wide the panel is about 200 high, less than 4 of 11 of 640, so
    // the two layouts differ by about 30 at the line.
    for (final (height, low) in [(640.0, false), (639.0, true)]) {
      testWidgets('a screen $height high is ${low ? 'low' : 'tall'}', (
        tester,
      ) async {
        expect(AddUserPage.lowHeight, 640);
        await open(
          tester,
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(height: height, child: AddUserPage(_person())),
          ),
          size: tabletUpright,
        );

        final preview = tester.getSize(_preview()).height;
        if (low) {
          // The preview takes all that the panel leaves.
          expect(preview, greaterThan(height * 7 / 11 + 1));
        } else {
          expect(preview, closeTo(height * 7 / 11, 0.5));
        }
        expectControlsInSight(tester, 'Huỷ', tabletUpright);
        expect(tester.takeException(), isNull);

        await close(tester);
      }, variant: android);
    }
  });

  group('what the screen says when the server refuses the photograph (slice S11)', () {
    // The server's sentences end with a full stop once translated (decision D144), and
    // for a 409 and a 422 the screen adds a sentence of its own after one. Before S11
    // the screen put its own stop after the server's, which would now be two.
    test('a face that belongs to somebody else: one stop after the server\'s sentence', () {
      final said = enrolmentRefusalText(
        const ApiException(
          'this face is already enrolled to Võ Ngọc Đức (NV0012), matched at 97.5%',
          statusCode: 409,
        ),
      );
      expect(
        said,
        'Khuôn mặt này đã được đăng ký cho người khác. '
        'Khuôn mặt này đã được đăng ký cho Võ Ngọc Đức (NV0012), trùng khớp 97.5%. '
        'Hãy kiểm tra lại danh sách nhân viên trước khi đăng ký.',
      );
      expect(said, isNot(contains('..')));
    });

    test('no face, or more than one: the server\'s sentence, then what to do', () {
      expect(
        enrolmentRefusalText(
          const ApiException('no face detected', statusCode: 422),
        ),
        'Không thấy khuôn mặt trong khung hình. Chỉ để một người trong khung hình.',
      );
      expect(
        enrolmentRefusalText(
          const ApiException(
            '2 faces detected; enrolment needs exactly one',
            statusCode: 422,
          ),
        ),
        'Có 2 khuôn mặt trong khung hình, chỉ để một người. '
        'Chỉ để một người trong khung hình.',
      );
    });

    test('words the app has no translation for are given their stop, and only one', () {
      expect(
        enrolmentRefusalText(
          const ApiException('something new', statusCode: 422),
        ),
        'something new. Chỉ để một người trong khung hình.',
      );
    });

    test('any other refusal is the server\'s sentence alone', () {
      expect(
        enrolmentRefusalText(
          const ApiException('insufficient privileges', statusCode: 403),
        ),
        'Bạn không có quyền thực hiện việc này.',
      );
    });
  });
}
