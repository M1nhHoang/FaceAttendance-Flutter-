/// One line for every camera plugin call in the app.
///
/// `camera_android` keeps a single native `Camera` object for the whole app.
/// `create` closes whatever camera was there before, and `dispose`,
/// `stopImageStream`, `pausePreview` and `resumePreview` ignore the camera id
/// they are given and act on the current camera. Two controllers are therefore
/// never independent: a late `dispose` from one screen closes the camera the
/// next screen has just opened.
///
/// The plugin is also not safe against its own threads. `Camera.close()` runs
/// on the platform thread and clears `captureSession` right after
/// `cameraDevice.close()` returns, while the device's `onClosed` callback runs
/// `closeCaptureSession()` on the CameraBackground thread and reads the same
/// field twice without a lock. When the platform thread clears it between those
/// two reads, the background thread throws a NullPointerException and the
/// process dies (camera_android 0.10.10+14, Camera.java:1312; 0.10.13 is the
/// same). The app cannot remove that window, but it can stop opening it more
/// often than necessary: every close here happens alone, after the operation
/// before it has finished, and never as one of several closes in a row.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Runs camera operations one at a time, in the order they were queued.
///
/// An operation must never queue another operation and wait for it: the second
/// one cannot start until the first has finished, so the first would wait for
/// ever. Code that runs inside an operation calls the plugin directly.
class CameraQueue {
  CameraQueue({this.stuckAfter = const Duration(seconds: 45)});

  /// The queue every camera screen shares. It is shared because the native
  /// camera is shared; see the library comment.
  ///
  /// Replaceable only so that each test can start from an empty queue: futures
  /// left in one test's fake-time zone are never completed in the next.
  static CameraQueue instance = CameraQueue();

  /// How long one operation may hold the queue. A plugin call whose reply
  /// never comes would otherwise leave every camera screen dark until the app
  /// is restarted, and an unattended kiosk has nobody to restart it. After this
  /// the next operation starts anyway; the stuck one is not cancelled.
  ///
  /// Longer than the longest operation that is still making progress, so that
  /// only a call that really hangs is overtaken. The longest is an open:
  ///
  /// * the old controller's release, which waits up to 300 ms for a frame, and
  ///   another screen's release through [claim], which waits the same;
  /// * `initialize()`, bounded at 12 s, or 30 s after a timeout (see
  ///   `initializeCameraController` in `camera_lifecycle.dart`);
  /// * then either the native dispose of a failed open (3 s) or the kiosk's
  ///   flash and focus settings (3 s each).
  ///
  /// That is under 37 s. The permission check, `availableCameras`,
  /// `stopImageStream` and `dispose` have no bound of their own and normally
  /// take milliseconds; 45 s leaves them about 8 s. An open that is overtaken
  /// anyway does not touch the camera afterwards: see [isLatestClaim].
  final Duration stuckAfter;

  Future<void> _tail = Future<void>.value();
  int _unfinished = 0;

  Object? _holder;
  Future<void> Function()? _surrender;

  /// How many claims there have been. Each claim is followed by a `create`,
  /// and on Android the plugin keeps one camera and closes the previous one on
  /// every `create`, so the latest claim says whose camera is the current one.
  int _claims = 0;

  /// True while an operation is running or waiting to run.
  bool get isBusy => _unfinished > 0;

  /// The screen that currently holds a camera controller, if any.
  Object? get holder => _holder;

  /// Runs [operation] after every operation queued before it has finished.
  ///
  /// The returned future completes with the operation's result or error. An
  /// operation that fails does not stop the ones queued after it.
  Future<R> run<R>(Future<R> Function() operation) {
    _unfinished++;
    final previous = _tail;
    final result = previous.then((_) => operation());
    // The stuck timer starts when the operation starts, not when it is queued.
    // Started at queue time, it ran down while earlier operations were still
    // working, so an operation queued behind a slow one could be cut off a few
    // seconds into its own run, and the next one then overlapped it.
    _tail = previous
        .then(
          (_) => result
              .then<void>((_) {}, onError: (Object _, StackTrace _) {})
              .timeout(
                stuckAfter,
                onTimeout: () {
                  if (kDebugMode) {
                    print('camera operation still running after $stuckAfter; '
                        'starting the next one');
                  }
                },
              ),
        )
        .whenComplete(() => _unfinished--);
    return result;
  }

  /// Records [holder] as the screen that holds the camera.
  ///
  /// Call it inside an operation, before building a controller. If another
  /// screen still holds one, its [surrender] callback runs first and is awaited,
  /// so its controller is disposed before the new one is created. Without this
  /// the old screen's own dispose, arriving later, would close the new camera.
  ///
  /// Returns this claim's number, for [isLatestClaim].
  Future<int> claim(Object holder, Future<void> Function() surrender) async {
    final previous = _holder;
    final release = _surrender;
    if (previous != null && !identical(previous, holder) && release != null) {
      _holder = null;
      _surrender = null;
      try {
        await release();
      } catch (_) {}
    }
    _holder = holder;
    _surrender = surrender;
    return ++_claims;
  }

  /// Whether no claim has been made since the one that returned [claimNumber].
  ///
  /// An open checks this when its `initialize()` returns or fails, before it
  /// keeps or disposes the controller it built. The plugin's `dispose` ignores
  /// the camera id it is given and closes the current camera, so an open that
  /// was overtaken past [stuckAfter] would otherwise close the camera of the
  /// claim after it. That claim may be another screen's, or the same screen's
  /// next attempt, which is why the holder alone is not enough to tell.
  bool isLatestClaim(int claimNumber) => claimNumber == _claims;

  /// Forgets [holder] if it is the current holder. Call it after disposing its
  /// controller.
  void release(Object holder) {
    if (identical(_holder, holder)) {
      _holder = null;
      _surrender = null;
    }
  }
}
