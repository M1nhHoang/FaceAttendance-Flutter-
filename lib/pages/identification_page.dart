import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api/api.dart';
import '../widgets/widgets.dart';

final FlutterTts flutterTts = FlutterTts();

List<CameraDescription>? cameras;

final RouteObserver<ModalRoute> routeObserver = RouteObserver<ModalRoute>();

/// The two colours this screen is allowed to invent.
///
/// Everything here is drawn on live video, and a frame can be any colour at
/// all: `AppColors.ink` on a night shot and `AppColors.surface` on a window are
/// both invisible. Pure white and pure black are the only values that hold
/// contrast against an arbitrary sensor frame, which is the camera-overlay
/// exception the design system documents. Type, radii and every status colour
/// still come from the tokens — only these alphas are literal, and they are
/// confined to this one place so nobody has to guess whether the next
/// `Colors.black38` was deliberate.
abstract final class _CameraInk {
  static const Color on = Colors.white;
  static final Color onFaint = Colors.white.withValues(alpha: 0.78);
  static final Color hairline = Colors.white.withValues(alpha: 0.20);

  /// The pill behind the hint text and the back button.
  static final Color chip = Colors.black.withValues(alpha: 0.48);

  /// The result card.
  static final Color card = Colors.black.withValues(alpha: 0.58);

  /// Darkens the top and bottom bands only, so the middle of the frame — where
  /// the face has to be — stays as bright as the sensor gave it.
  static final LinearGradient scrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.black.withValues(alpha: 0.55),
      Colors.transparent,
      Colors.transparent,
      Colors.black.withValues(alpha: 0.72),
    ],
    stops: const [0.0, 0.18, 0.52, 1.0],
  );
}

/// What the screen is waiting on between the auto-capture and the result.
enum _Capture { locating, sending }

/// Which of the three things the server can say came back. Drives the accent on
/// the result card; the wording itself is composed from [CheckOutcome].
enum _ResultKind { recorded, duplicate, failed }

/// One line of the result card: the wording, and the marker in front of it.
///
/// The marker used to be an emoji at the head of the string. As a widget it can
/// take a colour from the palette, which the emoji glyph could not — the
/// platform font drew it in whatever hue it shipped with, on top of live video.
class _ResultLine {
  const _ResultLine(this.text, {required this.icon, this.tone});

  final String text;
  final IconData icon;

  /// Null on a line that reports detail rather than a verdict — the address —
  /// which then takes the card's own muted ink instead of a status colour.
  final AzTone? tone;

  Color get color => tone?.fg ?? _CameraInk.onFaint;
}

/// The employee's own camera. Submits one frame as a check.
///
/// There is no direction parameter any more, so this page no longer takes a
/// `title` saying which half of a pair it is: v1 sent the literal 'check_in' or
/// 'check_out' in a field named `user_id` and the server switched on it. A check
/// is now just a check.
class IdentificationPage extends StatefulWidget {
  const IdentificationPage({super.key});

  @override
  State<IdentificationPage> createState() => _IdentificationPageState();
}

class _IdentificationPageState extends State<IdentificationPage>
    with WidgetsBindingObserver, RouteAware {
  /// The thumbnail edge in the result card, and the width the captured JPEG is
  /// decoded to — a full ResolutionPreset.medium frame held at full size while
  /// the stream is still running is a real spike on a low-end handset.
  static const double _thumbSize = 60;

  CameraController? _cameraController;
  bool _isCameraDisposed = true;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  bool _isSending = false;
  XFile? _lastImage;
  bool _isCameraStreamActive = false;
  int _frameSkipCounter = 0;
  bool _showOverlay = false;
  bool _hasFaceDetected = false;
  static const int _frameSkipLimit = 3;
  Timer? _locationTimer;
  static const int _detectionIntervalMs = 1000;
  DateTime _lastDetectionTime = DateTime.now().subtract(
    const Duration(milliseconds: _detectionIntervalMs),
  );

  /// True only once the camera has actually failed. Separating this from "not
  /// ready yet" is what lets the fallback below be legible: the same four
  /// states used to share one near-invisible line of text, so making it
  /// readable without this flag would flash a hard error on every entry for the
  /// second before `initialize()` returns.
  bool _cameraFailed = false;

  _Capture? _capture;

  /// The result card's content, one line per element. Kept as parts rather than
  /// a single composed string so each line can be styled, and derived from the
  /// [CheckOutcome] fields rather than parsed back out of the message. The
  /// Vietnamese wording is what this screen has always shown, word for word;
  /// only the leading emoji is gone, and [_ResultLine.icon] says what it said.
  List<_ResultLine> _resultLines = const [];
  _ResultKind? _resultKind;

  Position? _initialPosition;
  String? _initialAddress;
  List<Face> _facesDetected = [];

  /// The server has answered "cannot use this frame" at least once for the
  /// person currently in front of the camera. Drives the hint escalation; reset
  /// when they leave the frame or are finally recognised.
  bool _unrecognised = false;

  /// When the current unbroken run of face-in-frame began, so the hint can
  /// escalate on how long recognition has been failing rather than on how many
  /// times it has.
  DateTime? _faceSinceAt;
  DateTime? _lastFaceAt;

  static const Duration _repositionAfter = Duration(seconds: 3);
  static const Duration _notEnrolledAfter = Duration(seconds: 6);
  static const Duration _faceLostAfter = Duration(milliseconds: 1500);

  Duration get _unrecognisedFor {
    final since = _faceSinceAt;
    if (since == null) return Duration.zero;
    return DateTime.now().difference(since);
  }

  /// Stop uploading once the screen has concluded the face is not enrolled.
  ///
  /// Every frame costs the server a full detect-and-embed, and this screen was
  /// posting one a second for as long as somebody stood in front of it -- so a
  /// person whose face is not enrolled generated an unbounded stream of 422s
  /// that could never turn into anything. Nothing about the answer changes by
  /// asking again, so it stops asking and waits for a different person: the
  /// clock resets when the frame has been empty for [_faceLostAfter].
  bool get _givenUp => _unrecognised && _unrecognisedFor >= _notEnrolledAfter;

  bool get _showResult => _showOverlay && _resultLines.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLocationOnce();
    _requestPermissions().then((_) => _initializeCamera());

    _locationTimer = Timer.periodic(const Duration(minutes: 10), (timer) {
      _initLocationOnce();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);

    // Stop the stream before disposing the controller: disposing mid-stream
    // throws on Android.
    _stopCameraStream();
    _cameraController?.dispose();
    _cameraController = null;
    _isCameraDisposed = true;

    _faceDetector.close();
    _locationTimer?.cancel();
    flutterTts.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    try {
      if (state == AppLifecycleState.inactive ||
          state == AppLifecycleState.paused) {
        _stopCameraStream();
        try {
          _cameraController?.pausePreview();
        } catch (_) {}
      } else if (state == AppLifecycleState.resumed) {
        try {
          _cameraController?.resumePreview();
        } catch (_) {}
        if (!_isCameraStreamActive) {
          _startCameraStream();
        }
      }
    } catch (e) {
      if (kDebugMode) print("Lifecycle camera error: $e");
    }
  }

  Future<void> _requestPermissions() async {
    var cameraStatus = await Permission.camera.request();
    var locationStatus = await Permission.locationWhenInUse.request();
    var storageStatus = await Permission.storage.request();
    if (kDebugMode) {
      print("Camera permission: $cameraStatus");
      print("Location permission: $locationStatus");
      print("Storage permission: $storageStatus");
    }
  }

  Future<void> _initializeCamera() async {
    if (await Permission.camera.status.isDenied) {
      if (!mounted) return;
      setState(() => _cameraFailed = true);
      return;
    }

    try {
      cameras = await availableCameras();

      if (cameras?.isEmpty ?? true) {
        if (!mounted) return;
        setState(() => _cameraFailed = true);
        return;
      }

      final camera = cameras!.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras!.first,
      );

      if (_cameraController != null) {
        try {
          await _cameraController!.dispose();
        } catch (_) {}
        _cameraController = null;
      }

      _cameraController = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );

      await _cameraController!.initialize();
      _isCameraDisposed = false;

      if (!mounted) return;
      // Not a no-op: this is what swaps the "starting" state for the preview.
      setState(() => _cameraFailed = false);

      _startCameraStream();
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _cameraFailed = true);
      if (kDebugMode) {
        print("CameraException initializing camera: ${e.description}");
      }
      _isCameraDisposed = true;
    } catch (e) {
      if (!mounted) return;
      setState(() => _cameraFailed = true);
      if (kDebugMode) {
        print("Error initializing camera: $e");
      }
      _isCameraDisposed = true;
    }
  }

  void _startCameraStream() {
    if (!mounted) return;
    if (_cameraController == null) return;
    if (!_cameraController!.value.isInitialized) {
      if (kDebugMode) print("Cannot start stream: Camera not initialized");
      return;
    }
    if (_isCameraStreamActive) {
      if (kDebugMode) print("Cannot start stream: Stream already active");
      return;
    }

    try {
      _cameraController!.startImageStream(_processCameraImage);
      _isCameraStreamActive = true;

      if (mounted) {
        setState(() {});
      }

      if (kDebugMode) print("Camera stream started");
    } catch (e) {
      _isCameraStreamActive = false;
      if (mounted) {
        setState(() {});
      }
      if (kDebugMode) print("Error starting stream: $e");
    }
  }

  void _stopCameraStream() {
    if (_cameraController == null) return;

    try {
      if (_cameraController!.value.isStreamingImages) {
        // stopImageStream throws if the controller is already disposed.
        _cameraController!.stopImageStream();
      }
    } catch (e) {
      if (kDebugMode) print("Error stopping stream: $e");
    } finally {
      _isCameraStreamActive = false;
      if (kDebugMode) print("Camera stream stopped");
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (!_isCameraStreamActive) return;
    if (_isSending) return;

    // Detection runs on at most one frame in three, and at most once a second:
    // ML Kit in accurate mode does not keep up with the stream, and a backlog
    // of frames is a backlog of memory.
    _frameSkipCounter++;
    if (_frameSkipCounter < _frameSkipLimit) {
      return;
    }
    _frameSkipCounter = 0;

    final now = DateTime.now();
    if (now.difference(_lastDetectionTime) <
        const Duration(milliseconds: _detectionIntervalMs)) {
      return;
    }
    _lastDetectionTime = now;

    try {
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      final Size imageSize = Size(
        image.width.toDouble(),
        image.height.toDouble(),
      );

      final camera = _cameraController!.description;
      final sensorOrientation = camera.sensorOrientation;
      final imageRotation =
          InputImageRotationValue.fromRawValue(sensorOrientation) ??
          InputImageRotation.rotation0deg;

      final inputImageFormat =
          InputImageFormatValue.fromRawValue(image.format.raw) ??
          InputImageFormat.nv21;

      final imageMetadata = InputImageMetadata(
        size: imageSize,
        rotation: imageRotation,
        format: inputImageFormat,
        bytesPerRow: image.planes.isNotEmpty
            ? image.planes.first.bytesPerRow
            : image.width,
      );

      final inputImage = InputImage.fromBytes(
        bytes: bytes,
        metadata: imageMetadata,
      );

      final faces = await _faceDetector.processImage(inputImage);

      final now = DateTime.now();

      if (faces.isEmpty) {
        if (!mounted) return;
        final lost = _lastFaceAt;
        setState(() {
          _hasFaceDetected = false;
          _facesDetected = [];
          // Only once they have really gone. Detection drops frames on a blink
          // or a head turn, and restarting the clock on each of those would
          // mean the guidance never reached its later steps.
          if (lost != null && now.difference(lost) > _faceLostAfter) {
            _faceSinceAt = null;
            _unrecognised = false;
          }
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _facesDetected = faces;
        _hasFaceDetected = true;
        _lastFaceAt = now;
        _faceSinceAt ??= now;
      });

      // The face is there but the answer is already known. Keep the preview and
      // the brackets running -- they are what tells the person the screen is
      // still awake -- but stop paying for a round trip that cannot change.
      if (_givenUp) return;

      _isSending = true;
      await _takePictureAndSend();
    } catch (e, st) {
      if (kDebugMode) {
        print("Error in _processCameraImage: $e\n$st");
      }
      if (!mounted) return;
      setState(() {
        _hasFaceDetected = false;
      });
    } finally {
      _isSending = false;
    }
  }

  Future<void> _initLocationOnce() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw Exception("User did not grant location permission.");
        }
      }

      Future<Position> getPositionWithRetry({int retries = 3}) async {
        for (int i = 0; i < retries; i++) {
          try {
            Position? pos = await Geolocator.getLastKnownPosition();
            if (pos != null) return pos;

            pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 5),
              ),
            );
            return pos;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 500));
        }
        throw Exception("Failed to get location $retries times.");
      }

      Position position = await getPositionWithRetry();

      if (!mounted) return;
      setState(() {
        _initialPosition = position;
      });

      // Reverse geocoding is not awaited: the coordinates are what the check
      // needs, and the street name is only ever read back to the user.
      Future<void> fetchAddress(Position pos) async {
        try {
          List<Placemark> placemarks = await placemarkFromCoordinates(
            pos.latitude,
            pos.longitude,
          );
          String address = "";
          if (placemarks.isNotEmpty) {
            final place = placemarks.first;
            address = [
              place.street,
              place.subLocality,
              place.locality,
              place.administrativeArea,
              place.country,
            ].where((e) => e != null && e.isNotEmpty).join(', ');
          }
          if (!mounted) return;
          setState(() {
            _initialAddress = address;
          });
          if (kDebugMode) print("Location: $address");
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _initialAddress = "Unknown";
          });
        }
      }

      fetchAddress(position);
    } catch (e) {
      if (kDebugMode) print("Failed to get location: $e");
      if (!mounted) return;
      setState(() {
        _initialPosition = null;
        _initialAddress = "Unknown";
      });
    }
  }

  /// Capture one frame and submit it as a check.
  ///
  /// No direction, no user name, no client-supplied timestamp: the server records
  /// the instant itself, from the database clock, so a handset with a drifting
  /// clock cannot file a check under the wrong business day.
  Future<void> _takePictureAndSend() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      if (!mounted) return;
      setState(() {});
      return;
    }

    try {
      final file = await _cameraController!.takePicture();

      // Location is attached when it is known and simply left out when it is
      // not. v1 refused to send at all without a fix, which meant an employee
      // with GPS switched off could not check in; the schema takes both
      // coordinates or neither, so absent is a valid answer.
      if (_initialPosition == null) {
        // Three attempts at five seconds each: up to ~16.5s in which the screen
        // used to look like a frozen preview. Say what it is waiting for.
        _setCapture(_Capture.locating);
        await _initLocationOnce();
      }

      _setCapture(_Capture.sending);

      final outcome = await Api.attendance.mobileCheck(
        filePath: file.path,
        latitude: _initialPosition?.latitude,
        longitude: _initialPosition?.longitude,
      );

      if (!mounted) return;

      if (outcome.recorded) {
        final time = outcome.loggedAt == null
            ? ''
            : DateFormat('HH:mm:ss').format(outcome.loggedAt!);
        final where = _initialAddress ?? 'Không rõ vị trí';

        setState(() {
          // Recognised, so the run of misses is over.
          _unrecognised = false;
          _lastImage = file;
          _resultKind = _ResultKind.recorded;
          _resultLines = [
            _ResultLine(
              'Đã chấm công $time',
              icon: Icons.check_circle_outline,
              tone: AzTone.success,
            ),
            // The whole line goes away when the server did not score the match.
            if (outcome.confidence != null)
              _ResultLine(
                // The server already sends a percentage; see the note in
                // logs_page.dart on the same field.
                'Độ khớp: ${outcome.confidence!.toStringAsFixed(1)}%',
                icon: Icons.verified_outlined,
                tone: AzTone.success,
              ),
            _ResultLine(where, icon: Icons.place_outlined),
          ];
          _showOverlay = true;
        });

        await _sayHello(Session.instance.employee?.displayName ?? 'bạn');
        if (!mounted) return;
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) Navigator.pop(context, true);
        });
        return;
      }

      // Recorded == false is not a failure: the database absorbed a second check
      // inside the debounce window. Saying so is reassurance, not an error.
      setState(() {
        _unrecognised = false;
        _lastImage = file;
        _resultKind = _ResultKind.duplicate;
        _resultLines = [
          _ResultLine(
            outcome.reason ?? 'Vừa chấm công xong',
            icon: Icons.info_outline,
            tone: AzTone.info,
          ),
        ];
        _showOverlay = true;
      });
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) Navigator.pop(context, true);
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      if (error.isForbidden) {
        // The signed-in identity is authoritative and the face has to agree with
        // it. v1 compared the recognised name against a client-supplied string.
        showDialog(
          context: context,
          // Barrier-dismissible, as it has always been. Tapping outside skips
          // the double pop and leaves the user on a live camera that will 403
          // again -- changing that is a decision about behaviour, not styling.
          builder: (_) => AlertDialog(
            icon: const Icon(
              Icons.person_off_outlined,
              color: AppColors.danger,
            ),
            title: const Text('Không khớp'),
            content: const Text(
              'Khuôn mặt không khớp với tài khoản đang đăng nhập.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context, false);
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }

      // 422 means the frame could not be used -- no face, or nobody recognised.
      // That is the ordinary state of a camera pointed at somebody who has not
      // lined up yet, and the screen re-captures about once a second, so
      // rendering it as a red error card made the whole screen flash red for as
      // long as recognition kept missing. It now says nothing here and lets the
      // hint strip escalate instead: keep trying, then reposition, then tell
      // them their face is not enrolled.
      if (error.isUnprocessable) {
        _unrecognised = true;
        setState(() {});
        return;
      }

      setState(() {
        _resultKind = _ResultKind.failed;
        _resultLines = [
          _ResultLine(
            error.message,
            icon: Icons.error_outline,
            tone: AzTone.danger,
          ),
        ];
        _showOverlay = true;
      });
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showOverlay = false);
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("PlatformException: ${e.message}");
    } catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("Error sending image: $e");
    } finally {
      _setCapture(null);
    }
  }

  Future<void> _sayHello(String name) async {
    await flutterTts.setLanguage("vi-VN");
    await flutterTts.setPitch(1);
    await flutterTts.setSpeechRate(0.5);
    await flutterTts.speak("Chào $name");
  }

  void _setCapture(_Capture? phase) {
    if (!mounted) return;
    setState(() => _capture = phase);
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);
    final gutter = isTablet ? AppSpace.gutterTablet : AppSpace.gutter;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The app-wide app bar theme asks for dark status-bar glyphs, which would
      // disappear into the preview. app_theme.dart names the camera screens as
      // the exception that sets its own.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.inkStrong,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Do not re-parent, pad or inset anything from here down to
              // CameraPreview. As the first non-positioned child of an expanded
              // Stack it gets tight constraints, so the AspectRatio never
              // applies and the preview is stretch-filled to the SafeArea box --
              // and _FacePainter's scale factors and offsets are calibrated
              // against exactly that stretch.
              Builder(
                key: const ValueKey('preview'),
                builder: (context) {
                  if (!mounted ||
                      _isCameraDisposed ||
                      _cameraController == null ||
                      !_cameraController!.value.isInitialized) {
                    return _cameraFailed
                        ? _cameraUnavailable(isTablet)
                        : _cameraStarting();
                  }
                  final controller = _cameraController!;
                  final previewSize = controller.value.previewSize;
                  final aspectRatio =
                      (previewSize?.height ?? 16) / (previewSize?.width ?? 9);
                  return Visibility(
                    visible: _cameraController != null && !_isCameraDisposed,
                    child: AspectRatio(
                      aspectRatio: aspectRatio,
                      child: CameraPreview(controller),
                    ),
                  );
                },
              ),

              // Every child of this Stack carries a key. The bracket overlay is
              // mounted by a bare `if`, so without keys each face-detect flip
              // shifts the index of its siblings, Flutter matches the wrong
              // elements, and the glow AnimationController and the result
              // card's entry animation are torn down and restarted mid-flight.
              DecoratedBox(
                key: const ValueKey('scrim'),
                decoration: BoxDecoration(gradient: _CameraInk.scrim),
              ),

              if (_hasFaceDetected &&
                  _facesDetected.isNotEmpty &&
                  _cameraController != null &&
                  _cameraController!.value.isInitialized)
                FaceBoundingBox(
                  key: const ValueKey('brackets'),
                  faces: _facesDetected,
                  cameraController: _cameraController!,
                  isFrontCamera:
                      _cameraController!.description.lensDirection ==
                      CameraLensDirection.front,
                ),

              Positioned(
                key: const ValueKey('back'),
                top: AppSpace.sm,
                left: gutter,
                child: AzCircleButton(
                  icon: Icons.arrow_back,
                  tooltip: 'Quay lại',
                  background: _CameraInk.chip,
                  foreground: _CameraInk.on,
                  // The system back gesture has always popped with null and the
                  // caller refetches the day either way, so this does the same.
                  onPressed: () => Navigator.maybePop(context),
                  size: 44,
                ),
              ),

              Positioned(
                key: const ValueKey('hint'),
                left: gutter,
                right: gutter,
                bottom: AppSpace.section,
                child: _hintStrip(isTablet),
              ),

              if (_showResult)
                Positioned(
                  key: const ValueKey('result'),
                  left: gutter,
                  right: gutter,
                  bottom: AppSpace.lg,
                  // This is not an AzPage, so nothing above caps the column for
                  // a tablet; without this the card runs the full width of an
                  // iPad. heightFactor is what keeps it at the bottom: the
                  // Positioned offers the whole Stack height and an unfactored
                  // Center would take all of it, floating the card into the
                  // middle of the frame.
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppBreakpoint.maxContentWidth,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: _doneBadge()),
                          const SizedBox(height: AppSpace.md),
                          _resultCard(context, isTablet),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The second or so before `initialize()` returns. Deliberately not the
  /// failure state: see [_cameraFailed].
  Widget _cameraStarting() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(strokeWidth: 2.5, color: _CameraInk.on),
          SizedBox(height: AppSpace.lg),
          Text('Đang khởi động camera ...', style: AppText.prose),
        ],
      ),
    );
  }

  /// Permission refused, no camera hardware, or a failed initialize. One string
  /// has always covered all three; the Vietnamese line under it names the only
  /// one the user can do anything about.
  Widget _cameraUnavailable(bool isTablet) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.no_photography_outlined,
              size: 44,
              color: _CameraInk.onFaint,
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              'Check camera',
              textAlign: TextAlign.center,
              style: AppText.scaled(
                AppText.headingSm,
                isTablet,
              ).copyWith(color: _CameraInk.on),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Không truy cập được camera. Kiểm tra quyền camera trong cài đặt thiết bị.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: _CameraInk.onFaint),
            ),
          ],
        ),
      ),
    );
  }

  /// The one line of chrome that is always on screen: what to do, or what the
  /// screen is waiting for. It steps aside rather than stacking under the
  /// result card, which occupies the same corner.
  Widget _hintStrip(bool isTablet) {
    final busy = _capture != null;

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _showResult ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.md,
            ),
            decoration: BoxDecoration(
              color: _CameraInk.chip,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: _hintIsWarning
                    ? AppColors.warning
                    : _CameraInk.hairline,
                width: _hintIsWarning ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 18,
                  width: 18,
                  child: busy
                      ? const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _CameraInk.on,
                        )
                      : Icon(
                          _hintIcon,
                          size: 18,
                          color: _hintIsWarning
                              ? AppColors.warning
                              : _CameraInk.on,
                        ),
                ),
                const SizedBox(width: AppSpace.sm),
                Flexible(
                  child: Text(
                    _hintLabel,
                    style: AppText.scaled(AppText.prose, isTablet).copyWith(
                      color: _hintIsWarning ? AppColors.warning : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The hint escalates the longer recognition keeps missing.
  ///
  /// A 422 is the ordinary answer while somebody is still lining up, so it says
  /// nothing at first. After a few seconds the most likely fix is one they can
  /// carry out themselves; only after that does the screen conclude that their
  /// face was never enrolled -- which, for a signed-in employee, is a thing
  /// only HR can put right.
  String get _hintLabel => switch (_capture) {
    _Capture.locating => 'Đang lấy vị trí ...',
    _Capture.sending => 'Đang gửi chấm công ...',
    null when !_hasFaceDetected => 'Đưa khuôn mặt vào giữa khung',
    null when _unrecognised && _unrecognisedFor >= _notEnrolledAfter =>
      'Khuôn mặt của bạn chưa được đăng ký. Vui lòng liên hệ bộ phận nhân sự.',
    null when _unrecognised && _unrecognisedFor >= _repositionAfter =>
      'Vui lòng nhìn thẳng vào camera, tránh ngược sáng',
    null => 'Đã nhận diện khuôn mặt, giữ yên',
  };

  IconData get _hintIcon {
    if (!_hasFaceDetected) return Icons.center_focus_weak;
    if (_unrecognised && _unrecognisedFor >= _notEnrolledAfter) {
      return Icons.person_off_outlined;
    }
    if (_unrecognised && _unrecognisedFor >= _repositionAfter) {
      return Icons.face_retouching_off;
    }
    return Icons.face_retouching_natural;
  }

  /// Amber once the screen has concluded the face is not enrolled. Nobody did
  /// anything wrong, so it never goes red.
  bool get _hintIsWarning =>
      _hasFaceDetected &&
      _capture == null &&
      _unrecognised &&
      _unrecognisedFor >= _notEnrolledAfter;

  Color get _resultAccent => switch (_resultKind) {
    _ResultKind.recorded => AppColors.success,
    _ResultKind.duplicate => AppColors.info,
    _ResultKind.failed => AppColors.danger,
    null => AppColors.unknown,
  };

  /// The confirmation badge.
  ///
  /// It mounts on the failure paths too — 'Chưa nhận diện được, thử lại' has
  /// always arrived with a 'Hoàn thành' check above it, because both halves of
  /// the overlay are gated on the one flag. That is a behavioural quirk with a
  /// sign-off attached to it, not something to fix while changing the paint, so
  /// the icon and the label stay outcome-independent and the card below carries
  /// the tone instead.
  Widget _doneBadge() {
    return TweenAnimationBuilder<double>(
      // Short on purpose: the success path pops the page one second after this
      // mounts, so anything slower finishes after the screen is gone.
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      tween: Tween<double>(begin: 0.85, end: 1),
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        // The same surface as the result card 12pt below, not a page-white one:
        // both are drawn on live video, and a lifted white card with a soft
        // shadow is the language of the list screens, where there is a page to
        // lift off. See [_CameraInk].
        decoration: BoxDecoration(
          color: _CameraInk.card,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: _CameraInk.hairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.info,
              ),
              child: const Icon(
                Icons.check,
                size: 20,
                color: AppColors.onBrand,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Hoàn thành',
              style: AppText.chip.copyWith(color: _CameraInk.onFaint),
            ),
          ],
        ),
      ),
    );
  }

  /// The captured frame next to what the server said about it.
  ///
  /// No exit animation: on both the success and the duplicate paths the page
  /// pops out from under this card, and on 422 the flag that mounts it is the
  /// same flag that would drive the fade.
  Widget _resultCard(BuildContext context, bool isTablet) {
    final accent = _resultAccent;
    final ratio = MediaQuery.devicePixelRatioOf(context);

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: _CameraInk.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: accent),
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: accent, width: 2),
            ),
            child: ClipOval(
              child: SizedBox(
                height: _thumbSize,
                width: _thumbSize,
                child: _lastImage != null
                    ? Image.file(
                        File(_lastImage!.path),
                        fit: BoxFit.cover,
                        cacheWidth: (_thumbSize * ratio).round(),
                      )
                    : const Icon(Icons.person, size: 40, color: _CameraInk.on),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _resultLines.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpace.xs),
                  _resultRow(_resultLines[i], lead: i == 0, isTablet: isTablet),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One line of the result card: the marker, then the wording.
  ///
  /// [lead] is the verdict line and carries the weight; anything after it is
  /// detail.
  Widget _resultRow(
    _ResultLine line, {
    required bool lead,
    required bool isTablet,
  }) {
    final style = lead
        ? AppText.scaled(
            AppText.headingSm,
            isTablet,
          ).copyWith(color: _CameraInk.on)
        : AppText.meta.copyWith(color: _CameraInk.onFaint);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Boxed to the height of one line and sized to the type, so the marker
        // centres on the first line rather than on the row -- an address long
        // enough to wrap would otherwise drag it half a line down.
        SizedBox(
          height: (style.fontSize ?? 0) * (style.height ?? 1),
          child: Icon(line.icon, size: style.fontSize, color: line.color),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(line.text, style: style)),
      ],
    );
  }
}

class FaceBoundingBox extends StatefulWidget {
  final List<Face> faces;
  final CameraController cameraController;
  final bool isFrontCamera;

  const FaceBoundingBox({
    super.key,
    required this.faces,
    required this.cameraController,
    this.isFrontCamera = true,
  });

  @override
  State<FaceBoundingBox> createState() => _FaceBoundingBoxState();
}

class _FaceBoundingBoxState extends State<FaceBoundingBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _glowAnimation = Tween<double>(
      begin: 0.2,
      end: 0.6,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.cameraController.value.isInitialized) {
      return const SizedBox.shrink();
    }

    // The full screen, status bar included -- not the SafeArea box this paints
    // into. The offsets in _FacePainter.paint exist to reconcile the two.
    final screenSize = MediaQuery.of(context).size;
    final previewSize = widget.cameraController.value.previewSize;
    if (previewSize == null) return const SizedBox.shrink();

    // Independent axes on purpose: the preview is stretch-filled rather than
    // letterboxed, so one uniform scale would not track it.
    double scaleX = screenSize.width / previewSize.height;
    double scaleY = screenSize.height / previewSize.width;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _glowAnimation,
        builder: (context, child) {
          return CustomPaint(
            painter: _FacePainter(
              faces: widget.faces,
              scaleX: scaleX,
              scaleY: scaleY,
              isFrontCamera: widget.isFrontCamera,
              screenWidth: screenSize.width,
              screenHeight: screenSize.height,
              previewWidth: previewSize.width,
              previewHeight: previewSize.height,
              glowOpacity: _glowAnimation.value,
            ),
          );
        },
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  final List<Face> faces;
  final double scaleX;
  final double scaleY;
  final bool isFrontCamera;
  final double screenWidth;
  final double screenHeight;
  final double previewWidth;
  final double previewHeight;
  final double glowOpacity;

  _FacePainter({
    required this.faces,
    required this.scaleX,
    required this.scaleY,
    this.isFrontCamera = true,
    required this.screenWidth,
    required this.screenHeight,
    required this.previewWidth,
    required this.previewHeight,
    this.glowOpacity = 0.3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      // Pure white: the bracket has to read against whatever the sensor sees,
      // and no palette colour survives both a night shot and a bright window.
      ..color = _CameraInk.on
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // The glow is the one place on this screen with room for brand colour: it
    // sits directly on top of the white stroke, so it never has to carry the
    // contrast on its own.
    final glowPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          AppColors.accent.withValues(alpha: glowOpacity * 0.7),
          AppColors.accent.withValues(alpha: glowOpacity),
        ],
      ).createShader(Rect.fromLTWH(0, 0, screenWidth, screenHeight))
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLength = 20.0;
    const cornerCurve = 6.0;

    final previewRatio = previewWidth / previewHeight;
    final screenRatio = screenWidth / screenHeight;
    double yOffset = 0;
    if (screenRatio > previewRatio) {
      final fittedHeight = screenWidth / previewRatio;
      yOffset = (screenHeight - fittedHeight) / 2;
    }

    // Measured, not derived: the scale factors above are computed from the full
    // screen height while this canvas is laid out inside SafeArea, and these two
    // constants are what close the gap on the devices this shipped on. They are
    // only correct for the current layout box -- an app bar, a padded Stack or a
    // preview that is inset or given rounded corners slides every bracket off
    // the faces, and nothing but looking at a device will catch it.
    const double fixedYOffset = -52;
    const double fixedXOffset = 10;

    for (var face in faces) {
      double left = face.boundingBox.left * scaleX + fixedXOffset;
      double top = face.boundingBox.top * scaleY + yOffset + fixedYOffset;
      double right = face.boundingBox.right * scaleX + fixedXOffset;
      double bottom = face.boundingBox.bottom * scaleY + yOffset + fixedYOffset;

      if (isFrontCamera) {
        double tmpLeft = left;
        left = screenWidth - right;
        right = screenWidth - tmpLeft;
      }

      void drawCorner(Offset start, Offset mid, Offset end) {
        final path = Path();
        path.moveTo(start.dx, start.dy);
        path.quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
        canvas.drawPath(path, basePaint);
        canvas.drawPath(path, glowPaint);
      }

      // Top-left
      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top),
        Offset(left + cornerCurve, top),
      );
      drawCorner(
        Offset(left + cornerCurve, top),
        Offset(left + cornerLength, top),
        Offset(left + cornerLength, top),
      );

      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top + cornerLength),
        Offset(left, top + cornerLength),
      );

      // Top-right
      drawCorner(
        Offset(right - cornerCurve, top),
        Offset(right, top),
        Offset(right, top + cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, top),
        Offset(right - cornerLength, top),
        Offset(right - cornerCurve, top),
      );

      // Bottom-left
      drawCorner(
        Offset(left, bottom - cornerCurve),
        Offset(left, bottom),
        Offset(left + cornerCurve, bottom),
      );
      drawCorner(
        Offset(left + cornerCurve, bottom),
        Offset(left + cornerLength, bottom),
        Offset(left + cornerLength, bottom),
      );

      // Bottom-right
      drawCorner(
        Offset(right - cornerCurve, bottom),
        Offset(right, bottom),
        Offset(right, bottom - cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, bottom),
        Offset(right - cornerLength, bottom),
        Offset(right - cornerCurve, bottom),
      );
    }
  }

  // The glow alpha changes on every vsync while a face is on screen, so there is
  // never a frame where the previous painting is still valid.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
