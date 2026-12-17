/// Keeps a kiosk's attestation session alive (contract section 6).
///
/// A kiosk sends a frame a second, far too many to attest one by one (and Play
/// Integrity's daily allowance is shared by every server the store app talks
/// to). So it attests itself once to open a session, sends the session with
/// every frame (`X-Station-Session`), and opens a new one before the old ends.
///
/// While no session can be had the kiosk is in [StationAttestState.failed]: the
/// screen says so in place of its hint, sends nothing, and this keeps trying
/// every [retryEvery]. With the server's emergency switch on, frames go without
/// a session ([StationAttestState.bypass]) and a session is still tried for,
/// less often.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/api.dart';
import 'attest_messages.dart';
import 'attestation.dart';

enum StationAttestState {
  /// The first answer has not come yet. Frames wait for it.
  starting,

  /// The server verifies nothing for this platform, or refused the kiosk's
  /// credentials (which the frames will say): frames go as they always did.
  notRequired,

  /// A session is in hand.
  ready,

  /// No session, and the emergency switch is on: frames go without one.
  bypass,

  /// No session and no switch: nothing can be recorded.
  failed,
}

class StationAttestation extends ChangeNotifier {
  StationAttestation({
    AppAttestation? attestation,
    AttestSubject? Function()? subject,
    DateTime Function()? now,
    Timer Function(Duration after, void Function() run)? timer,
    this.retryEvery = const Duration(seconds: 30),
    this.bypassRetryEvery = const Duration(seconds: 60),
    this.refreshBefore = const Duration(seconds: 120),
  }) : _attestation = attestation ?? AppAttestation.instance,
       _subject = subject ?? (() => AttestSubject.kiosk),
       _now = now ?? DateTime.now,
       _timer = timer ?? Timer.new;

  final AppAttestation _attestation;
  final AttestSubject? Function() _subject;
  final DateTime Function() _now;
  final Timer Function(Duration after, void Function() run) _timer;

  /// How long after a failure the next attempt is made. Also the pause after
  /// the server answers that it cannot reach Google.
  final Duration retryEvery;

  /// How often a session is tried for while the emergency switch is on.
  final Duration bypassRetryEvery;

  /// A session is renewed when less than this is left of it.
  final Duration refreshBefore;

  StationAttestState _state = StationAttestState.starting;
  StationSession? _session;
  Map<String, String> _bypassFields = const {};
  String? _message;
  Timer? _next;
  Future<void>? _running;
  bool _disposed = false;

  StationAttestState get state => _state;

  /// What the screen says while nothing can be recorded; null otherwise.
  String? get message =>
      _state == StationAttestState.failed ? _message : null;

  bool get failed => _state == StationAttestState.failed;

  /// Whether a frame may be sent now.
  bool get blocksChecks =>
      _state == StationAttestState.starting ||
      _state == StationAttestState.failed;

  /// The session for the next frame, or null when there is none or it has run
  /// out (the server would refuse it; the refusal renews it).
  String? get session {
    final current = _session;
    if (current == null || !_now().isBefore(current.expiresAt)) return null;
    return current.session;
  }

  /// What a frame carries without a session, under the emergency switch.
  Map<String, String> get frameFields =>
      _state == StationAttestState.bypass ? _bypassFields : const {};

  /// Opens the first session. Call once, when the kiosk opens.
  void start() => unawaited(_obtain());

  /// The kiosk came back to the front: renew what may have run out meanwhile.
  void resume() {
    final current = _session;
    if (_state == StationAttestState.ready &&
        current != null &&
        current.expiresAt.difference(_now()) > refreshBefore) {
      return;
    }
    unawaited(_obtain());
  }

  /// A frame was refused for its session (428): opens a new one. True when
  /// the frame may be sent once more, with [session] and [frameFields].
  Future<bool> renew() async {
    _session = null;
    await _obtain();
    return _state == StationAttestState.ready ||
        _state == StationAttestState.bypass ||
        _state == StationAttestState.notRequired;
  }

  /// A frame sent again after [renew] was refused once more. Something is
  /// wrong that a new session does not mend, and asking for one a second would
  /// spend an attestation on every frame: the kiosk stops and tries later.
  void refusedAgain() {
    if (_disposed) return;
    _session = null;
    _message = AttestText.kioskFailed;
    _set(StationAttestState.failed);
    _schedule(retryEvery);
  }

  Future<void> _obtain() => _running ??= _run().whenComplete(() {
    _running = null;
  });

  Future<void> _run() async {
    _next?.cancel();
    final subject = _subject();
    if (subject == null) {
      // Not provisioned: the kiosk says so on its own screen.
      _set(StationAttestState.notRequired);
      return;
    }
    try {
      final outcome = await _attestation.stationSession(subject);
      if (_disposed) return;
      switch (outcome) {
        case StationNoAttestation():
          _session = null;
          _set(StationAttestState.notRequired);
        case StationSessionOpened(:final session):
          _session = session;
          _set(StationAttestState.ready);
          _schedule(_untilRenewal(session));
        case StationBypass(:final fields):
          _session = null;
          _bypassFields = fields;
          _set(StationAttestState.bypass);
          _schedule(bypassRetryEvery);
      }
    } catch (error) {
      if (_disposed) return;
      if (kDebugMode) debugPrint('kiosk attestation: $error');
      final current = _session;
      if (_state == StationAttestState.ready &&
          current != null &&
          _now().isBefore(current.expiresAt)) {
        // A renewal that failed: the session in hand works until it ends.
        final left = current.expiresAt.difference(_now());
        _schedule(left < retryEvery ? left : retryEvery);
        return;
      }
      _session = null;
      _message = error is AttestRefusal
          ? error.message
          : AttestText.kioskFailed;
      _set(StationAttestState.failed);
      _schedule(retryEvery);
    }
  }

  /// From now until [session] is to be renewed; never less than a few seconds,
  /// so a server handing out very short sessions is not asked in a loop.
  Duration _untilRenewal(StationSession session) {
    final wait = session.expiresAt.subtract(refreshBefore).difference(_now());
    const floor = Duration(seconds: 10);
    return wait < floor ? floor : wait;
  }

  void _schedule(Duration after) {
    _next?.cancel();
    if (_disposed) return;
    _next = _timer(after, () {
      if (!_disposed) unawaited(_obtain());
    });
  }

  void _set(StationAttestState state) {
    _state = state;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    super.dispose();
  }
}
