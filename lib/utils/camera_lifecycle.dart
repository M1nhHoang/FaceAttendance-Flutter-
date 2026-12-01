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
///   rejected Future, so a synchronous `catch` cannot see it.
/// * Nothing ordered the plugin calls. A resume, a pause, a watchdog rebuild
///   and the screen's own dispose each fired their calls without waiting for
///   the others, and the plugin crashed the process on the overlap. The worst
///   case was the watchdog: it was re-armed at the end of every open, even when
///   the app had gone inactive during that open, so behind the Google location
///   accuracy dialog it restarted the image stream on a paused preview, saw no
///   frames, and disposed and reopened the camera; and after a successful check
///   it rebuilt the camera in the second before the screen closed, so the
///   screen's dispose landed in the middle of the rebuild. See
///   `camera_queue.dart` for the native race those closes kept hitting.
///
/// So every plugin call now runs on [CameraQueue], one at a time, app-wide. The
/// triggers (app lifecycle, route changes, the watchdog) do not call the plugin
/// themselves: they change what the screen wants and ask for one reconcile,
/// which compares that with what the camera is doing and takes the steps in
/// between. Nothing here trusts `CameraValue.isInitialized` to say the camera
/// is alive; only arriving frames do.
library;

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart'
    show CameraPlatform;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'camera_queue.dart';

/// Whether the camera lifecycle writes its steps to the log. Off unless the app
/// is built with `--dart-define=FA_TRACE_CAMERA=true`, so normal builds log
/// nothing from here. Read with `adb logcat -s flutter`.
const bool kTraceCamera = bool.fromEnvironment('FA_TRACE_CAMERA');

/// One line of the camera trace; a no-op unless [kTraceCamera].
void traceCamera(String message) {
  if (kTraceCamera) debugPrint('FA_CAM $message');
}

/// The clock the watchdog reads. A test sets it to the test binding's fake
/// clock, which advances with `tester.pump`; `DateTime.now()` does not, so a
/// pumped wait for the frame timeout never looked like silence.
@visibleForTesting
DateTime Function() cameraNow = DateTime.now;

/// Dispose the native camera without going through a `CameraController` whose
/// `initialize()` never finished or failed.
///
/// `CameraController.dispose()` cannot do it: it awaits the initialise first, so
/// it waits for ever on one that never answers and rethrows on one that failed,
/// and in both cases the native camera and its SurfaceTexture stay behind.
/// Best-effort and bounded, so that it cannot itself become the next call that
/// never answers. An id below zero means the camera was never created.
///
/// On Android the id does not choose the camera. camera_android removes the
/// Dart-side handler registered for [cameraId] and then closes whichever camera
/// is current on the native side. The caller must therefore know that the
/// current camera is still the one it built: see [CameraQueue.isLatestClaim].
Future<void> disposeNativeCamera(int cameraId) async {
  if (cameraId < 0) return;
  try {
    await CameraPlatform.instance
        .dispose(cameraId)
        .timeout(const Duration(seconds: 3));
  } catch (e) {
    if (kDebugMode) print('native dispose of camera $cameraId failed: $e');
  }
}

/// How long `initialize()` may take normally.
///
/// It can stay pending for ever: the plugin completes it only on its
/// "initialized" event, and a device error, a disconnect during the open, a
/// failed session configuration or an exception in `onOpened` send an error
/// event instead.
const Duration kCameraInitializeLimit = Duration(seconds: 12);

/// How long `initialize()` may take after the previous attempt timed out.
///
/// A slow camera HAL can need more than [kCameraInitializeLimit]. Cutting such
/// an open off makes it worse, not just slower: the native dispose that follows
/// a timeout stops the CameraBackground thread, and the plugin's
/// `CameraHandlerExecutor` ignores the result of `post()` (b/74605221), so the
/// late `onOpened` is dropped and the opened device is left with no owner. A
/// kiosk whose watchdog kept retrying at 12 s would repeat that on every try.
const Duration kSlowCameraInitializeLimit = Duration(seconds: 30);

/// Whether the last `initialize()` timed out. App-wide, like the native camera
/// it describes; cleared by the next one that succeeds.
bool _lastCameraInitializeTimedOut = false;

/// The limit the next [initializeCameraController] will use.
@visibleForTesting
Duration get cameraInitializeLimit => _lastCameraInitializeTimedOut
    ? kSlowCameraInitializeLimit
    : kCameraInitializeLimit;

/// Forget an earlier timeout, so a test starts from the normal limit.
@visibleForTesting
void resetCameraInitializeLimit() => _lastCameraInitializeTimedOut = false;

/// `controller.initialize()`, abandoned after [cameraInitializeLimit].
///
/// A timeout makes the next attempt use [kSlowCameraInitializeLimit]; a success
/// brings the limit back to [kCameraInitializeLimit]. Any other failure leaves
/// it as it was: it says nothing about how fast the camera opens.
Future<void> initializeCameraController(CameraController controller) async {
  try {
    await controller.initialize().timeout(cameraInitializeLimit);
  } on TimeoutException {
    _lastCameraInitializeTimedOut = true;
    rethrow;
  }
  _lastCameraInitializeTimedOut = false;
}

/// The next thing a reconcile does to the camera.
enum CameraStep { nothing, open, resume, startStream, pause }

/// Decides the next reconcile step from what the screen wants and what the
/// camera is doing. Pure, so the decisions can be tested without a camera.
///
/// * [retired]: the screen has finished with the camera; it may still be
///   paused, but nothing opens, resumes, starts or rebuilds it any more.
/// * [wanted]: the screen can be seen -- the app is in front and nothing covers
///   the screen. Not affected by [retired].
/// * [healthy]: false when the controller reports an error that the caller has
///   decided to act on.
@visibleForTesting
CameraStep nextCameraStep({
  required bool retired,
  required bool wanted,
  required bool hasController,
  required bool initialized,
  required bool healthy,
  required bool failed,
  required bool rebuildWanted,
  required bool previewPaused,
  required bool streaming,
}) {
  if (!wanted) {
    // Never open, resume or start anything for a screen nobody can see. That
    // includes the moment a system dialog makes the app inactive.
    //
    // Checked before [retired]: a screen that has just answered a check is
    // retired and still on screen for a second, and the Home button in that
    // second used to leave the camera and the detector running in the
    // background until the user came back.
    if (hasController && initialized && (streaming || !previewPaused)) {
      return CameraStep.pause;
    }
    return CameraStep.nothing;
  }
  if (retired) return CameraStep.nothing;
  if (!hasController || failed || rebuildWanted || !initialized || !healthy) {
    return CameraStep.open;
  }
  // The preview first: a stream started on a paused preview delivers nothing,
  // and the watchdog then reads the silence as a dead camera.
  if (previewPaused) return CameraStep.resume;
  if (!streaming) return CameraStep.startStream;
  return CameraStep.nothing;
}

/// What the watchdog does on one tick.
enum WatchdogVerdict { stop, wait, retry, rebuild }

/// Decides one watchdog tick. Pure, for the same reason as [nextCameraStep].
///
/// [busy] means a camera operation is running or queued; the tick then waits
/// rather than judge a camera that is in the middle of changing.
/// [mayRebuild] is the screen's say: false while it is in the middle of
/// something a rebuild would only disturb.
@visibleForTesting
WatchdogVerdict watchdogVerdict({
  required bool wanted,
  required bool busy,
  required bool mayRebuild,
  required bool hasController,
  required bool failed,
  required bool streaming,
  required DateTime? lastFrameAt,
  required DateTime now,
  required Duration timeout,
}) {
  if (!wanted) return WatchdogVerdict.stop;
  if (busy) return WatchdogVerdict.wait;
  if (!hasController || failed || !streaming) return WatchdogVerdict.retry;
  if (lastFrameAt == null) return WatchdogVerdict.wait;
  if (now.difference(lastFrameAt) < timeout) return WatchdogVerdict.wait;
  if (!mayRebuild) return WatchdogVerdict.wait;
  return WatchdogVerdict.rebuild;
}

/// Camera ownership for a screen that also mixes in [WidgetsBindingObserver] and
/// [RouteAware].
///
/// Declare it last: `with WidgetsBindingObserver, RouteAware, CameraLifecycle`.
/// The screen supplies [onCameraFrame], calls [initializeCamera] once it has
/// asked for permissions, and calls [retireCamera] once it has finished with
/// the camera. The controller is released by this mixin's [dispose]; the screen
/// must not dispose it itself.
mixin CameraLifecycle<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver, RouteAware {
  CameraController? cameraController;
  bool isCameraDisposed = true;
  bool isCameraStreamActive = false;

  /// True only once the camera has actually failed, as opposed to not being
  /// ready yet. Keeping the two apart is what lets a screen show a real error
  /// without flashing it during the second before `initialize()` returns.
  bool cameraFailed = false;

  final CameraQueue _queue = CameraQueue.instance;

  /// Another route is on top of this screen.
  bool _routeCovered = false;

  /// The screen has finished with the camera. Set by [retireCamera] and by
  /// [dispose]; never cleared.
  bool _retired = false;

  /// The watchdog has judged the camera dead; the next reconcile rebuilds it.
  bool _rebuildWanted = false;

  /// The screen has just come back to the front, so a controller that reports
  /// an error is rebuilt at once instead of waiting for the watchdog.
  bool _recheckOnReturn = false;

  /// The reconcile that is queued and has not started yet. Further requests
  /// share it, because it will read the state as it is when it starts.
  Future<void>? _pendingSync;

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

  /// Frames since the last watchdog tick; only read by the trace.
  int _framesSinceTick = 0;

  /// How long a supposedly running stream may deliver nothing before the camera
  /// is rebuilt. Generous: a cold start on a low-end tablet can take a couple of
  /// seconds, and rebuilding needlessly is its own black preview.
  static const Duration _frameTimeout = Duration(seconds: 6);
  static const Duration _watchdogPeriod = Duration(seconds: 3);

  /// For tests: whether the watchdog timer is running.
  @visibleForTesting
  bool get cameraWatchdogRunning => _watchdog != null;

  /// For tests: whether the screen has finished with the camera.
  @visibleForTesting
  bool get cameraRetired => _retired;

  /// For tests: deliver one frame the way the image stream does.
  @visibleForTesting
  Future<void> deliverFrameForTest(CameraImage image) =>
      _recordAndHandleFrame(image);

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

  /// Whether the watchdog may rebuild a camera that has gone quiet. The
  /// check-in screen says no while a check is in flight.
  bool get mayRebuildCamera => true;

  /// The app is in front. Read from the binding rather than tracked, so it is
  /// right even for a state change that arrived before this screen existed.
  /// `inactive` counts as away: it is what a system dialog over the app gives.
  bool get _inForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  /// The screen can be seen: mounted, the app in front, nothing on top.
  bool get _cameraVisible => mounted && _inForeground && !_routeCovered;

  /// Visible, and the screen still has a use for the camera.
  bool get _cameraWanted => _cameraVisible && !_retired;

  /// Open the camera, unless the screen cannot be seen right now; it then opens
  /// when the screen comes back.
  Future<void> initializeCamera() => _requestSync();

  /// The screen has finished with the camera and is about to close.
  ///
  /// From here on nothing opens, resumes, pauses or rebuilds the camera; the
  /// preview stays as it is until [dispose] releases it. A screen that closes
  /// a second after a successful check otherwise had a watchdog rebuild land on
  /// its dispose, which is the crash this file was rewritten for.
  void retireCamera() {
    traceCamera('${widget.runtimeType} retired');
    _retired = true;
    _stopWatchdog();
  }

  /// Stop the image stream and leave the preview running.
  Future<void> stopCameraStream() =>
      _queue.run(_stopStreamNow).catchError(_logError);

  // ----------------------------------------------------------- the reconcile

  Future<void> _requestSync() {
    return _pendingSync ??= _queue.run(() {
      _pendingSync = null;
      return _reconcile();
    }).catchError(_logError);
  }

  /// Runs on the queue. Takes the steps from the current state to the wanted
  /// one, re-reading both after every step, because the app may have gone to
  /// the background or come back while a step was awaited.
  Future<void> _reconcile() async {
    // Started before any step, not after them all: a step can wait a long time
    // (an open whose `initialize()` never answers), and an unattended kiosk
    // needs the watchdog running meanwhile to retry once the step gives up.
    if (_cameraWanted) _startWatchdog();
    // Four steps at most: open, resume, start the stream, or pause. A step that
    // changes nothing ends the loop, so a camera that keeps failing is left for
    // the watchdog to retry rather than retried here in a tight loop.
    for (var i = 0; i < 4; i++) {
      // A disposed screen's release is already queued behind this operation.
      if (!mounted) break;
      final controller = cameraController;
      final value = controller?.value;
      final step = nextCameraStep(
        retired: _retired,
        wanted: _cameraVisible,
        hasController: controller != null,
        initialized: value?.isInitialized ?? false,
        healthy: !(_recheckOnReturn && (value?.hasError ?? false)),
        failed: cameraFailed,
        rebuildWanted: _rebuildWanted,
        previewPaused: value?.isPreviewPaused ?? false,
        streaming: isCameraStreamActive,
      );
      if (step != CameraStep.nothing) traceCamera('${widget.runtimeType} $step');
      final progressed = switch (step) {
        CameraStep.nothing => false,
        CameraStep.open => await _openNow(),
        CameraStep.resume => await _resumeNow(),
        CameraStep.startStream => await _startStreamNow(),
        CameraStep.pause => await _pauseNow(),
      };
      if (!progressed) break;
    }
    _recheckOnReturn = false;
    if (_cameraWanted) {
      _startWatchdog();
    } else {
      _stopWatchdog();
    }
  }

  /// Runs on the queue. Returns whether the controller is now open.
  Future<bool> _openNow() async {
    try {
      if (await Permission.camera.status.isDenied) {
        _markFailed();
        return false;
      }

      final available = await availableCameras();
      // Let the next pass decide again: the screen may have gone away during
      // the await, and then there is nothing to open.
      if (!_cameraWanted) return true;
      if (available.isEmpty) {
        _markFailed();
        return false;
      }

      final camera = available.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => available.first,
      );

      _rebuildWanted = false;
      // Whatever this screen had goes first, stream stopped before dispose:
      // disposing mid-stream throws on Android. Then any other screen's.
      // Redrawn first: on a watchdog rebuild the old controller is still the
      // one `CameraPreview` renders, and a frame built after its dispose throws
      // "Disposed CameraController".
      await _releaseNow(redraw: true);
      final claim = await _queue.claim(this, _surrender);

      final opening = CameraController(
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

      Object? openError;
      try {
        await initializeCameraController(opening);
      } catch (e) {
        openError = e;
      }

      // Overtaken: this open outlasted [CameraQueue.stuckAfter], and a later
      // claim -- another screen's, or this screen's own next attempt -- has
      // created the current camera since, which closed this one natively. Any
      // dispose from here would close that newer camera instead, because the
      // plugin's dispose ignores the id; and keeping this controller would put
      // a closed camera in place of the newer one. So it is left alone, and its
      // outcome is not this screen's state any more. The Dart-side controller
      // is dropped without a dispose; its native camera is already closed.
      if (!_queue.isLatestClaim(claim)) {
        traceCamera('${widget.runtimeType} open overtaken, left alone');
        return false;
      }

      if (openError != null) {
        // Neither a timed-out nor a failed `initialize()` can be undone with
        // `opening.dispose()`: it awaits the initialise first, so it would wait
        // for ever on the one and rethrow on the other, and in both cases the
        // native camera and its SurfaceTexture would be left behind.
        traceCamera('${widget.runtimeType} open failed: $openError');
        await disposeNativeCamera(opening.cameraId);
        _queue.release(this);
        throw openError;
      }

      if (!mounted) {
        // The screen went while the camera was opening, and its final release
        // has run before this open finished (an overtaken open is handled
        // above, so this is the latest camera and disposing it is safe).
        try {
          await opening.dispose();
        } catch (_) {}
        _queue.release(this);
        return false;
      }

      // Assigned even when the screen has just been retired: its final release
      // runs at dispose and disposes whatever `cameraController` holds.
      cameraController = opening;
      isCameraDisposed = false;
      if (_retired) return false;

      await afterCameraOpened();
      if (!mounted) return false;

      // Not a no-op: this is what swaps the "starting" state for the preview.
      setState(() => cameraFailed = false);
      return true;
    } catch (e) {
      if (kDebugMode) print('Error initializing camera: $e');
      _markFailed();
      return false;
    }
  }

  void _markFailed() {
    isCameraDisposed = true;
    if (mounted) setState(() => cameraFailed = true);
  }

  /// Runs on the queue.
  Future<bool> _startStreamNow() async {
    final controller = cameraController;
    if (!mounted || controller == null || !controller.value.isInitialized) {
      return false;
    }
    try {
      if (!controller.value.isStreamingImages) {
        await controller.startImageStream(_recordAndHandleFrame);
      }
      isCameraStreamActive = true;
      _lastFrameAt = cameraNow();
      if (mounted) setState(() {});
      return true;
    } catch (e) {
      // The flag stays false so the watchdog is still willing to try again.
      isCameraStreamActive = false;
      if (mounted) setState(() {});
      if (kDebugMode) print('Error starting stream: $e');
      return false;
    }
  }

  /// Stamp the arrival, then hand the frame to the screen.
  Future<void> _recordAndHandleFrame(CameraImage image) {
    // Frames keep arriving until the queued release stops the stream. Handed
    // to a disposed screen, they reached `processImage()` on its closed face
    // detector, and google_mlkit 0.10.0 then builds a new native detector that
    // nothing ever closes.
    if (!mounted) return Future<void>.value();
    _lastFrameAt = cameraNow();
    _framesSinceTick++;
    return onCameraFrame(image);
  }

  /// Runs on the queue.
  Future<bool> _resumeNow() async {
    final controller = cameraController;
    if (controller == null) return false;
    try {
      await controller.resumePreview();
    } catch (_) {
      // Rebuilt on the next step of this same reconcile.
      _rebuildWanted = true;
      return true;
    }
    // Whether that worked is not knowable here -- `resumePreview` succeeds
    // against a session the OS already dropped. The watchdog decides.
    _lastFrameAt = cameraNow();
    return true;
  }

  /// Runs on the queue.
  Future<bool> _pauseNow() async {
    final controller = cameraController;
    if (controller == null) return false;
    await _stopStreamNow();
    _lastFrameAt = null;
    try {
      await controller.pausePreview();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Runs on the queue.
  Future<void> _stopStreamNow() async {
    final controller = cameraController;
    // Cleared first, so frames still in flight are ignored by the screen.
    isCameraStreamActive = false;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      if (kDebugMode) print('Error stopping stream: $e');
    }
  }

  /// Runs on the queue. Stops the stream before disposing: disposing
  /// mid-stream throws on Android.
  Future<void> _releaseNow({bool redraw = false}) async {
    final controller = cameraController;
    isCameraStreamActive = false;
    cameraController = null;
    isCameraDisposed = true;
    _lastFrameAt = null;
    _queue.release(this);
    if (controller == null) return;
    traceCamera('${widget.runtimeType} release');
    // Before the dispose, so the preview stops asking for this controller. The
    // frame is waited for as well, or the dispose can still land before the
    // rebuild. Bounded: with the app in the background no frame is produced.
    if (redraw && mounted) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 300),
        onTimeout: () {},
      );
    }
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      if (kDebugMode) print('Error stopping stream: $e');
    }
    try {
      await controller.dispose();
    } catch (_) {}
  }

  /// Another screen is opening the camera. Runs inside that screen's queued
  /// operation. This screen reopens when it next reconciles, which a return to
  /// the front or a watchdog tick will ask for.
  Future<void> _surrender() => _releaseNow(redraw: true);

  // ------------------------------------------------------------- the watchdog

  void _startWatchdog() {
    _watchdog ??= Timer.periodic(_watchdogPeriod, (_) => _checkStillAlive());
  }

  void _stopWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  /// Rebuild a camera that says it is fine and is delivering nothing.
  ///
  /// This is the recovery that `isInitialized` cannot trigger, and it is what
  /// actually fixes the reported "black screen until you kill the app": the
  /// controller survives an OS reclaim looking perfectly healthy, so the only
  /// evidence is the absence of frames. It also retries an open that failed,
  /// because an unattended kiosk has nobody to press anything.
  void _checkStillAlive() {
    final verdict = watchdogVerdict(
      wanted: _cameraWanted,
      busy: _pendingSync != null || _queue.isBusy,
      mayRebuild: mayRebuildCamera,
      hasController: cameraController != null,
      failed: cameraFailed,
      streaming: isCameraStreamActive,
      lastFrameAt: _lastFrameAt,
      now: cameraNow(),
      timeout: _frameTimeout,
    );
    traceCamera('${widget.runtimeType} frames $_framesSinceTick, $verdict');
    _framesSinceTick = 0;
    switch (verdict) {
      case WatchdogVerdict.stop:
        _stopWatchdog();
      case WatchdogVerdict.wait:
        break;
      case WatchdogVerdict.retry:
        unawaited(_requestSync());
      case WatchdogVerdict.rebuild:
        if (kDebugMode) {
          print('camera delivered no frame for $_frameTimeout; rebuilding');
        }
        _rebuildWanted = true;
        unawaited(_requestSync());
    }
  }

  // ------------------------------------------------------------- the triggers

  /// Back at the front of the stack, so take the camera back.
  @override
  void didPopNext() {
    _routeCovered = false;
    _recheckOnReturn = true;
    onCameraResumed();
    unawaited(_requestSync());
  }

  /// This screen's own route is being popped, by the back button or by code.
  ///
  /// It stays mounted through the exit animation, and until now it went on
  /// wanting the camera there: a watchdog tick in that window could rebuild the
  /// camera, and the release at dispose then closed the brand-new controller.
  @override
  void didPop() {
    retireCamera();
  }

  /// Another route is on top. Pause rather than hold a running camera behind a
  /// screen nobody is looking at.
  @override
  void didPushNext() {
    _routeCovered = true;
    _stopWatchdog();
    unawaited(_requestSync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recheckOnReturn = true;
      onCameraResumed();
    } else {
      _stopWatchdog();
    }
    // A dialog's inactive-then-resumed flip often arrives before the first
    // reconcile has started; the two requests then share one reconcile, which
    // sees only the final state and does nothing to the camera.
    unawaited(_requestSync());
  }

  /// Releases the camera after whatever camera operation is in flight, and
  /// refuses any later one from this screen.
  @override
  void dispose() {
    _retired = true;
    _stopWatchdog();
    unawaited(_queue.run(_releaseNow).catchError(_logError));
    super.dispose();
  }

  static void _logError(Object error) {
    if (kDebugMode) print('camera operation failed: $error');
  }
}
