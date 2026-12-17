import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api/api.dart';
import '../api/endpoints/attendance_endpoints.dart' show AttendanceEndpoints;
import '../services/attestation/attest_messages.dart';
import '../services/attestation/attestation.dart';
import '../services/check_location.dart';
import '../utils/camera_frame.dart';
import '../utils/camera_input.dart';
import '../utils/camera_lifecycle.dart';
import '../utils/route_observer.dart';
import '../widgets/location_panel.dart';
import '../widgets/widgets.dart';

final FlutterTts flutterTts = FlutterTts();

List<CameraDescription>? cameras;

/// What the screen is waiting on between the auto-capture and the result.
enum _Capture { locating, sending }

/// Which of the two things the server can say came back. Drives the accent on
/// the result card; the wording itself is composed from [CheckOutcome].
///
/// There was a third, `duplicate`, for a check the 60-second debounce absorbed.
/// This screen no longer distinguishes it: the person tapped Chấm công and their
/// attendance is on the record, so a separate card saying otherwise was noise.
/// The kiosk keeps its own equivalent, where a queue makes the distinction worth
/// drawing.
enum _ResultKind { recorded, failed }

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

  Color get color => tone?.fg ?? CameraInk.onFaint;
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
    with WidgetsBindingObserver, RouteAware, CameraLifecycle {
  /// The thumbnail edge in the result card, and the width the captured JPEG is
  /// decoded to — a full ResolutionPreset.medium frame held at full size while
  /// the stream is still running is a real spike on a low-end handset.
  static const double _thumbSize = 60;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  bool _isSending = false;
  Uint8List? _lastImage;
  int _frameSkipCounter = 0;
  bool _showOverlay = false;
  bool _hasFaceDetected = false;
  static const int _frameSkipLimit = 3;
  static const int _detectionIntervalMs = 1000;
  DateTime _lastDetectionTime = DateTime.now().subtract(
    const Duration(milliseconds: _detectionIntervalMs),
  );

  _Capture? _capture;

  /// The result card's content, one line per element. Kept as parts rather than
  /// a single composed string so each line can be styled, and derived from the
  /// [CheckOutcome] fields rather than parsed back out of the message. The
  /// Vietnamese wording is what this screen has always shown, word for word;
  /// only the leading emoji is gone, and [_ResultLine.icon] says what it said.
  List<_ResultLine> _resultLines = const [];
  _ResultKind? _resultKind;

  /// Followed for as long as this screen is open; see `check_location.dart`.
  /// The address is looked up from the same fixes and shown on the result card
  /// only when it belongs to the fix the check was sent with.
  ///
  /// It also says whether location is ready for a check at all. While it is
  /// not, the hint gives way to a panel that says what is missing, and no
  /// frame is sent.
  late final CheckAddress _address = CheckAddress(onChanged: _onAddress);
  late final CheckLocation _location = CheckLocation(
    onFix: _address.offer,
    onStateChanged: _onLocationState,
  );

  /// Location became ready, or stopped being ready, or the panel's button is
  /// at work: the panel comes or goes. Brackets drawn before a block would
  /// stay frozen on screen, since no frame is looked at while it lasts.
  void _onLocationState() {
    if (!mounted) return;
    setState(() {
      if (_location.blocksChecks) {
        _hasFaceDetected = false;
        _facesDetected = [];
      }
    });
  }

  /// The fix the check was sent with, or null when it went without one.
  CheckFix? _sentFix;

  /// Why the last check could not be attested and was not sent, or null.
  ///
  /// While it is set the hint gives way to a panel that says so, with a button
  /// to try again, and no frame is looked at: trying again by itself once a
  /// second would ask Google or Apple once a second for an answer that has
  /// just failed, and report the same failure each time.
  String? _attestBlock;

  /// Another route covers this screen, so the location stays paused even if the
  /// app goes to the background and comes back.
  bool _covered = false;

  /// A late address replaces the coordinates on a card that is still up.
  void _onAddress(String? address) {
    final fix = _sentFix;
    if (!mounted ||
        fix == null ||
        _resultKind != _ResultKind.recorded ||
        _resultLines.length < 2) {
      return;
    }
    setState(() {
      _resultLines = [
        _resultLines.first,
        _ResultLine(_address.placeFor(fix), icon: Icons.place_outlined),
      ];
    });
  }
  List<Face> _facesDetected = [];

  /// The server has said this account has no enrolled face.
  ///
  /// A fact about the account rather than about the frame, which is why it is
  /// separate from [_missesInARow] and why nothing resets it: the signed-in
  /// identity cannot change while this screen is up, so no later frame can make
  /// it false. It short-circuits the escalation clock, which otherwise required
  /// six unbroken seconds of face-in-frame to reach the same conclusion and in
  /// practice never got there.
  bool _notEnrolled = false;

  /// The server has answered this person's check, and the screen is closing.
  ///
  /// Not a rate limit. Somebody who has just checked in is still standing in
  /// front of their own phone reading the confirmation -- that is what anyone
  /// would do, and the camera going on recognising them is correct. What is
  /// wrong is asking again: the job is done, the page is already animating out,
  /// and the only thing a second answer can do is make the first one worse.
  ///
  /// It did. The debounce absorbs a repeat and replies without a `logged_at`,
  /// so the card that read "Đã chấm công 17:01:15" was repainted as a bare "Đã
  /// chấm công" a second later -- the confirmed time vanishing in front of the
  /// person it was confirming. The server was also doing two or three full
  /// detect-and-embed passes for every real check, which the log shows plainly,
  /// but that is the smaller half of it.
  bool _completed = false;

  /// Fired once. `mounted` is not the same as "this route is still on top": it
  /// stays true for the whole exit transition, so a delayed pop could remove
  /// the screen underneath after the user had already tapped back.
  bool _popped = false;

  /// A 403 has been answered, and its dialog is up or has been.
  ///
  /// Nothing pauses the capture loop while a dialog is on screen -- this page
  /// subscribes to the route observer but implements none of its callbacks --
  /// so without this the next frame a second later asked the same settled
  /// question and pushed a second dialog on top of the last, once a second for
  /// as long as somebody stood in front of the camera. One answer, one dialog.
  ///
  /// Never reset: a mismatch ends this page, so there is no run to resume.
  bool _mismatchShown = false;

  /// When the current unbroken run of face-in-frame began, so the hint can
  /// escalate on how long recognition has been failing rather than on how many
  /// times it has.
  DateTime? _faceSinceAt;
  DateTime? _lastFaceAt;

  /// Consecutive answers of "cannot use this frame", NOT elapsed time.
  ///
  /// This used to be a clock measured from `_faceSinceAt` -- when the face
  /// entered the frame -- which sounds equivalent and is not. Waiting for a GPS
  /// fix took up to about sixteen seconds then (eight now) with the face in
  /// shot the whole time,
  /// so the FIRST 422 to arrive after it already read as "six seconds of
  /// failure". One blurred frame then told a properly enrolled employee that
  /// their account has no face and stopped uploading entirely, with no way back
  /// but to take the phone away from their face for a second and a half --
  /// which nothing on screen tells them to do.
  ///
  /// Counting the failures themselves cannot make that mistake. `home_page`
  /// reached the same conclusion earlier and for the same reason.
  int _missesInARow = 0;

  static const int _repositionAfterMisses = 3;
  static const int _notEnrolledAfterMisses = 6;
  static const Duration _faceLostAfter = Duration(milliseconds: 1500);

  /// Stop uploading once the screen has concluded the face is not enrolled.
  ///
  /// Every frame costs the server a full detect-and-embed, and this screen was
  /// posting one a second for as long as somebody stood in front of it -- so a
  /// person whose face is not enrolled generated an unbounded stream of 422s
  /// that could never turn into anything. Nothing about the answer changes by
  /// asking again, so it stops asking and waits for a different person: the
  /// clock resets when the frame has been empty for [_faceLostAfter].
  bool get _givenUp =>
      _notEnrolled ||
      _completed ||
      _missesInARow >= _notEnrolledAfterMisses;

  bool get _showResult => _showOverlay && _resultLines.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A fresh challenge, and the token provider or key ready, while the
    // camera starts and the person lines up: the check itself then waits a
    // few hundred milliseconds for its token at most.
    _warmUpAttestation();
    // The location follows the permission request rather than racing it, so
    // the user is not shown two location dialogs at once.
    _requestPermissions().then((_) {
      if (!mounted) return;
      initializeCamera();
      _location.start();
    });
  }

  void _warmUpAttestation() {
    final subject = AttestSubject.signedIn;
    if (subject != null) {
      unawaited(AppAttestation.instance.warmUp(subject));
    }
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

    // The camera is released by CameraLifecycle.dispose, queued behind any
    // camera operation still in flight. Disposing it here as well, unawaited,
    // is what let the close overlap a watchdog rebuild and crash the process.

    _faceDetector.close();
    _location.dispose();
    _address.close();
    flutterTts.stop();
    super.dispose();
  }

  /// The location is followed only while this screen is in front: paused with
  /// the camera when the app goes to the background or another route covers
  /// it, and started again when it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    _location.appInactive = state == AppLifecycleState.inactive;
    if (state == AppLifecycleState.resumed) {
      if (!_covered) _location.resume();
      // The challenge may have run out while the app was away, and the
      // emergency switch may have changed.
      _warmUpAttestation();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _location.pause();
    }
  }

  @override
  void didPushNext() {
    super.didPushNext();
    _covered = true;
    _location.pause();
  }

  @override
  void didPopNext() {
    super.didPopNext();
    _covered = false;
    _location.resume();
  }

  /// Re-open the camera when this route comes back to the front.
  ///
  /// The subscription in `didChangeDependencies` existed already but no callback
  /// was implemented, and `RouteAware`'s defaults are empty -- so it did nothing
  /// at all. Three screens in this app open the camera, and whichever is pushed
  /// on top of this one takes the device away; coming back left a controller
  /// that had been torn down underneath us and a preview that never returned.
  Future<void> _requestPermissions() async {
    var cameraStatus = await Permission.camera.request();
    // Not requested when approximate or precise location is already granted:
    // on Android 12+ a request over approximate-only permission shows the
    // "change to precise?" dialog at every opening of this screen.
    await requestLocationPermissionIfNeeded();
    var storageStatus = await Permission.storage.request();
    if (kDebugMode) {
      print("Camera permission: $cameraStatus");
      print("Storage permission: $storageStatus");
    }
  }

  /// Forget a conclusion reached while this screen was away.
  ///
  /// [_notEnrolled] is a fact about the account, and the account cannot change
  /// while this page is up -- but its ENROLMENT can. If HR registers this
  /// person's face while the app sits in the background, coming back to a live
  /// preview that will never upload again, still saying "liên hệ bộ phận nhân
  /// sự", is wrong. Leaving and re-entering the page already fixed it; this
  /// makes simply returning enough.
  ///
  /// A completed check is not re-armed: that screen is on its way out.
  @override
  void onCameraResumed() {
    if (_completed) return;
    if (!_notEnrolled && _missesInARow == 0) return;
    setState(() {
      _notEnrolled = false;
      _missesInARow = 0;
    });
  }

  /// No rebuild while a check is waiting for a fix or for the server. The
  /// emulator's stream has been seen to stall for most of that wait, and a
  /// rebuild then lands a second before the screen closes.
  @override
  bool get mayRebuildCamera => !_isSending;

  @override
  Future<void> onCameraFrame(CameraImage image) async {
    if (!isCameraStreamActive) return;
    if (_isSending) return;
    // Location is not ready, or the last check could not be attested: nothing
    // may be sent, so nothing is looked for. The panel says why, and the
    // preview keeps running behind it.
    if (_location.blocksChecks || _attestBlock != null) return;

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

    // Whether THIS frame took the right to send. Only the frame that did may
    // give it back: a frame that returns early (no face, nothing to send) must
    // not clear the flag while an earlier frame's check is still waiting for a
    // fix or for the server, or the next frame starts a second check.
    var claimed = false;
    try {
      final frameRotation = uprightRotation(cameraController!.description);
      final inputImage = inputImageFromCamera(image, frameRotation);
      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);
      // Location may have stopped being ready while the detector ran. The
      // panel is up then: this frame is neither shown nor sent, or its
      // brackets would stay frozen on the face behind the panel.
      if (_location.blocksChecks || _attestBlock != null) return;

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
            // A different person is about to stand here. They start clean.
            _missesInARow = 0;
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
      //
      // `_mismatchShown` is checked here as well as at the call site because
      // backgrounding the app and returning restarts the stream from
      // `didChangeAppLifecycleState`, which would otherwise resume posting
      // frames that can only 403 again behind the dialog.
      //
      // `_isSending` is checked again here: another frame may have claimed it
      // while the detector above was being awaited.
      if (_givenUp || _mismatchShown || _isSending) return;

      _isSending = true;
      claimed = true;
      await _sendCheck(image, frameRotation);
    } catch (e, st) {
      if (kDebugMode) {
        print("Error in onCameraFrame: $e\n$st");
      }
      if (!mounted) return;
      setState(() {
        _hasFaceDetected = false;
      });
    } finally {
      if (claimed) _isSending = false;
    }
  }

  /// Capture one frame and submit it as a check.
  ///
  /// No direction, no user name, no client-supplied timestamp: the server records
  /// the instant itself, from the database clock, so a handset with a drifting
  /// clock cannot file a check under the wrong business day.
  Future<void> _sendCheck(CameraImage frame, int rotation) async {
    if (cameraController == null || !cameraController!.value.isInitialized) {
      if (!mounted) return;
      setState(() {});
      return;
    }

    try {
      // Encoded from the frame the detector just judged, never
      // `takePicture()`. This was the last caller of it left in the app -- the
      // kiosk and the enrolment screen were moved off it deliberately -- and it
      // is what crashed the process twice this afternoon.
      //
      // A still capture runs its own request through the camera HAL and the
      // plugin calls `unlockAutoFocus()` from the completion callback. That
      // callback checks whether the capture session is null and NOT whether the
      // device is closed, and it catches only CameraAccessException -- so if the
      // controller has been disposed in between, an IllegalStateException lands
      // on the CameraBackground thread, uncaught, and kills the process. This
      // screen disposes its controller a second after a successful check, on the
      // way out, which is squarely inside that window. The same race replied
      // twice on the platform channel and produced "Reply already submitted".
      //
      // Encoding the stream frame removes the still capture entirely, and with
      // it the shutter lag, the focus hunt and the mis-decoded red preview
      // frame that `encodePreviewFrame` was written to avoid.
      final jpeg = await encodePreviewFrame(frame, rotation: rotation);
      if (jpeg == null) {
        if (kDebugMode) print('Could not encode the frame; skipping this one');
        return;
      }

      // Location is attached when a fresh fix is available. Only a fix taken
      // moments ago and accurate to a few tens of metres is used at once;
      // without one this waits a few seconds for a new fix, and says so on the
      // hint strip while it does.
      final fix = await _location.fixForCheck(
        onWaiting: () => _setCapture(_Capture.locating),
      );
      // Without one, location must still be on for the check to go: the
      // platform is asked again now, and with permission refused or location
      // switched off (or Play services' dialog refused meanwhile) the panel
      // comes up and nothing is sent. With location on and simply no fix in
      // time, the check goes without coordinates.
      if (fix == null && await _location.blockedWithoutFix()) {
        traceLocation('phone check not sent: location ${_location.state.name}');
        return;
      }
      // Why there is no position, for the record (`location_missing`). Any
      // phone check without coordinates is marked "Không có vị trí" for a
      // group with an office, whatever the reason.
      final missing = fix == null ? await _location.missingReason() : null;
      traceLocation(
        'phone check sends: ${fix ?? 'no coordinates, ${missing?.wire ?? 'reason unknown'}'}',
      );
      _sentFix = fix;
      // Looked up for whatever the check carries, accurate or not: the card
      // shows the address of the place the check was sent from.
      if (fix != null) _address.offer(fix);

      _setCapture(_Capture.sending);

      // Made once: the attestation is bound to a hash of these very strings
      // and of these very bytes, and the upload sends the same ones.
      final fields = AttendanceEndpoints.locationFields(
        fix?.latitude,
        fix?.longitude,
        accuracy: fix?.accuracy,
        age: fix?.age,
        mocked: fix?.mocked,
        missing: missing,
      );
      final outcome = await AppAttestation.instance.sendCheck(
        image: jpeg,
        fields: fields,
        send: (attest) => Api.attendance.sendMobileCheck(
          image: jpeg,
          fields: fields,
          attest: attest,
        ),
      );

      if (!mounted) return;

      // The job is done and the screen closes in a moment. From here the camera
      // is left exactly as it is until dispose: a watchdog rebuild in this last
      // second put a close and a reopen right on top of the screen's own close.
      retireCamera();

      // `recorded: false` gets the same answer as `true`, deliberately.
      //
      // It means the debounce absorbed a second check inside the same minute.
      // That is a detail of how the row is written, not something the person
      // holding the phone did or can act on: they tapped Chấm công, and their
      // attendance is on the record either way. Reporting it put an extra card
      // in front of somebody one second after showing them a tick, to tell them
      // nothing they could use.
      //
      // The kiosk still separates the two, and should: it faces a queue, and
      // "Bạn vừa chấm công rồi" is what stops one person standing there waiting
      // for a second tick while everybody behind them waits too.
      //
      // The time is omitted rather than blank when the server did not send one,
      // which is the debounce case -- no row was written, so there is no moment
      // to name.
      final time = outcome.loggedAt == null
          ? ''
          : ' ${DateFormat('HH:mm:ss').format(outcome.loggedAt!)}';
      // The place this check was sent from, never an earlier one: the address
      // when it is known and near the fix, otherwise the coordinates and their
      // accuracy; "Không rõ vị trí" only for a check that carried no fix.
      final where = _address.placeFor(fix);

      setState(() {
        // Recognised, so the run of misses is over -- and so is this screen's
        // job. See [_completed].
        _missesInARow = 0;
        _completed = true;
        _lastImage = jpeg;
        _resultKind = _ResultKind.recorded;
        _resultLines = [
          _ResultLine(
            'Đã chấm công$time',
            icon: Icons.check_circle_outline,
            tone: AzTone.success,
          ),
          // No match score. It was the one number on this card an employee could
          // not act on, and a percentage shown beside somebody's own attendance
          // is an invitation to argue with the recogniser about a figure that
          // decides nothing -- the check is already recorded by the time this is
          // drawn. It is still on the record and still visible where it is
          // useful: `logs_page` shows it to HR against each check.
          _ResultLine(where, icon: Icons.place_outlined),
        ];
        _showOverlay = true;
      });

      // Spoken only for a check that actually wrote a row. Greeting somebody
      // again for one the debounce swallowed is the same noise in another
      // medium.
      if (outcome.recorded) {
        await _sayHello(Session.instance.employee?.displayName ?? 'bạn');
        if (!mounted) return;
      }
      _popSoon(const Duration(seconds: 1));
      return;
    } on AttestRefusal catch (refusal) {
      // Not attested, so not sent (or refused for it). The panel says why
      // until the person asks to try again.
      if (!mounted) return;
      setState(() {
        _attestBlock = refusal.message;
        _hasFaceDetected = false;
        _facesDetected = [];
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      // This version is too old for the server. The update dialog is already
      // over this screen (`ApiClient.onUpgradeRequired`); a red card under it
      // would only repeat it.
      if (error.isUpgradeRequired) return;

      if (error.isForbidden) {
        // The signed-in identity is authoritative and the face has to agree with
        // it. v1 compared the recognised name against a client-supplied string.
        //
        // A 403 is a settled answer -- this face is not this account, and no
        // further frame of the same person can change that -- so it is asked
        // once and it ends the page. The guard and the stopped stream are what
        // make that true: the capture loop runs on regardless of what is on
        // screen, so the previous version pushed one of these dialogs a second
        // until the user gave up, and every OK tap then ate two routes off the
        // stack instead of one.
        if (_mismatchShown) return;
        _mismatchShown = true;
        retireCamera();
        stopCameraStream();

        // Taken before the await, because this State's `context` is what the
        // pop below cannot use once the dialog has closed the page over it.
        final navigator = Navigator.of(context);

        await showDialog<void>(
          context: context,
          // Barrier-dismissible, as it has always been.
          builder: (dialogContext) => AlertDialog(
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
                // The dialog's own context. Popping the page's navigator from
                // in here took the route *under* the dialog rather than the
                // dialog itself -- so the second pop of the pair ate whatever
                // was beneath, which is how repeated taps walked the user back
                // to the home screen -- and once the page had gone it threw on
                // a deactivated ancestor, leaving a dialog nothing could close.
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          ),
        );

        // Whatever closed the dialog -- the button, the barrier or the system
        // back gesture -- leaves the camera. This is a behaviour change on the
        // barrier and the back gesture, which used to drop the user back onto
        // the running camera: with the analysis stream stopped that is now a
        // live preview that can never produce another answer, and leaving them
        // there to watch it would be worse than the 403 loop it replaces.
        // This is the one pop; there is no longer a pair of them to get wrong.
        if (!mounted) return;
        navigator.pop(false);
        return;
      }

      // 422 means the frame could not be used -- no face, or nobody recognised.
      // That is the ordinary state of a camera pointed at somebody who has not
      // lined up yet, and the screen re-captures about once a second, so
      // rendering it as a red error card made the whole screen flash red for as
      // long as recognition kept missing. It now says nothing here and lets the
      // hint strip escalate instead: keep trying, then reposition, then tell
      // them their face is not enrolled.
      // Terminal, and separated from the rest of 422 for that reason. The
      // escalation below is a clock: it needs the face to stay in frame for six
      // unbroken seconds before it will say the account is not enrolled, and
      // `_faceSinceAt` restarts the moment the face slips out. Somebody signed
      // in on an account with no enrolled face never sat still that long, so the
      // hint stayed on its default branch -- "Đã nhận diện khuôn mặt, giữ yên",
      // which is not true of them -- alternating with "Đang gửi chấm công ..."
      // once a second for as long as they stood there. Reported from the admin
      // account, which has no face and never will.
      //
      // No frame can change this answer, so the screen stops asking rather than
      // waiting out a timer that will never elapse.
      if (error.isNoFaceEnrolled) {
        setState(() {
          _notEnrolled = true;
        });
        return;
      }

      if (error.isUnprocessable) {
        setState(() {
          _missesInARow++;
        });
        return;
      }

      // Counted as a miss too, so a server that is down or unreachable stops
      // the loop instead of painting a red card on and off once a second for as
      // long as somebody stands there -- which reads, from a hand's length away,
      // as the app rejecting them over and over.
      setState(() {
        _missesInARow++;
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
              // Fills the box by cropping, never by stretching.
              //
              // This used to hand `CameraPreview` the Stack's tight constraints
              // and let the sensor frame be pulled to whatever shape the screen
              // is. `CameraPreview` wraps itself in an `AspectRatio` and so did
              // the code here, but neither can do anything under tight
              // constraints, so both were inert and every face came out
              // elongated -- 26% on the 800x1340 tablet, 47% on a 1080x2124
              // handset, which is where it was finally noticed.
              //
              // A `SizedBox` at the sensor's own rotated dimensions gives the
              // preview the loose box it needs, and `BoxFit.cover` scales that
              // box up on ONE factor until it covers the screen. What does not
              // fit is clipped, which is the right trade at a camera: losing a
              // strip of the edges costs nothing, and the face in the middle
              // keeps its proportions.
              //
              // `_FacePainter` reproduces exactly this transform. The two must
              // be changed together or the brackets slide off the faces.
              Builder(
                key: const ValueKey('preview'),
                builder: (context) {
                  if (!mounted ||
                      isCameraDisposed ||
                      cameraController == null ||
                      !cameraController!.value.isInitialized) {
                    return cameraFailed
                        ? _cameraUnavailable(isTablet)
                        : _cameraStarting();
                  }
                  return CameraPreviewBox(controller: cameraController!);
                },
              ),

              // Every child of this Stack carries a key. The bracket overlay is
              // mounted by a bare `if`, so without keys each face-detect flip
              // shifts the index of its siblings, Flutter matches the wrong
              // elements, and the glow AnimationController and the result
              // card's entry animation are torn down and restarted mid-flight.
              DecoratedBox(
                key: const ValueKey('scrim'),
                decoration: BoxDecoration(gradient: CameraInk.scrim),
              ),

              // None while the location panel is up: nothing is being looked
              // for, and a face marked as found would say otherwise.
              if (!_location.blocksChecks &&
                  _attestBlock == null &&
                  _hasFaceDetected &&
                  _facesDetected.isNotEmpty &&
                  cameraController != null &&
                  cameraController!.value.isInitialized)
                FaceBoundingBox(
                  key: const ValueKey('brackets'),
                  faces: _facesDetected,
                  cameraController: cameraController!,
                  isFrontCamera:
                      cameraController!.description.lensDirection ==
                      CameraLensDirection.front,
                ),

              Positioned(
                key: const ValueKey('back'),
                top: AppSpace.sm,
                left: gutter,
                child: AzCircleButton(
                  icon: Icons.arrow_back,
                  tooltip: 'Quay lại',
                  background: CameraInk.chip,
                  foreground: CameraInk.on,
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
                child:
                    _locationPanel(isTablet) ??
                    _attestPanel(isTablet) ??
                    _hintStrip(isTablet),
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
  /// failure state: see [cameraFailed].
  Widget _cameraStarting() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(strokeWidth: 2.5, color: CameraInk.on),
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
              color: CameraInk.onFaint,
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              'Check camera',
              textAlign: TextAlign.center,
              style: AppText.scaled(
                AppText.headingSm,
                isTablet,
              ).copyWith(color: CameraInk.on),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Không truy cập được camera. Kiểm tra quyền camera trong cài đặt thiết bị.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: CameraInk.onFaint),
            ),
          ],
        ),
      ),
    );
  }

  /// What stops checks while location is not ready, with the button that fixes
  /// it, or null when nothing does. It takes the hint's place: a hint to look
  /// at the camera would be a promise the screen cannot keep.
  Widget? _locationPanel(bool isTablet) {
    if (!_location.blocksChecks) return null;
    final copy = locationPanelCopy(_location.state, defaultTargetPlatform);
    if (copy == null) return null;
    return LocationPanel(
      copy: copy,
      busy: _location.isResolving,
      isTablet: isTablet,
      onPressed: () => unawaited(_location.resolve()),
    );
  }

  /// Why the last check was not sent for want of an attestation, with the
  /// button that tries again, or null when nothing stops a check.
  Widget? _attestPanel(bool isTablet) {
    final message = _attestBlock;
    if (message == null) return null;
    return LocationPanel(
      copy: LocationPanelCopy(message, AttestText.retry),
      icon: Icons.gpp_maybe_outlined,
      isTablet: isTablet,
      onPressed: () {
        setState(() => _attestBlock = null);
        // Asked again rather than trusted: the switch may be on by now.
        _warmUpAttestation();
      },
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
              color: CameraInk.chip,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: _hintIsWarning ? AppColors.warning : CameraInk.hairline,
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
                          color: CameraInk.on,
                        )
                      : Icon(
                          _hintIcon,
                          size: 18,
                          color: _hintIsWarning
                              ? AppColors.warning
                              : CameraInk.on,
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
  /// True once the screen has concluded the account has no enrolled face --
  /// either because the server said so outright, or because the clock ran out.
  bool get _concludedNotEnrolled =>
      _notEnrolled || _missesInARow >= _notEnrolledAfterMisses;

  String get _hintLabel => switch (_capture) {
    // Ahead of everything, including the capture states: once this is settled
    // the screen has stopped uploading, so a stale "Đang gửi chấm công ..."
    // must not be left sitting on top of the one message that matters.
    _ when _concludedNotEnrolled =>
      'Tài khoản này chưa đăng ký khuôn mặt. Vui lòng liên hệ bộ phận nhân sự.',
    _Capture.locating => 'Đang lấy vị trí ...',
    _Capture.sending => 'Đang gửi chấm công ...',
    null when !_hasFaceDetected => 'Đưa khuôn mặt vào giữa khung',
    null when _missesInARow >= _repositionAfterMisses =>
      'Vui lòng nhìn thẳng vào camera, tránh ngược sáng',
    null => 'Đã nhận diện khuôn mặt, giữ yên',
  };

  IconData get _hintIcon {
    if (_concludedNotEnrolled) return Icons.person_off_outlined;
    if (!_hasFaceDetected) return Icons.center_focus_weak;
    if (_missesInARow >= _repositionAfterMisses) {
      return Icons.face_retouching_off;
    }
    return Icons.face_retouching_natural;
  }

  /// Amber once the screen has concluded the face is not enrolled. Nobody did
  /// anything wrong, so it never goes red.
  ///
  /// No longer requires a face in the frame: the conclusion is about the
  /// account, and hiding the only actionable message the moment somebody looks
  /// away is how it went unread.
  bool get _hintIsWarning => _concludedNotEnrolled;

  Color get _resultAccent => switch (_resultKind) {
    _ResultKind.recorded => AppColors.success,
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
        // lift off. See [CameraInk].
        decoration: BoxDecoration(
          color: CameraInk.card,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: CameraInk.hairline),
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
              style: AppText.chip.copyWith(color: CameraInk.onFaint),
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
        color: CameraInk.card,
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
                // From memory, not from a temp file: the frame is encoded in
                // this process now rather than written out by a still capture,
                // so there is no path on disk to read back.
                child: _lastImage != null
                    ? Image.memory(
                        _lastImage!,
                        fit: BoxFit.cover,
                        cacheWidth: (_thumbSize * ratio).round(),
                        gaplessPlayback: true,
                      )
                    : const Icon(Icons.person, size: 40, color: CameraInk.on),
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

  /// Leave, once, and only if this screen is still the one on top.
  ///
  /// The user may well have pressed back while the confirmation was up; popping
  /// then takes the screen BELOW this one and lands them two pages back, or on
  /// nothing at all.
  void _popSoon(Duration after) {
    Future.delayed(after, () {
      if (!mounted || _popped) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _popped = true;
      Navigator.pop(context, true);
    });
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
          ).copyWith(color: CameraInk.on)
        : AppText.meta.copyWith(color: CameraInk.onFaint);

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

