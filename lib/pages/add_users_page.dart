import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';

import '../api/api.dart';
import '../utils/camera_frame.dart';
import '../utils/camera_input.dart';
import '../utils/camera_lifecycle.dart'
    show disposeNativeCamera, initializeCameraController, traceCamera;
import '../utils/camera_queue.dart';
import '../widgets/widgets.dart';
import 'staff/staff_enrolment.dart';

/// What the screen says when the server refused the photograph.
///
/// For a 409 and a 422 the screen adds a sentence of its own after the server's.
/// The server's sentence, translated, already ends with a full stop (decision
/// D144); one that came through untranslated may not, so it is given one, and never
/// a second.
String enrolmentRefusalText(ApiException error) {
  final said = error.message.trimRight();
  final sentence = said.endsWith('.') ? said : '$said.';
  return switch (error) {
    // 409: the frame is fine and retaking it will not help. This face already
    // belongs to somebody on the roster, and the server names them in the message
    // so HR can go and look rather than guess.
    final e when e.isConflict =>
      'Khuôn mặt này đã được đăng ký cho người khác. $sentence '
          'Hãy kiểm tra lại danh sách nhân viên trước khi đăng ký.',
    // 422 is the framing one: no face, or more than one.
    final e when e.isUnprocessable =>
      '$sentence Chỉ để một người trong khung hình.',
    _ => error.message,
  };
}

/// Enrol one person's face. HR or admin.
///
/// Takes the [Employee] rather than a name, because enrolment is keyed on the
/// database id -- v1 posted a display name and the server matched it against a
/// pickle keyed by that name, which is how two people called Lân ended up sharing
/// one identity.
///
/// The frame must contain exactly one face. Zero and two are both refused: with
/// two, guessing which to store is how the wrong person becomes recognised as this
/// one. Re-enrolling REPLACES the stored vector; in v1 it appended another and the
/// index averaged them, so every accidental repeat quietly degraded recognition.
///
/// The live preview is this screen's photograph, so the controls sit on a white
/// page sheet below it rather than on glass: frosted panels belong over a photo,
/// and there is no photo left once the preview ends.
///
/// Pressing the shutter ends the preview immediately. The frame that was taken
/// replaces it as a still, and the camera is released -- both because an
/// enrolment can take several seconds on the server and a preview that goes on
/// moving through all of it says, wrongly, that the photograph has not been
/// taken yet. Operators read that as "keep holding the tablet up", and did.
class AddUserPage extends StatefulWidget {
  final Employee employee;

  /// Told about the photograph that is on its way to the server, from the shutter
  /// (or the choice of a picture) until the server has answered, and whether the
  /// server took it, so that the screen that opened this one can wait for the answer
  /// when this one is left before it comes (the profile of the Nhân sự tab does).
  /// Null when nobody is waiting.
  final EnrolmentProgress? progress;

  /// What the buttons that leave this screen say, or null for the screen's own words
  /// ("Huỷ", and "Quay lại" when the camera could not be opened). The second step of
  /// adding somebody says "Để sau": the person is saved already, and leaving puts the
  /// face off without undoing anything (decision D10). The buttons do what they always
  /// did.
  final String? leaveLabel;

  const AddUserPage(
    this.employee, {
    super.key,
    this.progress,
    this.leaveLabel,
  });

  /// The height of the camera's part of the screen under which it is laid out for a
  /// low window (decision D139): the preview takes all that the panel leaves. The
  /// office tablet held sideways is 601 high, and the second step of adding somebody
  /// puts a title and the steps (104) over this screen, which leaves it less than 500.
  /// At this height and over (a phone held upright, a tablet upright) the panel has
  /// at least [panelShare] of it, as it always had (decision D140).
  static const double lowHeight = 640;

  /// The panel's least share of a window of [lowHeight] and over: 4 of 11, the
  /// preview having the other 7, as in the stack this screen always had.
  static const double panelShare = 4 / 11;

  /// What the preview keeps at the least, so that a face can still be framed in it.
  static const double lowPreviewMin = 96;

  @override
  State<AddUserPage> createState() => _AddUserPageState();
}

class _AddUserPageState extends State<AddUserPage> {
  /// Light glyphs: the preview runs full-bleed under the status bar, and the
  /// theme's default assumes an app bar on a white page underneath.
  static const SystemUiOverlayStyle _overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  /// Larger than the 48pt pill beside it: the shutter is found by shape and
  /// size while the operator is looking at the preview, not at the buttons.
  static const double _shutterSize = 64;

  /// A face narrower than this fraction of the frame is too far away to enrol
  /// from. Stricter than the kiosk's floor on purpose: a check compares against
  /// a stored vector and can afford a mediocre frame, while THIS frame becomes
  /// the vector everything else is compared against for as long as the person
  /// works here. A bad one degrades every check they ever make.
  static const double _minFaceWidthFraction = 0.28;

  /// And a face wider than this fills the frame, which is its own failure.
  ///
  /// The server's detector loses a face entirely once it outgrows the frame:
  /// measured against production's own buffalo_l pack, det_score decays from
  /// 0.85 through 0.59 as the face approaches the edges and then drops to no
  /// detection at all. `detect_for_enrolment` would pad a tight crop and try
  /// again, but only for images 512px or smaller, and a preview frame is 720
  /// wide -- so the retry never fires and the enrolment simply fails.
  ///
  /// Deliberately generous. Nobody has yet been blocked by leaning in -- the
  /// complaint this release fixes was the opposite, a gate that never opened --
  /// and a threshold set too tight would invent the refusal it is meant to
  /// prevent. This only fires when the face genuinely dominates the frame.
  static const double _maxFaceWidthFraction = 0.85;

  /// How far off straight the head may be, in degrees. The recogniser aligns on
  /// landmarks and copes with a little, but a three-quarter view enrolled as
  /// somebody's reference face is how they stop being recognised head-on.
  static const double _maxYaw = 16;
  static const double _maxRoll = 12;

  static const int _detectionIntervalMs = 300;

  CameraController? _controller;

  /// Every camera plugin call on this screen runs on the app-wide queue, one at
  /// a time and never on top of another screen's; see `camera_queue.dart`.
  final CameraQueue _queue = CameraQueue.instance;

  String _status = '';
  _EnrolStatus _statusKind = _EnrolStatus.pending;
  bool _isSending = false;

  /// The photograph that was taken, shown in place of the preview from the
  /// moment the shutter is pressed until the operator either leaves or retakes.
  /// Non-null is the whole of "the camera is no longer running": the widget
  /// tree stops asking for [CameraPreview], so the controller can be released.
  _Shot? _shot;

  /// Why the camera could not be opened. Rendered, unlike the message
  /// `_initCamera` used to write into `_status`, which only the ready branch
  /// showed -- so a denied permission left this screen spinning for ever with
  /// the reason sitting in a field nobody drew.
  String? _cameraError;

  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  /// What the preview is showing right now, and therefore whether the shutter
  /// does anything. Enrolling from a frame nobody checked first is how a blurred
  /// three-quarter view of the wrong person becomes somebody's reference face.
  _ReadyStage _stage = _ReadyStage.starting;

  /// The most recent frame judged [_ReadyStage.ready], held so the shutter
  /// enrols exactly the picture the operator was looking at when they pressed
  /// it. Going back to the camera for a fresh one reintroduces shutter lag --
  /// and a blink inside that lag is enrolled without anybody seeing it.
  CameraImage? _readyFrame;
  /// From [uprightRotation], not the raw sensor value - see camera_input.dart.
  int _frameRotation = 0;

  bool _isDetecting = false;
  bool _streaming = false;
  DateTime _lastDetectionAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _canEnrol => _stage == _ReadyStage.ready && !_isSending;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  /// Open the camera, or say why it could not be opened.
  ///
  /// Also the way back from a still: releasing and rebuilding the controller is
  /// what "Chụp lại" does, so this has to be safe to call over a live one.
  Future<void> _initCamera() =>
      _queue.run(_initCameraNow).catchError(_logCameraError);

  /// Runs on the queue, so it calls the `...Now` versions, never the queued
  /// ones: an operation that waits for a later one waits for ever.
  Future<void> _initCameraNow() async {
    await _releaseNow();
    if (!mounted) return;
    setState(() {
      _cameraError = null;
      _stage = _ReadyStage.starting;
    });

    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _frameRotation = uprightRotation(frontCamera);
      // Takes the camera from any other screen that still holds it, and waits
      // for that screen's controller to be disposed before creating this one.
      final claim = await _queue.claim(this, _surrender);
      final controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        // NV21 on Android, and it has to be NV21: ML Kit's Android bridge reads
        // every frame as NV21 no matter what it is told, so asking for yuv420
        // and stitching the planes by hand only worked on devices that pad no
        // rows. Requesting it here makes the plugin do the destriping properly.
        // See `utils/camera_input.dart`.
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      Object? openError;
      try {
        await initializeCameraController(controller);
      } catch (e) {
        openError = e;
      }
      // Overtaken past the queue's stuck limit: a later claim has created the
      // current camera, which closed this one natively, and the plugin's
      // dispose would close that newer camera instead of this one. Left alone;
      // see the same check in `camera_lifecycle.dart`.
      if (!_queue.isLatestClaim(claim)) {
        traceCamera('AddUserPage open overtaken, left alone');
        return;
      }
      if (openError != null) {
        // Released natively: `controller.dispose()` awaits the failed or
        // pending initialise and so never reaches the native camera, which then
        // stayed open with its SurfaceTexture. See `disposeNativeCamera`.
        await disposeNativeCamera(controller.cameraId);
        _queue.release(this);
        throw openError;
      }
      // Leaving this screen during the initialise leaves a live camera behind
      // that nothing will ever dispose, because dispose() has already run.
      if (!mounted) {
        try {
          await controller.dispose();
        } catch (_) {}
        _queue.release(this);
        return;
      }
      _controller = controller;
      setState(() {
        _stage = _ReadyStage.searching;
        // The live preview is back, so the still it replaced goes. Cleared here
        // rather than at the tap on "Chụp lại" so the operator keeps looking at
        // the photograph until there is a moving picture to replace it with.
        _shot = null;
        _readyFrame = null;
      });
      await controller.startImageStream(_onFrame);
      _streaming = true;
      traceCamera('AddUserPage stream started');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraError = '$e';
        // The still goes too, or it keeps winning in `_body` and the reason the
        // camera would not open is never drawn. That is the dead end this path
        // reaches from the gallery: enrol a photo with no camera, be refused,
        // press "Chụp lại", and nothing at all appears to happen.
        _shot = null;
      });
    }
  }

  /// Stop feeding the detector and hold the last frame on screen.
  ///
  /// Order matters and is not interchangeable: on Android `stopImageStream`
  /// rebuilds the capture session and starts the preview again, so pausing
  /// first would be undone a moment later and the preview would carry on moving
  /// through the encode.
  Future<void> _pauseCamera() =>
      _queue.run(_pauseCameraNow).catchError(_logCameraError);

  Future<void> _pauseCameraNow() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      if (_streaming) {
        await controller.stopImageStream();
        _streaming = false;
      }
      // The surface keeps its last frame, which is what makes the picture stop
      // at the moment of the tap rather than when the JPEG is ready several
      // hundred milliseconds later.
      await controller.pausePreview();
    } catch (e) {
      if (kDebugMode) print("Could not pause the preview: $e");
    }
  }

  /// Give the camera back to the system.
  ///
  /// Called once the still is on screen, so the sensor and its indicator light
  /// go off while the server is working. Every step is guarded: a controller
  /// that failed to initialise, or one already disposed, must not turn a
  /// successful enrolment into a crash on the way out.
  Future<void> _releaseCamera() =>
      _queue.run(_releaseNow).catchError(_logCameraError);

  Future<void> _releaseNow({bool redraw = false}) async {
    final controller = _controller;
    _controller = null;
    _queue.release(this);
    if (controller == null) return;
    traceCamera('AddUserPage release');
    // Before the dispose, so the preview stops asking for this controller.
    if (redraw && mounted) setState(() {});
    if (_streaming) {
      // Disposing a controller that is still streaming throws on Android.
      try {
        await controller.stopImageStream();
      } catch (_) {}
      _streaming = false;
    }
    try {
      await controller.dispose();
    } catch (_) {}
  }

  /// Another screen is opening the camera. Runs inside that screen's queued
  /// operation.
  Future<void> _surrender() => _releaseNow(redraw: true);

  static void _logCameraError(Object error) {
    if (kDebugMode) print('camera operation failed: $error');
  }

  /// Judge the live frame: one face, close enough, looking straight ahead.
  Future<void> _onFrame(CameraImage image) async {
    // `_shot` as well as `_isSending`: a frame that arrives in the gap between
    // the shutter and the stream actually stopping must not overwrite the frame
    // that is already being enrolled.
    if (_isDetecting || _isSending || _shot != null || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastDetectionAt).inMilliseconds <
        _detectionIntervalMs) {
      return;
    }
    _lastDetectionAt = now;
    _isDetecting = true;

    try {
      final input = inputImageFromCamera(image, _frameRotation);
      if (input == null) return;
      final faces = await _detector.processImage(input);
      if (!mounted) return;

      final rotated = _frameRotation == 90 || _frameRotation == 270;
      final frameWidth = rotated
          ? image.height.toDouble()
          : image.width.toDouble();
      final stage = _judge(faces, frameWidth);

      setState(() {
        _stage = stage;
        // Held only while it is worth enrolling. Clearing it otherwise is what
        // stops the shutter using a frame that WAS good several seconds ago.
        _readyFrame = stage == _ReadyStage.ready ? image : null;
      });
    } catch (e) {
      if (kDebugMode) print("Enrolment preview check failed: $e");
    } finally {
      _isDetecting = false;
    }
  }

  _ReadyStage _judge(List<Face> faces, double frameWidth) {
    if (faces.isEmpty) return _ReadyStage.searching;
    if (faces.length > 1) return _ReadyStage.crowded;

    final face = faces.first;
    if (frameWidth > 0) {
      final fraction = face.boundingBox.width / frameWidth;
      if (fraction < _minFaceWidthFraction) return _ReadyStage.tooFar;
      if (fraction > _maxFaceWidthFraction) return _ReadyStage.tooClose;
    }

    // Null on a detector build that does not report the angle; absent evidence
    // is not evidence of a turned head, so it passes.
    final yaw = face.headEulerAngleY?.abs() ?? 0;
    final roll = face.headEulerAngleZ?.abs() ?? 0;
    if (yaw > _maxYaw || roll > _maxRoll) return _ReadyStage.turned;

    return _ReadyStage.ready;
  }

  /// Message and severity move together: a message left beside the previous
  /// run's tone would show a green tick over a failure.
  void _setStatus(_EnrolStatus kind, String message) {
    _statusKind = kind;
    _status = message;
  }

  @override
  void dispose() {
    // Queued, not fired: it runs after any camera operation still in flight,
    // so the stream stop and the dispose never overlap an open or a pause. An
    // initialise still in flight is handled by the mounted check inside
    // _initCameraNow, which disposes the controller it built.
    unawaited(_queue.run(_releaseNow).catchError(_logCameraError));
    _detector.close();
    super.dispose();
  }

  /// One frame, from the live preview or from the gallery.
  ///
  /// The caller has already set `_isSending` and the pending message. That has
  /// to happen at the moment of the tap rather than here: on the camera path
  /// there is a freeze and an encode in between, and the preview would go on
  /// moving through both of them.
  ///
  /// It also has the [attempt] that was started at that moment, and says how it
  /// ended as soon as the server has answered. That is above the `mounted` check
  /// on purpose: a screen that was left meanwhile has enrolled somebody all the
  /// same, and whoever waits for it is to be told.
  Future<void> _enrol({
    required EnrolmentAttempt attempt,
    String? filePath,
    Uint8List? bytes,
  }) async {
    // Taken before the wait, which this screen can be closed during.
    final employeeId = widget.employee.id;
    try {
      final result = await Api.employees.enrolFace(
        employeeId,
        filePath: filePath,
        bytes: bytes,
      );
      attempt.finish(taken: true);

      if (!mounted) return;
      setState(() {
        _isSending = false;
        // A missing masked variant is not a failure: the server synthesises one
        // from the same frame and enrols the plain face alone when it cannot.
        _setStatus(
          _EnrolStatus.done,
          result.maskedEnrolled
              ? 'Đã đăng ký (thường + khẩu trang)'
              : 'Đã đăng ký khuôn mặt thường',
        );
      });

      await Future.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (error) {
      attempt.finish(taken: false);
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _setStatus(_EnrolStatus.failed, enrolmentRefusalText(error));
      });
    }
  }

  /// Enrol the frame the operator was looking at when they pressed.
  ///
  /// Not `takePicture()`. That fires a still capture, which costs a shutter's
  /// worth of lag -- long enough to enrol the blink that happened after the
  /// preview said "ready" -- and drives the capture-session reconfiguration that
  /// makes this hardware hand the preview a mis-decoded red frame. The stream
  /// frame is the one that was actually judged, and it is the same resolution.
  Future<void> _captureAndSend() async {
    if (_isSending || _shot != null) return;
    final frame = _readyFrame;
    if (frame == null || !_stage.isReady) {
      setState(() => _setStatus(_EnrolStatus.failed, _stage.text));
      return;
    }

    // The photograph is on its way from here, and not from the request: the person
    // can go back while the camera is put away and the frame encoded, and whoever
    // opened this screen is to wait for what becomes of it all the same
    // ([EnrolmentProgress]). Every way out of this method finishes the attempt.
    final attempt = (widget.progress ?? EnrolmentProgress()).start();
    try {
      setState(() {
        _isSending = true;
        _setStatus(
          _EnrolStatus.pending,
          'Đã chụp xong. Đang gửi lên máy chủ ...',
        );
      });

      // Before the encode, not after it. Everything below this line takes time an
      // operator can see, and the point of the whole change is that none of it is
      // spent in front of a moving picture.
      await _pauseCamera();

      final jpeg = await encodePreviewFrame(
        frame,
        rotation: _frameRotation,
        // Higher than a check frame: this one becomes the reference every future
        // comparison is made against, and it is encoded exactly once.
        quality: 95,
      );
      if (!mounted) return;
      // Gone back meanwhile: the screen is drawn until the transition that closes
      // it is over, so `mounted` does not say. Nothing is sent, and nobody waits
      // for it.
      if (enrolmentScreenLeft(context)) return;
      if (jpeg == null) {
        attempt.finish(taken: false);
        setState(() {
          _isSending = false;
          _setStatus(
            _EnrolStatus.failed,
            'Không đọc được khung hình. Thử lại.',
          );
        });
        // The preview is paused and there is no still to show, so the screen has
        // nothing left to draw. Rebuild the camera rather than leave it frozen.
        await _initCamera();
        return;
      }

      setState(() => _shot = _Shot.bytes(jpeg));
      // Released after this frame paints, not before it: disposing a controller
      // that CameraPreview is still holding is what makes the plugin throw.
      WidgetsBinding.instance.addPostFrameCallback((_) => _releaseCamera());

      await _enrol(attempt: attempt, bytes: jpeg);
    } finally {
      attempt.finish(taken: false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isSending || _shot != null) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    // Not gated on the live readiness check -- there is no live frame to judge.
    // The server still refuses a picture with no face or with two.
    if (picked == null || !mounted) return;

    // On its way from the choice, as it is from the shutter (see `_captureAndSend`).
    final attempt = (widget.progress ?? EnrolmentProgress()).start();
    try {
      setState(() {
        _isSending = true;
        _shot = _Shot.file(picked.path);
        _setStatus(_EnrolStatus.pending, 'Đang gửi ảnh lên máy chủ ...');
      });
      await _pauseCamera();
      // Gone back while the camera was put away: nothing is sent.
      if (!mounted) return;
      if (enrolmentScreenLeft(context)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _releaseCamera());

      await _enrol(attempt: attempt, filePath: picked.path);
    } finally {
      attempt.finish(taken: false);
    }
  }

  /// Back to a live preview after a refusal.
  ///
  /// Clears the message here rather than in `_initCamera`, which is also the
  /// recovery path for a frame that could not be encoded -- and that one has to
  /// keep its reason on screen, or the shutter appears to have done nothing.
  Future<void> _retake() async {
    if (_isSending) return;
    setState(() => _setStatus(_EnrolStatus.pending, ''));
    await _initCamera();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _overlayStyle,
      child: Scaffold(
        // CameraPreview keeps the sensor's aspect ratio, so something has to
        // fill the letterbox around it.
        backgroundColor: AppColors.ink,
        body: _body(isTablet),
      ),
    );
  }

  /// A still outranks the camera: once a photograph has been taken the screen
  /// keeps showing it whether or not there is a controller left alive, which is
  /// the point -- the camera has been given back to the system by then.
  Widget _body(bool isTablet) {
    if (_shot != null) return _cameraBody(isTablet);
    if (_cameraError != null) return _cameraFailed(isTablet);
    if (_controller?.value.isInitialized ?? false) return _cameraBody(isTablet);
    return _initialising();
  }

  Widget _initialising() {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.onAction),
    );
  }

  /// The camera could not be opened -- almost always a denied permission.
  ///
  /// This screen used to spin for ever here: the reason was written into
  /// `_status`, which only the ready branch drew, so nothing was ever shown and
  /// there was no way out except the back gesture. Enrolling from a photograph
  /// still works with no camera at all, so it is offered rather than only the
  /// retry.
  Widget _cameraFailed(bool isTablet) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoint.maxContentWidth,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpace.xxl),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.no_photography_outlined,
                    size: 40,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'Không mở được camera',
                    textAlign: TextAlign.center,
                    style: AppText.scaled(AppText.headingSm, isTablet),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Kiểm tra quyền truy cập camera trong Cài đặt của thiết bị, '
                    'hoặc đăng ký bằng một ảnh có sẵn.',
                    textAlign: TextAlign.center,
                    style: AppText.scaled(
                      AppText.body.copyWith(color: AppColors.inkMuted),
                      isTablet,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  // The platform's own words. Useless to an operator on its own,
                  // which is why it sits under the sentence that is not -- but it
                  // is the only thing that tells whoever they ring which failure
                  // this was.
                  Text(
                    _cameraError ?? '',
                    textAlign: TextAlign.center,
                    style: AppText.scaled(AppText.meta, isTablet),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  AzButton(
                    label: 'Thử lại',
                    icon: Icons.refresh,
                    onPressed: () => _initCamera(),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AzButton.secondary(
                    label: 'Chọn ảnh từ thư viện',
                    icon: Icons.photo_library_outlined,
                    onPressed: _isSending ? null : _pickFromGallery,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Center(
                    child: AzLink(
                      label: widget.leaveLabel ?? 'Quay lại',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The preview over the panel, the two filling the screen, so that the shutter, the
  /// button that leaves and the gallery button are always on screen.
  ///
  /// The panel is as tall as what it holds, and the preview has the rest. In a window
  /// of [AddUserPage.lowHeight] and over, the panel has at least
  /// [AddUserPage.panelShare] of the height: the preview and the panel then stand as
  /// they always stood, in shares of 7 and 4, the panel's content at its top and the
  /// sheet white below it (decision D140). In a lower window the preview has all the
  /// panel leaves (decision D139). The preview keeps [AddUserPage.lowPreviewMin] at
  /// the least, and a panel given less than it holds scrolls from its foot (see
  /// [_panel]).
  ///
  /// The size of the camera's frame has no say in any of it. The stack this replaces
  /// was an `IntrinsicHeight` in a scroll view, as tall as the larger of what the
  /// preview and the panel asked for by their shares, and what the preview asked for
  /// was the height of the camera's frame in the camera's own pixels (the [SizedBox]
  /// of [_viewfinder]). The emulators' cameras send a small frame, so the panel and
  /// the window decided, and that is the layout that was checked. A phone's camera
  /// held upright sends a frame 720 high, which made the stack about 1131 high and
  /// put the shutter under the fold (2026-11-28); a still taken with it did the same.
  Widget _cameraBody(bool isTablet) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Column(
          children: [
            Expanded(child: _preview(isTablet)),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: height >= AddUserPage.lowHeight
                    ? height * AddUserPage.panelShare
                    : 0,
                maxHeight: (height - AddUserPage.lowPreviewMin).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: _panel(isTablet),
            ),
          ],
        );
      },
    );
  }

  /// The live video or the photograph, with what is said over it.
  ///
  /// No clip, no AspectRatio, no BoxFit.cover. The frame that gets enrolled is the
  /// whole sensor frame whatever the preview shows, so a tidier crop would hide the
  /// second person the server then refuses with 422.
  Widget _preview(bool isTablet) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _viewfinder(),
        if (_shotOverlay(isTablet) case final overlay?)
          overlay
        else if (_shot == null)
          Positioned(
            left: AppSpace.lg,
            right: AppSpace.lg,
            bottom: AppSpace.lg,
            child: _readyStrip(isTablet),
          ),
      ],
    );
  }

  /// Live video, or the photograph that replaced it.
  ///
  /// The still is drawn `contain`, for the same reason the preview is not
  /// cropped: this is the frame the server is judging, and a crop that tidied
  /// it up would hide the second face that comes back as a 422.
  ///
  /// It is not mirrored, and the front preview above it was. That flip is worth
  /// living with -- the still has to be the picture that was actually sent, not
  /// a friendlier version of it, or an operator comparing it against the person
  /// in front of them is comparing it against something else.
  Widget _viewfinder() {
    final shot = _shot;
    if (shot != null) {
      return ColoredBox(
        color: AppColors.ink,
        child: Center(child: shot.build()),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: AppColors.ink);
    }
    // `contain`, not `cover`, and not the bare CameraPreview this replaces.
    //
    // Bare, it inherited the tight constraints of the expanded Stack above, and
    // a tight box defeats the AspectRatio that CameraPreview wraps itself in --
    // so the sensor frame was stretched to whatever shape the viewfinder slot
    // happened to be. The two check-in screens had the same fault and it made
    // faces up to 47% too tall.
    //
    // But this screen must not crop either, for the reason the doc comment
    // above gives: the operator has to see the whole frame the server is about
    // to judge, including the colleague standing behind the subject who is
    // going to turn this into a 422. `contain` is what satisfies both -- every
    // pixel of the frame, in its true proportions, letterboxed into the slot.
    final rotated = rotatedPreviewSize(controller);
    return ColoredBox(
      color: AppColors.ink,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.center,
        child: SizedBox(
          width: rotated.width,
          height: rotated.height,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  /// What is happening to the photograph, said over the photograph.
  ///
  /// Null while the preview is live -- [_readyStrip] has that job -- and null
  /// again once an attempt has failed, because the panel below is already
  /// carrying the reason and the retake button, and the operator needs to see
  /// the picture that was refused.
  Widget? _shotOverlay(bool isTablet) {
    if (_isSending) {
      return _scrim(
        isTablet,
        icon: null,
        title: 'Đã chụp xong',
        // The sentence the whole change exists for. An operator who is not told
        // this holds the tablet up to somebody's face for the entire enrolment,
        // because until now nothing on the screen said the photograph had been
        // taken.
        detail: 'Đang gửi lên máy chủ. Bạn có thể hạ điện thoại xuống.',
      );
    }
    if (_statusKind == _EnrolStatus.done && _status.isNotEmpty) {
      return _scrim(
        isTablet,
        icon: Icons.check_circle,
        title: 'Đã đăng ký',
        detail: _status,
        tone: AppColors.success,
      );
    }
    return null;
  }

  Widget _scrim(
    bool isTablet, {
    required IconData? icon,
    required String title,
    required String detail,
    Color tone = Colors.white,
  }) {
    return IgnorePointer(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.55),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 48, color: tone)
                else
                  SizedBox(
                    height: 40,
                    width: 40,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: tone,
                    ),
                  ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppText.scaled(
                    AppText.headingSm,
                    isTablet,
                  ).copyWith(color: tone),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: AppText.scaled(
                    AppText.prose,
                    isTablet,
                  ).copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The white sheet under the preview: who is being enrolled, the advice, the
  /// controls, and what became of the last attempt.
  ///
  /// It is laid out at whatever height [_cameraBody] gives it. Given more than it
  /// holds, its content stands at the top and the sheet is white below it, as in the
  /// stack this screen always had. Given less (a window too low for it), the content
  /// scrolls inside the sheet's padding, from the foot: the controls and the line
  /// under them stay in sight, and what goes over the top edge is the name and the
  /// advice, which a drag brings back.
  Widget _panel(bool isTablet) {
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: AppBreakpoint.maxContentWidth,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _identity(isTablet),
          // Framing advice is for somebody still framing. Once the
          // photograph is taken it is one more thing to read while
          // waiting, and it describes a camera that is no longer on.
          if (_shot == null) ...[
            const SizedBox(height: AppSpace.md),
            _guidance(isTablet),
          ],
          const SizedBox(height: AppSpace.lg),
          _controls(),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            _statusLine(isTablet),
          ],
        ],
      ),
    );

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            gutter,
            AppSpace.lg,
            gutter,
            AppSpace.md,
          ),
          // The least height is the room the panel was given less its padding:
          // the content stands at the top of it. A reversed scroll view starts
          // at its foot when the content is taller than the room.
          child: LayoutBuilder(
            builder: (context, room) => SingleChildScrollView(
              reverse: true,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: room.minHeight),
                child: Align(alignment: Alignment.topCenter, child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Severity comes from [_statusKind], never from the message text: a screen
  /// that read a marker back out of the string to pick its colour would show
  /// the wrong one the first time a message was reworded, and the server writes
  /// half of these messages.
  Widget _statusLine(bool isTablet) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(_statusKind.icon, size: 18, color: _statusKind.tone.fg),
        const SizedBox(width: AppSpace.sm),
        Flexible(
          child: Text(
            _status,
            textAlign: TextAlign.center,
            // Muted, not toned: the icon carries the severity, and a whole
            // sentence in red is harder to read than a black one beside a
            // red mark.
            style: AppText.scaled(
              AppText.body.copyWith(color: AppColors.inkMuted),
              isTablet,
            ),
          ),
        ),
      ],
    );
  }

  Widget _identity(bool isTablet) {
    return Row(
      children: [
        AzAvatar(
          employeeId: widget.employee.id,
          name: widget.employee.displayName,
          // The face on record right now -- the one this enrolment replaces.
          // Null means the caller never asked for it, so do not go looking.
          hasPhoto: widget.employee.faceEnrolled ?? false,
          size: isTablet ? 56 : 48,
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Shown, never typed. An editable name here is how v1 enrolled a
              // face against the wrong person.
              Text(
                widget.employee.displayName,
                style: AppText.scaled(AppText.headingSm, isTablet),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpace.xs),
              // Payroll's reference, not the id the POST carries. Three v1
              // accounts share the code 001, so the two must stay distinct.
              AzChip(label: 'Mã: ${widget.employee.employeeCode}'),
            ],
          ),
        ),
      ],
    );
  }

  /// What the camera can see, said on the preview where the operator is looking.
  ///
  /// The panel below already carries a written rule, but nobody reads a rule
  /// while pointing a tablet at somebody's face. This is the same information as
  /// a live verdict, and it turns green only when pressing the shutter will
  /// actually work -- which is the whole point: a disabled button with no
  /// explanation is worse than the wasted photograph it prevents.
  Widget _readyStrip(bool isTablet) {
    final stage = _stage;
    // Pure white and near-black: this sits on live video, where any palette ink
    // can land on a matching pixel and disappear. The one exception is the
    // ready state, which has to be unmistakable at a glance and gets the
    // system's success green.
    final accent = stage.isReady ? AppColors.success : Colors.white;

    return IgnorePointer(
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: stage.isReady
                  ? AppColors.success
                  : Colors.white.withValues(alpha: 0.20),
              width: stage.isReady ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(stage.icon, size: 20, color: accent),
              const SizedBox(width: AppSpace.sm),
              Flexible(
                child: Text(
                  stage.text,
                  style: AppText.scaled(
                    AppText.prose,
                    isTablet,
                  ).copyWith(color: accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Said before the shutter rather than only in the 422 that comes back after
  /// it: the server's framing rule used to arrive one wasted photo too late.
  Widget _guidance(bool isTablet) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.center_focus_strong_outlined,
          size: 18,
          color: AppColors.inkFaint,
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
            'Đưa khuôn mặt vào giữa khung hình, đủ sáng và chỉ một người.',
            style: AppText.scaled(AppText.meta, isTablet),
          ),
        ),
      ],
    );
  }

  /// A shutter and a gallery pick while there is something to photograph; a way
  /// forward and a way back once there is not.
  ///
  /// The swap is deliberate. Leaving a greyed shutter under a photograph that
  /// has already been taken is what a spinning preview was in miniature: a
  /// control for an action that is no longer the one in front of the operator.
  Widget _controls() {
    return _shot == null ? _liveControls() : _shotControls();
  }

  Widget _liveControls() {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            // Stays live during an upload on purpose: it is the documented way
            // out, and the mounted guards in _enrol absorb the response that
            // arrives after the route is gone.
            child: AzButton.secondary(
              label: widget.leaveLabel ?? 'Huỷ',
              expand: false,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        _shutter(),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: AzCircleButton(
              icon: Icons.photo_library_outlined,
              tooltip: 'Chọn ảnh từ thư viện',
              background: AppColors.subtle,
              foreground: _isSending ? AppColors.inkDisabled : AppColors.ink,
              size: 56,
              onPressed: _isSending ? null : _pickFromGallery,
            ),
          ),
        ),
      ],
    );
  }

  Widget _shotControls() {
    // Disabled on success as well as while sending: the screen closes itself a
    // moment later, and a retake that reopened the camera in that gap would
    // leave a live camera behind on a route that is already popping.
    final settled = !_isSending && _statusKind != _EnrolStatus.done;

    return Row(
      children: [
        Expanded(
          child: AzButton.secondary(
            label: widget.leaveLabel ?? 'Huỷ',
            onPressed: () => Navigator.pop(context),
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: AzButton(
            label: 'Chụp lại',
            icon: Icons.refresh,
            onPressed: settled ? _retake : null,
          ),
        ),
      ],
    );
  }

  Widget _shutter() {
    // Greyed until the preview says the frame is worth enrolling. The strip over
    // the video says why, so this is never a dead button with no explanation.
    final armed = _canEnrol;
    return Tooltip(
      message: armed ? 'Chụp và đăng ký' : _stage.text,
      child: Material(
        color: armed ? AppColors.action : AppColors.subtle,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Left tappable while sending -- _captureAndSend already returns early
          // on re-entry, so the spinner is the whole of the busy state.
          onTap: _captureAndSend,
          child: SizedBox(
            height: _shutterSize,
            width: _shutterSize,
            child: Center(
              child: _isSending
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.onAction,
                      ),
                    )
                  : Icon(
                      Icons.camera_alt_outlined,
                      size: 28,
                      color: armed ? AppColors.onAction : AppColors.inkDisabled,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The photograph on screen, from whichever of the two sources produced it.
///
/// Both cases exist because both are enrolled: the camera path holds the JPEG
/// it is uploading, and the gallery path holds a file the picker has already
/// written. Keeping the bytes rather than re-reading them is what makes the
/// still and the upload provably the same picture.
class _Shot {
  const _Shot.bytes(Uint8List this.jpeg) : path = null;
  const _Shot.file(String this.path) : jpeg = null;

  final Uint8List? jpeg;
  final String? path;

  Widget build() {
    final bytes = jpeg;
    if (bytes != null) {
      // gaplessPlayback so the still does not blink white while the decode
      // runs; there is nothing behind it but the letterbox.
      return Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
    }
    return Image.file(File(path!), fit: BoxFit.contain);
  }
}

/// What the live preview is showing, and therefore whether the shutter is armed.
///
/// The whole point of the type is the wording: an operator who is told only
/// "cannot enrol" takes the same bad photograph again. Each of these says which
/// thing to change, and only one of them lets the shutter fire.
enum _ReadyStage {
  starting('Đang khởi động camera ...', Icons.hourglass_empty_outlined),
  searching('Đưa khuôn mặt vào giữa khung hình', Icons.center_focus_weak),
  tooFar('Đưa mặt lại gần camera hơn', Icons.zoom_in),
  tooClose('Đưa mặt ra xa hơn một chút', Icons.zoom_out),
  turned('Nhìn thẳng vào camera', Icons.face_retouching_off),
  crowded('Chỉ để một người trong khung hình', Icons.groups_outlined),
  ready('Đã sẵn sàng đăng ký', Icons.check_circle_outline);

  const _ReadyStage(this.text, this.icon);

  final String text;
  final IconData icon;

  bool get isReady => this == _ReadyStage.ready;
}

/// How far the current enrolment attempt got, kept beside the message rather
/// than encoded into it, so the icon and the colour come from the design system
/// and the Vietnamese text stays plain prose.
enum _EnrolStatus {
  pending,
  done,
  failed;

  AzTone get tone => switch (this) {
    _EnrolStatus.pending => AzTone.neutral,
    _EnrolStatus.done => AzTone.success,
    _EnrolStatus.failed => AzTone.danger,
  };

  IconData get icon => switch (this) {
    _EnrolStatus.pending => Icons.hourglass_empty_outlined,
    _EnrolStatus.done => Icons.check_circle_outline,
    _EnrolStatus.failed => Icons.error_outline,
  };
}
