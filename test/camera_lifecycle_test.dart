import 'package:flutter_application_1/utils/camera_lifecycle.dart';
import 'package:flutter_test/flutter_test.dart';

/// The decisions the camera mixin takes, without a camera.
///
/// The cases named after a log are the sequences that crashed or nearly crashed
/// the check screen on the Android 16 emulator (logs/r4, Etrial_03 and
/// Etrial_06).
void main() {
  group('nextCameraStep', () {
    CameraStep step({
      bool retired = false,
      bool wanted = true,
      bool hasController = true,
      bool initialized = true,
      bool healthy = true,
      bool failed = false,
      bool rebuildWanted = false,
      bool previewPaused = false,
      bool streaming = true,
    }) => nextCameraStep(
      retired: retired,
      wanted: wanted,
      hasController: hasController,
      initialized: initialized,
      healthy: healthy,
      failed: failed,
      rebuildWanted: rebuildWanted,
      previewPaused: previewPaused,
      streaming: streaming,
    );

    test('a running camera that is wanted is left alone', () {
      expect(step(), CameraStep.nothing);
    });

    test('a screen with no controller opens one', () {
      expect(
        step(hasController: false, initialized: false, streaming: false),
        CameraStep.open,
      );
    });

    test('a failed, errored or condemned camera is rebuilt', () {
      expect(step(failed: true), CameraStep.open);
      expect(step(healthy: false), CameraStep.open);
      expect(step(rebuildWanted: true), CameraStep.open);
      expect(step(initialized: false), CameraStep.open);
    });

    test('a paused preview is resumed before the stream starts', () {
      expect(step(previewPaused: true, streaming: false), CameraStep.resume);
      expect(step(streaming: false), CameraStep.startStream);
    });

    test('nothing is opened while the screen cannot be seen', () {
      // Etrial_03: the location accuracy dialog made the app inactive while
      // the camera was opening; the camera must wait for the app to return.
      expect(
        step(
          wanted: false,
          hasController: false,
          initialized: false,
          streaming: false,
        ),
        CameraStep.nothing,
      );
      expect(
        step(wanted: false, failed: true, streaming: false),
        isNot(CameraStep.open),
      );
      expect(
        step(wanted: false, rebuildWanted: true, previewPaused: true,
            streaming: false),
        CameraStep.nothing,
      );
    });

    test('a running camera that is no longer wanted is paused, once', () {
      expect(step(wanted: false), CameraStep.pause);
      expect(step(wanted: false, streaming: false), CameraStep.pause);
      expect(
        step(wanted: false, previewPaused: true, streaming: false),
        CameraStep.nothing,
      );
    });

    test('a retired screen in view never opens, resumes, starts or rebuilds', () {
      // Etrial_06: after a successful check the screen closes a second later,
      // and a rebuild in that second put a close on top of the screen's own.
      expect(step(retired: true, rebuildWanted: true), CameraStep.nothing);
      expect(
        step(retired: true, hasController: false, initialized: false),
        CameraStep.nothing,
      );
      expect(
        step(retired: true, previewPaused: true, streaming: false),
        CameraStep.nothing,
      );
      expect(step(retired: true, failed: true), CameraStep.nothing);
    });

    test('a retired screen out of view is still paused', () {
      // "Not wanted" is decided before "retired": Home pressed in the second
      // after a successful check used to leave the camera and the detector
      // running in the background until the user came back.
      expect(step(retired: true, wanted: false), CameraStep.pause);
      expect(step(retired: true, wanted: false, streaming: false),
          CameraStep.pause);
      // Already paused: nothing more to do, and still nothing is opened.
      expect(
        step(retired: true, wanted: false, previewPaused: true,
            streaming: false),
        CameraStep.nothing,
      );
      expect(
        step(retired: true, wanted: false, hasController: false,
            initialized: false, streaming: false),
        CameraStep.nothing,
      );
    });
  });

  group('watchdogVerdict', () {
    final now = DateTime(2026, 11, 20, 10, 37, 2);
    const timeout = Duration(seconds: 6);

    WatchdogVerdict verdict({
      bool wanted = true,
      bool busy = false,
      bool mayRebuild = true,
      bool hasController = true,
      bool failed = false,
      bool streaming = true,
      Duration? sinceLastFrame = const Duration(seconds: 1),
    }) => watchdogVerdict(
      wanted: wanted,
      busy: busy,
      mayRebuild: mayRebuild,
      hasController: hasController,
      failed: failed,
      streaming: streaming,
      lastFrameAt: sinceLastFrame == null ? null : now.subtract(sinceLastFrame),
      now: now,
      timeout: timeout,
    );

    test('a camera delivering frames is left alone', () {
      expect(verdict(), WatchdogVerdict.wait);
    });

    test('a silent camera is rebuilt once the timeout has passed', () {
      expect(
        verdict(sinceLastFrame: const Duration(seconds: 5)),
        WatchdogVerdict.wait,
      );
      expect(
        verdict(sinceLastFrame: const Duration(seconds: 7)),
        WatchdogVerdict.rebuild,
      );
    });

    test('the watchdog stops itself when the camera is not wanted', () {
      // Etrial_03: re-armed by the open while the dialog was up, it restarted
      // the stream on a paused preview and then rebuilt the camera behind it.
      expect(
        verdict(wanted: false, sinceLastFrame: const Duration(seconds: 30)),
        WatchdogVerdict.stop,
      );
      expect(verdict(wanted: false, streaming: false), WatchdogVerdict.stop);
    });

    test('nothing is judged while a camera operation is under way', () {
      expect(
        verdict(busy: true, sinceLastFrame: const Duration(seconds: 30)),
        WatchdogVerdict.wait,
      );
      expect(verdict(busy: true, hasController: false), WatchdogVerdict.wait);
    });

    test('no rebuild while the screen says it is busy', () {
      // Etrial_06: the stream stalled while the check waited for a fix and the
      // server, and the rebuild landed a second before the screen closed.
      expect(
        verdict(mayRebuild: false, sinceLastFrame: const Duration(seconds: 30)),
        WatchdogVerdict.wait,
      );
    });

    test('a missing, failed or stopped camera is retried', () {
      expect(verdict(hasController: false), WatchdogVerdict.retry);
      expect(verdict(failed: true), WatchdogVerdict.retry);
      expect(verdict(streaming: false), WatchdogVerdict.retry);
    });

    test('a stream that has not stamped a frame yet is given time', () {
      expect(verdict(sinceLastFrame: null), WatchdogVerdict.wait);
    });
  });
}
