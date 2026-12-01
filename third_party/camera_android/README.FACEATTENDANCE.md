# camera_android 0.10.10+14, patched for FaceAttendance

This folder is a copy of `camera_android` 0.10.10+14 from pub.dev, byte for
byte, except for `android/src/main/java/io/flutter/plugins/camera/Camera.java`
and this file. `pubspec.yaml` at the project root points to it with a
`dependency_overrides` entry. The upstream `LICENSE` (BSD-3-Clause) is kept
unchanged.

## Why the copy exists

The app crashed about once in 50 face checks on an Android 16 emulator, as the
check screen closed its camera:

```
FATAL EXCEPTION: CameraBackground
java.lang.NullPointerException: Attempt to invoke virtual method
  'void android.hardware.camera2.CameraCaptureSession.close()' on a null object reference
  at io.flutter.plugins.camera.Camera.closeCaptureSession(Camera.java:1312)
  at io.flutter.plugins.camera.Camera$1.onClosed(Camera.java:409)
```

The plugin touches the same fields from more than one thread without a lock:

- `Camera.close()` runs on the platform thread. It calls `cameraDevice.close()`
  and then sets `captureSession = null`.
- `cameraDevice.close()` makes Android call the device's `onClosed` on the
  CameraBackground thread. `onClosed` calls `closeCaptureSession()`, which
  checks `captureSession != null` and then reads the field again to call
  `close()` on it. When the platform thread sets the field to null between
  those two reads, the second read is null and the process dies.
- `close()` also runs on CameraBackground, from `onError`, `onDisconnected` and
  a failed `onOpened`, so it can overlap the platform thread's own `close()`.
- `onConfigured` runs on the session executor thread (API 28 and later) and
  calls `refreshPreviewCaptureSession()`, which checks and then re-reads
  `captureSession` while the platform thread may be clearing it.

An exception on the platform thread inside a plugin call is caught by the
generated Pigeon handler and returned to Dart as an error. An exception on
CameraBackground or on the session executor is not caught by anything and
kills the process. That is why only the code that runs on those two threads is
patched.

Version 0.10.13 has the same code, so upgrading does not fix it.

## The change

Every patched site reads the shared field into a local variable once and works
on the local, except the last three rows, which are described below the table.
Each site is marked with a `FaceAttendance patch` comment. Line numbers refer
to the original 0.10.10+14 `Camera.java`, except where another file is named.

| Original lines | Method | Field | Runs on |
|---|---|---|---|
| 1308-1315 | `closeCaptureSession()` | `captureSession` (copied, cleared, then the copy is closed) | CameraBackground (`onClosed`), platform |
| 573, 583 | `refreshPreviewCaptureSession()` | `captureSession` | session executor (`onConfigured`), platform |
| 1339-1342 | `stopAndReleaseCamera()` | `cameraDevice` | platform, CameraBackground (via `close()`) |
| 1322-1329 | `close()` | `pictureImageReader`, `imageStreamReader` (copied, cleared, then closed) | platform, CameraBackground |
| 764-766 | `stopBackgroundThread()` | `backgroundHandlerThread` | platform, CameraBackground (via `close()`) |
| 586-600 | `refreshPreviewCaptureSession()` | also catches `IllegalArgumentException` (see below) | session executor (`onConfigured`) |
| 1327 | `close()`, new `closeStreamReaderAfterQueuedFrames()` | the stream reader is closed on CameraBackground (see "Frames in flight" below) | platform, CameraBackground |
| `media/ImageStreamReader.java` 248-255, 268-270 | the frame listener in `subscribeListener()`, and `close()` | new `closeLock` and `closed`: a frame's acquire and conversion, and the close, run under one lock (see "Frames in flight") | CameraBackground (frames), platform or CameraBackground (close) |

The `IllegalArgumentException` row is not a local copy. When `close()` has already run
`stopBackgroundThread()`, `backgroundHandler` is null, and `setRepeatingRequest`
with a null handler, called on the session executor thread (which has no
Looper), throws `IllegalArgumentException`. The method caught only
`IllegalStateException` and `CameraAccessException`, so on that thread the
exception ended the process. It is now reported as a camera error event, like
the other two.

With the local copy, two threads can close the same object. That is safe for
all three objects closed this way:

- `CameraCaptureSession.close()`: the Android reference says "Closing a session
  is idempotent; closing more than once has no effect."
- `CameraDevice.close()`: after it, every call throws `IllegalStateException`
  "except for calls to close()".
- `ImageReader.close()`: the reference does not say, but the platform code makes
  a second close harmless on every API level the app supports (24 and up). From
  AOSP 7.0 (API 24) onwards, `close()` runs under `mCloseLock`, the native close
  returns early when called a second time, and an acquire after the close
  returns null instead of failing.

### Left unchanged, and why

- `mediaRecorder` in `close()`: the app never records video, so the field is
  always null. A local copy would turn the overlap into `reset()` after
  `release()`, which throws as well, so a copy would not make it safe.
- `lockAutoFocus()`, `unlockAutoFocus()`, `runPrecaptureSequence()` and
  `takePictureAfterPrecapture()`: they run on CameraBackground only during a
  still capture. The app does not call `takePicture()`.
- `pausePreview()`, `setFocusMode()` and the other methods called from Dart:
  they run on the platform thread, where an exception reaches Dart as an error
  instead of killing the process.
- `ImageStreamReader.onImageAvailable()` itself (its reads of the image, such
  as `getWidth()` and `getHeight()` at lines 114-115 and the plane reads after
  them): the reader can no longer be closed while one of its frames is being
  read, so these reads are safe as upstream wrote them. See "Frames in flight".

## Frames in flight

The image stream converts each frame on CameraBackground, in
`ImageStreamReader.onImageAvailable()`. On API 31 and up, removing the listener
(as `stopImageStream` does) does not cancel a frame that is already queued on
that thread: the platform posts a callback that captured the listener, so the
queued frame still acquires an image and reads its planes. On API 24 to 30,
`ImageReader.ListenerHandler.handleMessage` reads the listener when the message
is handled, so removing it does cancel queued frames. The change below is
correct on both. Upstream `close()` then closed the `ImageReader` on the
platform thread.
`ImageReader.close()` frees the buffers of every image acquired from the
reader, so a frame being read at that moment read freed memory.

This was seen once on the API 36 emulator during the re-test after the review
fixes (cycle 3 of 20): the app was closing the check screen, `dispose` ran
`close()` while CameraBackground was still converting a frame, and the process
died with SIGSEGV in `ImageStreamReaderUtils.unpackPlane`. That is a native
crash, so no Java `catch` can stop it.

`close()` now hands the reader to `closeStreamReaderAfterQueuedFrames()`, which:

1. removes the listener on the calling thread, so no new frame is queued;
2. posts `close()` to the CameraBackground looper, so it runs after the frames
   already queued there. `stopBackgroundThread()` uses `quitSafely()`, which
   still runs messages that are already queued;
3. closes the reader directly when `close()` itself runs on CameraBackground
   (no frame can be in progress then), when there is no background thread, or
   when the post fails because the looper is already quitting.

A frame queued after the close finds the reader closed and does nothing.

Step 3 still had a narrow window. When CameraBackground has run its own
`close()` (after `onError` or `onDisconnected`), its looper has quit, so a
later `close()` on the platform thread cannot post and closes the reader
directly. A frame queued before the quit could still be converting at that
moment. So `ImageStreamReader` now has a safety net of its own:

- the frame listener takes `closeLock`, checks a `closed` flag, and only then
  acquires and converts the frame;
- `close()` takes the same lock, sets `closed`, and closes the reader.

A close from any thread therefore waits for the frame in progress, and every
later frame sees `closed` and returns. There is no deadlock. While a frame
holds the lock it takes only the reader's own lock (in `acquireNextImage` and
`Image.close`) and calls `Handler.post` for the main thread, which does not
block. `close()` takes `closeLock` and then the reader's lock, the same order,
and `ImageReader.close()` waits for no other thread. The post to CameraBackground
stays as the first line of defence, so a close normally never has to wait.

The picture reader is left as it was: the app never takes a picture, so
nothing reads its images.

## How to drop the override

1. Check the upstream `camera_android` changelog and its `Camera.java` for a
   fix to `closeCaptureSession()` (a local copy, a lock, or a removal of the
   double read) and to the other sites in the table.
2. Delete the `dependency_overrides:` block for `camera_android` from the root
   `pubspec.yaml`, delete this folder, and remove the `third_party/**` line from
   `analysis_options.yaml`.
3. Run `flutter pub get`. Confirm that `pubspec.lock` lists `camera_android`
   with `source: hosted` at the fixed version, not `source: path`.
4. Rebuild and run the camera stress test again.
