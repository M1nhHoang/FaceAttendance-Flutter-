import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pages/staff/staff_enrolment.dart';

import 'staff_test_support.dart';

/// What the profile waits for when the camera screen is left while the photograph is
/// still on its way to the server (decision D86): the answer of the server, and not
/// the closing of the screen. The profile and the list reading the roster after it
/// are in `staff_changes_test.dart`; this is the part that knows about the request.

/// The camera screen, as far as the part that matters here goes: a button that
/// sends a photograph (a request that is answered when the test says so), and one
/// that runs the screen to its end.
class _Camera extends StatelessWidget {
  const _Camera({required this.progress, required this.request});

  final EnrolmentProgress progress;
  final Completer<void> request;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Camera'),
          TextButton(
            onPressed: () => unawaited(progress.track(() => request.future)),
            child: const Text('Chụp'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xong'),
          ),
        ],
      ),
    ),
  );
}

/// What `openEnrolmentWith` answered, once it has.
class _Answer {
  bool done = false;
  bool? value;
}

/// A page with one button, "Mở", that opens the camera with `openEnrolmentWith`.
Widget _opener(Completer<void> request, _Answer answer) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => unawaited(
            openEnrolmentWith(
              context,
              screen: (progress) =>
                  _Camera(progress: progress, request: request),
            ).then((value) {
              answer
                ..done = true
                ..value = value;
            }),
          ),
          child: const Text('Mở'),
        ),
      ),
    ),
  ),
);

void main() {
  group('EnrolmentProgress', () {
    test(
      'a screen closed before the server has answered waits for the answer',
      () async {
        final progress = EnrolmentProgress();
        final request = Completer<String>();
        final sent = progress.track(() => request.future);

        var settled = false;
        final settling = progress.settle(null).then((answer) {
          settled = true;
          return answer;
        });
        // Time to spare, for it to be done if it were going to be.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(settled, isFalse);

        request.complete('the server has it');
        expect(await settling, isTrue);
        expect(await sent, 'the server has it');
      },
    );

    test(
      'a screen that ran to its end is believed, and not waited on',
      () async {
        final progress = EnrolmentProgress();
        // A request that is never answered.
        unawaited(progress.track(() => Completer<void>().future));

        expect(await progress.settle(true), isTrue);
      },
    );

    test('a photograph that the server refused enrols nobody', () async {
      final progress = EnrolmentProgress();
      await expectLater(
        progress.track<void>(() async => throw StateError('no face detected')),
        throwsStateError,
      );

      // What the screen answered stands.
      expect(await progress.settle(null), isNull);
      expect(await progress.settle(false), isFalse);
    });

    test('a screen that sent nothing is answered as it answered', () async {
      expect(await EnrolmentProgress().settle(null), isNull);
      expect(await EnrolmentProgress().settle(false), isFalse);
      expect(await EnrolmentProgress().settle(true), isTrue);
    });

    test('only the last photograph is waited for', () async {
      final progress = EnrolmentProgress();
      await expectLater(
        progress.track<void>(() async => throw StateError('no face detected')),
        throwsStateError,
      );
      // The person took another one.
      final again = Completer<void>();
      unawaited(progress.track(() => again.future));

      final settling = progress.settle(null);
      again.complete();
      expect(await settling, isTrue);
    });

    test(
      'gives back what the request gives back, and throws what it throws',
      () async {
        final progress = EnrolmentProgress();
        expect(await progress.track(() async => 7), 7);

        final error = StateError('refused');
        await expectLater(
          progress.track<void>(() => Future<void>.error(error)),
          throwsA(same(error)),
        );
      },
    );

    test(
      'a photograph on its way from the shutter is waited for, though it is sent later',
      () async {
        final progress = EnrolmentProgress();
        // The shutter: the frame is still to be made and nothing has been sent, and
        // the screen is left (seen on the emulator, 2026-11-27).
        final attempt = progress.start();
        var settled = false;
        final settling = progress.settle(null).then((answer) {
          settled = true;
          return answer;
        });
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(settled, isFalse);

        // The frame is made, sent, and the server takes it.
        attempt.finish(taken: true);
        expect(await settling, isTrue);
      },
    );

    test('an attempt that ends with nothing sent lets the closing go as it was', () async {
      final progress = EnrolmentProgress();
      final attempt = progress.start();
      final settling = progress.settle(null);

      // The screen was left before the frame was made: nothing is sent.
      attempt.finish(taken: false);
      expect(await settling, isNull);
    });

    test('an attempt ends once, and the first word counts', () async {
      final progress = EnrolmentProgress();
      final attempt = progress.start();
      attempt.finish(taken: true);
      // The code around it leaves by the same door at any early exit, and says "not
      // taken" there whether or not it has already said so.
      attempt.finish(taken: false);

      expect(await progress.settle(null), isTrue);
    });
  });

  group('enrolmentScreenLeft', () {
    testWidgets('is false on top, true from the pop though the screen is still drawn, and true when it is gone', (
      tester,
    ) async {
      late BuildContext inside;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) {
                        inside = context;
                        return const Scaffold(body: Text('Màn đăng ký'));
                      },
                    ),
                  ),
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.text('Màn đăng ký'), findsOneWidget);
      expect(enrolmentScreenLeft(inside), isFalse);

      // The pop: the route is off the navigator at once, and the screen is drawn
      // for the length of the transition that closes it.
      Navigator.of(inside).pop();
      expect(inside.mounted, isTrue);
      expect(enrolmentScreenLeft(inside), isTrue);
      await tester.pump(const Duration(milliseconds: 50));
      expect(inside.mounted, isTrue);
      expect(find.text('Màn đăng ký'), findsOneWidget);
      expect(enrolmentScreenLeft(inside), isTrue);

      await tester.pumpAndSettle();
      expect(find.text('Màn đăng ký'), findsNothing);
      expect(inside.mounted, isFalse);
      expect(enrolmentScreenLeft(inside), isTrue);
    });

    testWidgets('is false for a screen with a dialog over it: that is not leaving it', (
      tester,
    ) async {
      late BuildContext inside;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              inside = context;
              return const Scaffold(body: Text('Màn đăng ký'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        showDialog<void>(
          context: inside,
          builder: (_) => const AlertDialog(title: Text('Hộp thoại')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hộp thoại'), findsOneWidget);
      // Something over it is not the screen being left.
      expect(enrolmentScreenLeft(inside), isFalse);
    });
  });

  group('openEnrolmentWith', () {
    testWidgets('answers true at once when the screen ran to its end', (
      tester,
    ) async {
      final request = Completer<void>();
      final answer = _Answer();
      await tester.pumpWidget(_opener(request, answer));
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.text('Camera'), findsOneWidget);

      // A photograph is on its way, and the screen says it has run to its end all
      // the same: the screen is believed.
      await tester.tap(find.text('Chụp'));
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();

      expect(find.text('Camera'), findsNothing);
      expect(answer.done, isTrue);
      expect(answer.value, isTrue);
    });

    testWidgets(
      'waits for the server when the screen is left while the photograph is on its way',
      (tester) async {
        final request = Completer<void>();
        final answer = _Answer();
        await tester.pumpWidget(_opener(request, answer));
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Chụp'));
        await pressSystemBack(tester);

        // The screen has closed, and nothing has been answered: the server has not.
        expect(find.text('Camera'), findsNothing);
        expect(answer.done, isFalse);

        request.complete();
        await tester.pumpAndSettle();
        expect(answer.done, isTrue);
        expect(answer.value, isTrue);
      },
    );

    testWidgets('answers nothing when the screen is left with nothing sent', (
      tester,
    ) async {
      final request = Completer<void>();
      final answer = _Answer();
      await tester.pumpWidget(_opener(request, answer));
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();

      await pressSystemBack(tester);

      expect(find.text('Camera'), findsNothing);
      expect(answer.done, isTrue);
      expect(answer.value, isNull);
    });
  });
}
