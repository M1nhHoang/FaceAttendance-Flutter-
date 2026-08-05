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
import '../widgets/widgets.dart';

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
class AddUserPage extends StatefulWidget {
  final Employee employee;

  const AddUserPage(this.employee, {super.key});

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

  /// How far off straight the head may be, in degrees. The recogniser aligns on
  /// landmarks and copes with a little, but a three-quarter view enrolled as
  /// somebody's reference face is how they stop being recognised head-on.
  static const double _maxYaw = 16;
  static const double _maxRoll = 12;

  static const int _detectionIntervalMs = 300;

  CameraController? _controller;
  String _status = '';
  _EnrolStatus _statusKind = _EnrolStatus.pending;
  bool _isSending = false;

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
  int _sensorOrientation = 0;

  bool _isDetecting = false;
  bool _streaming = false;
  DateTime _lastDetectionAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _canEnrol => _stage == _ReadyStage.ready && !_isSending;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _sensorOrientation = frontCamera.sensorOrientation;
      _controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        // The stream is what the readiness check reads, and ML Kit wants these
        // formats. Left to the platform default it is whatever the plugin picks.
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );
      await _controller!.initialize();
      if (!mounted) return;
      setState(() => _stage = _ReadyStage.searching);
      await _controller!.startImageStream(_onFrame);
      _streaming = true;
    } catch (e) {
      if (mounted) {
        setState(
          () => _setStatus(_EnrolStatus.failed, 'Lỗi khởi tạo camera: $e'),
        );
      }
    }
  }

  /// Judge the live frame: one face, close enough, looking straight ahead.
  Future<void> _onFrame(CameraImage image) async {
    if (_isDetecting || _isSending || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastDetectionAt).inMilliseconds < _detectionIntervalMs) {
      return;
    }
    _lastDetectionAt = now;
    _isDetecting = true;

    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final faces = await _detector.processImage(input);
      if (!mounted) return;

      final rotated = _sensorOrientation == 90 || _sensorOrientation == 270;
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
    if (frameWidth > 0 &&
        face.boundingBox.width < frameWidth * _minFaceWidthFraction) {
      return _ReadyStage.tooFar;
    }

    // Null on a detector build that does not report the angle; absent evidence
    // is not evidence of a turned head, so it passes.
    final yaw = face.headEulerAngleY?.abs() ?? 0;
    final roll = face.headEulerAngleZ?.abs() ?? 0;
    if (yaw > _maxYaw || roll > _maxRoll) return _ReadyStage.turned;

    return _ReadyStage.ready;
  }

  InputImage? _toInputImage(CameraImage image) {
    final buffer = WriteBuffer();
    for (final plane in image.planes) {
      buffer.putUint8List(plane.bytes);
    }
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    final rotation =
        InputImageRotationValue.fromRawValue(_sensorOrientation);
    if (format == null || rotation == null) return null;

    return InputImage.fromBytes(
      bytes: buffer.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.isNotEmpty
            ? image.planes.first.bytesPerRow
            : image.width,
      ),
    );
  }

  /// Message and severity move together: a message left beside the previous
  /// run's tone would show a green tick over a failure.
  void _setStatus(_EnrolStatus kind, String message) {
    _statusKind = kind;
    _status = message;
  }

  @override
  void dispose() {
    // Stop the stream before disposing the controller: disposing one that is
    // still streaming throws on Android.
    if (_streaming) {
      try {
        _controller?.stopImageStream();
      } catch (_) {}
    }
    _controller?.dispose();
    _detector.close();
    super.dispose();
  }

  /// One frame, from the live preview or from the gallery.
  Future<void> _enrol({String? filePath, Uint8List? bytes}) async {
    setState(() {
      _isSending = true;
      _setStatus(_EnrolStatus.pending, 'Đang đăng ký ...');
    });

    try {
      final result = await Api.employees.enrolFace(
        widget.employee.id,
        filePath: filePath,
        bytes: bytes,
      );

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
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _setStatus(
          _EnrolStatus.failed,
          switch (error) {
            // 409: the frame is fine and retaking it will not help. This face
            // already belongs to somebody on the roster, and the server names
            // them in the message so HR can go and look rather than guess.
            final e when e.isConflict =>
              'Khuôn mặt này đã được đăng ký cho người khác — ${e.message}. '
                  'Hãy kiểm tra lại danh sách nhân viên trước khi đăng ký.',
            // 422 is the framing one: no face, or more than one.
            final e when e.isUnprocessable =>
              '${e.message}. Chỉ để một người trong khung hình.',
            _ => error.message,
          },
        );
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
    if (_isSending) return;
    final frame = _readyFrame;
    if (frame == null || !_stage.isReady) {
      setState(
        () => _setStatus(_EnrolStatus.failed, _stage.text),
      );
      return;
    }

    setState(() {
      _isSending = true;
      _setStatus(_EnrolStatus.pending, 'Đang đăng ký ...');
    });

    final jpeg = await encodePreviewFrame(
      frame,
      rotation: _sensorOrientation,
      // Higher than a check frame: this one becomes the reference every future
      // comparison is made against, and it is encoded exactly once.
      quality: 95,
    );
    if (!mounted) return;
    if (jpeg == null) {
      setState(() {
        _isSending = false;
        _setStatus(_EnrolStatus.failed, 'Không đọc được khung hình. Thử lại.');
      });
      return;
    }
    await _enrol(bytes: jpeg);
  }

  Future<void> _pickFromGallery() async {
    if (_isSending) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    // Not gated on the live readiness check -- there is no live frame to judge.
    // The server still refuses a picture with no face or with two.
    if (picked != null) await _enrol(filePath: picked.path);
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final ready = _controller?.value.isInitialized ?? false;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _overlayStyle,
      child: Scaffold(
        // CameraPreview keeps the sensor's aspect ratio, so something has to
        // fill the letterbox around it.
        backgroundColor: AppColors.ink,
        body: ready ? _cameraBody(isTablet) : _initialising(),
      ),
    );
  }

  /// Camera-init failure also lands here, permanently: `_initCamera` writes its
  /// error into `_status`, which only the ready branch renders, so a denied
  /// permission spins for ever. Left as found -- surfacing it is a fix, not a
  /// restyle, and it needs the owner's call.
  Widget _initialising() {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.onAction),
    );
  }

  Widget _cameraBody(bool isTablet) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              // Flexible, not Expanded. A tight fit under IntrinsicHeight inside
              // a scroll view asserts at layout time; the flex numbers are the
              // only part of this stack that is safe to tune.
              child: Column(
                children: [
                  Flexible(
                    flex: 7,
                    // No clip, no AspectRatio, no BoxFit.cover. The frame that
                    // gets enrolled is the whole sensor frame whatever the
                    // preview shows, so a tidier crop would hide the second
                    // person the server then refuses with 422.
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CameraPreview(_controller!),
                        Positioned(
                          left: AppSpace.lg,
                          right: AppSpace.lg,
                          bottom: AppSpace.lg,
                          child: _readyStrip(isTablet),
                        ),
                      ],
                    ),
                  ),
                  Flexible(flex: 4, child: _panel(isTablet)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _panel(bool isTablet) {
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;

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
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppBreakpoint.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _identity(isTablet),
                  const SizedBox(height: AppSpace.md),
                  _guidance(isTablet),
                  const SizedBox(height: AppSpace.lg),
                  _controls(),
                  if (_status.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.md),
                    _statusLine(isTablet),
                  ],
                ],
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
                  style: AppText.scaled(AppText.prose, isTablet)
                      .copyWith(color: accent),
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

  Widget _controls() {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            // Stays live during an upload on purpose: it is the documented way
            // out, and the mounted guards in _enrol absorb the response that
            // arrives after the route is gone.
            child: AzButton.secondary(
              label: 'Huỷ',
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
                      color: armed
                          ? AppColors.onAction
                          : AppColors.inkDisabled,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the live preview is showing, and therefore whether the shutter is armed.
///
/// The whole point of the type is the wording: an operator who is told only
/// "cannot enrol" takes the same bad photograph again. Each of these says which
/// thing to change, and only one of them lets the shutter fire.
enum _ReadyStage {
  starting('Đang khởi động camera ...', Icons.hourglass_empty_outlined),
  searching(
    'Đưa khuôn mặt vào giữa khung hình',
    Icons.center_focus_weak,
  ),
  tooFar('Đưa mặt lại gần camera hơn', Icons.zoom_in),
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
