import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pages/staff/staff_question.dart';

/// The request a question makes (decision D91): it lives outside the sheet or the dialog
/// that asks, so what the server said does not depend on the question still being open.
/// No screen here: the request is a plain object that tells those who listen.

void main() {
  group('the request of a question', () {
    test('is not on its way, and has not been done, before it is asked for', () {
      final attempt = StaffAttempt(() async => null);

      expect(attempt.busy, isFalse);
      expect(attempt.succeeded, isFalse);
      expect(attempt.error, isNull);
    });

    test('is on its way while the answer is awaited, and done when it came', () async {
      final answer = Completer<String?>();
      final attempt = StaffAttempt(() => answer.future);
      final told = <bool>[];
      attempt.addListener(() => told.add(attempt.busy));

      final waiting = attempt.run();
      expect(attempt.busy, isTrue);
      answer.complete(null);
      await waiting;

      expect(attempt.busy, isFalse);
      expect(attempt.succeeded, isTrue);
      expect(attempt.error, isNull);
      // Told when it began and when it ended, so a question is drawn again both times.
      expect(told, [true, false]);
    });

    test('says why it was not done when the answer is a refusal, and can be asked again', () async {
      var refuse = true;
      var calls = 0;
      final attempt = StaffAttempt(() async {
        calls++;
        return refuse ? 'Không được.' : null;
      });

      await attempt.run();
      expect(attempt.succeeded, isFalse);
      expect(attempt.error, 'Không được.');

      refuse = false;
      await attempt.run();
      expect(attempt.succeeded, isTrue);
      expect(attempt.error, isNull);
      expect(calls, 2);
    });

    test('asked twice while it is on its way is one request and one wait', () async {
      final answer = Completer<String?>();
      var calls = 0;
      final attempt = StaffAttempt(() {
        calls++;
        return answer.future;
      });

      final first = attempt.run();
      final second = attempt.run();
      expect(calls, 1);
      expect(identical(first, second), isTrue);
      answer.complete(null);
      await Future.wait([first, second]);

      expect(calls, 1);
      expect(attempt.succeeded, isTrue);
    });

    test('finished is nothing to wait for when no request is on its way', () async {
      final attempt = StaffAttempt(() async => null);

      var done = false;
      unawaited(attempt.finished.then((_) => done = true));
      await Future<void>.delayed(Duration.zero);

      expect(done, isTrue);
      expect(attempt.succeeded, isFalse);
    });

    test('finished is the wait for the request that is on its way', () async {
      final answer = Completer<String?>();
      final attempt = StaffAttempt(() => answer.future);
      unawaited(attempt.run());

      var done = false;
      unawaited(attempt.finished.then((_) => done = true));
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);

      answer.complete(null);
      await attempt.finished;
      expect(attempt.succeeded, isTrue);
    });

    test('a fault in the request is reported and said shortly, and nothing is left stuck', () async {
      final reported = <FlutterErrorDetails>[];
      final handler = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = handler);

      final attempt = StaffAttempt(() async => throw StateError('broken'));
      await attempt.run();

      expect(attempt.busy, isFalse);
      expect(attempt.succeeded, isFalse);
      expect(attempt.error, 'Không làm được.');
      expect(reported.single.exception, isA<StateError>());
    });

    test('the refusal of an earlier try is gone while the next one is on its way', () async {
      var first = true;
      final answer = Completer<String?>();
      final attempt = StaffAttempt(() {
        if (first) {
          first = false;
          return Future<String?>.value('Từ chối.');
        }
        return answer.future;
      });

      await attempt.run();
      expect(attempt.error, 'Từ chối.');

      unawaited(attempt.run());
      expect(attempt.error, isNull);
      expect(attempt.busy, isTrue);
      answer.complete(null);
      await attempt.finished;
      expect(attempt.succeeded, isTrue);
    });
  });
}
