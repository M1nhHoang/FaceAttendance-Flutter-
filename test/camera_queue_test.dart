import 'dart:async';

import 'package:flutter_application_1/utils/camera_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CameraQueue.run', () {
    test('runs operations one at a time, in the order they were queued',
        () async {
      final queue = CameraQueue();
      final log = <String>[];

      Future<void> op(String name, int ms) async {
        log.add('$name start');
        await Future<void>.delayed(Duration(milliseconds: ms));
        log.add('$name end');
      }

      // The first is the slowest: without the queue the others would start and
      // finish inside it, which is exactly the overlap that crashed the app.
      final a = queue.run(() => op('open', 30));
      final b = queue.run(() => op('pause', 1));
      final c = queue.run(() => op('dispose', 10));
      await Future.wait([a, b, c]);

      expect(log, [
        'open start',
        'open end',
        'pause start',
        'pause end',
        'dispose start',
        'dispose end',
      ]);
    });

    test('does not start an operation in the same call that queued it', () {
      final queue = CameraQueue();
      var started = false;
      queue.run(() async => started = true);
      expect(started, isFalse);
    });

    test('returns each operation\'s result to its caller', () async {
      final queue = CameraQueue();
      final first = queue.run(() async => 1);
      final second = queue.run(() async => 'two');
      expect(await first, 1);
      expect(await second, 'two');
    });

    test('a failing operation reports to its caller and does not block the '
        'next', () async {
      final queue = CameraQueue();
      final failing = queue.run<void>(() async => throw StateError('boom'));
      final after = queue.run(() async => 'ran');
      await expectLater(failing, throwsStateError);
      expect(await after, 'ran');
    });

    test('an operation that throws synchronously is still contained', () async {
      final queue = CameraQueue();
      final failing = queue.run<void>(() => throw ArgumentError('sync'));
      final after = queue.run(() async => 'ran');
      await expectLater(failing, throwsArgumentError);
      expect(await after, 'ran');
    });

    test('isBusy covers queued and running operations', () async {
      final queue = CameraQueue();
      expect(queue.isBusy, isFalse);
      final gate = Completer<void>();
      final running = queue.run(() => gate.future);
      final waiting = queue.run(() async {});
      expect(queue.isBusy, isTrue);
      gate.complete();
      await running;
      await waiting;
      // The bookkeeping runs one microtask after the operation completes.
      await Future<void>.delayed(Duration.zero);
      expect(queue.isBusy, isFalse);
    });

    // The two timing tests run on testWidgets' fake clock: with real timers a
    // busy test machine could stretch one delay past another and fail them.
    // The queue is made inside the test body, in the fake-time zone.
    testWidgets(
        'the stuck timer starts when an operation starts, not when it is queued',
        (tester) async {
      // Three operations queued at once. The second starts only after the
      // first (8 s) and runs 6 s; with a 10 s limit counted from queue time it
      // was cut off at 10 s and the third overlapped it.
      final queue = CameraQueue(stuckAfter: const Duration(seconds: 10));
      final log = <String>[];
      unawaited(queue.run(() async {
        await Future<void>.delayed(const Duration(seconds: 8));
        log.add('first end');
      }));
      unawaited(queue.run(() async {
        log.add('second start');
        await Future<void>.delayed(const Duration(seconds: 6));
        log.add('second end');
      }));
      unawaited(queue.run(() async => log.add('third start')));

      await tester.pump(const Duration(seconds: 11));
      expect(log, ['first end', 'second start'],
          reason: 'at 11 s the second has run 3 s of its own 10 s');
      await tester.pump(const Duration(seconds: 4));
      expect(log, ['first end', 'second start', 'second end', 'third start']);
    });

    testWidgets('a stuck operation holds the queue only until stuckAfter',
        (tester) async {
      final queue = CameraQueue(stuckAfter: const Duration(seconds: 10));
      final never = Completer<void>();
      unawaited(queue.run(() => never.future));
      var nextRan = false;
      unawaited(queue.run(() async => nextRan = true));

      await tester.pump(const Duration(seconds: 9));
      expect(nextRan, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(nextRan, isTrue);
    });
  });

  group('CameraQueue.claim', () {
    test('takes the camera from the previous holder, and waits for it to let '
        'go', () async {
      final queue = CameraQueue();
      final kioskA = Object();
      final kioskB = Object();
      final log = <String>[];

      await queue.claim(kioskA, () async {
        log.add('A releasing');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('A released');
      });
      expect(queue.holder, same(kioskA));

      await queue.claim(kioskB, () async => log.add('B released'));
      log.add('B opens');

      expect(log, ['A releasing', 'A released', 'B opens']);
      expect(queue.holder, same(kioskB));
    });

    test('claiming again as the same holder does not release it', () async {
      final queue = CameraQueue();
      final screen = Object();
      var released = 0;
      await queue.claim(screen, () async => released++);
      await queue.claim(screen, () async => released++);
      expect(released, 0);
      expect(queue.holder, same(screen));
    });

    test('a failing release does not stop the new holder', () async {
      final queue = CameraQueue();
      final old = Object();
      final fresh = Object();
      await queue.claim(old, () async => throw StateError('already gone'));
      await queue.claim(fresh, () async {});
      expect(queue.holder, same(fresh));
    });

    test('isLatestClaim is true only until the next claim, by anyone',
        () async {
      final queue = CameraQueue();
      final screen = Object();
      final other = Object();
      final first = await queue.claim(screen, () async {});
      expect(queue.isLatestClaim(first), isTrue);

      // The same screen claiming again still makes the first claim stale: its
      // `create` closed the camera the first claim built.
      final second = await queue.claim(screen, () async {});
      expect(queue.isLatestClaim(first), isFalse);
      expect(queue.isLatestClaim(second), isTrue);

      // A release does not make a new camera, so the claim stays the latest.
      queue.release(screen);
      expect(queue.isLatestClaim(second), isTrue);

      await queue.claim(other, () async {});
      expect(queue.isLatestClaim(second), isFalse);
    });

    test('release only forgets the current holder', () async {
      final queue = CameraQueue();
      final holder = Object();
      final other = Object();
      var released = 0;
      await queue.claim(holder, () async => released++);

      queue.release(other);
      expect(queue.holder, same(holder));

      queue.release(holder);
      expect(queue.holder, isNull);

      // Nothing is held any more, so the next claim has nobody to release.
      await queue.claim(other, () async {});
      expect(released, 0);
    });
  });
}
