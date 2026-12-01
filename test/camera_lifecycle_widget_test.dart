import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/utils/camera_lifecycle.dart';
import 'package:flutter_application_1/utils/camera_queue.dart';
import 'package:flutter_test/flutter_test.dart';

/// The camera mixin against a fake camera plugin.
///
/// The fake answers like camera_android does in the two ways that matter here:
///
/// * it keeps one camera: `createCamera` makes the new camera the current one,
///   which closes the previous one;
/// * `dispose(id)` ignores the id and closes the current camera, as the real
///   `AndroidCamera.dispose` does (the id only removes a Dart-side handler).
///
/// A test can also leave `initializeCamera` pending for ever for chosen
/// cameras, which is what the plugin does when the native side sends only an
/// error event.
class _FakeCamera extends CameraPlatform {
  /// Whether `initializeCamera` for this camera id never answers.
  bool Function(int cameraId) hangs = (_) => false;

  int _nextId = 1;
  int? _current;
  final List<int> created = [];

  /// The ids callers asked to dispose.
  final List<int> disposeRequests = [];

  /// The cameras actually closed by a dispose: always the current one.
  final List<int> disposed = [];

  /// Called inside `dispose`, so a test can look at the screen at that moment.
  void Function(int cameraId)? onDispose;
  final Map<int, StreamController<CameraInitializedEvent>> _initialized = {};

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
    final id = _nextId++;
    created.add(id);
    _current = id;
    _initialized[id] = StreamController<CameraInitializedEvent>.broadcast();
    return id;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized[cameraId]!.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream<DeviceOrientationChangedEvent>.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) {
    if (hangs(cameraId)) return Completer<void>().future;
    scheduleMicrotask(() => _initialized[cameraId]!.add(
          CameraInitializedEvent(
              cameraId, 640, 480, ExposureMode.auto, true, FocusMode.auto, true),
        ));
    return Future<void>.value();
  }

  /// A stream that never delivers: the camera looks open and stays silent,
  /// which is what makes the watchdog rebuild it.
  ///
  /// With an `onCancel`, as the real plugin has: without one, `cancel()`
  /// returns a future of the root zone, and `stopImageStream` then waits for the
  /// real event loop, which `tester.pump` never turns.
  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) =>
      StreamController<CameraImageData>(onCancel: () async {}).stream;

  @override
  Future<void> dispose(int cameraId) async {
    disposeRequests.add(cameraId);
    final current = _current;
    if (current != null) {
      disposed.add(current);
      _current = null;
    }
    onDispose?.call(cameraId);
  }
}

class _Probe extends StatefulWidget {
  const _Probe({super.key, this.observer});

  /// When given, the probe subscribes to it like the real screens subscribe to
  /// the app's `routeObserver`.
  final RouteObserver<ModalRoute<dynamic>>? observer;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe>
    with WidgetsBindingObserver, RouteAware, CameraLifecycle<_Probe> {
  int frames = 0;

  /// Whether the last build still had a controller to render.
  bool lastBuildHadController = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) widget.observer?.subscribe(this, route);
  }

  @override
  void dispose() {
    widget.observer?.unsubscribe(this);
    super.dispose();
  }

  @override
  Future<void> onCameraFrame(CameraImage image) async => frames++;

  @override
  Widget build(BuildContext context) {
    lastBuildHadController = cameraController != null;
    return const SizedBox();
  }
}

CameraImage _frame() => CameraImage.fromPlatformInterface(
      const CameraImageData(
        format: CameraImageFormat(ImageFormatGroup.nv21, raw: 17),
        planes: [],
        height: 1,
        width: 1,
      ),
    );

void main() {
  // setUp touches the test binding, which the plain test() below does not start.
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeCamera fake;

  setUp(() {
    fake = _FakeCamera();
    CameraPlatform.instance = fake;
    // permission_handler asks over this channel; 1 is "granted".
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 1 : null,
    );
    cameraNow = DateTime.now;
    resetCameraInitializeLimit();
  });

  tearDown(() {
    cameraNow = DateTime.now;
    resetCameraInitializeLimit();
  });

  // CameraController.startImageStream asserts Android or iOS; the variant sets
  // and restores the target platform inside each test, as flutter_test requires.
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  /// Each test starts from an empty queue, made inside the test body: a queue
  /// made in setUp belongs to the real zone, and callbacks chained on it are
  /// then never run by `tester.pump`, which advances only the test's fake zone.
  void freshQueue({Duration? stuckAfter}) => CameraQueue.instance =
      stuckAfter == null ? CameraQueue() : CameraQueue(stuckAfter: stuckAfter);

  /// Unmount, then let the queued release and any open still pending finish,
  /// so no timer outlives the test. Long enough for an open on the slow limit.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Pump in one-second steps until [done], at most [limit] seconds. Returns the
  /// number of seconds pumped.
  Future<int> pumpUntil(WidgetTester tester, bool Function() done,
      {int limit = 60}) async {
    var seconds = 0;
    while (!done() && seconds < limit) {
      await tester.pump(const Duration(seconds: 1));
      seconds++;
    }
    return seconds;
  }

  testWidgets('finding 1: an open that never answers times out, is released '
      'natively, and the watchdog retries it', (tester) async {
    freshQueue();
    fake.hangs = (_) => true;
    await tester.pumpWidget(const _Probe());
    final state = tester.state<_ProbeState>(find.byType(_Probe));

    unawaited(state.initializeCamera());
    await tester.pump(const Duration(milliseconds: 100));
    expect(fake.created, [1], reason: 'the open has started');
    expect(state.cameraWatchdogRunning, isTrue,
        reason: 'the watchdog runs while the open is still waiting');

    await tester.pump(const Duration(seconds: 13));
    expect(fake.disposed, [1], reason: 'the timed-out camera is closed natively');
    expect(state.cameraFailed, isTrue);

    // A kiosk has nobody to press anything: the watchdog opens it again.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(fake.created.length, greaterThanOrEqualTo(2),
        reason: 'the watchdog retried the open');

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 1: after a timeout the next open may take up to 30 s, '
      'and a success brings the limit back to 12 s', (tester) async {
    freshQueue();
    fake.hangs = (_) => true;
    await tester.pumpWidget(const _Probe());
    final state = tester.state<_ProbeState>(find.byType(_Probe));
    expect(cameraInitializeLimit, kCameraInitializeLimit);

    unawaited(state.initializeCamera());
    await pumpUntil(tester, () => fake.disposed.isNotEmpty);
    expect(fake.disposed, [1], reason: 'the first open timed out');
    expect(cameraInitializeLimit, kSlowCameraInitializeLimit);

    // The watchdog retries; that open must not be cut off at 12 s.
    await pumpUntil(tester, () => fake.created.length >= 2);
    await tester.pump(const Duration(seconds: 20));
    expect(fake.disposed, [1],
        reason: 'the second open is still allowed to finish after 20 s');
    await pumpUntil(tester, () => fake.disposed.length >= 2, limit: 15);
    expect(fake.disposed, [1, 2], reason: 'it gives up at about 30 s');

    // The camera answers again: the next open succeeds and the limit is back.
    fake.hangs = (_) => false;
    await pumpUntil(tester, () => state.cameraController != null);
    expect(state.cameraController, isNotNull);
    expect(cameraInitializeLimit, kCameraInitializeLimit);

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 2: an overtaken open does not close the camera another '
      'screen opened after it', (tester) async {
    // A short stuck limit, so that the next operation starts while the first
    // open is still waiting; in the app that takes a call that really hangs.
    freshQueue(stuckAfter: const Duration(seconds: 2));
    fake.hangs = (id) => id == 1;
    await tester.pumpWidget(const Column(children: [
      _Probe(key: ValueKey('a')),
      _Probe(key: ValueKey('b')),
    ]));
    final a = tester.state<_ProbeState>(find.byKey(const ValueKey('a')));
    final b = tester.state<_ProbeState>(find.byKey(const ValueKey('b')));

    unawaited(a.initializeCamera());
    await tester.pump(const Duration(milliseconds: 100));
    // Screen A is finishing (a Back press, say) while its open still waits, so
    // its watchdog will not try again.
    a.retireCamera();
    unawaited(b.initializeCamera());

    // After the stuck limit, B opens camera 2, which closes A's camera 1.
    await pumpUntil(tester, () => b.cameraController != null);
    expect(b.cameraController!.cameraId, 2);

    // A's open now times out. The plugin's dispose would close camera 2.
    await tester.pump(const Duration(seconds: 12));
    expect(fake.disposeRequests, isEmpty,
        reason: 'the overtaken open left the current camera alone');
    expect(b.cameraController!.value.isInitialized, isTrue);

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 2: an overtaken open does not close the same screen\'s '
      'next camera', (tester) async {
    // The holder check alone misses this one: the screen that claimed the
    // camera since is the same screen, on its next attempt.
    freshQueue(stuckAfter: const Duration(seconds: 2));
    fake.hangs = (id) => id == 1;
    await tester.pumpWidget(const _Probe());
    final state = tester.state<_ProbeState>(find.byType(_Probe));

    unawaited(state.initializeCamera());
    // Past the stuck limit the watchdog's retry runs and opens camera 2.
    await pumpUntil(tester, () => state.cameraController != null);
    expect(state.cameraController!.cameraId, 2);

    // The first open times out about 12 s after it started.
    await tester.pump(const Duration(seconds: 12));
    expect(fake.disposeRequests, isEmpty,
        reason: 'the late timeout did not close the newer camera');
    expect(state.cameraController!.cameraId, 2);
    expect(state.cameraFailed, isFalse,
        reason: 'the overtaken open is not this screen\'s state any more');

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 4: popping the route retires the camera before the exit '
      'animation', (tester) async {
    freshQueue();
    final observer = RouteObserver<ModalRoute<dynamic>>();
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [observer],
      home: const SizedBox(),
    ));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(
      builder: (_) => _Probe(observer: observer),
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final state = tester.state<_ProbeState>(find.byType(_Probe));
    unawaited(state.initializeCamera());
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.cameraController, isNotNull);
    expect(state.cameraRetired, isFalse);

    navigator.pop();
    await tester.pump();
    expect(find.byType(_Probe), findsOneWidget,
        reason: 'still mounted: the exit animation is running');
    expect(state.cameraRetired, isTrue);
    expect(state.cameraWatchdogRunning, isFalse,
        reason: 'no tick can rebuild the camera during the exit animation');

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(_Probe), findsNothing);
    expect(fake.disposed, [1], reason: 'released once the screen was gone');
    expect(fake.created, [1], reason: 'nothing reopened it on the way out');

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 6: a watchdog rebuild redraws before disposing the old '
      'controller', (tester) async {
    freshQueue();
    // The watchdog judges silence by the clock; pumping advances only the
    // test binding's fake clock, not DateTime.now().
    cameraNow = () => tester.binding.clock.now();
    await tester.pumpWidget(const _Probe());
    final state = tester.state<_ProbeState>(find.byType(_Probe));
    bool? hadControllerAtFirstDispose;
    fake.onDispose = (id) =>
        hadControllerAtFirstDispose ??= state.lastBuildHadController;

    unawaited(state.initializeCamera());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(state.cameraController, isNotNull);
    expect(state.lastBuildHadController, isTrue);

    // The stream delivers nothing, so after the frame timeout the watchdog
    // rebuilds: the old controller is disposed and a new one created. Pumped in
    // small steps, as a running app draws a frame every 16 ms: the release
    // waits at most 300 ms for the frame that drops the old controller.
    for (var i = 0; i < 300 && fake.disposed.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fake.disposed, contains(1), reason: 'the watchdog rebuilt it');
    expect(hadControllerAtFirstDispose, isFalse,
        reason: 'the screen was rebuilt without the controller before it was '
            'disposed, so CameraPreview never renders a disposed controller');

    await unmount(tester);
  }, variant: android);

  testWidgets('finding 7: frames after dispose do not reach the screen',
      (tester) async {
    freshQueue();
    await tester.pumpWidget(const _Probe());
    final state = tester.state<_ProbeState>(find.byType(_Probe));

    await state.deliverFrameForTest(_frame());
    expect(state.frames, 1);

    await unmount(tester);
    await state.deliverFrameForTest(_frame());
    expect(state.frames, 1,
        reason: 'a disposed screen must not call its closed face detector');
  }, variant: android);

  test('disposeNativeCamera skips a camera that was never created', () async {
    fake = _FakeCamera();
    CameraPlatform.instance = fake;
    await disposeNativeCamera(-1);
    expect(fake.disposeRequests, isEmpty);
    await disposeNativeCamera(7);
    expect(fake.disposeRequests, [7]);
  });
}
