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
/// No fix at all is not an error. The check goes ahead without coordinates,
/// which the server accepts; v1 refused to check without a position, which
/// locked out anybody with GPS switched off.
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

/// Why a check went without coordinates, or [ready] when it need not have.
enum CheckLocationState {
  /// Not started yet.
  idle,

  /// Permission granted and the location service on.
  ready,

  /// The user has not granted location permission.
  denied,

  /// The location service (GPS) is switched off.
  serviceOff,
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
    final handler = await Permission.locationWhenInUse.status;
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
      final answer = await Permission.locationWhenInUse.request();
      traceLocation('permission request answered: location $answer');
  }
}

/// Remembers, on this device, that the user refused the Play services
/// location-settings dialog. See [CheckLocation.usesPlatformProvider].
abstract class LocationRefusalStore {
  Future<bool> load();
  Future<void> save();
}

/// [LocationRefusalStore] in SharedPreferences. Kept until the app's data is
/// cleared: the user said no to that dialog, and it is not shown again.
class SharedPreferencesRefusalStore implements LocationRefusalStore {
  const SharedPreferencesRefusalStore();

  static const String _key = 'location_settings_dialog_refused';

  @override
  Future<bool> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  @override
  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }
}

/// The platform calls [CheckLocation] makes, so tests can replace them.
abstract class LocationSource {
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();

  /// Whether the app holds only approximate (reduced accuracy) location:
  /// coarse without fine on Android 12+, "Precise Location" off on iOS 14+.
  /// False when it cannot be told.
  Future<bool> isReducedAccuracy();

  /// Whether [forceLocationManager] means anything here: true on Android only.
  bool get canForceLocationManager;

  /// Continuous high-accuracy updates for as long as the subscription lives.
  /// With [forceLocationManager], on Android, from the platform's
  /// LocationManager instead of Play services.
  Stream<Position> positionStream({bool forceLocationManager = false});

  /// One new high-accuracy fix, failing after [timeLimit]. See
  /// [positionStream] for [forceLocationManager].
  Future<Position> currentPosition(
    Duration timeLimit, {
    bool forceLocationManager = false,
  });

  /// The position the platform last had, without asking for a new one, or
  /// null when it has none. Shows no dialog. See [positionStream] for
  /// [forceLocationManager].
  Future<Position?> lastKnownPosition({bool forceLocationManager = false});
}

/// [LocationSource] backed by geolocator.
class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<bool> isReducedAccuracy() async {
    try {
      return await Geolocator.getLocationAccuracy() ==
          LocationAccuracyStatus.reduced;
    } catch (_) {
      return false;
    }
  }

  @override
  bool get canForceLocationManager =>
      defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<Position> positionStream({bool forceLocationManager = false}) =>
      Geolocator.getPositionStream(
        locationSettings: _settings(forceLocationManager: forceLocationManager),
      );

  @override
  Future<Position> currentPosition(
    Duration timeLimit, {
    bool forceLocationManager = false,
  }) =>
      Geolocator.getCurrentPosition(
        locationSettings: _settings(
          timeLimit: timeLimit,
          forceLocationManager: forceLocationManager,
        ),
      );

  /// geolocator_android 5.2.1 answers this with Play services'
  /// `getLastLocation()`, or with `LocationManager.getLastKnownLocation()` on
  /// every enabled provider when [forceLocationManager] is set. Neither runs
  /// the location-settings check, so this cannot show the "Google Location
  /// Accuracy" dialog.
  @override
  Future<Position?> lastKnownPosition({bool forceLocationManager = false}) =>
      Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: forceLocationManager,
      );

  /// High accuracy and no distance filter. The filter must stay at zero: a
  /// kiosk does not move, and with a filter it would stop receiving fixes, so
  /// the last one would age past [CheckLocation.maxAge] and every check would
  /// go without coordinates.
  ///
  /// [forceLocationManager] (Android only) makes geolocator_android 5.2.1 use
  /// its `LocationManagerClient` instead of `FusedLocationClient`. That client
  /// never runs the Play services location-settings check, so it cannot show
  /// the "Google Location Accuracy" dialog; it only fails when no provider is
  /// enabled at all. Its provider (`LocationManagerClient.determineProvider`):
  /// on API 31 and up the platform's own `fused` provider when it is enabled;
  /// below API 31, `gps`, then `network` when GPS is off. A GPS-only provider
  /// often gets no fix indoors; the check then goes without coordinates, which
  /// is accepted.
  static LocationSettings _settings({
    Duration? timeLimit,
    bool forceLocationManager = false,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        // About one fix every two seconds: well inside the freshness window,
        // without asking the receiver for every fix it can produce.
        intervalDuration: const Duration(seconds: 2),
        timeLimit: timeLimit,
        forceLocationManager: forceLocationManager,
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

/// Follows the position while a check screen is open and picks the fix a
/// check may use. One instance per screen.
///
/// Call [start] once permissions have been asked for, [pause] and [resume]
/// when the app goes to the background and comes back, and [dispose] when the
/// screen closes. At the moment of a check call [fixForCheck].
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
    this.checkLimit,
    this.onFix,
    LocationRefusalStore? refusalStore,
  }) : _source = source ?? const GeolocatorLocationSource(),
       _clock = clock ?? SystemCheckClock(),
       _refusalStore = refusalStore ?? const SharedPreferencesRefusalStore();

  final LocationSource _source;
  final CheckClock _clock;
  final LocationRefusalStore _refusalStore;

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
  /// that is taken for a refused settings dialog, and the refusal is kept for
  /// the whole life of the screen -- which on a kiosk is days. Waited out, a
  /// real switch-off reads as off and the next check starts again.
  final Duration failureSettle;

  /// The longest [fixForCheck] may take altogether, whatever the platform
  /// calls underneath do. Defaults to [maxWait] plus two seconds. When it runs
  /// out, the check goes with what [bestRecentFix] has, or without coordinates.
  final Duration? checkLimit;

  /// Called with every fix accurate enough for a check, as it arrives. The
  /// screens use it to look up the address they show.
  final void Function(CheckFix fix)? onFix;

  CheckLocationState _state = CheckLocationState.idle;
  CheckLocationState get state => _state;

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

  /// The user refused the Play services location-settings dialog (for example
  /// "Google Location Accuracy") on this device, now or in an earlier session.
  /// geolocator reports the refusal as [LocationServiceDisabledException] even
  /// though the service is on.
  ///
  /// On Android the refusal switches this instance to the platform provider
  /// ([usesPlatformProvider]) and is saved in [_refusalStore], so every later
  /// instance starts there: the dialog is shown at most once per device.
  ///
  /// Where there is no such provider to switch to, the refusal is kept for the
  /// life of this instance instead, and while it is set the stream is not
  /// restarted and no one-off request is made, because each of those would
  /// show the dialog again -- and its closing resumes the app, which would
  /// restart the stream, in a loop. See [_blockedByRefusal].
  bool _refused = false;
  bool get isRefused => _refused;

  /// Following and requests go through the platform's LocationManager
  /// (`forceLocationManager`), which never shows the settings dialog. Set by a
  /// refusal, or read from [_refusalStore] before the first stream or request.
  bool _platformProvider = false;
  bool get usesPlatformProvider => _platformProvider;

  bool _refusalLoaded = false;
  Future<void>? _refusalLoad;

  /// A refusal stops all following and requests: only where there is no
  /// platform provider to switch to.
  bool get _blockedByRefusal => _refused && !_platformProvider;
  Future<void>? _failureCheck;
  bool _paused = false;
  bool _disposed = false;
  Future<void>? _starting;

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

  /// Begin following the position. Safe to call again; a call while one is in
  /// flight joins it.
  ///
  /// Does not ask for permission. Both screens ask through
  /// [requestLocationPermissionIfNeeded] before this runs, and asking a second
  /// time straight after a refusal only puts the same dialog in front of the
  /// user again.
  Future<void> start() {
    if (_disposed) return Future.value();
    _paused = false;
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  /// Reads a refusal saved by an earlier instance, once, before this instance
  /// first follows or requests: the first stream must already be the platform
  /// one, or it would show the dialog again.
  Future<void> _loadRefusal() async {
    if (_refusalLoaded) return;
    await (_refusalLoad ??= () async {
      bool saved;
      try {
        saved = await _refusalStore.load();
      } catch (error) {
        traceLocation('saved settings refusal unreadable: $error');
        saved = false;
      }
      _refusalLoaded = true;
      if (saved && !_refused) {
        _refused = true;
        if (_source.canForceLocationManager) {
          _platformProvider = true;
          traceLocation(
            'using platform location provider: the settings dialog was '
            'refused earlier on this device',
          );
        }
      }
    }());
  }

  Future<void> _start() async {
    if (_subscription != null) return;
    // A failure being looked into may be the refusal; see [_noteFailure].
    await _failureCheck;
    await _loadRefusal();
    if (_blockedByRefusal) {
      traceLocation('stream not started: location settings were refused');
      return;
    }
    if (!await _refreshState()) {
      traceLocation('stream not started: state ${_state.name}');
      return;
    }
    // The screen may have gone, or the app to the background, while the
    // checks above were awaited.
    if (_disposed || _paused || _subscription != null) return;
    _streamStartedAt = _clock.elapsed();
    _lastStreamFixAt = null;
    final platform = _platformProvider;
    _subscription = _source.positionStream(forceLocationManager: platform).listen(
      _acceptFromStream,
      onError: (Object error) {
        // Typically the location service switched off, or permission
        // withdrawn in the settings. The next check or resume starts again.
        if (kDebugMode) print('location stream failed: $error');
        traceLocation('stream error, stopped: $error');
        _stopFollowing();
        _failureCheck = _noteFailure(error);
      },
      onDone: () {
        traceLocation('stream ended, stopped');
        _stopFollowing();
      },
      cancelOnError: true,
    );
    traceLocation(
      'stream started, state ${_state.name}, provider '
      '${platform ? 'platform LocationManager (forceLocationManager)' : 'default (Play services fused where available)'}',
    );
  }

  /// Re-reads permission and the service switch into [state]. True when a fix
  /// can be had at all.
  Future<bool> _refreshState() async {
    try {
      final permission = await _source.checkPermission();
      traceLocation('permission ${permission.name}');
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        _state = CheckLocationState.denied;
        return false;
      }
      final serviceOn = await _source.isServiceEnabled();
      traceLocation('location service ${serviceOn ? 'on' : 'off'}');
      if (!serviceOn) {
        _state = CheckLocationState.serviceOff;
        return false;
      }
      _reduced = await _source.isReducedAccuracy();
      traceLocation(
        'location accuracy permission ${_reduced ? 'reduced' : 'precise'}',
      );
      _state = CheckLocationState.ready;
      return true;
    } catch (error) {
      if (kDebugMode) print('location state unknown: $error');
      traceLocation('location state unknown: $error');
      _state = CheckLocationState.serviceOff;
      return false;
    }
  }

  /// Why a check is going without a position, asked of the platform at the
  /// moment the check is sent: permission refused, location switched off, or
  /// neither (location on, no fix in time).
  ///
  /// Read afresh rather than from [state]: a check can be sent from the
  /// cooldown or after a refused settings dialog without [state] having been
  /// read again, and the person may have changed either setting since. Null
  /// when the platform cannot say ("unable to determine", or the call failed),
  /// so that the server marks nobody on a guess.
  Future<LocationMissing?> missingReason() async {
    try {
      final permission = await _source.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return LocationMissing.denied;
      }
      if (permission == LocationPermission.unableToDetermine) return null;
      if (!await _source.isServiceEnabled()) return LocationMissing.off;
      return LocationMissing.noFix;
    } catch (error) {
      traceLocation('reason for no position unknown: $error');
      return null;
    }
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
  /// and the fix is dropped; see [_acceptFromStream]. A platform-provider
  /// stream has no settings check, so it is stopped like any other.
  void pause() {
    _paused = true;
    _latest = null;
    _recent.clear();
    if (_subscription != null &&
        _lastStreamFixAt == null &&
        !_platformProvider) {
      traceLocation(
        'paused, fixes forgotten, silent stream kept: a settings check may '
        'be pending',
      );
      return;
    }
    traceLocation('paused, fixes forgotten');
    _stopFollowing();
  }

  /// Follow again after [pause].
  Future<void> resume() {
    traceLocation('resumed');
    return start();
  }

  void dispose() {
    _disposed = true;
    traceLocation('disposed');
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

  /// Looks at a failed stream or request. A [LocationServiceDisabledException]
  /// while the service still reports on is the user refusing the platform's
  /// settings dialog, which is remembered in [_refused]. With the service
  /// really off it is only that, and the next check or resume tries again.
  ///
  /// On Android the refusal moves this instance to the platform provider at
  /// once and saves it for every later one; see [_refused].
  Future<void> _noteFailure(Object error) async {
    if (error is! LocationServiceDisabledException || _disposed || _refused) {
      return;
    }
    bool serviceOn;
    try {
      await Future<void>.delayed(failureSettle);
      if (_disposed) return;
      serviceOn = await _source.isServiceEnabled();
    } catch (_) {
      return;
    }
    if (!serviceOn || _disposed || _refused) return;
    _refused = true;

    if (_source.canForceLocationManager) {
      _platformProvider = true;
      traceLocation(
        'location settings dialog refused: using platform location provider',
      );
      unawaited(
        _refusalStore
            .save()
            .then((_) => traceLocation('settings refusal persisted'))
            .catchError(
              (Object error) =>
                  traceLocation('settings refusal not persisted: $error'),
            ),
      );
      // Follow through the platform provider at once, so the check that met
      // the dialog can still get a fix within its wait. A running stream is
      // the Play services one (a refused one-off request leaves it running),
      // and it goes. Not while the screen is away: [resume] starts it then.
      // Waiting checks keep waiting; the new stream may answer them.
      _stopFollowing();
      if (!_paused) unawaited(start());
      return;
    }

    traceLocation(
      'location settings dialog refused, remembered: no more stream starts '
      'or requests from this screen',
    );
    // A check that is waiting should not keep waiting for a fix that cannot
    // come.
    for (final waiter in List.of(_waiters)) {
      if (!waiter.isCompleted) waiter.complete(null);
    }
    for (final waiter in List.of(_firstFixWaiters)) {
      if (!waiter.isCompleted) waiter.complete();
    }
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
    // Before any request: a refusal saved earlier decides the provider.
    await _loadRefusal();
    if (_disposed) return null;

    if (_blockedByRefusal) {
      traceLocation('check: location settings were refused, no request');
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
    if (!await _refreshState() || _disposed) {
      traceLocation('check: no location, state ${_state.name}');
      return null;
    }
    if (_blockedByRefusal) {
      traceLocation('check: location settings were refused, no request');
      return _fallback();
    }
    // A stream started here, or only just started, is young: see
    // [_streamMayBeAskingUser].
    final startingNow = _subscription == null && !_paused;
    if (startingNow) unawaited(start());
    // The platform provider never shows the settings dialog, so a request
    // beside its young stream cannot queue a second one.
    final holdOff =
        !_platformProvider && (startingNow || _settingsDialogMayBeShowing);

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
        _source
            .currentPosition(maxWait, forceLocationManager: _platformProvider)
            .then(_accept)
            .catchError((
          Object error,
        ) {
          if (kDebugMode) print('location request failed: $error');
          traceLocation('one-off request failed: $error');
          return _noteFailure(error);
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
      position = await _source
          .lastKnownPosition(forceLocationManager: _platformProvider)
          .timeout(reducedWait);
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
      _accept(
        await _source.currentPosition(
          reducedWait,
          forceLocationManager: _platformProvider,
        ),
      );
    } catch (error) {
      if (kDebugMode) print('location request failed: $error');
      traceLocation('one-off request failed: $error');
      await _noteFailure(error);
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
  ///
  /// Never on the platform provider: it has no settings check to ask with.
  bool get _streamMayBeAskingUser {
    final startedAt = _streamStartedAt;
    return !_platformProvider &&
        _subscription != null &&
        startedAt != null &&
        _lastStreamFixAt == null &&
        _clock.elapsed() - startedAt < maxWait;
  }

  /// Whether a settings dialog may be in front of the user: the stream's check
  /// may be pending ([_streamMayBeAskingUser]), or the app is inactive, which
  /// is what a system dialog makes it -- however long ago the stream started.
  ///
  /// Never on the platform provider, which cannot show that dialog: a request
  /// made while some other dialog has the app inactive asks the user nothing.
  bool get _settingsDialogMayBeShowing =>
      !_platformProvider && (_streamMayBeAskingUser || _appInactive);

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
