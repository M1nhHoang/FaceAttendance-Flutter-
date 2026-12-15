/// Where the device is at the moment of a check, and how much to trust it.
///
/// Both check screens (the employee's own camera and the kiosk) used to fetch
/// one position when they opened, starting from `getLastKnownPosition`, and
/// then reuse it for every check -- refreshed only by a 10- or 60-minute timer.
/// A check could therefore carry a fix that was many minutes old, taken
/// somewhere else, at low accuracy, and the server had no way to tell.
///
/// This replaces that with these rules:
///
/// * While a check screen is open, the position is followed continuously at
///   high accuracy. That also keeps the GPS warm, so a check does not wait for
///   a cold start.
/// * A check uses a fresh, accurate fix at once: at most [CheckLocation.maxAge]
///   old and with an accuracy of [CheckLocation.maxAccuracy] metres or better.
///   With none to hand it asks for a new one and waits at most
///   [CheckLocation.maxWait].
/// * If that wait ends without an accurate fix, the check still carries the
///   most accurate fix that is at most [CheckLocation.maxAge] old, with its
///   real accuracy, so whoever reads the record can judge it. That is what an
///   "approximate location" permission or a weak signal indoors produces.
/// * With precise permission nothing old is ever reused: no last-known
///   position, no periodic timer.
/// * With approximate permission only, Android hands the app a new position
///   only about once in ten minutes. When there is none from the last
///   [CheckLocation.maxAge], a check takes the newest position up to
///   [CheckLocation.reducedMaxAge] old, the platform's last-known one
///   included, and sends it with its real age.
///
/// No fix is not an error. With location on, a check that gets no fix in time
/// goes ahead without coordinates, which the server accepts.
///
/// Location switched on is required, though (decided 2026-12-10, phone and
/// kiosk alike): a check is sent only while [CheckLocation.state] does not
/// block it. That means a location permission (approximate is enough), the
/// location service on, and on Android with Play services "Google Location
/// Accuracy" on, which is what Play services' own settings dialog asks for when
/// a stream starts. While any of them is missing the screen shows a panel that
/// says which, with the one button that fixes it ([CheckLocation.resolve]), and
/// sends nothing; the moment it is fixed the panel goes and checks go again.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/models/enums.dart' show LocationMissing;

/// Whether the location flow writes its decisions to the log. Off unless the
/// app is built with `--dart-define=FA_TRACE_LOCATION=true`, so normal builds
/// log nothing from here. Read with `adb logcat -s flutter`.
const bool kTraceLocation = bool.fromEnvironment('FA_TRACE_LOCATION');

/// One line of the location trace; a no-op unless [kTraceLocation].
void traceLocation(String message) {
  if (kTraceLocation) debugPrint('FA_LOC $message');
}

/// One fix as it is sent with a check.
@immutable
class CheckFix {
  const CheckFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.age,
    required this.mocked,
  });

  final double latitude;
  final double longitude;

  /// Horizontal accuracy in metres, as the platform reported it.
  final double accuracy;

  /// Time from the fix to the moment this object was made, measured on this
  /// device. See [CheckLocation] for how it is measured.
  final Duration age;

  /// The OS reported that a mock provider supplied the fix. On Android that is
  /// what a fake-GPS app does.
  final bool mocked;

  @override
  String toString() =>
      'CheckFix($latitude, $longitude, accuracy ${accuracy.toStringAsFixed(1)} m, '
      'age ${age.inMilliseconds} ms${mocked ? ', mocked' : ''})';
}

/// Whether location is ready for a check, and when it is not, what is missing:
/// each blocking value is one panel on the check screens.
enum CheckLocationState {
  /// Not read yet. Blocks nothing: the first reading follows at once, and a
  /// check about to go without a position reads it itself.
  idle,

  /// Permission granted, the location service on, nothing refused.
  ready,

  /// No location permission, and the system can still ask for it.
  denied,

  /// Location permission refused for good (or restricted): only the app's
  /// page in the system settings can give it now. iOS says this after one
  /// refusal.
  deniedForever,

  /// The location service is switched off.
  serviceOff,

  /// Android: the user refused Play services' location-settings dialog
  /// ("Google Location Accuracy"). Remembered by this screen only, and shown
  /// again only when the user taps the panel's button.
  settingsRefused,

  /// The platform could not say (a call failed or never answered). Blocks
  /// nothing: a check is not stopped on a guess.
  unknown;

  /// Whether a check may not be sent in this state.
  bool get blocksChecks => switch (this) {
    denied || deniedForever || serviceOff || settingsRefused => true,
    idle || ready || unknown => false,
  };
}

/// What a check screen does about location permission when it opens.
enum LocationPermissionAction {
  /// Nothing is granted and the system may still ask: show the request.
  request,

  /// Approximate or precise location is granted already: ask nothing.
  skipGranted,

  /// Denied for good (or restricted): the system would not show a dialog.
  skipPermanentlyDenied,
}

/// Decides [LocationPermissionAction] from what the two plugins report.
///
/// permission_handler cannot be asked alone. On Android its location status
/// is the strictest of ACCESS_COARSE_LOCATION and ACCESS_FINE_LOCATION
/// (`PermissionManager.determinePermissionStatus` then `strictestStatus`), so
/// with approximate location only it reports `denied`, or `permanentlyDenied`
/// once fine has been refused. Requesting again on that answer is what showed
/// Android 12's "change to precise?" dialog at every opening.
///
/// geolocator's `checkPermission` answers `whileInUse` (or `always`) as soon as
/// any location permission in the manifest is granted, coarse included, so it
/// is the one that says "granted". On Android it answers `denied` both before
/// the first request and after a permanent refusal, so permission_handler,
/// which tells those two apart, is the one that says "permanently denied". On
/// iOS geolocator says `deniedForever` itself.
LocationPermissionAction locationPermissionAction({
  required LocationPermission geolocator,
  required PermissionStatus handler,
}) {
  if (geolocator == LocationPermission.whileInUse ||
      geolocator == LocationPermission.always) {
    return LocationPermissionAction.skipGranted;
  }
  if (geolocator == LocationPermission.deniedForever ||
      handler.isPermanentlyDenied ||
      handler.isRestricted) {
    return LocationPermissionAction.skipPermanentlyDenied;
  }
  return LocationPermissionAction.request;
}

/// Asks for location permission only when nothing is granted and the system
/// can still ask: never asked, or denied but not for good.
///
/// Both check screens call this as they open. If the state cannot be read, it
/// requests, as the screens always did before.
Future<void> requestLocationPermissionIfNeeded({
  LocationSource source = const GeolocatorLocationSource(),
}) async {
  LocationPermissionAction action;
  String seen;
  try {
    final geolocator = await source.checkPermission();
    final handler = await source.permissionStatus();
    action = locationPermissionAction(geolocator: geolocator, handler: handler);
    seen = 'geolocator ${geolocator.name}, permission_handler ${handler.name}';
  } catch (error) {
    action = LocationPermissionAction.request;
    seen = 'state unknown: $error';
  }
  switch (action) {
    case LocationPermissionAction.skipGranted:
      traceLocation('permission request skipped, already granted ($seen)');
    case LocationPermissionAction.skipPermanentlyDenied:
      traceLocation('permission request skipped, permanently denied ($seen)');
    case LocationPermissionAction.request:
      final answer = await source.requestPermission();
      traceLocation('permission request answered: location $answer');
  }
}

/// Where versions up to 1.0.5 saved that the user refused Play services'
/// location-settings dialog. They then switched every later screen, for good,
/// to the platform's own location provider, which never shows the dialog.
///
/// Reversed on 2026-12-10: "Google Location Accuracy" is now part of location
/// being on, a refusal is remembered by one screen only, and nothing switches
/// provider. The saved flag is not read by anything any more and is removed
/// ([forgetLegacySettingsRefusal]).
const String legacySettingsRefusalKey = 'location_settings_dialog_refused';

/// Removes the flag of [legacySettingsRefusalKey] that an older version may
/// have saved on this device. Called once at start; never throws.
Future<void> forgetLegacySettingsRefusal() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(legacySettingsRefusalKey)) {
      await prefs.remove(legacySettingsRefusalKey);
      traceLocation('saved settings refusal of an older version removed');
    }
  } catch (error) {
    traceLocation('saved settings refusal not removed: $error');
  }
}

/// The platform calls [CheckLocation] makes, so tests can replace them.
abstract class LocationSource {
  /// Which platform this is. Only Android has Play services' settings dialog,
  /// and the panels' words differ between Android and iOS.
  TargetPlatform get platform;

  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();

  /// permission_handler's reading of location permission. Asked only to tell
  /// a permission that can still be asked for from one refused for good,
  /// which geolocator cannot on Android; see [locationPermissionAction].
  Future<PermissionStatus> permissionStatus();

  /// Shows the system's location permission dialog, where it still can.
  Future<PermissionStatus> requestPermission();

  /// Opens this app's page in the system settings.
  Future<bool> openAppSettings();

  /// Opens the system's location settings.
  Future<bool> openLocationSettings();

  /// Whether the app holds only approximate (reduced accuracy) location:
  /// coarse without fine on Android 12+, "Precise Location" off on iOS 14+.
  /// False when it cannot be told.
  Future<bool> isReducedAccuracy();

  /// Continuous high-accuracy updates for as long as the subscription lives.
  ///
  /// On Android with Play services, starting it runs Play services' settings
  /// check, which shows the location-settings dialog when the settings need
  /// changing ("Google Location Accuracy" off, or location off altogether); a
  /// refusal arrives as a [LocationServiceDisabledException].
  Stream<Position> positionStream();

  /// One new high-accuracy fix, failing after [timeLimit]. Runs the same
  /// settings check as [positionStream].
  Future<Position> currentPosition(Duration timeLimit);

  /// The position the platform last had, without asking for a new one, or
  /// null when it has none. Shows no dialog.
  Future<Position?> lastKnownPosition();
}

/// [LocationSource] backed by geolocator.
class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  TargetPlatform get platform => defaultTargetPlatform;

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<PermissionStatus> permissionStatus() =>
      Permission.locationWhenInUse.status;

  @override
  Future<PermissionStatus> requestPermission() =>
      Permission.locationWhenInUse.request();

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  @override
  Future<bool> isReducedAccuracy() async {
    try {
      return await Geolocator.getLocationAccuracy() ==
          LocationAccuracyStatus.reduced;
    } catch (_) {
      return false;
    }
  }

  /// geolocator_android 5.2.1 (`FusedLocationClient.startPositionUpdates`)
  /// runs Play services' `checkLocationSettings` first. RESOLUTION_REQUIRED
  /// shows the dialog (`startResolutionForResult`), and a refusal comes back
  /// as LOCATION_SERVICES_DISABLED; SETTINGS_CHANGE_UNAVAILABLE, or no Play
  /// services at all (`LocationManagerClient`), just goes ahead, so such a
  /// device is never held up by the dialog.
  @override
  Stream<Position> positionStream() =>
      Geolocator.getPositionStream(locationSettings: _settings());

  @override
  Future<Position> currentPosition(Duration timeLimit) =>
      Geolocator.getCurrentPosition(
        locationSettings: _settings(timeLimit: timeLimit),
      );

  /// geolocator_android 5.2.1 answers this with Play services'
  /// `getLastLocation()`, which does not run the location-settings check, so
  /// this cannot show the "Google Location Accuracy" dialog.
  @override
  Future<Position?> lastKnownPosition() => Geolocator.getLastKnownPosition();

  /// High accuracy and no distance filter. The filter must stay at zero: a
  /// kiosk does not move, and with a filter it would stop receiving fixes, so
  /// the last one would age past [CheckLocation.maxAge] and every check would
  /// go without coordinates.
  static LocationSettings _settings({Duration? timeLimit}) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        // About one fix every two seconds: well inside the freshness window,
        // without asking the receiver for every fix it can produce.
        intervalDuration: const Duration(seconds: 2),
        timeLimit: timeLimit,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        // iOS would otherwise stop updates for a phone lying still on a desk.
        pauseLocationUpdatesAutomatically: false,
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      timeLimit: timeLimit,
    );
  }
}

/// Wall clock and monotonic clock, so tests can move time.
abstract class CheckClock {
  /// The device's wall clock, compared with the fix's own timestamp.
  DateTime now();

  /// A monotonic clock. Ages are carried forward on this one, so a wall clock
  /// that is corrected while the screen is open does not change them.
  Duration elapsed();
}

class SystemCheckClock implements CheckClock {
  SystemCheckClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  @override
  DateTime now() => DateTime.now();

  @override
  Duration elapsed() => _stopwatch.elapsed;
}

/// A fix as it arrived: the position, when it arrived on the monotonic clock,
/// and how old it already was on arrival.
class _Received {
  _Received(this.position, this.receivedAt, this.ageOnArrival);

  final Position position;
  final Duration receivedAt;
  final Duration ageOnArrival;
}

/// A tap on the panel's button that asks Play services to change the location
/// settings ([CheckLocation.resolve]): a new stream, whose settings check shows
/// Google's dialog when the settings need changing.
class _SettingsAttempt {
  _SettingsAttempt(this.kind);

  /// What the panel showed when the button was tapped: [CheckLocationState.serviceOff]
  /// or [CheckLocationState.settingsRefused]. The panel keeps showing it, with
  /// the button busy, until the attempt has an answer.
  final CheckLocationState kind;

  /// The app went inactive during the attempt: a dialog is, or was, in front.
  bool sawDialog = false;

  /// The attempt's stream reported an error; [CheckLocation._noteFailure] has
  /// the last word on what it meant.
  bool failed = false;

  /// Runs after the app came back from the dialog; see [CheckLocation.attemptGrace].
  Timer? grace;

  /// Runs from the tap; see [CheckLocation.attemptLimit].
  Timer? limit;

  void cancelTimers() {
    grace?.cancel();
    limit?.cancel();
  }
}

/// Follows the position while a check screen is open, picks the fix a check
/// may use, and says whether location is ready for a check at all. One
/// instance per screen.
///
/// Call [start] once permissions have been asked for, [pause] and [resume]
/// when the app goes to the background and comes back, and [dispose] when the
/// screen closes. At the moment of a check call [fixForCheck], and when it
/// comes back without a fix, [blockedWithoutFix]. The screen shows a panel
/// while [blocksChecks], with a button that calls [resolve].
///
/// **How the age is measured.** Entirely on this device: the fix's timestamp
/// is compared with the device's wall clock once, when the fix arrives, and
/// from then on the age grows on a monotonic clock. A fix stamped in the
/// future (the device clock is behind) counts as zero seconds old on arrival.
/// The age sent with a check is "fix to check", never "fix to server", so the
/// server needs no clock agreement with the phone.
class CheckLocation {
  CheckLocation({
    LocationSource? source,
    CheckClock? clock,
    this.maxAge = const Duration(seconds: 15),
    this.maxAccuracy = 50,
    this.maxWait = const Duration(seconds: 8),
    this.waitCooldown = const Duration(seconds: 60),
    this.reducedWait = const Duration(seconds: 4),
    this.reducedMaxAge = const Duration(minutes: 10),
    this.failureSettle = const Duration(seconds: 2),
    this.attemptGrace = const Duration(seconds: 1),
    this.attemptLimit = const Duration(seconds: 6),
    this.checkLimit,
    this.onFix,
    this.onStateChanged,
  }) : _source = source ?? const GeolocatorLocationSource(),
       _clock = clock ?? SystemCheckClock();

  final LocationSource _source;
  final CheckClock _clock;

  /// The oldest fix a check may use.
  final Duration maxAge;

  /// The worst accuracy, in metres, a check may use.
  final double maxAccuracy;

  /// The longest a check waits for a new fix when there is no fresh one.
  final Duration maxWait;

  /// After a wait has timed out, how long further checks go without waiting.
  ///
  /// A screen that cannot get a fix -- indoors, or a receiver that has given
  /// up -- would otherwise make every attempt wait the full [maxWait]: the
  /// employee screen retries about once a second while recognition misses,
  /// and the kiosk uploads for every person in the queue. The stream keeps
  /// running meanwhile, so the moment a fresh fix arrives it is used again.
  final Duration waitCooldown;

  /// The longest the one-off request for a fresh position may take when the app
  /// holds approximate location only. Shorter than [maxWait]: there is no
  /// accurate fix to wait for, only the platform's answer.
  final Duration reducedWait;

  /// The oldest fix a check may use when the app holds approximate location
  /// only, and then only when there is no fix at most [maxAge] old. Android
  /// hands such an app a new position only about once in ten minutes, so with
  /// [maxAge] alone most of its checks went without coordinates: on an
  /// Android 16 emulator the newest position on offer was about eight minutes
  /// old. The fix's real age goes with the check, so the record says how old
  /// the position was.
  final Duration reducedMaxAge;

  /// How long after a [LocationServiceDisabledException] to wait before asking
  /// whether the location service is on. When the user (or a kiosk's
  /// installer) switches location off, the stream reports the error at once
  /// while the platform still answers "on" for a moment; read straight away,
  /// that is taken for a refused settings dialog, and the screen would show
  /// "Google Location Accuracy" instead of "location off" -- and keep it, since
  /// a refusal is only asked about again when the user taps. Waited out, a
  /// real switch-off reads as off.
  final Duration failureSettle;

  /// After the app comes back from Play services' dialog, how long to wait for
  /// a refusal before the panel's request counts as accepted. A refusal is
  /// delivered before the app is resumed (`onActivityResult` runs before
  /// `onResume`), so this is only a margin; a fix arriving ends it sooner.
  final Duration attemptGrace;

  /// How long a request from the panel's button waits for anything at all --
  /// a dialog, an error, a fix -- before deciding without one: no dialog and
  /// no error means the settings were fine after all. On Android with location
  /// switched off and no dialog possible (no Play services), it opens the
  /// system's location settings instead.
  final Duration attemptLimit;

  /// The longest [fixForCheck] may take altogether, whatever the platform
  /// calls underneath do. Defaults to [maxWait] plus two seconds. When it runs
  /// out, the check goes with what [bestRecentFix] has, or without coordinates.
  final Duration? checkLimit;

  /// Called with every fix accurate enough for a check, as it arrives. The
  /// screens use it to look up the address they show.
  final void Function(CheckFix fix)? onFix;

  /// Called whenever [state] or [isResolving] changes, so the screen can show
  /// or take away its panel. Never called after [dispose].
  final void Function()? onStateChanged;

  /// What the platform said when it was last asked: permission, the switch.
  CheckLocationState _platform = CheckLocationState.idle;

  /// Whether location is ready for a check, and what is missing when it is not.
  ///
  /// The platform's own answer first (permission, then the switch); with both
  /// fine, [CheckLocationState.settingsRefused] after a refusal of Play
  /// services' dialog. While a request from the panel's button is under way the
  /// panel keeps what it showed when it was tapped.
  CheckLocationState get state {
    final attempt = _attempt;
    if (attempt != null) return attempt.kind;
    if (_platform == CheckLocationState.ready && _refused) {
      return CheckLocationState.settingsRefused;
    }
    return _platform;
  }

  /// The panel's button is at work: the permission dialog is up, or a request
  /// to Play services has not been answered yet.
  bool get isResolving => _attempt != null || _requestingPermission;

  /// Whether the screen must not send a check now.
  bool get blocksChecks => isResolving || state.blocksChecks;

  /// The app holds only approximate location, as of the last [_refreshState].
  /// No fix of [maxAccuracy] metres can then ever arrive -- the platform
  /// reports about 2000 m -- and it delivers stream updates only about once
  /// in ten minutes, so a check does not wait for one, and accepts one up to
  /// [reducedMaxAge] old; see [fixForCheck].
  bool _reduced = false;
  bool get isReducedAccuracy => _reduced;

  StreamSubscription<Position>? _subscription;
  _Received? _latest;

  /// Every fix that has arrived and has not yet passed [_keepFor], so the best
  /// of them can be chosen when no fix is accurate enough. Pruned on arrival
  /// and on every read.
  final List<_Received> _recent = [];
  Duration? _lastWaitFailedAt;
  Future<void>? _reducedRequest;
  Future<void>? _lastKnownLookup;

  /// How long a fix is kept for a check: [maxAge], or [reducedMaxAge] while
  /// the app holds approximate location only.
  Duration get _keepFor =>
      _reduced && reducedMaxAge > maxAge ? reducedMaxAge : maxAge;

  /// The user refused Play services' location-settings dialog (for example
  /// "Google Location Accuracy") on this screen. geolocator reports the
  /// refusal as [LocationServiceDisabledException] even though the service is
  /// on. Android only.
  ///
  /// Kept for the life of this instance and nowhere else: the next screen
  /// starts clean and its first stream may show the dialog again. While it is
  /// set, checks are blocked ([CheckLocationState.settingsRefused]), the
  /// stream is not restarted and no one-off request is made, because each of
  /// those would show the dialog again -- and its closing resumes the app,
  /// which would restart the stream, in a loop. Only the panel's button
  /// ([resolve]) shows it again.
  ///
  /// Versions up to 1.0.5 saved the refusal for good and switched to the
  /// platform's own provider; see [legacySettingsRefusalKey].
  bool _refused = false;
  bool get isRefused => _refused;

  /// The request the panel's button made to Play services, while it has no
  /// answer.
  _SettingsAttempt? _attempt;

  /// The permission dialog asked for by the panel's button is up.
  bool _requestingPermission = false;

  Future<void>? _failureCheck;
  bool _paused = false;
  bool _disposed = false;
  Future<void>? _starting;

  /// What [onStateChanged] was last called for.
  (CheckLocationState, bool)? _announced;

  /// When the current stream was subscribed, on the monotonic clock, and what
  /// it has delivered since. Reset on every (re)start. They tell a stream that
  /// is simply young from one that has stalled; see [_streamMayBeAskingUser].
  Duration? _streamStartedAt;
  Duration? _lastStreamFixAt;

  /// The app is in the `inactive` lifecycle state: another activity is in front
  /// of it. A system dialog -- the Play services settings dialog above all --
  /// does that. Set by the screens from their lifecycle callback.
  bool _appInactive = false;
  set appInactive(bool value) {
    if (value == _appInactive) return;
    _appInactive = value;
    if (value) _attempt?.sawDialog = true;
    traceLocation(
      value
          ? 'app inactive: a system dialog may be showing'
          : 'app active again',
    );
  }

  /// Completed by the first fix the stream delivers, whatever its quality.
  final List<Completer<void>> _firstFixWaiters = [];

  /// Waiters in [fixForCheck], completed by the next acceptable fix.
  final List<Completer<CheckFix?>> _waiters = [];

  /// How many fixes are being kept, for tests.
  @visibleForTesting
  int get recentCount => _recent.length;

  /// Whether a position stream is currently subscribed.
  bool get isFollowing => _subscription != null;

  bool get _isAndroid => _source.platform == TargetPlatform.android;

  /// Tells the screen when what it shows has changed.
  void _changed() {
    if (_disposed) return;
    final now = (state, isResolving);
    if (now == _announced) return;
    _announced = now;
    traceLocation(
      'state ${now.$1.name}${now.$2 ? ', the panel button at work' : ''}',
    );
    onStateChanged?.call();
  }

  /// Begin following the position, after reading permission and the switch
  /// again. Safe to call again; a call while one is in flight joins it.
  ///
  /// Does not ask for permission. Both screens ask through
  /// [requestLocationPermissionIfNeeded] before this runs, and asking a second
  /// time straight after a refusal only puts the same dialog in front of the
  /// user again; the panel's button asks ([resolve]).
  Future<void> start() {
    if (_disposed) return Future.value();
    _paused = false;
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    // A failure being looked into may be the refusal; see [_noteFailure].
    await _failureCheck;
    final canFollow = await _refreshState();
    if (!canFollow) {
      traceLocation('stream not started: state ${state.name}');
      return;
    }
    // The screen may have gone, or the app to the background, while the
    // checks above were awaited. A request from the panel's button owns the
    // stream until it has an answer.
    if (_disposed || _paused || _subscription != null || _attempt != null) {
      return;
    }
    _subscribe();
  }

  void _subscribe() {
    _streamStartedAt = _clock.elapsed();
    _lastStreamFixAt = null;
    _subscription = _source.positionStream().listen(
      _acceptFromStream,
      onError: (Object error) {
        // Typically the location service switched off, permission withdrawn
        // in the settings, or Play services' dialog refused. The next check
        // or resume starts again, unless it was the refusal.
        if (kDebugMode) print('location stream failed: $error');
        traceLocation('stream error, stopped: $error');
        _stopFollowing();
        _attempt?.failed = true;
        _failureCheck = _noteFailure(error);
      },
      onDone: () {
        traceLocation('stream ended, stopped');
        _stopFollowing();
      },
      cancelOnError: true,
    );
    traceLocation('stream started, state ${state.name}');
  }

  /// Reads permission and the switch again, as a screen does when the kiosk's
  /// timer asks; follows when that has become possible and the screen is not
  /// paused. After a refusal of Play services' dialog it starts nothing, so it
  /// can never show that dialog by itself.
  Future<void> refresh() async {
    if (_disposed) return;
    if (_paused) {
      await _refreshState();
      return;
    }
    await start();
  }

  /// Re-reads permission and the service switch into [state]. True when a fix
  /// can be had at all: both fine and nothing refused.
  Future<bool> _refreshState() async {
    try {
      final permission = await _source.checkPermission();
      traceLocation('permission ${permission.name}');
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _platform = await _deniedKind(permission);
      } else if (permission == LocationPermission.unableToDetermine) {
        _platform = CheckLocationState.unknown;
      } else {
        final serviceOn = await _source.isServiceEnabled();
        traceLocation('location service ${serviceOn ? 'on' : 'off'}');
        if (!serviceOn) {
          _platform = CheckLocationState.serviceOff;
        } else {
          _reduced = await _source.isReducedAccuracy();
          traceLocation(
            'location accuracy permission ${_reduced ? 'reduced' : 'precise'}',
          );
          _platform = CheckLocationState.ready;
        }
      }
    } catch (error) {
      if (kDebugMode) print('location state unknown: $error');
      traceLocation('location state unknown: $error');
      _platform = CheckLocationState.unknown;
    }
    _changed();
    return _platform == CheckLocationState.ready && !_refused;
  }

  /// Denied, or denied for good: geolocator says the second itself on iOS, and
  /// on Android only permission_handler can tell them apart (see
  /// [locationPermissionAction]). When it cannot, the system may still ask.
  Future<CheckLocationState> _deniedKind(LocationPermission permission) async {
    if (permission == LocationPermission.deniedForever) {
      return CheckLocationState.deniedForever;
    }
    try {
      final handler = await _source.permissionStatus();
      if (handler.isPermanentlyDenied || handler.isRestricted) {
        return CheckLocationState.deniedForever;
      }
    } catch (error) {
      traceLocation('permission_handler status unknown: $error');
    }
    return CheckLocationState.denied;
  }

  /// For a check that is about to go without coordinates: whether it must not
  /// go after all. Asks the platform afresh -- permission and the switch may
  /// have changed since the screen last looked -- and waits for a failure that
  /// is still being looked into, which may be a refusal of Play services'
  /// dialog. True means the panel is up ([state] says why) and the check is
  /// not sent; false means location is on and simply had no fix in time.
  ///
  /// A platform that does not answer cannot hold the check: after a few
  /// seconds it goes, as it would have before.
  Future<bool> blockedWithoutFix() async {
    if (_disposed) return false;
    Future<bool> recheck() async {
      await _failureCheck;
      await _refreshState();
      return blocksChecks;
    }

    try {
      final blocked = await recheck().timeout(
        failureSettle + const Duration(seconds: 3),
        onTimeout: () {
          traceLocation('check: location state not read in time, sending');
          return false;
        },
      );
      if (blocked) {
        traceLocation('check: not sent, location state ${state.name}');
      }
      return blocked;
    } catch (error) {
      traceLocation('check: location state unknown, sending: $error');
      return false;
    }
  }

  /// Why a check is going without a position, asked of the platform at the
  /// moment the check is sent: permission refused, location switched off, or
  /// neither (location on, no fix in time). The phone sends it as
  /// `location_missing`; since [blockedWithoutFix] holds back a check in the
  /// first two cases, what goes out is almost always "no_fix".
  ///
  /// Read afresh rather than from [state], and null when the platform cannot
  /// say ("unable to determine", a failed call, or no answer in time).
  Future<LocationMissing?> missingReason() async {
    Future<LocationMissing?> ask() async {
      final permission = await _source.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return LocationMissing.denied;
      }
      if (permission == LocationPermission.unableToDetermine) return null;
      if (!await _source.isServiceEnabled()) return LocationMissing.off;
      return LocationMissing.noFix;
    }

    try {
      return await ask().timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
    } catch (error) {
      traceLocation('reason for no position unknown: $error');
      return null;
    }
  }

  /// What the panel's button does, for what the panel shows:
  ///
  /// * [CheckLocationState.denied]: the system's permission dialog.
  /// * [CheckLocationState.deniedForever]: this app's page in the system
  ///   settings. Coming back resumes the screen, which reads it all again.
  /// * [CheckLocationState.serviceOff] on Android: Play services' dialog,
  ///   which switches location on in one tap, by starting a stream; where
  ///   that dialog cannot be shown, the system's location settings.
  /// * [CheckLocationState.settingsRefused]: Play services' dialog again, the
  ///   only way it is ever shown again after a refusal.
  ///
  /// Anything else (iOS with location off has no button) reads the state again.
  Future<void> resolve() async {
    if (_disposed || isResolving) return;
    final now = state;
    traceLocation('panel button for ${now.name}');
    switch (now) {
      case CheckLocationState.denied:
        await _requestPermission();
      case CheckLocationState.deniedForever:
        await _openAppSettings();
      case CheckLocationState.serviceOff when _isAndroid:
        _beginSettingsAttempt(CheckLocationState.serviceOff);
      case CheckLocationState.settingsRefused:
        _beginSettingsAttempt(CheckLocationState.settingsRefused);
      default:
        await refresh();
    }
  }

  Future<void> _requestPermission() async {
    _requestingPermission = true;
    _changed();
    try {
      final answer = await _source.requestPermission();
      traceLocation('permission request from the panel answered: $answer');
    } catch (error) {
      traceLocation('permission request from the panel failed: $error');
    }
    _requestingPermission = false;
    if (_disposed) return;
    _changed();
    await refresh();
  }

  Future<void> _openAppSettings() async {
    try {
      await _source.openAppSettings();
    } catch (error) {
      traceLocation('app settings not opened: $error');
    }
  }

  Future<void> _openLocationSettings() async {
    try {
      traceLocation('no settings dialog possible: opening location settings');
      await _source.openLocationSettings();
    } catch (error) {
      traceLocation('location settings not opened: $error');
    }
  }

  /// Starts a stream for its settings check, whatever the switch says: with
  /// Play services that check is what shows the dialog. The panel stays as it
  /// is, with its button busy, until the attempt has an answer:
  ///
  /// * a fix: accepted;
  /// * an error: refused, or no dialog was possible ([_noteFailure] decides,
  ///   then [_attemptFailed]);
  /// * the app back from the dialog with no error after [attemptGrace]:
  ///   accepted;
  /// * nothing at all within [attemptLimit] ([_attemptTimedOut]).
  void _beginSettingsAttempt(CheckLocationState kind) {
    final attempt = _SettingsAttempt(kind);
    _attempt = attempt;
    _changed();
    traceLocation('asking Play services to change the settings (${kind.name})');
    _stopFollowing();
    _subscribe();
    attempt.limit = Timer(attemptLimit, () => _attemptTimedOut(attempt));
  }

  void _startGrace(_SettingsAttempt attempt) {
    attempt.grace?.cancel();
    attempt.grace = Timer(attemptGrace, () {
      if (_attempt != attempt || attempt.failed) return;
      traceLocation('settings dialog closed with no error: accepted');
      _finishAttempt(attempt, accepted: true);
    });
  }

  Future<void> _attemptTimedOut(_SettingsAttempt attempt) async {
    // A dialog is, or was, up: its answer decides. An error: [_noteFailure]
    // decides.
    if (_attempt != attempt || attempt.sawDialog || attempt.failed) return;
    if (attempt.kind == CheckLocationState.serviceOff) {
      bool on;
      try {
        on = await _source.isServiceEnabled();
      } catch (_) {
        on = false;
      }
      if (_attempt != attempt) return;
      if (!on) {
        _finishAttempt(attempt, accepted: false);
        if (!_paused) await _openLocationSettings();
        return;
      }
    }
    traceLocation('no settings dialog and no error: the settings are fine');
    _finishAttempt(attempt, accepted: true);
  }

  /// The attempt's stream failed and [_noteFailure] has said what it meant.
  void _attemptFailed(_SettingsAttempt attempt) {
    if (_attempt != attempt) return;
    // No dialog could be shown (no Play services, or settings it cannot
    // change): the system's own page is the way to switch location on.
    final openSettings =
        attempt.kind == CheckLocationState.serviceOff &&
        !attempt.sawDialog &&
        !_paused &&
        _platform == CheckLocationState.serviceOff;
    _finishAttempt(attempt, accepted: false);
    if (openSettings) unawaited(_openLocationSettings());
  }

  void _finishAttempt(_SettingsAttempt attempt, {required bool accepted}) {
    if (_attempt != attempt) return;
    attempt.cancelTimers();
    _attempt = null;
    if (accepted) _refused = false;
    traceLocation(
      'settings request ${accepted ? 'accepted' : 'not accepted'} '
      '(${attempt.kind.name})',
    );
    _changed();
    // The switch may have changed with the dialog's answer.
    if (!_disposed) unawaited(_refreshState());
  }

  /// Stop following, for a screen that has gone to the background, and forget
  /// every fix.
  ///
  /// Fixes are not kept across a pause. Their age is carried on a monotonic
  /// clock, and on Android that clock stops while the device is suspended: a
  /// fix taken before the phone was locked would still look a few seconds old
  /// when the phone is unlocked somewhere else minutes later.
  ///
  /// A stream that has delivered nothing yet is NOT stopped: its settings check
  /// may be waiting on a dialog that is still on screen behind the app. Cancel
  /// it and the user's answer reaches nobody -- a refusal is lost, and the
  /// [resume] that follows starts a new stream, which shows the dialog again.
  /// Kept, it hears the answer. If it delivers while paused it is stopped then
  /// and the fix is dropped; see [_acceptFromStream].
  void pause() {
    _paused = true;
    _latest = null;
    _recent.clear();
    // Coming back from the dialog is what the grace waits for, and this is not it.
    _attempt?.grace?.cancel();
    if (_subscription != null && _lastStreamFixAt == null) {
      traceLocation(
        'paused, fixes forgotten, silent stream kept: a settings check may '
        'be pending',
      );
      return;
    }
    traceLocation('paused, fixes forgotten');
    _stopFollowing();
  }

  /// Follow again after [pause], reading permission and the switch again: the
  /// user may have changed them while away.
  Future<void> resume() {
    traceLocation('resumed');
    final attempt = _attempt;
    // Back from the dialog a request from the panel's button showed.
    if (attempt != null && attempt.sawDialog) _startGrace(attempt);
    return start();
  }

  void dispose() {
    _disposed = true;
    traceLocation('disposed');
    _attempt?.cancelTimers();
    _attempt = null;
    _stopFollowing();
    for (final waiter in _waiters) {
      if (!waiter.isCompleted) waiter.complete(null);
    }
    _waiters.clear();
    for (final waiter in _firstFixWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _firstFixWaiters.clear();
  }

  void _stopFollowing() {
    _subscription?.cancel();
    _subscription = null;
  }

  /// Looks at a failed stream or request, then reads the state again so the
  /// panel says what is now missing.
  ///
  /// A [LocationServiceDisabledException] while the service still reports on
  /// is, on Android, the user refusing Play services' settings dialog, which is
  /// remembered in [_refused] for this screen. With the service really off it
  /// is only that, and the panel says so. The service is asked only after
  /// [failureSettle]: see there.
  Future<void> _noteFailure(Object error) async {
    if (_disposed) return;
    final attempt = _attempt;
    // Location was off when the panel's button asked for it: whatever the
    // error, there is no refusal of the accuracy setting to tell apart.
    final switchingOn = attempt?.kind == CheckLocationState.serviceOff;
    if (error is LocationServiceDisabledException && !_refused && !switchingOn) {
      bool? serviceOn;
      try {
        await Future<void>.delayed(failureSettle);
        if (_disposed) return;
        serviceOn = await _source.isServiceEnabled();
      } catch (_) {
        serviceOn = null;
      }
      if (_disposed) return;
      if (serviceOn == true && _isAndroid && !_refused) {
        _refused = true;
        traceLocation(
          'location settings dialog refused, remembered for this screen: no '
          'more stream starts or requests until the panel button is tapped',
        );
        // A check that is waiting should not keep waiting for a fix that
        // cannot come.
        for (final waiter in List.of(_waiters)) {
          if (!waiter.isCompleted) waiter.complete(null);
        }
        for (final waiter in List.of(_firstFixWaiters)) {
          if (!waiter.isCompleted) waiter.complete();
        }
      }
    }
    if (_disposed) return;
    await _refreshState();
    if (attempt != null && attempt.failed) _attemptFailed(attempt);
  }

  /// The newest fix the stream has delivered, whatever its quality.
  CheckFix? get latest {
    final latest = _latest;
    return latest == null ? null : _asFix(latest);
  }

  /// A fix a check may use at once, or null: the newest fix that is at most
  /// [maxAge] old and at most [maxAccuracy] metres accurate.
  CheckFix? freshFix() {
    CheckFix? best;
    for (final fix in _recentFixes()) {
      if (isUsable(fix) && (best == null || fix.age < best.age)) best = fix;
    }
    return best;
  }

  /// The rule a fix must pass to be used at once.
  bool isUsable(CheckFix fix) =>
      fix.age <= maxAge && _hasAccuracy(fix) && fix.accuracy <= maxAccuracy;

  static bool _hasAccuracy(CheckFix fix) =>
      fix.accuracy.isFinite && fix.accuracy >= 0;

  /// The fixes that have not yet passed [_keepFor], in order of arrival.
  List<CheckFix> _recentFixes() {
    final keepFor = _keepFor;
    _recent.removeWhere((received) => _ageOf(received) > keepFor);
    return [for (final received in _recent) _asFix(received)];
  }

  /// The most accurate fix that is at most [maxAge] old, whatever its
  /// accuracy, or null. Among equally accurate fixes the newer one.
  CheckFix? bestRecentFix() {
    CheckFix? best;
    for (final fix in _recentFixes()) {
      // Kept longer with approximate permission ([_keepFor]), but not fresh.
      if (!_hasAccuracy(fix) || fix.age > maxAge) continue;
      if (best == null ||
          fix.accuracy < best.accuracy ||
          (fix.accuracy == best.accuracy && fix.age < best.age)) {
        best = fix;
      }
    }
    return best;
  }

  /// With approximate permission only: the newest fix at most [reducedMaxAge]
  /// old, whatever its accuracy, or null. Always null with precise permission.
  ///
  /// The newest rather than the most accurate: every approximate fix is
  /// rounded to about the same 2 km, so the newer one says more about where
  /// the device is now.
  CheckFix? _newestApproximateFix() {
    if (!_reduced) return null;
    CheckFix? newest;
    for (final fix in _recentFixes()) {
      if (!_hasAccuracy(fix) || fix.age > reducedMaxAge) continue;
      if (newest == null || fix.age < newest.age) newest = fix;
    }
    return newest;
  }

  /// The fix for a check with approximate permission only: a fix at most
  /// [maxAge] old when there is one, otherwise the newest one at most
  /// [reducedMaxAge] old.
  CheckFix? _approximateChoice() =>
      freshFix() ?? bestRecentFix() ?? _newestApproximateFix();

  /// The fix for a check happening now, or null to check without coordinates.
  ///
  /// 1. A fresh, accurate fix ([freshFix]) is returned at once.
  /// 2. Otherwise, provided permission is granted and the service is on, this
  ///    asks for a new fix and waits up to [maxWait] for one that passes
  ///    [isUsable] -- from that request or from the stream, whichever comes
  ///    first. [onWaiting] is called just before waiting starts, so the screen
  ///    can say what it is doing. A wait that comes back empty starts the
  ///    [waitCooldown].
  /// 3. If the wait ends without an accurate fix, or the cooldown is running
  ///    so there is no wait, the most accurate fix that is at most [maxAge]
  ///    old is returned, with its real accuracy ([bestRecentFix]).
  /// 4. With no fix of that age at all, null: the check carries no coordinates.
  ///
  /// With approximate-only permission ([isReducedAccuracy]) step 2 is skipped:
  /// an accurate fix cannot arrive, so waiting for one would only delay the
  /// check. A fresh position is requested at once, the platform's last-known
  /// position is looked up beside it, and the fix goes with its real accuracy
  /// and age. When neither gives a fix at most [maxAge] old, the newest one at
  /// most [reducedMaxAge] old is used, because Android hands such an app a new
  /// position only about once in ten minutes. Step 3 accepts that fix too.
  ///
  /// With precise permission an old fix is never returned, however good.
  ///
  /// Never takes longer than [checkLimit] ([maxWait] plus two seconds unless
  /// set): the platform calls underneath have no time limit of their own, and a
  /// check must always be sent.
  Future<CheckFix?> fixForCheck({void Function()? onWaiting}) =>
      _fixForCheck(onWaiting: onWaiting).timeout(
        checkLimit ?? maxWait + const Duration(seconds: 2),
        onTimeout: () {
          traceLocation('check: location took too long, sending without it');
          return _fallback();
        },
      );

  Future<CheckFix?> _fixForCheck({void Function()? onWaiting}) async {
    final fresh = freshFix();
    if (fresh != null) {
      traceLocation('check: fix accepted at once ${_describe(fresh)}');
      return fresh;
    }
    if (_disposed) return null;

    // A request now would show Play services' dialog again, or interfere with
    // the one the panel's button is waiting on.
    if (_refused || _attempt != null) {
      traceLocation('check: location settings refused or being asked, no request');
      return _fallback();
    }

    final failedAt = _lastWaitFailedAt;
    if (failedAt != null && _clock.elapsed() - failedAt < waitCooldown) {
      final left = waitCooldown - (_clock.elapsed() - failedAt);
      traceLocation(
        'check: cooldown active, ${left.inSeconds} s left, no wait',
      );
      // The stream may have stopped since (an error, a settings change). The
      // cooldown spares the wait, not the following.
      if (_subscription == null && !_paused) {
        traceLocation('check: stream was not running, restarting it');
        unawaited(start());
      }
      return _fallback();
    }

    // Permission or the switch may have changed since the screen opened.
    final canFollow = await _refreshState();
    if (_disposed) return null;
    if (_refused || _attempt != null) {
      traceLocation('check: location settings refused or being asked, no request');
      return _fallback();
    }
    if (!canFollow) {
      traceLocation('check: no location, state ${state.name}');
      return null;
    }
    // A stream started here, or only just started, is young: see
    // [_streamMayBeAskingUser].
    final startingNow = _subscription == null && !_paused;
    if (startingNow) unawaited(start());
    final holdOff = startingNow || _settingsDialogMayBeShowing;

    if (_reduced) return _fixWhenReduced(onWaiting, holdOff);

    onWaiting?.call();
    traceLocation(
      'check: no usable fix, waiting up to ${maxWait.inMilliseconds} ms',
    );
    final waitStart = _clock.elapsed();

    final waiter = Completer<CheckFix?>();
    _waiters.add(waiter);
    final timer = Timer(maxWait, () {
      if (!waiter.isCompleted) waiter.complete(null);
    });
    // A one-off request alongside the stream, for when the stream has died or
    // stalled. Not while the stream is young: its settings check may be pending
    // and the request would queue a second dialog behind it.
    if (!holdOff && _oneOffWorthwhile) {
      unawaited(
        _source.currentPosition(maxWait).then(_accept).catchError((
          Object error,
        ) {
          if (kDebugMode) print('location request failed: $error');
          traceLocation('one-off request failed: $error');
          // Kept where [blockedWithoutFix] waits for it: it may be a refusal.
          return _failureCheck = _noteFailure(error);
        }),
      );
    } else {
      traceLocation(
        holdOff
            ? 'check: stream is young or a dialog may be showing, waiting '
                  'for the stream, no one-off request'
            : 'check: stream is delivering, no one-off request',
      );
    }

    final fix = await waiter.future;
    timer.cancel();
    _waiters.remove(waiter);
    final waited = (_clock.elapsed() - waitStart).inMilliseconds;
    if (fix == null) {
      _lastWaitFailedAt = _clock.elapsed();
      traceLocation('check: waited $waited ms, no accurate fix');
      return _fallback();
    }
    _lastWaitFailedAt = null;
    // Measured again on return, so the age is as of the check.
    final result = freshFix() ?? fix;
    traceLocation('check: waited $waited ms, fix ${_describe(result)}');
    return result;
  }

  /// [fixForCheck] for approximate-only permission: one request for a fresh
  /// position, no wait for an accurate one, and a look at the platform's
  /// last-known position ([_lookUpLastKnown]) beside it. The fix is chosen by
  /// [_approximateChoice].
  Future<CheckFix?> _fixWhenReduced(
    void Function()? onWaiting,
    bool holdOff,
  ) async {
    onWaiting?.call();
    // Started first, so it runs during the wait or the request below. It shows
    // no dialog, so it is made even while the stream is young.
    final lookup = _lookUpLastKnown();
    if (holdOff) {
      // The stream's settings check may be pending, and a request now would
      // queue a second dialog. Wait for the stream's first fix instead, no
      // longer than the request would have taken, and make no request.
      traceLocation(
        'check: approximate permission, stream is young or a dialog may be '
        'showing, waiting up to '
        '${reducedWait.inMilliseconds} ms for its first fix, no request',
      );
      final waitStart = _clock.elapsed();
      await _firstFixOrTimeout(reducedWait);
      await lookup;
      if (_disposed) return null;
      final took = (_clock.elapsed() - waitStart).inMilliseconds;
      final fix = _approximateChoice();
      if (fix == null) {
        _lastWaitFailedAt = _clock.elapsed();
        traceLocation(
          'check: approximate permission, waited $took ms, no fix, '
          'no coordinates',
        );
      } else {
        traceLocation(
          'check: approximate permission, waited $took ms, '
          'fix ${_describe(fix)}',
        );
      }
      return fix;
    }
    traceLocation(
      'check: approximate permission, requesting a fresh fix without '
      'waiting for an accurate one (at most ${reducedWait.inMilliseconds} ms)',
    );
    final start = _clock.elapsed();
    // Checks that overlap (the employee screen can start several within a
    // second) share one request.
    final request = _reducedRequest ??= _requestFresh().whenComplete(
      () => _reducedRequest = null,
    );
    await request;
    await lookup;
    if (_disposed) return null;
    final took = (_clock.elapsed() - start).inMilliseconds;
    final fix = _approximateChoice();
    traceLocation(
      fix == null
          ? 'check: approximate permission, request took $took ms, '
                'no fix at most ${reducedMaxAge.inMinutes} min old, '
                'no coordinates'
          : 'check: approximate permission, request took $took ms, '
                'fix ${_describe(fix)}',
    );
    return fix;
  }

  /// Looks up the position the platform last had and hands it to [_accept],
  /// which keeps it only while it is at most [_keepFor] old. For approximate
  /// permission only. Checks that overlap share one lookup.
  Future<void> _lookUpLastKnown() =>
      _lastKnownLookup ??= _lastKnownOnce().whenComplete(
        () => _lastKnownLookup = null,
      );

  Future<void> _lastKnownOnce() async {
    Position? position;
    try {
      position = await _source.lastKnownPosition().timeout(reducedWait);
    } catch (error) {
      traceLocation('last known position unavailable: $error');
      return;
    }
    if (position == null) {
      traceLocation('last known position: none');
      return;
    }
    // Fixes are forgotten across a pause; see [pause].
    if (_paused || _disposed) {
      traceLocation('last known position arrived while paused, dropped');
      return;
    }
    traceLocation('last known position received');
    _accept(position);
  }

  Future<void> _requestFresh() async {
    try {
      _accept(await _source.currentPosition(reducedWait));
    } catch (error) {
      if (kDebugMode) print('location request failed: $error');
      traceLocation('one-off request failed: $error');
      // Kept where [blockedWithoutFix] waits for it: it may be a refusal.
      await (_failureCheck = _noteFailure(error));
      // Not answering is what the cooldown is for: the next checks use what
      // there is at once instead of each waiting for the request to give up.
      _lastWaitFailedAt = _clock.elapsed();
    }
  }

  /// Whether the stream may have the user in front of a settings dialog right
  /// now: it is running, has delivered nothing yet, and was subscribed less than
  /// [maxWait] ago.
  ///
  /// On Android every stream start and every one-off request runs the Play
  /// services location-settings check, and with "Google Location Accuracy" off
  /// that shows a system dialog. A one-off request made while the stream's
  /// check is pending queues a SECOND dialog behind it -- and each dialog sends
  /// the activity inactive and back, so the camera is torn down and started
  /// twice in quick succession. A young, silent stream is waited for instead.
  bool get _streamMayBeAskingUser {
    final startedAt = _streamStartedAt;
    return _subscription != null &&
        startedAt != null &&
        _lastStreamFixAt == null &&
        _clock.elapsed() - startedAt < maxWait;
  }

  /// Whether a settings dialog may be in front of the user: the stream's check
  /// may be pending ([_streamMayBeAskingUser]), or the app is inactive, which
  /// is what a system dialog makes it -- however long ago the stream started.
  bool get _settingsDialogMayBeShowing =>
      _streamMayBeAskingUser || _appInactive;

  /// Whether a one-off request is worth making alongside the stream: the stream
  /// is not running (paused, or stopped for good), or it has stalled -- silent
  /// for [maxWait] since it started, or its newest fix older than [maxAge].
  /// A stream that is only young, or is delivering fixes that are merely not
  /// accurate enough, is left to do its work.
  bool get _oneOffWorthwhile {
    if (_subscription == null) return true;
    if (_streamMayBeAskingUser) return false;
    final last = _lastStreamFixAt;
    if (last == null) return true; // silent for at least maxWait
    return _clock.elapsed() - last > maxAge;
  }

  /// Waits for the stream's first fix, at most [limit].
  Future<void> _firstFixOrTimeout(Duration limit) async {
    final waiter = Completer<void>();
    _firstFixWaiters.add(waiter);
    final timer = Timer(limit, () {
      if (!waiter.isCompleted) waiter.complete();
    });
    await waiter.future;
    timer.cancel();
    _firstFixWaiters.remove(waiter);
  }

  /// Steps 3 and 4 of [fixForCheck].
  CheckFix? _fallback() {
    final best = bestRecentFix();
    if (best != null) {
      traceLocation(
        'check: fallback fix, less accurate than '
        '${maxAccuracy.toStringAsFixed(0)} m: ${_describe(best)}',
      );
      return best;
    }
    final approximate = _newestApproximateFix();
    if (approximate != null) {
      traceLocation(
        'check: fallback fix, approximate permission, at most '
        '${reducedMaxAge.inMinutes} min old: ${_describe(approximate)}',
      );
      return approximate;
    }
    traceLocation(
      'check: no fix at most ${maxAge.inSeconds} s old, '
      'no coordinates',
    );
    return null;
  }

  String _describe(CheckFix fix) =>
      '${fix.latitude.toStringAsFixed(5)},${fix.longitude.toStringAsFixed(5)} '
      'accuracy ${fix.accuracy.toStringAsFixed(1)} m '
      'age ${fix.age.inMilliseconds} ms mocked ${fix.mocked}';

  void _acceptFromStream(Position position) {
    // A fix is the proof that the settings the panel's button asked for are
    // in place.
    final attempt = _attempt;
    if (attempt != null) _finishAttempt(attempt, accepted: true);
    if (_paused) {
      // A stream kept through a pause (see [pause]) answered while the screen
      // is away: stop following rather than run the receiver in the
      // background, and drop the fix.
      traceLocation('fix arrived while paused: stream stopped, fix dropped');
      _stopFollowing();
      return;
    }
    _lastStreamFixAt = _clock.elapsed();
    for (final waiter in List.of(_firstFixWaiters)) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _accept(position);
  }

  void _accept(Position position) {
    if (_disposed) return;
    final arrivedAt = _clock.elapsed();
    final lag = _clock.now().difference(position.timestamp);
    final received = _Received(
      position,
      arrivedAt,
      lag.isNegative ? Duration.zero : lag,
    );

    // A late reply to a one-off request must not replace a newer stream fix.
    final current = _latest;
    if (current == null || _ageOf(received) <= _ageOf(current)) {
      _latest = received;
    }
    // Pruned here as well as on every read: a kiosk that nobody uses never
    // reads, and would otherwise keep a fix for every update, forever.
    final keepFor = _keepFor;
    _recent.removeWhere((r) => _ageOf(r) > keepFor);
    if (_ageOf(received) <= keepFor) _recent.add(received);

    final fix = _asFix(received);
    traceLocation('fix received ${_describe(fix)} kept ${_recent.length}');
    if (!isUsable(fix)) return;
    for (final waiter in List.of(_waiters)) {
      if (!waiter.isCompleted) waiter.complete(fix);
    }
    onFix?.call(fix);
  }

  Duration _ageOf(_Received received) =>
      received.ageOnArrival + (_clock.elapsed() - received.receivedAt);

  CheckFix _asFix(_Received received) => CheckFix(
    latitude: received.position.latitude,
    longitude: received.position.longitude,
    accuracy: received.position.accuracy,
    age: _ageOf(received),
    mocked: received.position.isMocked,
  );
}

/// The street address shown beside a check, looked up from the fixes the
/// screen follows.
///
/// Reverse geocoding goes over the network, so it is not repeated for every
/// fix: only for the first one, after the device has moved [moveThreshold]
/// metres from the last place looked up, or after a failed lookup once
/// [retryAfter] has passed.
class CheckAddress {
  CheckAddress({
    required this.onChanged,
    this.moveThreshold = 100,
    this.retryAfter = const Duration(minutes: 5),
    this.matchRadius = 150,
  });

  /// Called when [address] changes; null means the lookup failed.
  final void Function(String? address) onChanged;
  final double moveThreshold;
  final Duration retryAfter;

  /// How far a check's fix may be from the place looked up and still be shown
  /// that place's address.
  final double matchRadius;

  String? _address;
  double? _lat;
  double? _lng;
  bool _failed = false;
  DateTime? _failedAt;
  bool _busy = false;
  bool _closed = false;

  /// The last address found, or null.
  String? get address => _address;

  /// What a check's card says about where it was made. Without a fix, that the
  /// place is unknown. With one, the address when it is known, and otherwise
  /// the coordinates with the fix's accuracy, in the form the admin site shows
  /// them: "10.7769, 106.7008 (± 12m)". The address is usually still being
  /// looked up when the card is drawn, and a fix that is not accurate enough to
  /// be looked up on its own still has a place worth showing.
  String placeFor(CheckFix? fix) {
    if (fix == null) return 'Không rõ vị trí';
    return addressFor(fix) ?? coordinatesOf(fix);
  }

  /// "10.7769, 106.7008 (± 12m)".
  static String coordinatesOf(CheckFix fix) {
    final place =
        '${fix.latitude.toStringAsFixed(4)}, '
        '${fix.longitude.toStringAsFixed(4)}';
    if (!fix.accuracy.isFinite || fix.accuracy < 0) return place;
    return '$place (± ${fix.accuracy.round()}m)';
  }

  /// The address to show for a check made at [fix], or null when the fix is
  /// missing or too far from the place that was looked up.
  String? addressFor(CheckFix? fix) {
    final address = _address;
    final lat = _lat;
    final lng = _lng;
    if (fix == null || address == null || lat == null || lng == null) {
      return null;
    }
    final distance = Geolocator.distanceBetween(
      lat,
      lng,
      fix.latitude,
      fix.longitude,
    );
    return distance <= matchRadius ? address : null;
  }

  /// Offer a new fix; looks up its address if it is worth doing.
  void offer(CheckFix fix) {
    if (_busy || _closed) return;
    final lat = _lat;
    final lng = _lng;
    if (lat != null && lng != null) {
      final moved = Geolocator.distanceBetween(
        lat,
        lng,
        fix.latitude,
        fix.longitude,
      );
      final failedAt = _failedAt;
      final retry =
          _failed &&
          failedAt != null &&
          DateTime.now().difference(failedAt) >= retryAfter;
      if (moved < moveThreshold && !retry) return;
    }
    unawaited(_lookUp(fix));
  }

  Future<void> _lookUp(CheckFix fix) async {
    _busy = true;
    String? found;
    try {
      final placemarks = await placemarkFromCoordinates(
        fix.latitude,
        fix.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final joined = [
          place.street,
          place.subLocality,
          place.locality,
          place.administrativeArea,
          place.country,
        ].where((e) => e != null && e.isNotEmpty).join(', ');
        if (joined.isNotEmpty) found = joined;
      }
    } catch (error) {
      if (kDebugMode) print('address lookup failed: $error');
    } finally {
      _busy = false;
    }
    if (_closed) return;
    _lat = fix.latitude;
    _lng = fix.longitude;
    _failed = found == null;
    _failedAt = found == null ? DateTime.now() : null;
    _address = found;
    if (kDebugMode) print('address: ${found ?? '(none)'}');
    onChanged(found);
  }

  void close() => _closed = true;
}
