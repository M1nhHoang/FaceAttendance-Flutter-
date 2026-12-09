import 'dart:async';

import 'package:flutter_application_1/api/endpoints/attendance_endpoints.dart';
import 'package:flutter_application_1/api/models/enums.dart' show LocationMissing;
import 'package:flutter_application_1/services/check_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// The fix a check may use, chosen with a fake clock and fake positions.
///
/// The clock is fake for ages and cooldowns. The wait for a new fix uses a real
/// timer, kept to a few tens of milliseconds, so a test that waits for it to
/// run out stays fast.
void main() {
  group('choosing the fix for a check', () {
    late _FakeClock clock;
    late _FakeSource source;
    late _FakeRefusalStore store;
    late List<CheckFix> offered;
    CheckLocation make({
      Duration maxWait = const Duration(milliseconds: 40),
      Duration reducedWait = const Duration(milliseconds: 25),
      Duration? checkLimit,
      Duration failureSettle = Duration.zero,
    }) => CheckLocation(
      source: source,
      clock: clock,
      maxWait: maxWait,
      reducedWait: reducedWait,
      checkLimit: checkLimit,
      failureSettle: failureSettle,
      onFix: offered.add,
      refusalStore: store,
    );

    setUp(() {
      clock = _FakeClock();
      source = _FakeSource();
      store = _FakeRefusalStore();
      offered = [];
    });

    test('a fresh, accurate fix is used at once', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      expect(location.state, CheckLocationState.ready);
      expect(location.isFollowing, isTrue);

      source.emit(_position(clock, accuracy: 12.34));
      await _settle();
      clock.advance(const Duration(seconds: 3));

      var waited = false;
      final fix = await location.fixForCheck(onWaiting: () => waited = true);

      expect(waited, isFalse);
      expect(source.currentRequests, 0);
      expect(fix, isNotNull);
      expect(fix!.latitude, 10.7769);
      expect(fix.longitude, 106.7008);
      expect(fix.accuracy, 12.34);
      expect(fix.age, const Duration(seconds: 3));
      expect(fix.mocked, isFalse);
      expect(offered, hasLength(1));
    });

    test(
      'a stale fix is not used; a new one is requested and waited for',
      () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, latitude: 1));
        await _settle();
        clock.advance(const Duration(seconds: 16));
        expect(location.freshFix(), isNull);
        expect(location.latest!.age, const Duration(seconds: 16));

        // The request answers with a new fix from somewhere else.
        source.nextCurrent = () async => _position(clock, latitude: 2);
        var waited = false;
        final fix = await location.fixForCheck(onWaiting: () => waited = true);

        expect(waited, isTrue);
        expect(source.currentRequests, 1);
        expect(fix!.latitude, 2);
        expect(fix.age, Duration.zero);
      },
    );

    test('a fix exactly at the limits is used', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, accuracy: 50));
      await _settle();
      clock.advance(const Duration(seconds: 15));
      expect(location.freshFix(), isNotNull);
    });

    test('an inaccurate fix is not used at once: the check waits first, then '
        'sends it with its real accuracy', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      clock.advance(const Duration(seconds: 1));
      source.emit(_position(clock, accuracy: 80));
      await _settle();
      clock.advance(const Duration(seconds: 2));
      // The request does not answer within the wait.
      source.nextCurrent = () => Completer<Position>().future;

      var waited = false;
      final watch = Stopwatch()..start();
      final fix = await location.fixForCheck(onWaiting: () => waited = true);

      expect(waited, isTrue);
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(35));
      // The stream is delivering, just not accurately enough: no one-off.
      expect(source.currentRequests, 0);
      expect(fix, isNotNull);
      expect(fix!.accuracy, 80);
      expect(fix.age, const Duration(seconds: 2));
      expect(fix.mocked, isFalse);
      // An inaccurate fix is not offered for the address.
      expect(offered, isEmpty);
    });

    test(
      'a fix just over the accuracy limit is a fallback, not a fresh fix',
      () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, accuracy: 50.1));
        await _settle();
        expect(location.freshFix(), isNull);
        source.nextCurrent = () => Completer<Position>().future;

        var waited = false;
        final fix = await location.fixForCheck(onWaiting: () => waited = true);

        expect(waited, isTrue);
        expect(fix!.accuracy, 50.1);
      },
    );

    test('the fallback is the most accurate fix of the last 15 seconds, '
        'including fixes that arrive during the wait', () async {
      final location = make(maxWait: const Duration(milliseconds: 80));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, latitude: 1, accuracy: 300));
      await _settle();
      clock.advance(const Duration(seconds: 4));
      source.emit(_position(clock, latitude: 2, accuracy: 120));
      await _settle();
      clock.advance(const Duration(seconds: 4));
      source.emit(_position(clock, latitude: 3, accuracy: 500));
      await _settle();
      source.nextCurrent = () => Completer<Position>().future;

      final pending = location.fixForCheck();
      await _settle();
      // During the wait: better than the 500 one, worse than the 120 one,
      // then better than both.
      source.emit(_position(clock, latitude: 4, accuracy: 200));
      await _settle();
      source.emit(_position(clock, latitude: 5, accuracy: 90));
      await _settle();
      final fix = await pending;

      expect(fix!.latitude, 5);
      expect(fix.accuracy, 90);
      expect(location.bestRecentFix()!.latitude, 5);
    });

    test('a better fix that is more than 15 seconds old is never the '
        'fallback', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, latitude: 1, accuracy: 20));
      await _settle();
      // Still fresh in accuracy terms, but 20 s old when the next one arrives.
      clock.advance(const Duration(seconds: 20));
      source.emit(_position(clock, latitude: 2, accuracy: 900));
      await _settle();
      source.nextCurrent = () => Completer<Position>().future;

      final fix = await location.fixForCheck();

      expect(fix!.latitude, 2);
      expect(fix.accuracy, 900);
    });

    test('no fix at most 15 seconds old at all: no coordinates, however good '
        'the old one was', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, accuracy: 3));
      await _settle();
      clock.advance(const Duration(seconds: 16));
      source.nextCurrent = () => Completer<Position>().future;

      expect(await location.fixForCheck(), isNull);
      expect(location.bestRecentFix(), isNull);
    });

    test('during the cooldown the fallback is used at once, without a wait '
        'or a request', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, accuracy: 700));
      await _settle();
      source.nextCurrent = () => Completer<Position>().future;
      expect(await location.fixForCheck(), isNotNull);
      expect(source.currentRequests, 0);

      // Inside the cooldown, the fix is still under 15 s old.
      clock.advance(const Duration(seconds: 5));
      source.emit(_position(clock, latitude: 7, accuracy: 400));
      await _settle();
      var waited = false;
      final watch = Stopwatch()..start();
      final fix = await location.fixForCheck(onWaiting: () => waited = true);

      expect(waited, isFalse);
      expect(watch.elapsedMilliseconds, lessThan(30));
      expect(source.currentRequests, 0);
      expect(fix!.latitude, 7);
      expect(fix.accuracy, 400);

      // Once nothing is under 15 s old, the cooldown gives no coordinates.
      clock.advance(const Duration(seconds: 20));
      expect(await location.fixForCheck(), isNull);
      expect(source.currentRequests, 0);
    });

    test('an accurate fix is preferred over a better-timed fallback', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, latitude: 1, accuracy: 30));
      await _settle();
      clock.advance(const Duration(seconds: 2));
      source.emit(_position(clock, latitude: 2, accuracy: 600));
      await _settle();

      final fix = await location.fixForCheck();

      expect(fix!.latitude, 1);
      expect(fix.accuracy, 30);
      expect(source.currentRequests, 0);
    });

    test('nothing at all, then the wait times out; the next checks do not '
        'wait again until the cooldown has passed', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.nextCurrent = () async => throw TimeoutException('no fix');

      var waits = 0;
      final watch = Stopwatch()..start();
      expect(await location.fixForCheck(onWaiting: () => waits++), isNull);
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(35));
      expect(waits, 1);
      expect(source.currentRequests, 1);

      // Inside the cooldown: no wait, no request.
      clock.advance(const Duration(seconds: 30));
      expect(await location.fixForCheck(onWaiting: () => waits++), isNull);
      expect(waits, 1);
      expect(source.currentRequests, 1);

      // A fresh fix arriving meanwhile is used even inside the cooldown.
      source.emit(_position(clock));
      await _settle();
      expect(await location.fixForCheck(), isNotNull);

      // Past the cooldown, with the fix gone stale, it waits again.
      clock.advance(const Duration(seconds: 61));
      expect(await location.fixForCheck(onWaiting: () => waits++), isNull);
      expect(waits, 2);
      expect(source.currentRequests, 2);
    });

    test('a fix the stream delivers during the wait ends it', () async {
      final location = make(maxWait: const Duration(seconds: 5));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.nextCurrent = () => Completer<Position>().future;

      final pending = location.fixForCheck();
      await _settle();
      source.emit(_position(clock, latitude: 3));
      final watch = Stopwatch()..start();
      final fix = await pending;

      expect(fix!.latitude, 3);
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('a mocked fix is used and reported as mocked', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, mocked: true));
      await _settle();

      final fix = await location.fixForCheck();

      expect(fix!.mocked, isTrue);
    });

    test('permission denied: no stream, no wait, no location', () async {
      source.permission = LocationPermission.denied;
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);

      expect(location.state, CheckLocationState.denied);
      expect(location.isFollowing, isFalse);
      var waited = false;
      expect(
        await location.fixForCheck(onWaiting: () => waited = true),
        isNull,
      );
      expect(waited, isFalse);
      expect(source.currentRequests, 0);
      expect(source.streamsOpened, 0);
    });

    test('permission denied forever is treated the same', () async {
      source.permission = LocationPermission.deniedForever;
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      expect(location.state, CheckLocationState.denied);
      expect(await location.fixForCheck(), isNull);
    });

    test('location service off: no wait, no location; switched on later, '
        'the next check starts following again', () async {
      source.serviceOn = false;
      final location = make(maxWait: const Duration(seconds: 2));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);

      expect(location.state, CheckLocationState.serviceOff);
      expect(location.isFollowing, isFalse);
      expect(await location.fixForCheck(), isNull);
      expect(source.currentRequests, 0);

      source.serviceOn = true;
      // The check starts the stream and waits for it: no one-off request.
      final pending = location.fixForCheck();
      await _settle();
      await _settle();
      source.emit(_position(clock));
      final fix = await pending;
      expect(source.currentRequests, 0);
      expect(location.state, CheckLocationState.ready);
      expect(fix, isNotNull);
      expect(location.isFollowing, isTrue);
    });

    test(
      'the age counts how old the fix already was when it arrived',
      () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        // Stamped ten seconds before it reached the app.
        source.emit(_position(clock, takenAgo: const Duration(seconds: 10)));
        await _settle();
        expect(location.freshFix()!.age, const Duration(seconds: 10));
        clock.advance(const Duration(seconds: 6));
        expect(location.freshFix(), isNull);
        expect(location.latest!.age, const Duration(seconds: 16));
      },
    );

    test('a fix stamped in the future (device clock behind) counts from its '
        'arrival', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, takenAgo: const Duration(minutes: -5)));
      await _settle();
      expect(location.freshFix()!.age, Duration.zero);
      clock.advance(const Duration(seconds: 4));
      expect(location.freshFix()!.age, const Duration(seconds: 4));
    });

    test('a correction of the wall clock does not change an age', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock));
      await _settle();
      clock.wall = clock.wall.add(const Duration(hours: 3));
      clock.advance(const Duration(seconds: 2), wall: false);
      expect(location.freshFix()!.age, const Duration(seconds: 2));
    });

    test('a late reply to a request does not replace a newer fix', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, latitude: 5));
      await _settle();
      // Delivered now, but taken a minute ago.
      source.emit(
        _position(clock, latitude: 6, takenAgo: const Duration(minutes: 1)),
      );
      await _settle();
      expect(location.latest!.latitude, 5);
    });

    test(
      'pause stops following and resume starts again; dispose stops it',
      () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        expect(source.listening, isTrue);
        source.emit(_position(clock)); // delivering: nothing pending
        await _settle();

        location.pause();
        expect(location.isFollowing, isFalse);
        expect(source.listening, isFalse);

        await location.resume();
        expect(location.isFollowing, isTrue);
        expect(source.listening, isTrue);
        expect(source.streamsOpened, 2);

        location.dispose();
        expect(source.listening, isFalse);
        // A start after dispose does nothing.
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        expect(source.listening, isFalse);
      },
    );

    group('pause while a settings check may be pending', () {
      test('a stream that has delivered nothing is kept through a pause, so '
          'a refusal made while the app is away is heard', () async {
        final location = make();
        await location.start();
        location.pause();
        expect(location.isFollowing, isTrue);
        expect(source.listening, isTrue);

        // The user comes back and answers "No thanks".
        await location.resume();
        expect(source.streamsOpened, 1); // no second stream, no second dialog
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        expect(location.isRefused, isTrue);
        await location.resume();
        expect(source.streamsOpened, 1);
      });

      test('a kept stream that delivers while the app is paused is stopped and '
          'the fix dropped', () async {
        final location = make();
        await location.start();
        location.pause();
        source.emit(_position(clock, accuracy: 5));
        await _settle();

        expect(location.isFollowing, isFalse);
        expect(location.latest, isNull);
        expect(location.recentCount, 0);
        expect(offered, isEmpty);
        await location.resume();
        expect(source.streamsOpened, 2);
      });

      test(
        'a stream that was delivering is stopped by the pause as before',
        () async {
          final location = make();
          await location.start();
          source.emit(_position(clock));
          await _settle();
          location.pause();
          expect(location.isFollowing, isFalse);
          expect(source.listening, isFalse);
        },
      );
    });

    test('a pause while starting is honoured', () async {
      final location = make();
      final starting = location.start();
      location.pause();
      await starting;
      expect(location.isFollowing, isFalse);
      expect(source.streamsOpened, 0);
    });

    test('a stream error with the service really off stops following; the next '
        'check starts again', () async {
      final location = make(maxWait: const Duration(seconds: 2));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.serviceOn = false;
      source.fail(const LocationServiceDisabledException());
      await _settle();
      await _settle();
      expect(location.isFollowing, isFalse);
      expect(location.isRefused, isFalse);

      source.serviceOn = true;
      final pending = location.fixForCheck();
      await _settle();
      await _settle();
      source.emit(_position(clock));
      expect(await pending, isNotNull);
      expect(source.currentRequests, 0);
      expect(location.isFollowing, isTrue);
    });

    test('any other stream error stops following without a refusal', () async {
      final location = make(maxWait: const Duration(seconds: 2));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.fail(StateError('receiver died'));
      await _settle();
      await _settle();
      expect(location.isFollowing, isFalse);
      expect(location.isRefused, isFalse);

      final pending = location.fixForCheck();
      await _settle();
      await _settle();
      source.emit(_position(clock));
      expect(await pending, isNotNull);
    });

    group('switching location off is not a refusal', () {
      test('the stream error arrives while the platform still says "on": after '
          'the settle time it says off, so it is no refusal and the next check '
          'starts a stream again', () async {
        final location = make(failureSettle: const Duration(milliseconds: 50));
        await location.start();
        final asked = source.serviceAsked;
        source.fail(const LocationServiceDisabledException());
        await _settle();
        // The platform's answer catches up with the switch a moment later.
        source.serviceOn = false;
        // The settle time is a real timer, which a busy machine runs late: the
        // test waits for the look at the service the settle ends with, and not for
        // a fixed time. Turned on again before that look, the switch would read
        // as a refusal.
        await _until(() => source.serviceAsked > asked);
        await _settle();
        expect(source.serviceAsked, greaterThan(asked));
        expect(location.isRefused, isFalse);
        expect(location.isFollowing, isFalse);

        source.serviceOn = true; // switched on again
        final pending = location.fixForCheck();
        await _settle();
        await _settle();
        expect(location.isFollowing, isTrue);
        source.emit(_position(clock));
        expect(await pending, isNotNull);
        expect(source.streamsOpened, 2);
      });

      test('a service that stays on after the error is a refusal', () async {
        final location = make(failureSettle: const Duration(milliseconds: 50));
        await location.start();
        source.fail(const LocationServiceDisabledException());
        // Waits for the refusal itself, however late a busy machine runs the
        // settle's timer (it once waited a fixed 120 ms for the 50 ms one, and
        // failed when the whole suite ran at once).
        await _until(() => location.isRefused);
        expect(location.isRefused, isTrue);
      });

      test('a screen closed during the settle time ends it quietly', () async {
        final location = make(failureSettle: const Duration(milliseconds: 50));
        await location.start();
        source.fail(const LocationServiceDisabledException());
        await _settle();
        location.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(location.isRefused, isFalse);
      });
    });

    // Without a platform provider to switch to (anywhere but Android; the
    // fake's default). On Android see the next group.
    group('settings dialog refused, no provider to switch to', () {
      test('the stream error is remembered: resume does not restart the '
          'stream, and checks make no request', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        // The service is on, yet the platform reports it disabled: the user
        // said no to the Play services settings dialog.
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        expect(location.isRefused, isTrue);
        expect(location.isFollowing, isFalse);
        expect(source.streamsOpened, 1);

        // The dialog closing resumes the app, again and again.
        await location.resume();
        await location.resume();
        location.pause();
        await location.resume();
        expect(source.streamsOpened, 1);
        expect(location.isFollowing, isFalse);

        var waited = false;
        final watch = Stopwatch()..start();
        final fix = await location.fixForCheck(onWaiting: () => waited = true);
        expect(fix, isNull);
        expect(waited, isFalse);
        expect(watch.elapsedMilliseconds, lessThan(500));
        expect(source.currentRequests, 0);
        expect(source.streamsOpened, 1);
      });

      test('a refusal by the one-off request is remembered too, and ends the '
          'wait at once', () async {
        final location = make(maxWait: const Duration(seconds: 5));
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async =>
            throw const LocationServiceDisabledException();

        final watch = Stopwatch()..start();
        final fix = await location.fixForCheck();
        expect(fix, isNull);
        expect(watch.elapsedMilliseconds, lessThan(1000));
        expect(location.isRefused, isTrue);
        expect(source.currentRequests, 1);

        expect(await location.fixForCheck(), isNull);
        expect(source.currentRequests, 1);
      });

      test('the same on approximate-only permission', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async =>
            throw const LocationServiceDisabledException();

        expect(await location.fixForCheck(), isNull);
        expect(location.isRefused, isTrue);
        expect(await location.fixForCheck(), isNull);
        expect(source.currentRequests, 1);
      });

      test('a new instance starts clean', () async {
        final first = make();
        await first.start();
        // A stream that has been running a while: not young.
        clock.advance(first.maxWait);
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        expect(first.isRefused, isTrue);
        first.dispose();

        final second = make();
        await second.start();
        // A stream that has been running a while: not young.
        clock.advance(second.maxWait);
        expect(second.isRefused, isFalse);
        expect(second.isFollowing, isTrue);
      });

      test('a fix that arrived before the refusal is still used', () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, accuracy: 300));
        await _settle();
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();

        final fix = await location.fixForCheck();
        expect(fix!.accuracy, 300);
        expect(source.currentRequests, 0);
      });

      test('nothing is saved for later screens', () async {
        final location = make();
        await location.start();
        clock.advance(location.maxWait);
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        expect(location.isRefused, isTrue);
        expect(location.usesPlatformProvider, isFalse);
        expect(store.saves, 0);
      });
    });

    group('settings dialog refused on Android: the platform provider', () {
      setUp(() => source.canForceLocationManager = true);

      test('a refusal switches this instance to the platform provider, saves '
          'it, and follows through it at once', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        clock.advance(location.maxWait);
        expect(source.streamForced, [false]);

        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        await _settle();
        expect(location.isRefused, isTrue);
        expect(location.usesPlatformProvider, isTrue);
        expect(store.saved, isTrue);
        expect(store.saves, 1);
        expect(source.streamForced, [false, true]);
        expect(location.isFollowing, isTrue);

        // The dialog closing resumes the app: no fused stream again.
        location.pause();
        await location.resume();
        expect(source.streamForced, [false, true, true]);

        source.emit(_position(clock, accuracy: 8));
        await _settle();
        final fix = await location.fixForCheck();
        expect(fix!.accuracy, 8);
        expect(source.requestForced.every((forced) => forced), isTrue);
      });

      test('the check that met the dialog still gets a fix from the platform '
          'provider within its wait', () async {
        final location = make(maxWait: const Duration(seconds: 3));
        await location.start();
        // The stream is young: its settings check is the dialog.
        final pending = location.fixForCheck();
        await _settle();
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        await _settle();
        expect(source.streamForced.last, isTrue);

        source.emit(_position(clock, accuracy: 6));
        final fix = await pending;
        expect(fix, isNotNull);
        expect(fix!.accuracy, 6);
        expect(source.requestForced, isNot(contains(false)));
      });

      test('a refusal by the one-off request switches too, and the fused '
          'stream goes', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        clock.advance(location.maxWait);
        source.nextCurrent = () async =>
            throw const LocationServiceDisabledException();
        final pending = location.fixForCheck();
        await _settle();
        await _settle();
        await _settle();
        expect(location.usesPlatformProvider, isTrue);
        expect(source.streamForced, [false, true]);
        source.emit(_position(clock, accuracy: 9));
        expect((await pending)!.accuracy, 9);
      });

      test('a new instance with the saved refusal starts on the platform '
          'provider and never on the fused one', () async {
        store.saved = true;
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        expect(location.usesPlatformProvider, isTrue);
        expect(location.isRefused, isTrue);
        expect(source.streamForced, [true]);

        // A stale fix: a request is made, through the platform provider.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => _position(clock, accuracy: 7);
        final fix = await location.fixForCheck();
        expect(fix!.accuracy, 7);
        expect(source.currentRequests, 1);
        expect(source.requestForced, [true]);
        expect(store.saves, 0, reason: 'already saved');
      });

      test('a check before any start also uses the saved refusal', () async {
        store.saved = true;
        final location = make(maxWait: const Duration(seconds: 2));
        source.nextCurrent = () async => _position(clock, accuracy: 7);
        final pending = location.fixForCheck();
        await _settle();
        await _settle();
        source.emit(_position(clock, accuracy: 5));
        expect(await pending, isNotNull);
        expect(source.streamForced, [true]);
        expect(source.requestForced, isNot(contains(false)));
      });

      test('switching location off is not saved as a refusal', () async {
        final location = make(failureSettle: const Duration(milliseconds: 50));
        await location.start();
        source.fail(const LocationServiceDisabledException());
        await _settle();
        source.serviceOn = false;
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(location.isRefused, isFalse);
        expect(location.usesPlatformProvider, isFalse);
        expect(store.saved, isFalse);

        // Switched on again: the next stream is the default one.
        source.serviceOn = true;
        await location.start();
        expect(source.streamForced, [false, false]);
      });

      group('the check rules still hold on the platform provider', () {
        setUp(() => store.saved = true);

        test('a fresh, accurate fix is used at once', () async {
          final location = make();
          await location.start();
          source.emit(_position(clock, accuracy: 12));
          await _settle();
          clock.advance(const Duration(seconds: 3));
          final fix = await location.fixForCheck();
          expect(fix!.age, const Duration(seconds: 3));
          expect(source.currentRequests, 0);
        });

        test('a fix older than 15 s is not used', () async {
          final location = make();
          await location.start();
          source.emit(_position(clock, accuracy: 5));
          await _settle();
          clock.advance(const Duration(seconds: 16));
          expect(location.freshFix(), isNull);
          expect(location.bestRecentFix(), isNull);
          expect(await location.fixForCheck(), isNull);
        });

        test('a fix worse than 50 m is waited past, then sent with its real '
            'accuracy, and the cooldown spares the next wait', () async {
          final location = make(maxWait: const Duration(milliseconds: 60));
          await location.start();
          source.emit(_position(clock, accuracy: 120));
          await _settle();
          var waited = false;
          final fix = await location.fixForCheck(onWaiting: () => waited = true);
          expect(waited, isTrue);
          expect(fix!.accuracy, 120);

          waited = false;
          final again = await location.fixForCheck(
            onWaiting: () => waited = true,
          );
          expect(waited, isFalse, reason: 'the cooldown is running');
          expect(again!.accuracy, 120);
          expect(source.requestForced, isNot(contains(false)));
        });

        test('approximate permission: one request at once, no wait for an '
            'accurate fix', () async {
          source.reduced = true;
          final location = make(maxWait: const Duration(seconds: 5));
          await location.start();
          source.nextCurrent = () async => _position(clock, accuracy: 1800);
          final watch = Stopwatch()..start();
          final fix = await location.fixForCheck();
          expect(watch.elapsedMilliseconds, lessThan(500));
          expect(fix!.accuracy, 1800);
          expect(source.requestForced, [true]);
        });
      });
    });

    test('pause forgets every fix, so one taken before a sleep is never sent '
        'after it', () async {
      final location = make(maxWait: const Duration(seconds: 2));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, accuracy: 5));
      await _settle();
      expect(location.freshFix(), isNotNull);

      location.pause();
      expect(location.latest, isNull);
      expect(location.freshFix(), isNull);
      expect(location.bestRecentFix(), isNull);
      expect(location.recentCount, 0);

      // The monotonic clock stopped while suspended: only seconds passed on it.
      clock.advance(const Duration(seconds: 2), wall: false);
      await location.resume();
      // The resumed stream is young: the check waits for it, no one-off.
      final pending = location.fixForCheck();
      await _settle();
      source.emit(_position(clock, latitude: 9));
      final fix = await pending;
      expect(source.currentRequests, 0);
      expect(fix!.latitude, 9);
    });

    test('an idle screen does not keep every fix it receives', () async {
      final location = make();
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      for (var i = 0; i < 200; i++) {
        source.emit(_position(clock, latitude: i.toDouble() / 100));
        await _settle();
        clock.advance(const Duration(seconds: 2));
      }
      // No check was made, so nothing but the arrival of a fix could prune.
      // 15 s of fixes every 2 s: at most eight, never two hundred.
      expect(location.recentCount, lessThanOrEqualTo(8));
    });

    group('the cooldown', () {
      test('restarts a stream that stopped meanwhile', () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('no fix');
        expect(await location.fixForCheck(), isNull);
        // Now in the cooldown. The stream dies.
        source.fail(StateError('receiver died'));
        await _settle();
        await _settle();
        expect(location.isFollowing, isFalse);
        expect(source.streamsOpened, 1);

        var waited = false;
        expect(
          await location.fixForCheck(onWaiting: () => waited = true),
          isNull,
        );
        await _settle();
        await _settle();
        expect(waited, isFalse);
        expect(source.streamsOpened, 2);
        expect(location.isFollowing, isTrue);
      });

      test('does not restart a paused stream', () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('no fix');
        await location.fixForCheck();
        location.pause();

        await location.fixForCheck();
        await _settle();
        // Paused: no second stream is opened by a check in the cooldown.
        expect(source.streamsOpened, 1);
      });

      test('does not restart after a refusal', () async {
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('no fix');
        await location.fixForCheck();
        source.fail(const LocationServiceDisabledException());
        await _settle();
        await _settle();
        expect(location.isRefused, isTrue);

        await location.fixForCheck();
        await _settle();
        expect(source.streamsOpened, 1);
      });
    });

    test('the one-off request is capped at the reduced wait on approximate '
        'permission, and at the full wait on precise', () async {
      source.reduced = true;
      final approximate = make(
        maxWait: const Duration(seconds: 5),
        reducedWait: const Duration(milliseconds: 60),
      );
      await approximate.start();
      // A stream that has been running a while: not young.
      clock.advance(approximate.maxWait);
      source.nextCurrent = () => Completer<Position>().future;
      final watch = Stopwatch()..start();
      expect(await approximate.fixForCheck(), isNull);
      expect(watch.elapsedMilliseconds, lessThan(1500));
      expect(source.lastTimeLimit, const Duration(milliseconds: 60));
      approximate.dispose();

      source.reduced = false;
      final precise = make(maxWait: const Duration(milliseconds: 70));
      await precise.start();
      // A stream that has been running a while: not young.
      clock.advance(precise.maxWait);
      source.nextCurrent = () => Completer<Position>().future;
      await precise.fixForCheck();
      expect(source.lastTimeLimit, const Duration(milliseconds: 70));
    });

    test('a platform call that never answers cannot hold a check up: it goes '
        'without coordinates when the limit is reached', () async {
      final location = make(checkLimit: const Duration(milliseconds: 80));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.hangPermission = true;

      final watch = Stopwatch()..start();
      final fix = await location.fixForCheck();

      expect(fix, isNull);
      expect(watch.elapsedMilliseconds, lessThan(1500));
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(70));
    });

    test('at the limit a fix at most 15 seconds old is still sent', () async {
      final location = make(checkLimit: const Duration(milliseconds: 80));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.emit(_position(clock, accuracy: 400));
      await _settle();
      source.hangPermission = true;

      final fix = await location.fixForCheck();
      expect(fix!.accuracy, 400);
    });

    group('the one-off request', () {
      test('not made while the stream is young and has delivered nothing: its '
          'settings check may be pending', () async {
        final location = make(maxWait: const Duration(seconds: 5));
        await location.start(); // no clock advance: the stream is young
        var waited = false;
        final pending = location.fixForCheck(onWaiting: () => waited = true);
        await _settle();
        await _settle();
        expect(waited, isTrue);
        expect(source.currentRequests, 0);

        // The stream answers in the end (the user pressed "Turn on").
        source.emit(_position(clock, latitude: 3));
        final fix = await pending;
        expect(fix!.latitude, 3);
        expect(source.currentRequests, 0);
      });

      test(
        'a young silent stream is waited for to the end of the wait, then '
        'the check goes without coordinates and no request was ever made',
        () async {
          final location = make();
          await location.start();
          final fix = await location.fixForCheck();
          expect(fix, isNull);
          expect(source.currentRequests, 0);
        },
      );

      test(
        'a stream that was started by the check itself is young too',
        () async {
          source.serviceOn = false;
          final location = make();
          await location.start(); // not started: the service is off
          source.serviceOn = true;
          final pending = location.fixForCheck();
          await _settle();
          await _settle();
          expect(location.isFollowing, isTrue);
          expect(source.currentRequests, 0);
          source.emit(_position(clock));
          expect(await pending, isNotNull);
        },
      );

      test('made when the stream has stayed silent for the whole wait since '
          'it started', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        clock.advance(const Duration(seconds: 2));
        source.nextCurrent = () async => _position(clock, latitude: 4);
        final fix = await location.fixForCheck();
        expect(source.currentRequests, 1);
        expect(fix!.latitude, 4);
      });

      test('made when the newest fix of the stream is older than the maximum '
          'age: the stream looks stalled', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        source.emit(_position(clock, latitude: 1));
        await _settle();
        clock.advance(const Duration(seconds: 16));
        source.nextCurrent = () async => _position(clock, latitude: 5);
        final fix = await location.fixForCheck();
        expect(source.currentRequests, 1);
        expect(fix!.latitude, 5);
      });

      test(
        'not made when the stream is delivering, however inaccurately',
        () async {
          final location = make();
          await location.start();
          source.emit(_position(clock, accuracy: 300));
          await _settle();
          clock.advance(const Duration(seconds: 3));
          await location.fixForCheck();
          expect(source.currentRequests, 0);
        },
      );

      test(
        'made when the stream is not running because the screen is paused',
        () async {
          final location = make(maxWait: const Duration(seconds: 2));
          await location.start();
          source.emit(_position(clock)); // delivering, so the pause stops it
          await _settle();
          location.pause();
          expect(location.isFollowing, isFalse);
          source.nextCurrent = () async => _position(clock, latitude: 6);
          final fix = await location.fixForCheck();
          expect(source.currentRequests, 1);
          expect(fix!.latitude, 6);
        },
      );

      test('approximate permission: a young stream is waited for, no request, '
          'no 4 s of waiting once it has answered', () async {
        source.reduced = true;
        final location = make(reducedWait: const Duration(seconds: 3));
        await location.start(); // young
        final watch = Stopwatch()..start();
        final pending = location.fixForCheck();
        await _settle();
        source.emit(_position(clock, accuracy: 2000));
        final fix = await pending;
        expect(source.currentRequests, 0);
        expect(fix!.accuracy, 2000);
        expect(watch.elapsedMilliseconds, lessThan(1000));
      });

      test('approximate permission: a young stream that stays silent costs one '
          'wait of the reduced wait, no request, and a cooldown', () async {
        source.reduced = true;
        final location = make(reducedWait: const Duration(milliseconds: 60));
        await location.start();
        final watch = Stopwatch()..start();
        expect(await location.fixForCheck(), isNull);
        expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(50));
        expect(source.currentRequests, 0);

        watch.reset();
        expect(await location.fixForCheck(), isNull);
        expect(watch.elapsedMilliseconds, lessThan(30));
        expect(source.currentRequests, 0);
      });

      test('not made while the app is inactive (a system dialog is in front), '
          'however long the stream has been silent', () async {
        final location = make(maxWait: const Duration(seconds: 2));
        await location.start();
        clock.advance(const Duration(seconds: 30)); // silent for a long time
        location.appInactive = true;
        var waited = false;
        final pending = location.fixForCheck(onWaiting: () => waited = true);
        await _settle();
        expect(waited, isTrue);
        expect(source.currentRequests, 0);

        // The user answered: the stream delivers.
        location.appInactive = false;
        source.emit(_position(clock, latitude: 8));
        expect((await pending)!.latitude, 8);
        expect(source.currentRequests, 0);
      });

      test(
        'made once the app is active again and the stream is still silent',
        () async {
          final location = make(maxWait: const Duration(seconds: 2));
          await location.start();
          clock.advance(const Duration(seconds: 30));
          location.appInactive = true;
          location.appInactive = false;
          source.nextCurrent = () async => _position(clock, latitude: 9);
          expect((await location.fixForCheck())!.latitude, 9);
          expect(source.currentRequests, 1);
        },
      );

      test(
        'approximate permission and inactive: no request, the first fix of the stream '
        'is waited for',
        () async {
          source.reduced = true;
          final location = make(reducedWait: const Duration(seconds: 3));
          await location.start();
          clock.advance(const Duration(seconds: 30));
          location.appInactive = true;
          final pending = location.fixForCheck();
          await _settle();
          source.emit(_position(clock, accuracy: 2000));
          expect((await pending)!.accuracy, 2000);
          expect(source.currentRequests, 0);
        },
      );

      test('a refusal while a check waits on a young stream ends the wait at '
          'once, with no request', () async {
        final location = make(maxWait: const Duration(seconds: 5));
        await location.start();
        final watch = Stopwatch()..start();
        final pending = location.fixForCheck();
        await _settle();
        source.fail(const LocationServiceDisabledException());
        expect(await pending, isNull);
        expect(watch.elapsedMilliseconds, lessThan(1000));
        expect(location.isRefused, isTrue);
        expect(source.currentRequests, 0);
      });

      test('the same on approximate permission', () async {
        source.reduced = true;
        final location = make(reducedWait: const Duration(seconds: 5));
        await location.start();
        final watch = Stopwatch()..start();
        final pending = location.fixForCheck();
        await _settle();
        source.fail(const LocationServiceDisabledException());
        expect(await pending, isNull);
        expect(watch.elapsedMilliseconds, lessThan(1000));
        expect(source.currentRequests, 0);
      });

      test(
        'approximate permission: an aged stream still gets the one request',
        () async {
          source.reduced = true;
          final location = make();
          await location.start();
          clock.advance(location.maxWait);
          source.nextCurrent = () async => _position(clock, accuracy: 1800);
          final fix = await location.fixForCheck();
          expect(source.currentRequests, 1);
          expect(fix!.accuracy, 1800);
        },
      );
    });

    group('approximate-only permission', () {
      test('no wait: a fresh position is requested at once and sent with its '
          'real accuracy and age', () async {
        source.reduced = true;
        final location = make(maxWait: const Duration(seconds: 5));
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        expect(location.isReducedAccuracy, isTrue);
        source.nextCurrent = () async => _position(clock, accuracy: 1800);

        var waited = false;
        final watch = Stopwatch()..start();
        final fix = await location.fixForCheck(onWaiting: () => waited = true);

        expect(watch.elapsedMilliseconds, lessThan(500));
        expect(waited, isTrue);
        expect(source.currentRequests, 1);
        expect(fix!.accuracy, 1800);
        expect(fix.age, Duration.zero);
        expect(offered, isEmpty);
      });

      test('a fresh coarse fix already in hand needs no request at all, but '
          'an old one is not used', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, latitude: 1, accuracy: 2000));
        await _settle();
        clock.advance(const Duration(seconds: 20));
        source.nextCurrent = () async =>
            _position(clock, latitude: 2, accuracy: 2000);

        final fix = await location.fixForCheck();

        expect(fix!.latitude, 2);
        expect(source.currentRequests, 1);
      });

      test('the request fails: no coordinates, and the cooldown stops the '
          'next checks asking again', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('none');

        expect(await location.fixForCheck(), isNull);
        expect(source.currentRequests, 1);
        expect(await location.fixForCheck(), isNull);
        expect(source.currentRequests, 1);
      });

      test('checks that overlap share one request', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        final answer = Completer<Position>();
        source.nextCurrent = () => answer.future;

        final a = location.fixForCheck();
        final b = location.fixForCheck();
        final c = location.fixForCheck();
        await _settle();
        answer.complete(_position(clock, accuracy: 900));

        expect((await a)!.accuracy, 900);
        expect((await b)!.accuracy, 900);
        expect((await c)!.accuracy, 900);
        expect(source.currentRequests, 1);
      });

      test('a precise fix still wins when one is at hand', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, accuracy: 10));
        await _settle();

        final fix = await location.fixForCheck();

        expect(fix!.accuracy, 10);
        expect(source.currentRequests, 0);
      });

      test('precise permission keeps the wait', () async {
        source.reduced = false;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        expect(location.isReducedAccuracy, isFalse);
        source.nextCurrent = () async => _position(clock, accuracy: 1800);

        final watch = Stopwatch()..start();
        final fix = await location.fixForCheck();

        expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(35));
        expect(fix!.accuracy, 1800);
      });

      test('nothing newer: the last-known position, minutes old, is sent with '
          'its real age', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('none');
        source.nextLastKnown = () async => _position(
          clock,
          latitude: 3,
          accuracy: 2000,
          takenAgo: const Duration(minutes: 8),
        );

        final fix = await location.fixForCheck();

        expect(fix!.latitude, 3);
        expect(fix.accuracy, 2000);
        expect(fix.age, const Duration(minutes: 8));
        expect(source.currentRequests, 1);
        expect(source.lastKnownLookups, 1);
        expect(offered, isEmpty);
      });

      test('a last-known position older than ten minutes is not used',
          () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('none');
        source.nextLastKnown = () async => _position(
          clock,
          accuracy: 2000,
          takenAgo: const Duration(minutes: 10, seconds: 1),
        );

        expect(await location.fixForCheck(), isNull);
        expect(source.lastKnownLookups, 1);
        expect(location.recentCount, 0);
      });

      test('a fresh answer to the request wins over an older last-known '
          'position, even a more accurate one', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async =>
            _position(clock, latitude: 2, accuracy: 2000);
        source.nextLastKnown = () async => _position(
          clock,
          latitude: 1,
          accuracy: 1500,
          takenAgo: const Duration(minutes: 3),
        );

        final fix = await location.fixForCheck();

        expect(fix!.latitude, 2);
        expect(fix.age, Duration.zero);
      });

      test('a young stream: the last-known position is still looked up, and '
          'no request is made', () async {
        source.reduced = true;
        final location = make(reducedWait: const Duration(milliseconds: 60));
        await location.start(); // young
        source.nextLastKnown = () async => _position(
          clock,
          latitude: 4,
          accuracy: 2000,
          takenAgo: const Duration(minutes: 5),
        );

        final fix = await location.fixForCheck();

        expect(fix!.latitude, 4);
        expect(fix.age, const Duration(minutes: 5));
        expect(source.currentRequests, 0);
        expect(source.lastKnownLookups, 1);
      });

      test('a coarse fix from the stream is used until it is ten minutes '
          'old, within the cooldown too', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, latitude: 5, accuracy: 2000));
        await _settle();
        source.nextCurrent = () async => throw TimeoutException('none');

        clock.advance(const Duration(minutes: 9));
        final first = await location.fixForCheck();
        expect(first!.latitude, 5);
        expect(first.age, const Duration(minutes: 9));
        expect(source.currentRequests, 1);

        // The failed request started the cooldown: no new request, the same
        // fix.
        clock.advance(const Duration(seconds: 30));
        expect((await location.fixForCheck())!.latitude, 5);
        expect(source.currentRequests, 1);

        // Past ten minutes the fix has gone.
        clock.advance(const Duration(minutes: 1));
        expect(await location.fixForCheck(), isNull);
        expect(source.currentRequests, 2);
        expect(location.recentCount, 0);
      });

      test('precise permission never looks up the last-known position, and '
          'never sends a fix older than 15 s', () async {
        source.reduced = false;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.emit(_position(clock, latitude: 1, accuracy: 2000));
        await _settle();
        clock.advance(const Duration(seconds: 20));
        source.nextLastKnown = () async => _position(clock, latitude: 2);

        expect(await location.fixForCheck(), isNull);
        expect(source.lastKnownLookups, 0);
      });

      test('after a refusal the lookup goes through the platform provider',
          () async {
        source.canForceLocationManager = true;
        store.saved = true;
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('none');
        source.nextLastKnown = () async => _position(
          clock,
          latitude: 6,
          accuracy: 2000,
          takenAgo: const Duration(minutes: 2),
        );

        expect((await location.fixForCheck())!.latitude, 6);
        expect(source.lastKnownForced, [true]);
      });

      test('a last-known position that arrives after the screen went to the '
          'background is dropped', () async {
        source.reduced = true;
        final location = make();
        await location.start();
        // A stream that has been running a while: not young.
        clock.advance(location.maxWait);
        source.nextCurrent = () async => throw TimeoutException('none');
        final answer = Completer<Position?>();
        source.nextLastKnown = () => answer.future;

        final pending = location.fixForCheck();
        await _settle();
        expect(source.lastKnownLookups, 1);
        location.pause();
        answer.complete(
          _position(
            clock,
            accuracy: 2000,
            takenAgo: const Duration(minutes: 1),
          ),
        );

        expect(await pending, isNull);
        expect(location.recentCount, 0);
      });
    });

    test('dispose during a wait ends it with no location', () async {
      final location = make(maxWait: const Duration(seconds: 5));
      await location.start();
      // A stream that has been running a while: not young.
      clock.advance(location.maxWait);
      source.nextCurrent = () => Completer<Position>().future;
      final pending = location.fixForCheck();
      await _settle();
      location.dispose();
      expect(await pending, isNull);
    });
  });

  group('asking for location permission when a check screen opens', () {
    // On Android geolocator reports `denied` both before the first request and
    // after a permanent refusal, and permission_handler reports the strictest
    // of coarse and fine, so approximate-only reads `denied` there.
    LocationPermissionAction decide(
      LocationPermission geolocator,
      PermissionStatus handler,
    ) => locationPermissionAction(geolocator: geolocator, handler: handler);

    test('never asked: request', () {
      expect(
        decide(LocationPermission.denied, PermissionStatus.denied),
        LocationPermissionAction.request,
      );
    });

    test('denied, not permanently: request', () {
      // Indistinguishable from never asked on Android, and both may ask.
      expect(
        decide(LocationPermission.denied, PermissionStatus.denied),
        LocationPermissionAction.request,
      );
    });

    test('permanently denied: no request', () {
      expect(
        decide(LocationPermission.denied, PermissionStatus.permanentlyDenied),
        LocationPermissionAction.skipPermanentlyDenied,
      );
      // iOS: geolocator says so itself.
      expect(
        decide(
          LocationPermission.deniedForever,
          PermissionStatus.permanentlyDenied,
        ),
        LocationPermissionAction.skipPermanentlyDenied,
      );
      expect(
        decide(LocationPermission.denied, PermissionStatus.restricted),
        LocationPermissionAction.skipPermanentlyDenied,
      );
    });

    test('approximate only: no request, whatever permission_handler says', () {
      expect(
        decide(LocationPermission.whileInUse, PermissionStatus.denied),
        LocationPermissionAction.skipGranted,
      );
      // Precise refused for good, approximate still granted.
      expect(
        decide(
          LocationPermission.whileInUse,
          PermissionStatus.permanentlyDenied,
        ),
        LocationPermissionAction.skipGranted,
      );
    });

    test('precise: no request', () {
      expect(
        decide(LocationPermission.whileInUse, PermissionStatus.granted),
        LocationPermissionAction.skipGranted,
      );
      expect(
        decide(LocationPermission.always, PermissionStatus.granted),
        LocationPermissionAction.skipGranted,
      );
    });
  });

  group('the place shown on a check card', () {
    final address = CheckAddress(onChanged: (_) {});
    CheckFix fix({double accuracy = 12.4}) => CheckFix(
      latitude: 10.776889,
      longitude: 106.700806,
      accuracy: accuracy,
      age: Duration.zero,
      mocked: false,
    );

    test('no fix: the place is unknown', () {
      expect(address.placeFor(null), 'Không rõ vị trí');
    });

    test('a fix with no address yet: coordinates and accuracy, as the admin '
        'site shows them', () {
      expect(address.placeFor(fix()), '10.7769, 106.7008 (± 12m)');
      expect(
        address.placeFor(fix(accuracy: 2000)),
        '10.7769, 106.7008 (± 2000m)',
      );
      expect(
        address.placeFor(fix(accuracy: 49.6)),
        '10.7769, 106.7008 (± 50m)',
      );
    });

    test('a nonsense accuracy leaves it out', () {
      expect(address.placeFor(fix(accuracy: double.nan)), '10.7769, 106.7008');
    });
  });

  group('why a check goes without a position', () {
    late _FakeSource source;
    CheckLocation make() => CheckLocation(
      source: source,
      clock: _FakeClock(),
      refusalStore: _FakeRefusalStore(),
    );

    setUp(() => source = _FakeSource());

    test('permission refused, now or for good, is "denied"', () async {
      source.permission = LocationPermission.denied;
      expect(await make().missingReason(), LocationMissing.denied);
      source.permission = LocationPermission.deniedForever;
      expect(await make().missingReason(), LocationMissing.denied);
    });

    test('location switched off with permission given is "off"', () async {
      source.serviceOn = false;
      expect(await make().missingReason(), LocationMissing.off);
    });

    test('permission and location both on, and still no fix, is a weak signal', () async {
      expect(await make().missingReason(), LocationMissing.noFix);
    });

    test('a platform that cannot say gives no reason, so nobody is marked on a guess', () async {
      source.permission = LocationPermission.unableToDetermine;
      expect(await make().missingReason(), isNull);
      source
        ..permission = LocationPermission.whileInUse
        ..failPermission = true;
      expect(await make().missingReason(), isNull);
    });
  });

  group('the fields sent with a check', () {
    // The multipart fields both check endpoints send. Tested directly because
    // `ApiClient.postImage` sends through its own HTTP client, which a test
    // cannot intercept.
    const fields = AttendanceEndpoints.locationFields;

    test('a fix goes with its accuracy, age and mock flag', () {
      expect(
        fields(
          10.5,
          106.25,
          accuracy: 12.34,
          age: const Duration(milliseconds: 3900),
          mocked: true,
        ),
        {
          'lat': '10.5',
          'lng': '106.25',
          'accuracy': '12.3',
          'location_age': '3',
          'mocked': 'true',
        },
      );
      expect(
        fields(10.5, 106.25, accuracy: 8, age: Duration.zero, mocked: false),
        {
          'lat': '10.5',
          'lng': '106.25',
          'accuracy': '8.0',
          'location_age': '0',
          'mocked': 'false',
        },
      );
    });

    test('coordinates only: exactly what the old app sent', () {
      expect(fields(10.5, 106.25), {'lat': '10.5', 'lng': '106.25'});
    });

    test('without a position the reason goes alone, so the server can mark it', () {
      expect(fields(null, null, missing: LocationMissing.off), {
        'location_missing': 'off',
      });
      expect(fields(null, null, missing: LocationMissing.denied), {
        'location_missing': 'denied',
      });
      expect(fields(null, null, missing: LocationMissing.noFix), {
        'location_missing': 'no_fix',
      });
      // Half a pair is no position either.
      expect(fields(10.5, null, missing: LocationMissing.off), {
        'location_missing': 'off',
      });
    });

    test('with a position no reason is sent: the server keeps one only without', () {
      expect(fields(10.5, 106.25, missing: LocationMissing.noFix), {
        'lat': '10.5',
        'lng': '106.25',
      });
    });

    test('no coordinates: none of the quality fields either', () {
      expect(
        fields(null, null, accuracy: 5, age: Duration.zero, mocked: false),
        isEmpty,
      );
    });

    test('a half pair or an impossible coordinate is no location', () {
      expect(fields(10.5, null, accuracy: 5), isEmpty);
      expect(fields(null, 106.25, accuracy: 5), isEmpty);
      expect(fields(91, 106, accuracy: 5), isEmpty);
      expect(fields(10, 181, accuracy: 5), isEmpty);
      expect(fields(double.nan, 106, accuracy: 5), isEmpty);
    });

    test('nonsense quality values are left out, the coordinates kept', () {
      expect(
        fields(
          10.5,
          106.25,
          accuracy: double.nan,
          age: const Duration(seconds: -1),
        ),
        {'lat': '10.5', 'lng': '106.25'},
      );
      expect(fields(10.5, 106.25, accuracy: -3), {
        'lat': '10.5',
        'lng': '106.25',
      });
      expect(fields(10.5, 106.25, accuracy: double.infinity), {
        'lat': '10.5',
        'lng': '106.25',
      });
    });
  });
}

/// Lets queued stream events and microtasks run.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// Waits on the real clock until [done] says yes, or [limit] has gone by. For what a
/// real timer of the code does (the settle time of a failure): a busy machine runs
/// it late, so a test waits for its effect and not for a fixed time.
Future<void> _until(
  bool Function() done, {
  Duration limit = const Duration(seconds: 10),
}) async {
  final watch = Stopwatch()..start();
  while (!done() && watch.elapsed < limit) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Position _position(
  _FakeClock clock, {
  double latitude = 10.7769,
  double longitude = 106.7008,
  double accuracy = 10,
  bool mocked = false,
  Duration takenAgo = Duration.zero,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: clock.wall.subtract(takenAgo),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  isMocked: mocked,
);

class _FakeClock implements CheckClock {
  DateTime wall = DateTime.utc(2026, 11, 19, 1, 0, 0);
  Duration _elapsed = Duration.zero;

  void advance(Duration by, {bool wall = true}) {
    _elapsed += by;
    if (wall) this.wall = this.wall.add(by);
  }

  @override
  DateTime now() => wall;

  @override
  Duration elapsed() => _elapsed;
}

class _FakeRefusalStore implements LocationRefusalStore {
  bool saved = false;
  int saves = 0;

  @override
  Future<bool> load() async => saved;

  @override
  Future<void> save() async {
    saves++;
    saved = true;
  }
}

class _FakeSource implements LocationSource {
  LocationPermission permission = LocationPermission.whileInUse;
  bool serviceOn = true;
  bool reduced = false;
  bool hangPermission = false;
  Duration? lastTimeLimit;
  int currentRequests = 0;
  int streamsOpened = 0;
  Future<Position> Function()? nextCurrent;
  StreamController<Position>? _controller;

  /// False by default: the platform without a provider to switch to, where a
  /// refusal stops following (the tests written before the switch). The
  /// Android tests set it.
  @override
  bool canForceLocationManager = false;

  /// `forceLocationManager` of every stream opened and every request made.
  final List<bool> streamForced = [];
  final List<bool> requestForced = [];

  bool get listening => _controller?.hasListener ?? false;

  void emit(Position position) => _controller!.add(position);
  void fail(Object error) => _controller!.addError(error);

  /// How many times the platform was asked whether the service is on.
  int serviceAsked = 0;

  @override
  Future<bool> isServiceEnabled() async {
    serviceAsked++;
    return serviceOn;
  }

  /// The platform call fails, as a plugin with no answer does.
  bool failPermission = false;

  @override
  Future<LocationPermission> checkPermission() {
    if (hangPermission) return Completer<LocationPermission>().future;
    if (failPermission) return Future.error(StateError('no answer'));
    return Future.value(permission);
  }

  @override
  Future<bool> isReducedAccuracy() async => reduced;

  @override
  Stream<Position> positionStream({bool forceLocationManager = false}) {
    streamsOpened++;
    streamForced.add(forceLocationManager);
    final controller = StreamController<Position>();
    _controller = controller;
    return controller.stream;
  }

  @override
  Future<Position> currentPosition(
    Duration timeLimit, {
    bool forceLocationManager = false,
  }) {
    currentRequests++;
    requestForced.add(forceLocationManager);
    lastTimeLimit = timeLimit;
    final next = nextCurrent;
    // As the real plugin does: a request that has not answered in time fails.
    if (next == null) return Completer<Position>().future.timeout(timeLimit);
    return next().timeout(timeLimit);
  }

  /// What [lastKnownPosition] answers. Unset, the platform has no cached
  /// position and answers null.
  Future<Position?> Function()? nextLastKnown;
  int lastKnownLookups = 0;

  /// `forceLocationManager` of every last-known lookup.
  final List<bool> lastKnownForced = [];

  @override
  Future<Position?> lastKnownPosition({bool forceLocationManager = false}) {
    lastKnownLookups++;
    lastKnownForced.add(forceLocationManager);
    final next = nextLastKnown;
    return next == null ? Future.value(null) : next();
  }
}
