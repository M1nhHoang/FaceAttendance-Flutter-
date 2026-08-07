/// Opening, holding and recovering the camera, in one copy.
///
/// Both check-in screens ran their own identical version of this, and both
/// carried the same faults for as long as they existed. The ones that mattered:
///
/// * `didChangeAppLifecycleState` opened with a guard that returned when the
///   controller was null or uninitialised, which skipped the resume branch in
///   exactly the case the resume branch existed for.
/// * `RouteAware` was subscribed and never implemented, so returning from
///   another route left a dead camera behind a black preview.
/// * Every `try/catch` around a plugin call was dead code. `startImageStream`,
///   `stopImageStream`, `resumePreview` and `pausePreview` are all `async`, and
///   an `async` function never throws synchronously -- the error arrives as a
///   rejected Future, so a synchronous `catch` cannot see it. The "rebuild
///   rather than leave a black surface up" recovery was unreachable, and the
///   stream was marked active even when starting it had failed.
///
/// The last one is why this file now awaits every plugin call, and why nothing
/// here trusts `CameraValue.isInitialized` to tell it the camera is alive.
library;

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

/// Camera ownership for a screen that also mixes in [WidgetsBindingObserver] and
/// [RouteAware].
///
/// Declare it last: `with WidgetsBindingObserver, RouteAware, CameraLifecycle`.
/// The screen supplies [onCameraFrame]; everything else is handled here.
mixin CameraLifecycle<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver, RouteAware {
  CameraController? cameraController;
  bool isCameraDisposed = true;
  bool isCameraStreamActive = false;

  /// True only once the camera has actually failed, as opposed to not being
  /// ready yet. Keeping the two apart is what lets a screen show a real error
  /// without flashing it during the second before `initialize()` returns.
  bool cameraFailed = false;

  /// One camera open at a time.
  ///
  /// A resume and a return from another route routinely arrive together, and
  /// [_openCamera] awaits several times before it assigns [cameraController].
  /// Two calls interleaving there would each build a controller and the loser
  /// would never be disposed -- the device stays held by an object nothing can
  /// reach, which is the same black preview by another road.
  bool _isOpeningCamera = false;

  /// The app went to the background while a camera was being opened.
  ///
  /// The pause branch cannot act during that window, because there is no
  /// controller yet to pause. Without remembering the request, [_openCamera]
  /// finished a moment later and cheerfully started a preview and an image
  /// stream with the app off screen; coming back then found everything already
  /// "active" and did nothing, leaving a frozen preview.
  bool _pauseWanted = false;

  /// When the stream last delivered anything.
  ///
  /// This is the only trustworthy sign that the camera is alive.
  /// `CameraValue.isInitialized` is not: `camera_controller.dart` never listens
  /// for a device error or a disconnect, so once Android reclaims the camera --
  /// which Samsung's One UI does eagerly -- the Dart side still reports
  /// `isInitialized == true` for ever, `resumePreview()` succeeds as a no-op
  /// against a null native session, and `startImageStream` fails into a Future
  /// nobody is holding. Everything looks healthy and no frame ever arrives.
  DateTime? _lastFrameAt;
  Timer? _watchdog;

  /// How long a supposedly running stream may deliver nothing before the camera
  /// is rebuilt. Generous: a cold start on a low-end tablet can take a couple of
  /// seconds, and rebuilding needlessly is its own black preview.
  static const Duration _frameTimeout = Duration(seconds: 6);
  static const Duration _watchdogPeriod = Duration(seconds: 3);

  /// Every frame off the stream. The screen's own work.
  Future<void> onCameraFrame(CameraImage image);

  /// Run after the controller initialises, before the stream starts. The kiosk
  /// uses it to kill the flash and lock focus; the default does nothing.
  Future<void> afterCameraOpened() async {}

  /// The screen is on top again after an absence -- a resume, or a return from
  /// another route.
  ///
  /// A screen that concluded something while it was away may need to reconsider
  /// it: the check-in screen uses this to forget that the account looked
  /// unenrolled, because HR may have enrolled them in the meantime.
  void onCameraResumed() {}

  /// Open the camera if it is not already being opened.
  Future<void> initializeCamera() async {
    if (_isOpeningCamera) return;
    _isOpeningCamera = true;
    try {
      await _openCamera();
    } finally {
      _isOpeningCamera = false;
    }
    // Honour a pause that arrived while the open was in flight.
    if (_pauseWanted) {
      _pauseWanted = false;
      await _pauseCamera();
    }
  }

  Future<void> _openCamera() async {
    if (await Permission.camera.status.isDenied) {
      if (!mounted) return;
      setState(() => cameraFailed = true);
      return;
    }

    CameraController? opening;
    try {
      final available = await availableCameras();
      if (!mounted) return;
      if (available.isEmpty) {
        setState(() => cameraFailed = true);
        return;
      }

      final camera = available.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => available.first,
      );

      // Whatever was there goes first, through `disposeCamera`, which stops the
      // stream before disposing: disposing mid-stream throws on Android.
      await disposeCamera();

      opening = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        // NV21, not yuv420: ML Kit's Android bridge reads every frame as NV21
        // whatever it is told, so the plugin has to be the one that strips the
        // row padding. See `utils/camera_input.dart`.
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await opening.initialize();

      // Held in a local until it is fully open, and abandoned here if this
      // screen has gone. Assigning it first and bailing out on `!mounted` left
      // an initialised controller that no `dispose` could reach -- on iOS, one
      // session per controller, that keeps the device and the next camera
      // screen cannot open at all.
      if (!mounted) {
        await opening.dispose();
        return;
      }

      cameraController = opening;
      isCameraDisposed = false;

      await afterCameraOpened();
      if (!mounted) return;

      // Not a no-op: this is what swaps the "starting" state for the preview.
      setState(() => cameraFailed = false);
      await startCameraStream();
      _startWatchdog();
    } catch (e) {
      // Reached only for a controller that never became this screen's.
      if (opening != null && !identical(opening, cameraController)) {
        try {
          await opening.dispose();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => cameraFailed = true);
      isCameraDisposed = true;
      if (kDebugMode) print('Error initializing camera: $e');
      // A wall-mounted kiosk gets neither a resume nor a route change, so
      // without this a camera that was busy for one second at boot leaves the
      // unit showing an error until somebody walks over and restarts it.
      _startWatchdog();
    }
  }

  /// Awaited, unlike the version this replaces.
  Future<void> startCameraStream() async {
    if (!mounted) return;
    final controller = cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (isCameraStreamActive) return;

    try {
      await controller.startImageStream(_recordAndHandleFrame);
      if (!mounted) return;
      isCameraStreamActive = true;
      _lastFrameAt = DateTime.now();
      setState(() {});
    } catch (e) {
      // Now genuinely reachable, and the flag stays false so the watchdog and
      // the resume path are both still willing to try again.
      isCameraStreamActive = false;
      if (mounted) setState(() {});
      if (kDebugMode) print('Error starting stream: $e');
    }
  }

  /// Stamp the arrival, then hand the frame to the screen.
  Future<void> _recordAndHandleFrame(CameraImage image) {
    _lastFrameAt = DateTime.now();
    return onCameraFrame(image);
  }

  Future<void> stopCameraStream() async {
    final controller = cameraController;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      if (kDebugMode) print('Error stopping stream: $e');
    } finally {
      isCameraStreamActive = false;
    }
  }

  /// Stop the stream before disposing: disposing mid-stream throws on Android.
  Future<void> disposeCamera() async {
    await stopCameraStream();
    try {
      await cameraController?.dispose();
    } catch (_) {}
    cameraController = null;
    isCameraDisposed = true;
    _lastFrameAt = null;
  }

  // ------------------------------------------------------------- the watchdog

  void _startWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer.periodic(_watchdogPeriod, (_) => _checkStillAlive());
  }

  /// Rebuild a camera that says it is fine and is delivering nothing.
  ///
  /// This is the recovery that `isInitialized` cannot trigger, and it is what
  /// actually fixes the reported "black screen until you kill the app": the
  /// controller survives an OS reclaim looking perfectly healthy, so the only
  /// evidence is the absence of frames.
  Future<void> _checkStillAlive() async {
    if (!mounted || _isOpeningCamera) return;

    // Never opened, or the open failed outright: keep retrying, quietly. An
    // unattended terminal has nobody to press anything.
    if (cameraController == null || cameraFailed) {
      await initializeCamera();
      return;
    }

    if (!isCameraStreamActive) {
      await startCameraStream();
      return;
    }

    final last = _lastFrameAt;
    if (last == null) return;
    if (DateTime.now().difference(last) < _frameTimeout) return;

    if (kDebugMode) {
      print('camera delivered no frame for $_frameTimeout; rebuilding');
    }
    await initializeCamera();
  }

  void _stopWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  // ------------------------------------------------------------- the triggers

  /// Back at the front of the stack, so take the camera back.
  @override
  void didPopNext() {
    onCameraResumed();
    _startWatchdog();
    unawaited(_resumeCamera());
  }

  @override
  void didPushNext() {
    // Another route is on top and may want the camera. Let go of it rather than
    // holding the device behind a screen nobody is looking at.
    _stopWatchdog();
    unawaited(stopCameraStream());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onCameraResumed();
      _startWatchdog();
      unawaited(_resumeCamera());
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopWatchdog();
      unawaited(_pauseCamera());
    }
  }

  Future<void> _resumeCamera() async {
    final controller = cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.hasError) {
      await initializeCamera();
      return;
    }
    try {
      await controller.resumePreview();
    } catch (_) {
      await initializeCamera();
      return;
    }
    if (!isCameraStreamActive) await startCameraStream();
    // Whether that worked is not knowable here -- `resumePreview` succeeds
    // against a session the OS already dropped. The watchdog decides.
    _lastFrameAt = DateTime.now();
  }

  Future<void> _pauseCamera() async {
    if (_isOpeningCamera) {
      _pauseWanted = true;
      return;
    }
    final controller = cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    await stopCameraStream();
    try {
      await controller.pausePreview();
    } catch (_) {}
  }

  @override
  void dispose() {
    _stopWatchdog();
    super.dispose();
  }
}
