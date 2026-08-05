import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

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
import '../utils/camera_frame.dart';
import '../widgets/az/az_live_clock.dart';
import '../widgets/widgets.dart';
import 'station_setup_page.dart';

final FlutterTts flutterTts = FlutterTts();

List<CameraDescription>? cameras;

final RouteObserver<ModalRoute> routeObserver = RouteObserver<ModalRoute>();

/// The colours this screen is allowed to invent.
///
/// Everything here is drawn on live video, and a frame can be any colour at
/// all: `AppColors.ink` on a night shot and `AppColors.surface` on a window are
/// both invisible. Pure white and pure black are the only values that hold
/// contrast against an arbitrary sensor frame, which is the camera-overlay
/// exception the design system documents. Type, radii and every status colour
/// still come from the tokens — only these alphas are literal, and they are
/// confined to this one place so nobody has to guess whether the next
/// `Colors.black38` was deliberate.
///
/// They are heavier than the handheld camera screen's. This one is read from
/// the doorway, two metres back, where a panel that merely tints the video is
/// not legible at all.
abstract final class _CameraInk {
  static const Color on = Colors.white;
  static final Color onFaint = Colors.white.withValues(alpha: 0.80);
  static final Color hairline = Colors.white.withValues(alpha: 0.20);

  /// The pill behind the hint line.
  static final Color chip = Colors.black.withValues(alpha: 0.48);

  /// The confirmation cards. Near-opaque so a name stays readable over whatever
  /// the sensor happens to be pointed at.
  static final Color card = Colors.black.withValues(alpha: 0.86);

  /// Darkens the top and bottom bands only, so the middle of the frame — where
  /// the face has to be — stays as bright as the sensor gave it.
  static final LinearGradient scrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.black.withValues(alpha: 0.55),
      Colors.transparent,
      Colors.transparent,
      Colors.black.withValues(alpha: 0.65),
    ],
    stops: const [0.0, 0.18, 0.55, 1.0],
  );
}

/// What the hint strip is saying, in escalation order.
///
/// The wording is the whole point of this type: each stage has to be readable
/// at two metres by somebody who has been standing still for a few seconds and
/// is starting to wonder whether the machine is broken.
enum _HintStage {
  idle(
    'Nhìn vào camera để chấm công',
    null,
    Icons.center_focus_weak,
  ),
  searching(
    'Đang nhận diện ...',
    null,
    Icons.face_retouching_natural,
  ),
  reposition(
    'Vui lòng nhìn thẳng vào camera',
    'Đưa khuôn mặt vào giữa khung hình.',
    Icons.face_retouching_off,
  ),
  notEnrolled(
    'Khuôn mặt chưa có trong hệ thống',
    'Vui lòng liên hệ bộ phận nhân sự để đăng ký khuôn mặt.',
    Icons.person_off_outlined,
  );

  const _HintStage(this.text, this.advice, this.icon);

  final String text;
  final String? advice;
  final IconData icon;
}

/// What one announcement is reporting. A device fault is not one of these --
/// it belongs to the unit, not to a person, and has its own card.
enum _ResultKind { recorded, duplicate }

/// The person's face, cut out of the frame that recognised them.
///
/// The kiosk has no login, so it cannot fetch anybody's enrolled portrait from
/// `/employees/<id>/face` -- that route wants a Bearer token and a station has
/// none. It does have the picture it just uploaded, and the server now says
/// where in that picture each face sat, so the avatar on the card is literally
/// the person standing at the terminal a moment ago.
class _FaceShot {
  const _FaceShot(this.frame, this.rect);

  final ui.Image frame;

  /// The face, in [frame]'s own pixels.
  final Rect rect;
}

/// One person's check, announced once and left on screen while they are there.
///
/// The kiosk holds a list of these, keyed by [employeeId]: the camera re-reads
/// the same face every second, and without the key each pass would announce the
/// same person again.
class _Announcement {
  _Announcement({
    required this.employeeId,
    required this.name,
    required this.subtitle,
    required this.code,
    required this.time,
    required this.kind,
    required this.address,
    required this.subjects,
    required this.seenAt,
    required this.shownAt,
    this.shot,
  });

  final int employeeId;
  final String name;

  /// Position and team, already joined. Empty when the record carries neither.
  final String subtitle;
  final String? code;
  final String time;
  final _ResultKind kind;
  final String? address;
  final _FaceShot? shot;

  /// The tracked faces in front of the camera when this was made.
  ///
  /// This is what ties a card to a person rather than to "somebody is there".
  /// The card outlives none of them: once every one of these tracks has left
  /// the frame, the person it names has left with them, and a confirmation for
  /// a face that is no longer on camera is worse than no confirmation at all --
  /// the next person to walk up reads it as their own.
  ///
  /// Mutable because a tracker that briefly loses a face re-acquires it under a
  /// new id; see the re-bind in `_expireAnnouncements`.
  Set<int> subjects;

  /// When the server last placed this employee in a frame.
  ///
  /// The slow, authoritative half of the pair above. Tracking ids react the
  /// instant a different face appears; recognition is what still knows who is
  /// standing there on the frames where the tracker has lost its thread.
  DateTime seenAt;

  /// When this card went up, for the floor on how briefly it may be shown.
  final DateTime shownAt;

  void dispose() => shot?.frame.dispose();
}

/// The kiosk: a wall terminal that checks people in as they walk past it.
///
/// No app bar, no navigation and no way out — once a unit is provisioned this is
/// the whole application. [title] is required by both call sites and is
/// deliberately never drawn: an app bar here would push the preview down and
/// slide every face bracket off the faces, because `_FacePainter` is calibrated
/// against a full-bleed preview inside a bare `SafeArea`.
class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage>
    with WidgetsBindingObserver, RouteAware {
  CameraController? _cameraController;
  bool _isCameraDisposed = true;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      // Identity across frames, which this screen previously did without. Face
      // detection alone can say that A face is in shot, never which one, so a
      // confirmation card had no subject to outlive: it could only be retracted
      // by an empty doorway, and a doorway is rarely empty.
      enableTracking: true,
    ),
  );

  bool _isSending = false;
  bool _isCameraStreamActive = false;
  int _frameSkipCounter = 0;
  bool _hasFaceDetected = false;
  static const int _frameSkipLimit = 2;
  Timer? _locationTimer;
  Timer? _sweepTimer;

  /// How often the detector looks. This is how quickly the screen can notice
  /// that somebody has walked away, so it is no longer the same number as how
  /// often a frame is uploaded -- at one look a second a confirmation could not
  /// be retracted inside two, whatever the grace period said. Uploads are
  /// throttled separately by [_postEvery].
  static const int _detectionIntervalMs = 400;
  DateTime _lastDetectionTime = DateTime.now().subtract(
    const Duration(milliseconds: _detectionIntervalMs),
  );

  /// True only once the camera has actually failed. Separating this from "not
  /// ready yet" is what lets the fallback below be legible: permission denied,
  /// no hardware, a failed initialize and the normal half-second cold start all
  /// used to share one near-invisible line of text, and making that line loud
  /// without this flag would flash a hard error on every launch.
  bool _cameraFailed = false;

  /// Announcements for the people currently at the camera, oldest first: a new
  /// one is appended, so it enters at the bottom of the stack and pushes the
  /// earlier ones up.
  final List<_Announcement> _announced = [];

  /// Who has already been announced during this occupancy. Separate from the
  /// list because it must survive nothing -- both clear together when the
  /// doorway empties -- but it is what makes the announcement idempotent.
  final Set<int> _announcedIds = {};

  /// A provisioning or transport failure, which is about the device rather than
  /// about anybody standing in front of it.
  String? _deviceError;

  /// Whether [_deviceError] is a fault of the unit or just a bad minute on the
  /// network. Only the first is red; see [_faultAfterFailures].
  bool _deviceErrorIsFault = false;

  /// Consecutive failed uploads.
  ///
  /// One dropped request is weather, not a fault. This screen posts a frame a
  /// second, so a single interrupted connection used to raise a red-bordered
  /// card that cleared itself again on the next frame -- a red flash on a door
  /// terminal, which every passer-by reads as "rejected".
  int _failedInARow = 0;
  static const int _faultAfterFailures = 3;

  Position? _initialPosition;
  String? _initialAddress;

  /// The faces close enough to be somebody at the terminal. Only these are
  /// bracketed and only these count as presence -- see [_isSubject].
  List<Face> _facesDetected = [];

  /// Tracking id of each subject in front of the camera, and when it was last
  /// seen. Detection drops a face for a frame or two on a blink or a head turn,
  /// so an id counts as present for [_subjectGrace] after its last sighting.
  final Map<int, DateTime> _subjectSeenAt = {};

  /// Employees named by the most recent station response, and when it landed.
  /// Recognition is the only thing that can say a face under a NEW tracking id
  /// is the same person as before, which is what stops a card being retracted
  /// from somebody who never moved.
  Set<int> _recognisedLately = const {};
  DateTime? _recognisedLatelyAt;

  // --- Telling an unrecognised person what is happening ----------------------
  //
  // Standing in front of a camera that says nothing is the worst state this
  // screen can be in: recognition is silent on failure, so somebody whose face
  // is not enrolled just stands there while the wall ignores them. The screen
  // escalates instead -- first a nudge to reposition, then the answer.

  /// Answers in a row where the server saw a face and recognised nobody.
  ///
  /// The escalation counts THESE, not seconds. It used to measure how long one
  /// unbroken run of face-in-frame had lasted, which sounds equivalent and is
  /// not: the run was keyed on the tracker's id and on the face staying above a
  /// size threshold, and both break exactly when somebody follows the advice.
  /// Walking closer changes the face's scale enough for ML Kit to drop the track
  /// and issue a new id, and it crosses the size gate on the way in -- so the
  /// clock restarted at zero every time the person did what they were told, and
  /// "your face is not in the system" could take half a minute to arrive or
  /// never arrive at all.
  ///
  /// A failed recognition is the thing actually being counted, so count it. Six
  /// of them is six real attempts on six real frames, whatever the tracker
  /// thinks and however the person is moving.
  int _missesInARow = 0;

  /// The last frame a face appeared in, used to decide they have walked away.
  DateTime? _lastFaceAt;

  /// The set of subjects the last processed frame held.
  ///
  /// A change in this is the one local signal that the crowd in front of the
  /// camera is not the crowd it was, and it lifts the upload backoff so the new
  /// arrival is asked about at once. Without it the backoff keyed purely on
  /// "some face is present", so a second person walking up to somebody the
  /// camera had already given up on was never sent to the server at all.
  ///
  /// It deliberately does NOT touch [_missesInARow]. The tracker renumbers a
  /// face whenever it loses and re-acquires it, which is constant while someone
  /// is moving; letting that reset the escalation is precisely the bug this
  /// counter replaced.
  Set<int> _lastSubjects = const {};

  /// When the last frame was uploaded, for the slow retry after giving up.
  DateTime? _lastPostAt;

  /// A face narrower than this fraction of the frame is not the person at the
  /// terminal. It is somebody at the far end of the corridor, or the sliver of
  /// a head that stays in shot after its owner has stepped aside -- which is
  /// exactly what kept a confirmation card up after the person it named had
  /// walked away.
  ///
  /// Deliberately the server's own floor: `MIN_FACE_WIDTH_PX` is 80 in a frame
  /// 480 across, so a face this screen counts as present is one the server
  /// would agree is clockable, and the two ends cannot disagree about whether
  /// anybody is standing there.
  static const double _minFaceWidthFraction = 0.16;

  /// Once a face IS a subject it keeps its place down to here.
  ///
  /// A single threshold is a cliff, and somebody being told to come closer is
  /// standing right on it: a centimetre of sway put them in and out of the
  /// subject set several times a second, which flickered the brackets, the hint
  /// and — before the counter above replaced it — the escalation clock.
  static const double _keepFaceWidthFraction = 0.13;

  /// How often a frame is actually uploaded, however often the detector looks.
  ///
  /// Every upload costs the server a full detect-and-embed for each face in the
  /// picture, so looking more often must not mean asking more often.
  static const Duration _postEvery = Duration(milliseconds: 1000);

  /// How long a tracking id counts as present after its last sighting.
  ///
  /// Comfortably more than [_detectionIntervalMs] -- a subject must survive one
  /// missed look, or a blink would retract a card -- and no more than that, so
  /// walking away clears the screen inside about a second.
  static const Duration _subjectGrace = Duration(milliseconds: 700);

  /// How long an announcement outlives the last answer that named its employee.
  ///
  /// Frames go up once a second while a card is on screen, so this is roughly
  /// two answers' tolerance: enough that one blink, one turned head or one slow
  /// round trip does not retract a confirmation from somebody still standing
  /// there, and little enough that walking away clears the screen in about a
  /// second and a half.
  static const Duration _goneAfter = Duration(milliseconds: 1600);

  /// The longest a card may stay up with no answer at all coming back.
  ///
  /// Only reached when the server has stopped responding entirely; while that
  /// is true the screen has no way to know whether anybody is still there, so
  /// it holds what it last knew rather than retracting a true confirmation.
  static const Duration _staleCeiling = Duration(seconds: 30);

  /// No confirmation is retracted before this.
  ///
  /// A card appears only once the upload has come back, which is a second or
  /// two after the shutter, and somebody who checks in and immediately turns
  /// for the door would otherwise see it flash up and vanish -- leaving them
  /// exactly as unsure as the auto-dismiss timer this replaced.
  static const Duration _minCardLife = Duration(milliseconds: 1500);

  /// How stale the last station response may be and still be evidence that
  /// somebody is standing there under a new tracking id.
  static const Duration _recognitionIsFresh = Duration(milliseconds: 2500);

  /// Nudge them to reposition after this many failed recognitions.
  static const int _repositionAfterMisses = 3;

  /// And say so outright at this point. Frames go up about once a second, so
  /// the whole sequence still lands inside the seven seconds a person will
  /// stand still for -- but now it lands there whatever they do with their head.
  static const int _notEnrolledAfterMisses = 6;

  /// After giving up, still try this often. Slow, not stopped: a wall unit
  /// cannot tell one loitering stranger from a queue that has quietly changed
  /// behind them, so it has to keep looking -- just not once a second.
  static const Duration _slowRetryEvery = Duration(seconds: 5);

  /// A gap this long with no face means a different person may be next, so the
  /// clock restarts. Short blinks and head turns drop frames constantly and
  /// must not.
  static const Duration _faceLostAfter = Duration(milliseconds: 1500);

  /// Whether anything is being announced. The hint strip steps aside for it:
  /// "look at the camera" under a card that has just named somebody reads as a
  /// contradiction.
  bool get _showResult => _announced.isNotEmpty || _deviceError != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLocationOnce();
    _requestPermissions().then((_) => _initializeCamera());

    _locationTimer = Timer.periodic(const Duration(minutes: 60), (timer) {
      _initLocationOnce();
    });

    // Retracting a confirmation must not depend on a frame arriving to do it.
    // The image stream stalls whenever an upload is in flight, and a person can
    // walk away inside that window; without a clock of its own the card would
    // hang on screen until the next frame happened to be processed.
    _sweepTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || _announced.isEmpty) return;
      final now = DateTime.now();
      setState(() {
        _forgetSubjects(now);
        _expireAnnouncements(now);
      });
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

    // Stop the stream before disposing the controller: disposing one that is
    // still streaming throws on Android.
    _stopCameraStream();
    _cameraController?.dispose();
    _cameraController = null;
    _isCameraDisposed = true;

    _faceDetector.close();
    _locationTimer?.cancel();
    _sweepTimer?.cancel();
    // Each card holds a decoded frame; the engine will not collect those for us.
    _clearAnnouncements();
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
      setState(() => _cameraFailed = false);

      await _settleCapture();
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

  /// Stop the camera re-tuning itself before every single shot.
  ///
  /// `takePicture()` is not a snapshot of the preview. Unless the focus mode
  /// says otherwise it runs a full autofocus hunt, then an AE precapture
  /// sequence, then cancels both -- and this screen takes a picture every
  /// second for as long as somebody is standing there. The lens re-racks and
  /// the exposure and white balance re-converge continuously, which is the
  /// preview visibly "turning" and the colour flash people report at the
  /// terminal; on this ISP a white-balance swing lands warm, and a warm flash
  /// on a door unit reads as a rejection.
  ///
  /// Locking focus makes the plugin run exactly one focus pass here, at
  /// startup, and skip the per-shot hunt entirely. Flash off keeps the
  /// precapture from firing anything on a unit that has a lamp. Both are
  /// best-effort: a fixed-focus front camera refuses the first, and refusing it
  /// is harmless -- there was no hunt to skip.
  Future<void> _settleCapture() async {
    final controller = _cameraController;
    if (controller == null) return;
    try {
      await controller.setFlashMode(FlashMode.off);
    } catch (e) {
      if (kDebugMode) print("Could not disable flash: $e");
    }
    try {
      await controller.setFocusMode(FocusMode.locked);
    } catch (e) {
      if (kDebugMode) print("Could not lock focus: $e");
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

    // Two throttles and a re-entrancy guard, and all three are load-bearing:
    // together they are the only thing between a doorway with somebody standing
    // in it and a multipart POST per frame.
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

      // Faces big enough to be somebody AT the terminal rather than passing
      // behind it. This drives the brackets and the hint -- what the screen
      // says about the situation -- and nothing else. It deliberately does NOT
      // decide whose confirmation stays up: on-device detection cannot tell two
      // people apart, and it holds on to a sliver of a head long after its
      // owner has gone. Only the server knows who is actually in the picture.
      final subjects = faces
          .where((face) => _isSubject(face, imageSize, imageRotation))
          .toList();

      if (!mounted) return;
      final present = _trackIds(subjects);
      final lost = _lastFaceAt;
      final goneFor = subjects.isEmpty && lost != null
          ? now.difference(lost)
          : null;
      // A different SET of faces is a different situation -- not merely a
      // different count. This lifts the upload backoff so a new arrival is asked
      // about immediately instead of waiting out the slow retry, which is what
      // lets somebody walk up to a person the camera had already given up on and
      // still be checked in.
      final crowdChanged =
          subjects.isNotEmpty && !_sameSubjects(present, _lastSubjects);

      setState(() {
        _facesDetected = subjects;
        _hasFaceDetected = subjects.isNotEmpty;
        _lastSubjects = present;
        if (subjects.isNotEmpty) {
          _lastFaceAt = now;
          for (final id in present) {
            _subjectSeenAt[id] = now;
          }
        } else if (goneFor != null && goneFor > _faceLostAfter) {
          // Really gone, not blinking. The next person starts from nothing --
          // and this is the only place the miss count is cleared without an
          // answer from the server, because an empty doorway is the one thing
          // the local detector can be trusted to report.
          _missesInARow = 0;
        }
        _forgetSubjects(now);
        _expireAnnouncements(now);
      });

      // The crowd changed, so the previous answer no longer describes what is
      // in front of the camera. Drop the backoff rather than the escalation.
      if (crowdChanged) _lastPostAt = null;

      // Ask whenever there is anybody to recognise -- ANY face, not just a
      // close one, because the server applies its own size floor and is better
      // at this than we are -- and also whenever a card is up, because then the
      // answer this frame is being sent for is "is that person still there?"
      // and only the server can give it. That second case is what lets the
      // confirmation be retracted from real evidence instead of from a timer.
      if (faces.isEmpty && _announced.isEmpty) return;
      if (_shouldHoldOff) return;

      // Encoded from THIS frame rather than captured anew. See
      // `encodePreviewFrame`: a still capture is what paints the preview red.
      final jpeg = await encodePreviewFrame(image, rotation: sensorOrientation);
      if (jpeg == null || !mounted) return;

      _lastPostAt = DateTime.now();
      _isSending = true;
      await _sendFrame(jpeg);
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
          throw Exception("Người dùng không cấp quyền vị trí.");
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
        throw Exception("Không lấy được vị trí sau $retries lần thử.");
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
          String address = "Không xác định";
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
          if (kDebugMode) print("Vị trí: $address");
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _initialAddress = "Không xác định";
          });
        }
      }

      fetchAddress(position);
    } catch (e) {
      if (kDebugMode) print("Không lấy được vị trí: $e");
      if (!mounted) return;
      setState(() {
        _initialPosition = null;
        _initialAddress = "Không xác định";
      });
    }
  }

  /// Submit one kiosk frame. Every recognised face in it becomes a check.
  ///
  /// Authenticated by the station key and the device code, not by a login: there
  /// is no station account, and the database rejects a station check that names no
  /// registered device. v1 sent a hardcoded `user_id="BaoLan"` and no key at all.
  ///
  /// The result is read per face, because each was written in its own
  /// transaction: one person can be recorded, the next ignored for standing too
  /// far away, and a third fail, all in the same frame.
  /// The screen has concluded the face in front of it is not enrolled.
  bool get _givenUp => _missesInARow >= _notEnrolledAfterMisses;

  /// Whether to skip uploading this frame.
  ///
  /// A wall unit sees the same unenrolled person -- a visitor, a courier,
  /// somebody waiting by the door -- for minutes at a time, and every frame
  /// costs the server a full detect-and-embed, so one a second is wasteful once
  /// the answer is known.
  ///
  /// It slows down rather than stopping, which matters: stopping outright meant
  /// that once the camera had given up on somebody, a colleague who walked up
  /// beside them was never sent at all. The face-count check restarts the clock
  /// for that case, and this is the backstop for the ones it cannot see -- one
  /// person quietly replaced by another at the same distance.
  bool get _shouldHoldOff {
    final last = _lastPostAt;
    if (last == null) return false;
    final since = DateTime.now().difference(last);
    // The ordinary rate first. The detector now looks two and a half times a
    // second so that a card can be retracted promptly, and without this that
    // cadence would go straight through to the server as uploads.
    if (since < _postEvery) return true;
    return _givenUp && since < _slowRetryEvery;
  }

  /// Whether this face is the person at the terminal rather than scenery.
  ///
  /// ML Kit reports the box in the coordinate space of the image AFTER the
  /// rotation it was given, so on a portrait unit the frame's width is the
  /// sensor's height. Comparing against the wrong axis would move the threshold
  /// by a third.
  ///
  /// Two thresholds, not one: a face already being tracked keeps its place down
  /// to [_keepFaceWidthFraction], so somebody standing at exactly the distance
  /// the gate sits at stays a subject instead of flickering in and out of
  /// existence several times a second.
  bool _isSubject(Face face, Size imageSize, InputImageRotation rotation) {
    final sideways = rotation == InputImageRotation.rotation90deg ||
        rotation == InputImageRotation.rotation270deg;
    final frameWidth = sideways ? imageSize.height : imageSize.width;
    if (frameWidth <= 0) return true;

    final id = face.trackingId;
    final held = id != null && _subjectSeenAt.containsKey(id);
    final gate = held ? _keepFaceWidthFraction : _minFaceWidthFraction;
    return face.boundingBox.width >= frameWidth * gate;
  }

  /// Tracking ids of the given faces. Empty for a face the tracker could not
  /// follow, which simply leaves that face out of the identity bookkeeping --
  /// the recognition backstop in [_expireAnnouncements] covers it.
  Set<int> _trackIds(List<Face> faces) =>
      faces.map((face) => face.trackingId).whereType<int>().toSet();

  bool _sameSubjects(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  /// Drop tracking ids not seen for [_subjectGrace].
  void _forgetSubjects(DateTime now) {
    _subjectSeenAt.removeWhere(
      (_, seen) => now.difference(seen) > _subjectGrace,
    );
  }

  /// Record who the server just said is in front of the camera.
  ///
  /// Called for every answer, including the empty one. That emptiness is the
  /// cleanest evidence the screen ever gets that a doorway is a doorway again.
  void _notePresence(Set<int> named) {
    final at = DateTime.now();
    _recognisedLately = named;
    _recognisedLatelyAt = at;
    for (final announcement in _announced) {
      if (named.contains(announcement.employeeId)) announcement.seenAt = at;
    }
  }

  /// Retract every confirmation whose person the server can no longer see.
  ///
  /// Recognition is the authority here, not the on-device detector. The kiosk
  /// re-uploads a frame every second for as long as a card is up -- including
  /// frames the local detector thinks are empty -- precisely so this question
  /// is answered by the thing that can actually tell one face from another.
  /// [_goneAfter] is about two answers' worth of tolerance, so a single blink
  /// or a turned head does not retract a confirmation from somebody still
  /// standing there.
  ///
  /// The tracking ids are kept as an accelerator and nothing more: when the
  /// tracker says every face on camera has been replaced AND the newest answer
  /// does not name this person, there is no reason to wait out the clock.
  void _expireAnnouncements(DateTime now) {
    if (_announced.isEmpty) return;

    final live = _subjectSeenAt.keys.toSet();
    final answeredAt = _recognisedLatelyAt;
    final answerIsFresh =
        answeredAt != null && now.difference(answeredAt) < _recognitionIsFresh;

    final leaving = <_Announcement>[];
    for (final announcement in _announced) {
      final since = now.difference(announcement.seenAt);
      if (now.difference(announcement.shownAt) < _minCardLife) continue;

      if (!answerIsFresh) {
        // Nothing has come back lately, so there is no evidence either way.
        // Freeze rather than guess: a dropped upload is not a person leaving,
        // and pulling somebody's confirmation because the network hiccuped is
        // the exact failure this path exists to avoid. The ceiling is only so
        // that a card cannot outlive a server that never answers again.
        if (since >= _staleCeiling) leaving.add(announcement);
        continue;
      }

      if (_recognisedLately.contains(announcement.employeeId)) {
        // Still in the picture. Re-bind the tracks in case the tracker lost and
        // renumbered them, so the accelerator below stays meaningful.
        if (live.isNotEmpty) announcement.subjects = {...live};
        continue;
      }

      final replaced =
          live.isNotEmpty && !announcement.subjects.any(live.contains);
      if (replaced || since >= _goneAfter) leaving.add(announcement);
    }

    if (leaving.isEmpty) return;
    for (final announcement in leaving) {
      _announced.remove(announcement);
      _announcedIds.remove(announcement.employeeId);
      announcement.dispose();
    }
    if (_announced.isEmpty) {
      // Nothing left to keep alive, so stop holding a fault in front of an
      // empty corridor: if it is still real the next frame raises it again.
      _deviceError = null;
      _deviceErrorIsFault = false;
      _failedInARow = 0;
    }
  }

  /// Drop everything, disposing the frames the cards hold. Teardown only --
  /// while the screen is alive, cards leave one at a time as their subjects do.
  void _clearAnnouncements() {
    for (final announcement in _announced) {
      announcement.dispose();
    }
    _announced.clear();
    _announcedIds.clear();
    _recognisedLately = const {};
    _recognisedLatelyAt = null;
  }

  /// Submit one already-encoded preview frame as a station check.
  ///
  /// Takes bytes rather than taking its own picture. `takePicture()` used to be
  /// called here once a second, and the still capture it drives is what made
  /// the preview flash red -- see `encodePreviewFrame` for the whole story.
  Future<void> _sendFrame(Uint8List jpeg) async {
    try {
      // Attached when known, omitted when not: the schema takes both coordinates
      // or neither, and a kiosk indoors often has no fix at all. v1 refused to
      // send without one, which stopped the door working.
      if (_initialPosition == null) {
        await _initLocationOnce();
      }

      final result = await Api.attendance.stationCheck(
        bytes: jpeg,
        latitude: _initialPosition?.latitude,
        longitude: _initialPosition?.longitude,
      );

      if (!mounted) return;

      // The frame reached the server and came back. Whatever was wrong with the
      // network a moment ago is over.
      _failedInARow = 0;
      if (_deviceError != null) {
        setState(() {
          _deviceError = null;
          _deviceErrorIsFault = false;
        });
      }

      final recorded = result.checkedIn;
      final repeats = result.alreadyChecked;

      // Everybody recognition placed in this frame, whether or not it produced a
      // row. This is the authority on who is standing at the terminal: it is
      // what keeps a card up, and -- when somebody stops appearing in it -- what
      // takes theirs down.
      //
      // An EMPTY set is an answer too, and an important one. `sawNobody` used to
      // return before this line, so the one response that positively means "the
      // doorway is empty" was the one the screen threw away.
      final named = <int>{
        for (final face in [...recorded, ...repeats])
          if (face.employeeId != null) face.employeeId!,
      };
      _notePresence(named);

      // The escalation's only input: one answer, one verdict on whether the
      // person in front of the camera is known. Counted here rather than timed
      // in the frame loop, because this is where the fact actually exists.
      setState(() {
        if (named.isNotEmpty) {
          // Somebody was placed. Whatever run of misses was building is over.
          _missesInARow = 0;
        } else if (result.faces.isNotEmpty) {
          _missesInARow++;
        } else {
          // The server found no face at all, so there is nobody to fail to
          // recognise. An empty doorway resets rather than accumulates.
          _missesInARow = 0;
        }
      });

      if (result.sawNobody) {
        // An idle camera pointed at an empty doorway produces this continuously.
        return;
      }

      if (recorded.isEmpty && repeats.isEmpty) {
        // Faces were seen but nobody was recognised, or they were too small to
        // count. Not worth an overlay: the next frame is a second away.
        if (kDebugMode) {
          print("station frame: ${result.faces.length} face(s), "
              "none recorded, miss $_missesInARow");
        }
        return;
      }

      final time = DateFormat('HH:mm:ss').format(DateTime.now());
      final arrivals = <_Announcement>[];

      // Bound to the faces the camera is tracking RIGHT NOW rather than to the
      // frame that was uploaded a moment ago: the upload takes long enough that
      // the older set may already be stale, and a card bound to a track that no
      // longer exists would be retracted on the very next sweep.
      final subjects = _subjectSeenAt.keys.toSet();
      final at = DateTime.now();

      // `_announcedIds.add` returns false for somebody already on the stack, so
      // standing in front of the camera cannot re-announce the same person --
      // which is what the once-a-second re-read used to do, telling one person
      // over and over that they had checked in.
      for (final (kind, faces) in [
        (_ResultKind.recorded, recorded),
        (_ResultKind.duplicate, repeats),
      ]) {
        for (final face in faces) {
          // Nullable on the wire, but a face the server placed always carries
          // one. Skipping rather than substituting: without an id there is no
          // key to dedupe on, and an announcement that repeats every second is
          // worse than one that is missed.
          final id = face.employeeId;
          if (id == null || !_announcedIds.add(id)) continue;
          arrivals.add(
            _Announcement(
              employeeId: id,
              name: face.fullName ?? 'Nhân viên',
              subtitle: face.subtitle,
              code: face.employeeCode,
              time: time,
              kind: kind,
              address: _initialAddress,
              subjects: {...subjects},
              seenAt: at,
              shownAt: at,
              shot: await _cutOutFace(jpeg, face, result.frame),
            ),
          );
        }
      }

      if (arrivals.isEmpty) {
        // Everybody in frame is already on the stack. Their cards stay up; there
        // is nothing new to say, and the miss count was cleared above by the
        // same answer that named them.
        return;
      }

      if (!mounted) {
        for (final arrival in arrivals) {
          arrival.dispose();
        }
        return;
      }
      setState(() => _announced.addAll(arrivals));

      // Spoken after the card is up, and only for a genuinely new check: the
      // greeting used to repeat with the announcement.
      for (final arrival in arrivals) {
        if (arrival.kind != _ResultKind.recorded) continue;
        await _sayHello(arrival.name);
        if (!mounted) return;
      }
    } on ApiException catch (error) {
      if (!mounted) return;

      // 401 invalid key, 403 unknown or disabled device, 503 station access not
      // configured on this server. All three are provisioning problems, not
      // something the person at the camera can fix by standing closer, and every
      // frame will fail the same way -- so they are stated at once, in full.
      final provisioning = error.statusCode == 401 ||
          error.isForbidden ||
          error.isStationDisabled;

      _failedInARow++;
      // Anything else is a bad moment on the network. A kiosk posts a frame a
      // second; one interrupted connection is not a fault worth painting on the
      // wall, and painting it produced a red card that appeared and vanished
      // again within the second -- read from the doorway as a rejection.
      if (!provisioning && _failedInARow < _faultAfterFailures) {
        if (kDebugMode) print("station check failed (transient): $error");
        return;
      }

      setState(() {
        _deviceError = provisioning
            ? 'Thiết bị chưa được cấp quyền: ${error.message}'
            : error.message;
        _deviceErrorIsFault = provisioning;
      });
      if (kDebugMode) print("station check failed: $error");
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("PlatformException: ${e.message}");
    } catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("Error sending image: $e");
    }
  }

  /// The person's face, cut out of the frame that recognised them.
  ///
  /// The box arrives in the coordinate space of the image the SERVER decoded,
  /// which is why the response carries that image's size: the two decoders can
  /// disagree about scale, and a box applied at the wrong scale crops somebody's
  /// shoulder. Anything that does not add up returns null and the card falls
  /// back to an initial, because a confidently wrong portrait beside a name is
  /// worse than no portrait.
  Future<_FaceShot?> _cutOutFace(
    Uint8List jpeg,
    StationFace face,
    Size? serverFrame,
  ) async {
    final box = face.faceRect;
    if (box == null || serverFrame == null) return null;
    if (serverFrame.width <= 0 || serverFrame.height <= 0) return null;

    ui.Image? decoded;
    try {
      decoded = await decodeImageFromList(jpeg);

      final scaleX = decoded.width / serverFrame.width;
      final scaleY = decoded.height / serverFrame.height;
      // A transposed frame means the two decoders read the EXIF orientation
      // differently, and there is no honest way to guess which way to turn the
      // box. Refuse rather than crop the wrong quarter of the picture.
      if ((scaleX - scaleY).abs() > 0.05) {
        decoded.dispose();
        return null;
      }

      // Widened a little: the recogniser's box stops at the jaw, and a portrait
      // cropped that tight reads as a mugshot rather than as a face.
      final scaled = Rect.fromLTRB(
        box.left * scaleX,
        box.top * scaleY,
        box.right * scaleX,
        box.bottom * scaleY,
      );
      final margin = scaled.shortestSide * 0.22;
      final padded = scaled.inflate(margin).intersect(
            Rect.fromLTWH(
              0,
              0,
              decoded.width.toDouble(),
              decoded.height.toDouble(),
            ),
          );
      if (padded.isEmpty) {
        decoded.dispose();
        return null;
      }
      return _FaceShot(decoded, padded);
    } catch (e) {
      decoded?.dispose();
      if (kDebugMode) print("Could not cut out the face: $e");
      return null;
    }
  }

  Future<void> _sayHello(String name) async {
    await flutterTts.setLanguage("vi-VN");
    await flutterTts.setPitch(1);
    await flutterTts.setSpeechRate(0.5);
    await flutterTts.speak("Chào $name");
  }

  @override
  Widget build(BuildContext context) {
    // Without both station credentials every frame would be refused with a 401 or
    // a 403, once a second, silently. Say so instead of running the camera.
    if (!StationConfig.instance.isProvisioned) {
      return _unprovisioned(context);
    }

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
              // CameraPreview, and do not give this Stack an app bar or a
              // margin. _FacePainter's scale factors and offsets are calibrated
              // against exactly this box: a full-bleed preview filling a bare
              // SafeArea. Everything else on this screen is a Positioned or a
              // stretched sibling, neither of which moves the preview.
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

              // Every child of this Stack carries a key. The bracket overlay and
              // the confirmation are mounted by a bare `if`, so without keys each
              // face-detect flip shifts the index of its siblings, Flutter
              // matches the wrong elements, and the glow AnimationController is
              // torn down and restarted several times a second.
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
                key: const ValueKey('clock'),
                top: AppSpace.lg,
                left: gutter,
                right: gutter,
                child: _clock(isTablet),
              ),

              // Announcements and chrome share the bottom of the screen, in one
              // column so a new card pushes everything above it up rather than
              // covering the hint the next person is reading.
              Positioned(
                key: const ValueKey('chrome'),
                left: gutter,
                right: gutter,
                bottom: AppSpace.lg,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _announcements(isTablet),
                    // Unmounted rather than faded. An invisible hint strip and
                    // footer still reserve their height, which lifted the
                    // confirmation card a hundred points off the bottom of the
                    // screen and left it floating in the middle of the preview
                    // instead of sitting on the edge the design puts it on.
                    if (!_showResult) _bottomChrome(isTablet),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Back to provisioning, from either the unconfigured prompt or the long
  /// press on a running unit's device line.
  Future<void> _openStationSetup() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const StationSetupPage()),
    );
    // Only reached when the installer backs out without saving: a save
    // pushReplaces a fresh kiosk over this one, and disabling pops back past it.
    if (mounted) setState(() {});
  }

  /// The unit has no station key or no device code, so there is nothing it can
  /// usefully do. An ordinary page rather than a dressed-up camera screen: the
  /// reader is an installer holding a tablet, not an employee at a door.
  Widget _unprovisioned(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzPage(
      title: 'Máy chấm công',
      subtitle: 'Chưa cấu hình',
      child: Center(
        child: AzSection(
          padding: const EdgeInsets.all(AppSpace.xxl),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(AppSpace.lg),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: const Icon(
                  Icons.point_of_sale_outlined,
                  size: 40,
                  color: AppColors.info,
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xl),
            Center(
              child: Text(
                'Thiết bị chưa được cấu hình làm máy chấm công.\n'
                'Cần khoá dùng chung và mã thiết bị đã đăng ký.',
                textAlign: TextAlign.center,
                style: AppText.scaled(
                  AppText.body.copyWith(color: AppColors.inkMuted),
                  isTablet,
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xxl),
            Center(
              child: AzButton(
                label: 'Cấu hình',
                icon: Icons.settings_outlined,
                expand: false,
                onPressed: _openStationSetup,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The half-second before `initialize()` returns. Deliberately not the failure
  /// state: see [_cameraFailed].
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
  /// one anybody can do something about — and on an unattended wall unit that
  /// somebody is whoever walks past and reads it.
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
                AppText.headingLg,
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

  /// A door terminal is also the clock everyone glances at on the way in.
  ///
  /// [AzLiveClock] rather than a `Timer` on this State: the tick has to rebuild
  /// the four digits and nothing else, on a screen that is already rebuilding
  /// itself several times a second from the image stream.
  Widget _clock(bool isTablet) {
    return Align(
      alignment: Alignment.topLeft,
      child: AzLiveClock(
        builder: (context, now) => Text(
          DateFormat('HH:mm').format(now),
          style: AppText.scaled(
            AppText.clock,
            isTablet,
          ).copyWith(color: _CameraInk.on),
        ),
      ),
    );
  }

  /// What to do, and which unit this is. Both step aside while the confirmation
  /// is up — it repeats the address, and at two metres two copies of the same
  /// line read as a fault. The caller unmounts this; see the note there.
  Widget _bottomChrome(bool isTablet) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IgnorePointer(child: _hintStrip(isTablet)),
          const SizedBox(height: AppSpace.md),
          // Long-press the device line to get back to provisioning.
          //
          // A provisioned unit routes here at every launch and offers no other
          // way out, so rotating the shared key or re-registering a retired
          // device code would otherwise mean clearing the app's data. A long
          // press is deliberately not discoverable by a passer-by leaning on
          // the screen, and it is the installer -- reading the device code off
          // this very line -- who needs it.
          GestureDetector(
            onLongPress: _openStationSetup,
            behavior: HitTestBehavior.opaque,
            child: _footer(isTablet),
          ),
        ],
      ),
    );
  }

  /// The only instruction on the screen, and the only thing an unrecognised
  /// person ever hears back.
  ///
  /// Recognition fails silently by design -- a frame with no match looks the
  /// same to the server as an empty doorway -- so somebody whose face is not
  /// enrolled would otherwise stand there while the wall ignores them. It
  /// escalates instead: the reposition nudge first, because a bad angle is far
  /// more common than a missing enrolment, and only then the answer.
  ///
  /// It stays a strip rather than becoming a full-screen alert. The centre of
  /// this screen belongs to the confirmation that somebody's attendance was
  /// recorded; a person who was NOT recorded should not get the louder of the
  /// two.
  Widget _hintStrip(bool isTablet) {
    final stage = _hintStage;
    final loud = stage == _HintStage.notEnrolled;
    // Blue, not amber. Being unenrolled is news, not a warning -- nobody
    // standing there did anything wrong, and there is nothing they can do about
    // it either. An amber panel with an amber rule around it that appears when
    // recognition gives up and vanishes again the moment anybody recognisable
    // walks into shot is read, from two metres, as the terminal rejecting
    // somebody. Nothing on this screen carries an alarm colour now except a
    // device that genuinely cannot record attendance.
    final accent = loud ? AppColors.info : _CameraInk.on;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      constraints: BoxConstraints(
        maxWidth: loud ? 520 : double.infinity,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: _CameraInk.chip,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: _CameraInk.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(stage.icon, size: loud ? 26 : 20, color: accent),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stage.text,
                  style: AppText.scaled(
                    AppText.prose,
                    isTablet,
                  ).copyWith(color: loud ? accent : null),
                ),
                if (stage.advice != null)
                  Text(
                    stage.advice!,
                    style: AppText.scaled(
                      AppText.meta,
                      isTablet,
                    ).copyWith(color: _CameraInk.onFaint),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  _HintStage get _hintStage {
    if (!_hasFaceDetected) return _HintStage.idle;
    if (_missesInARow >= _notEnrolledAfterMisses) return _HintStage.notEnrolled;
    if (_missesInARow >= _repositionAfterMisses) return _HintStage.reposition;
    return _HintStage.searching;
  }

  /// Where this unit thinks it is and which `devices` row it is registered as.
  ///
  /// The device code comes from [StationConfig] rather than from the last
  /// response, so it is on screen before anybody has checked in — which is
  /// exactly when an installer needs to read it off the wall.
  Widget _footer(bool isTablet) {
    final address = _initialAddress;
    final device = StationConfig.instance.deviceCode;
    final style = AppText.scaled(
      AppText.meta,
      isTablet,
    ).copyWith(color: _CameraInk.onFaint);
    // A Material glyph drawn at the text's own size fills about the em box a
    // character would, so the marks keep their weight against the line.
    final markerSize = style.fontSize ?? AppText.meta.fontSize!;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (address != null)
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.place, size: markerSize, color: _CameraInk.onFaint),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                  child: Text(
                    address,
                    style: style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (address != null && device != null)
          const SizedBox(width: AppSpace.lg),
        if (device != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.desktop_windows,
                size: markerSize,
                color: _CameraInk.onFaint,
              ),
              const SizedBox(width: AppSpace.xs),
              Text(device, style: style),
            ],
          ),
      ],
    );
  }

  /// The stack of confirmations, oldest at the top.
  ///
  /// Appending puts a new card at the bottom, so the second person to be
  /// recognised pushes the first one up rather than replacing it -- two people
  /// walking in together each need to see their own name.
  ///
  /// Nothing here dismisses itself. The cards clear only when the doorway has
  /// been empty for [_occupancyEndsAfter]; a two-second timer meant somebody who
  /// glanced away came back to a blank screen and no way to tell whether they
  /// had been checked in.
  Widget _announcements(bool isTablet) {
    final error = _deviceError;
    if (_announced.isEmpty && error == null) return const SizedBox.shrink();

    return RepaintBoundary(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoint.maxContentWidth,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error != null) ...[
              _deviceErrorCard(error, isTablet),
              const SizedBox(height: AppSpace.sm),
            ],
            for (final announcement in _announced)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: _announcementCard(announcement, isTablet),
              ),
          ],
        ),
      ),
    );
  }

  /// One person's card: who they are, then what just happened to them.
  ///
  /// A light panel, not the dark one this used to be. It is the surface the
  /// design file draws a person on, and identity is the point of the card --
  /// the face, the name, the role and the code read as a badge, which is what a
  /// door terminal is confirming. Opaque rather than frosted: [AzGlassPanel]
  /// re-blurs its backdrop on every frame, and this backdrop is live video, so
  /// on a wall unit the blur is paid thirty times a second for an effect the
  /// design shows as flat grey anyway.
  Widget _announcementCard(_Announcement a, bool isTablet) {
    final recorded = a.kind == _ResultKind.recorded;
    final accent = recorded ? AppColors.success : AppColors.info;
    final avatar = isTablet ? 76.0 : 64.0;

    return TweenAnimationBuilder<double>(
      key: ValueKey(a.employeeId),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, t, child) => Opacity(
        opacity: t,
        // Rises into place, which is the direction the stack grows.
        child: Transform.translate(offset: Offset(0, (1 - t) * 16), child: child),
      ),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(isTablet ? AppSpace.xl : AppSpace.lg),
        decoration: BoxDecoration(
          color: AppColors.subtle,
          borderRadius: BorderRadius.circular(AppRadius.xxl),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadow.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _avatar(a, avatar),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.scaled(AppText.headingLg, isTablet)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (a.subtitle.isNotEmpty)
                        Text(
                          a.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.scaled(AppText.body, isTablet)
                              .copyWith(color: AppColors.inkMuted),
                        ),
                      if (a.code != null)
                        Text(
                          'ID: ${a.code}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.scaled(AppText.body, isTablet)
                              .copyWith(color: AppColors.inkFaint),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(
              color: AppColors.border,
              height: AppSpace.section,
            ),
            // No direction, deliberately. Which check turns out to be the
            // arrival is decided when the day closes, so the terminal states
            // that a check happened and at what time, and never calls it an
            // entry.
            _cardRow(
              icon: recorded ? Icons.check_circle_outline : Icons.history,
              label: recorded ? 'Đã chấm công:' : 'Bạn vừa chấm công rồi:',
              value: a.time,
              valueColor: accent,
              isTablet: isTablet,
            ),
            if (a.address != null)
              _cardRow(
                icon: Icons.place_outlined,
                label: null,
                value: a.address!,
                isTablet: isTablet,
              ),
          ],
        ),
      ),
    );
  }

  /// The person's enrolled portrait, in three descending degrees of certainty.
  ///
  /// The registered face first: it is the picture HR put on the record, it is
  /// the same one every other screen in the app shows for this person, and it
  /// is lit and framed properly. Failing that -- nobody enrolled an image, or
  /// the station route refused -- the face cut out of the frame that just
  /// recognised them, which is at least certainly them. Failing both, the
  /// initial, because a generic silhouette says nothing at all.
  Widget _avatar(_Announcement a, double size) {
    final shot = a.shot;
    final initial = Container(
      width: size,
      height: size,
      color: AppColors.border,
      alignment: Alignment.center,
      child: Text(
        a.name.characters.firstOrNull?.toUpperCase() ?? '?',
        style: AppText.headingLg.copyWith(color: AppColors.inkMuted),
      ),
    );

    return AuthImage.stationFace(
      a.employeeId,
      size: size,
      fallback: shot == null
          ? initial
          : CustomPaint(size: Size.square(size), painter: _FaceCropPainter(shot)),
    );
  }

  /// One labelled fact under the divider. [label] is null on the line that is
  /// all value -- the address -- which then runs the full width of the card
  /// instead of being squeezed into the value column.
  Widget _cardRow({
    required IconData icon,
    required String? label,
    required String value,
    required bool isTablet,
    Color? valueColor,
  }) {
    final labelStyle = AppText.scaled(AppText.body, isTablet)
        .copyWith(color: AppColors.inkMuted);
    final valueStyle = AppText.scaled(AppText.bodyStrong, isTablet)
        .copyWith(color: valueColor);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Boxed to one line of the type so the marker centres on the first
          // line rather than on the row: an address long enough to wrap would
          // otherwise drag it half a line down.
          SizedBox(
            height: (valueStyle.fontSize ?? 0) * (valueStyle.height ?? 1),
            child: Icon(
              icon,
              size: valueStyle.fontSize,
              color: valueColor ?? AppColors.inkFaint,
            ),
          ),
          const SizedBox(width: AppSpace.md),
          if (label != null) ...[
            Text(label, style: labelStyle),
            const SizedBox(width: AppSpace.sm),
          ],
          Expanded(child: Text(value, style: valueStyle)),
        ],
      ),
    );
  }

  /// A fault with the unit itself, which no one at the door can act on -- so it
  /// is stated plainly and left up until the next successful frame.
  ///
  /// Red only when the unit really is refused. A run of dropped uploads is
  /// amber: the network is a thing that comes back, and painting it in the
  /// colour of a rejection on a screen people walk up to is how a working
  /// terminal comes to look broken.
  Widget _deviceErrorCard(String message, bool isTablet) {
    final tone = _deviceErrorIsFault ? AppColors.danger : AppColors.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: _CameraInk.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tone, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            _deviceErrorIsFault ? Icons.error_outline : Icons.cloud_off_outlined,
            size: 22,
            color: tone,
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Text(
              message,
              style: AppText.scaled(
                AppText.prose,
                isTablet,
              ).copyWith(color: _CameraInk.on),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws one rectangle of a decoded frame into the whole of its box.
///
/// `drawImageRect` rather than a cropped copy of the bytes: the frame is already
/// on the GPU, the crop is one draw call, and nothing has to be re-encoded on a
/// screen that is producing a new frame every second.
class _FaceCropPainter extends CustomPainter {
  const _FaceCropPainter(this.shot);

  final _FaceShot shot;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      shot.frame,
      shot.rect,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _FaceCropPainter oldDelegate) =>
      oldDelegate.shot != shot;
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

    // Independent axes on purpose: the sensor is rotated, so the preview's width
    // scales against its height and one uniform factor would track neither.
    double scaleX = screenSize.width / previewSize.height;
    double scaleY = screenSize.height / previewSize.width;

    // The brackets repaint every vsync while a face is in frame. The boundary
    // keeps that off the layer the confirmation panel is drawn into.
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

    // One hue, and a cool one. This pulses at 1Hz for as long as a face is in
    // frame, and the brand magenta it used to fade through reads as a red
    // flash over skin tones -- on a door terminal a blinking red anything says
    // "rejected", which is the opposite of what a detected face means.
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

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
