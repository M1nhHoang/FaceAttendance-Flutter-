import 'dart:async';

import 'package:flutter/material.dart';

/// What the screen that enrols a face tells the profile that opened it, so that the
/// profile can wait for the server after the screen has gone.
///
/// The screen can be left while the photograph is still on its way: its "Huỷ" and the
/// Back key work then, on purpose, so that a server that does not answer does not
/// hold the person in the screen. The server goes on and has the face a few seconds
/// later. A profile that asked for the roster at the moment the screen closed asked
/// before that, was told the person has no face, and said "Chưa đăng ký" until
/// something else read the roster again (seen on the emulator, 2026-11-26).
///
/// "On its way" starts at the shutter, and not at the request. Between the two the
/// screen puts the camera away and encodes the frame, which takes from a fraction of
/// a second to more than a second, and a person who goes back in that time leaves a
/// screen that has a photograph to send and has not sent it yet. Seen on the emulator
/// on 2026-11-27: Back 0.4 seconds after the shutter, the screen was drawn for the
/// length of the transition that closed it, sent the photograph in that time, and the
/// profile, which had been told nothing was on its way, said the person had no face
/// while the server had it.
///
/// So the screen [start]s an attempt when the shutter is pressed and finishes it when
/// it knows how it ended, and the profile that opened the screen asks [settle] what
/// the screen's closing comes to: while an attempt is open it waits for it, and the
/// profile tells the roster only after it (decision D86).
class EnrolmentProgress {
  EnrolmentAttempt? _latest;

  /// The shutter was pressed, or a picture was chosen: a photograph is on its way from
  /// now until the returned attempt is finished, whatever becomes of the screen.
  EnrolmentAttempt start() {
    final attempt = EnrolmentAttempt._();
    _latest = attempt;
    return attempt;
  }

  /// [start]s an attempt around [send], a request that is the whole of it, and
  /// finishes the attempt when the request is over: the server took the photograph if
  /// [send] returns, and did not if it throws. Returns what [send] returns and throws
  /// what it throws.
  ///
  /// It does not depend on the screen being still there: a request that a screen sent
  /// and that was closed since is answered all the same, which a check of the screen's
  /// own `mounted` would not do.
  Future<T> track<T>(Future<T> Function() send) async {
    final attempt = start();
    try {
      final result = await send();
      attempt.finish(taken: true);
      return result;
    } catch (_) {
      attempt.finish(taken: false);
      rethrow;
    }
  }

  /// What the closing of the screen comes to, once the server has said what it has
  /// to say.
  ///
  /// [closed] is what the screen answered: true when it ran to its end, null when the
  /// person went back. True is believed and not waited on. Otherwise, when an attempt
  /// was started, this waits for the last one to be finished: true if the server took
  /// the photograph. If it did not (the server refused it or could not be reached, or
  /// none was sent because the screen was left first), nothing is enrolled and
  /// [closed] stands as it was.
  Future<bool?> settle(bool? closed) async {
    if (closed == true) return true;
    final latest = _latest;
    if (latest == null) return closed;
    return await latest.taken ? true : closed;
  }
}

/// One photograph on its way: from the shutter until the server has answered, or until
/// it is known that none will be sent (the screen was left while the picture was made,
/// or the picture could not be read).
class EnrolmentAttempt {
  EnrolmentAttempt._();

  final Completer<bool> _taken = Completer<bool>();

  /// Completes, once the attempt is finished, with whether the server took the
  /// photograph.
  Future<bool> get taken => _taken.future;

  /// Ends the attempt: [taken] says whether the server has the face. Only the first
  /// call counts, so that an attempt can be finished where its outcome is known and
  /// again, as not taken, at any place where the code around it can leave early.
  void finish({required bool taken}) {
    if (!_taken.isCompleted) _taken.complete(taken);
  }
}

/// Whether the screen that [context] belongs to has been left, though it may still be
/// drawn: a screen that is popped stays in the tree for the length of the transition
/// that closes it (a good part of a second, in which `mounted` is still true), and its
/// route is off the navigator from the moment of the pop.
///
/// The camera screen asks before it sends a photograph: a person who went back before
/// the photograph was on its way has changed their mind, and nothing is sent.
bool enrolmentScreenLeft(BuildContext context) {
  if (!context.mounted) return true;
  final route = ModalRoute.of(context);
  return route != null && !route.isActive;
}

/// Opens a screen that enrols a face over the navigator of [context], and answers
/// true when a face is on the server by the time the screen is done with.
///
/// [screen] builds the screen with the [EnrolmentProgress] it reports to. The answer
/// is the screen's own when it ran to its end; when it was left, it is given once the
/// photograph that was on its way, if there was one, has been answered ([settle]).
Future<bool?> openEnrolmentWith(
  BuildContext context, {
  required Widget Function(EnrolmentProgress progress) screen,
}) async {
  final progress = EnrolmentProgress();
  final closed = await Navigator.of(
    context,
  ).push<bool>(MaterialPageRoute<bool>(builder: (_) => screen(progress)));
  return progress.settle(closed);
}
