import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pages/history/day_question.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// The question that comes before "Bỏ nghỉ phép" (decision D106): "Bỏ nghỉ phép ngày
/// 19/11?", the two buttons "Huỷ" and "Bỏ nghỉ phép", and nothing else, which cannot be
/// closed while the server is answering.
///
/// The request is a function the test hands to the question, so that what the server
/// does (an answer, a refusal, no answer yet) is in the test's hands. The question in
/// its page, with the real request, is in `day_actions_flow_test.dart`.

const _phone = Size(390, 844);
const _tabletUpright = Size(834, 1194);

/// What the request the question makes does.
class _Request {
  int calls = 0;

  /// Null: it was done. Otherwise the words of why not.
  String? answer;

  /// While it is set the request waits for it, which is a server that has not answered.
  Completer<void>? hold;

  Future<String?> call() async {
    calls++;
    final gate = hold;
    if (gate != null) await gate.future;
    return answer;
  }
}

/// What the question answered, which is null until it has.
class _Asked {
  bool? answer;
}

Future<_Asked> _open(
  WidgetTester tester,
  _Request request, {
  Size size = _phone,
  DateTime? day,
}) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
  final asked = _Asked();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                asked.answer = await showWithdrawLeaveQuestion(
                  context,
                  name: 'Hồ Lê Minh Hoàng',
                  day: day ?? DateTime(2026, 11, 19),
                  submit: request.call,
                );
              },
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở'));
  await tester.pumpAndSettle();
  return asked;
}

Finder _confirm() => find.byKey(withdrawLeaveConfirmKey);
Finder _cancel() => find.widgetWithText(AzActionButton, 'Huỷ');

/// The question itself: the sheet of a phone or the dialog of a tablet.
Finder _question() =>
    find.byWidgetPredicate((w) => w is BottomSheet || w is Dialog);

/// Every piece of text in the question, in the order it is drawn.
List<String> _words(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: _question(), matching: find.byType(Text)),
  ))
    text.data ?? '',
];

/// The system's Back key, which goes through `maybePop` as the real one does.
Future<void> _pressBack(WidgetTester tester, {bool settle = true}) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  group('on a phone', () {
    testWidgets('it is a sheet that asks the question and has two buttons, and nothing else', (
      tester,
    ) async {
      await _open(tester, _Request());

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      // The question, who it is about, and the two answers: no line that explains.
      expect(_words(tester), [
        'Bỏ nghỉ phép ngày 19/11?',
        'Hồ Lê Minh Hoàng',
        'Huỷ',
        'Bỏ nghỉ phép',
      ]);
    });

    testWidgets('the buttons are side by side, 8 apart, and as wide as each other', (
      tester,
    ) async {
      await _open(tester, _Request());

      final cancel = tester.getRect(_cancel());
      final confirm = tester.getRect(_confirm());
      expect(cancel.top, confirm.top);
      expect(confirm.left - cancel.right, closeTo(8, 0.01));
      expect(cancel.width, closeTo(confirm.width, 0.01));
    });

    testWidgets('the day is told with its zeros: the 5th of January is 05/01', (
      tester,
    ) async {
      await _open(tester, _Request(), day: DateTime(2026, 1, 5));

      expect(find.text('Bỏ nghỉ phép ngày 05/01?'), findsOneWidget);
    });

    testWidgets('"Huỷ" closes it, answers no, and sends nothing', (tester) async {
      final request = _Request();
      final asked = await _open(tester, request);

      await tester.tap(_cancel());
      await tester.pumpAndSettle();

      expect(_question(), findsNothing);
      expect(request.calls, 0);
      expect(asked.answer, isFalse);
    });

    testWidgets('"Bỏ nghỉ phép" sends the request once, closes the question and answers yes', (
      tester,
    ) async {
      final request = _Request();
      final asked = await _open(tester, request);
      expect(request.calls, 0);

      await tester.tap(_confirm());
      await tester.pumpAndSettle();

      expect(request.calls, 1);
      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });

    testWidgets('the Back key and a tap on the dim close it while nothing has been asked', (
      tester,
    ) async {
      final request = _Request();
      final asked = await _open(tester, request);

      await _pressBack(tester);
      expect(_question(), findsNothing);
      expect(asked.answer, isFalse);

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(_question(), findsOneWidget);
      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);
      expect(request.calls, 0);
    });

    testWidgets('the sheet is not pulled down, before or after the request: a pull is not something a PopScope can hold back', (
      tester,
    ) async {
      await _open(tester, _Request());

      await tester.drag(find.text('Bỏ nghỉ phép ngày 19/11?'), const Offset(0, 500));
      await tester.pumpAndSettle();

      expect(_question(), findsOneWidget);
    });

    testWidgets('a refusal is told in the question, in red, and the question stays', (
      tester,
    ) async {
      final request = _Request()..answer = 'Không có bảng công của nhân viên này vào ngày đó.';
      final asked = await _open(tester, request);

      await tester.tap(_confirm());
      await tester.pumpAndSettle();

      expect(_question(), findsOneWidget);
      final why = find.text('Không có bảng công của nhân viên này vào ngày đó.');
      expect(why, findsOneWidget);
      expect(tester.widget<Text>(why).style!.color, AppPalette.dangerAlert);
      expect(asked.answer, isNull);
      // The buttons are there to try again or to give up.
      expect(tester.widget<AzActionButton>(_confirm()).busy, isFalse);
      expect(tester.widget<AzActionButton>(_cancel()).onPressed, isNotNull);
    });

    testWidgets('and asked again after a refusal, it is done, and the words of the refusal go', (
      tester,
    ) async {
      final request = _Request()..answer = 'Không làm được.';
      final asked = await _open(tester, request);

      await tester.tap(_confirm());
      await tester.pumpAndSettle();
      expect(find.text('Không làm được.'), findsOneWidget);

      request.answer = null;
      await tester.tap(_confirm());
      await tester.pumpAndSettle();

      expect(request.calls, 2);
      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });

    testWidgets('"Huỷ" after a refusal closes it, with nothing done', (tester) async {
      final request = _Request()..answer = 'Không làm được.';
      final asked = await _open(tester, request);

      await tester.tap(_confirm());
      await tester.pumpAndSettle();
      await tester.tap(_cancel());
      await tester.pumpAndSettle();

      expect(_question(), findsNothing);
      expect(request.calls, 1);
      expect(asked.answer, isFalse);
    });

    testWidgets('the words of an earlier refusal are gone while the next try is on its way', (
      tester,
    ) async {
      final request = _Request()..answer = 'Không làm được.';
      await _open(tester, request);
      await tester.tap(_confirm());
      await tester.pumpAndSettle();
      expect(find.text('Không làm được.'), findsOneWidget);

      request
        ..answer = null
        ..hold = Completer<void>();
      await tester.tap(_confirm());
      await tester.pump();

      expect(find.text('Không làm được.'), findsNothing);
      request.hold!.complete();
      await tester.pumpAndSettle();
    });

    group('while the server is answering, nothing closes it (D106)', () {
      /// Opens the question and sends the request, which waits until [hold] is
      /// completed.
      Future<_Asked> sendAndHold(
        WidgetTester tester,
        _Request request,
        Completer<void> hold, {
        Size size = _phone,
      }) async {
        request.hold = hold;
        final asked = await _open(tester, request, size: size);
        await tester.tap(_confirm());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.widget<AzActionButton>(_confirm()).busy, isTrue);
        return asked;
      }

      testWidgets('not "Huỷ", not a pull down, not the Back key, not a tap on the dim', (
        tester,
      ) async {
        final request = _Request();
        final hold = Completer<void>();
        final asked = await sendAndHold(tester, request, hold);

        // "Huỷ" cannot be pressed.
        expect(tester.widget<AzActionButton>(_cancel()).onPressed, isNull);
        await tester.tap(_cancel(), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(_question(), findsOneWidget);

        // Pulled down, as a finger does.
        await tester.drag(find.text('Bỏ nghỉ phép ngày 19/11?'), const Offset(0, 500));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_question(), findsOneWidget);

        // The Back key.
        await _pressBack(tester, settle: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(_question(), findsOneWidget);

        // A tap on the dim above the sheet.
        await tester.tapAt(const Offset(195, 30));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_question(), findsOneWidget);
        expect(asked.answer, isNull);

        hold.complete();
        await tester.pumpAndSettle();

        // The request ended, the question went, and it answered yes.
        expect(_question(), findsNothing);
        expect(request.calls, 1);
        expect(asked.answer, isTrue);
      });

      testWidgets('a second tap on the button that is busy sends nothing more', (
        tester,
      ) async {
        final request = _Request();
        final hold = Completer<void>();
        await sendAndHold(tester, request, hold);

        await tester.tap(_confirm(), warnIfMissed: false);
        await tester.pump();

        expect(request.calls, 1);
        hold.complete();
        await tester.pumpAndSettle();
        expect(request.calls, 1);
      });

      testWidgets('a refusal that comes then leaves it open again, with its words', (
        tester,
      ) async {
        final request = _Request()..answer = 'Không làm được.';
        final hold = Completer<void>();
        final asked = await sendAndHold(tester, request, hold);

        hold.complete();
        await tester.pumpAndSettle();

        expect(_question(), findsOneWidget);
        expect(find.text('Không làm được.'), findsOneWidget);
        expect(tester.widget<AzActionButton>(_confirm()).busy, isFalse);
        expect(asked.answer, isNull);

        // It can be closed now: nothing is on its way.
        await _pressBack(tester);
        expect(_question(), findsNothing);
      });
    });

    testWidgets('two taps before the button is drawn again ask the server once and close one screen', (
      tester,
    ) async {
      // The server has not answered: with an answer at once the question would close
      // between the two taps, and the second would land on a sheet that is leaving and
      // test nothing.
      final request = _Request()..hold = Completer<void>();
      final asked = await _open(tester, request);

      // `tap` draws no frame, so both taps land on the button as it was.
      await tester.tap(_confirm());
      await tester.tap(_confirm());
      expect(request.calls, 1);

      request.hold!.complete();
      await tester.pumpAndSettle();

      expect(request.calls, 1);
      expect(asked.answer, isTrue);
      // The question was closed once, and nothing under it with it.
      expect(_question(), findsNothing);
      expect(find.text('Mở'), findsOneWidget);
    });
  });

  group('on a tablet', () {
    testWidgets('it is a dialog with the name under the title and nothing empty in it', (
      tester,
    ) async {
      await _open(tester, _Request(), size: _tabletUpright);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      // Its own small layout, and not the frame of a form: that has a body between its
      // header and its footer, which here would be an empty grey strip.
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(_words(tester), [
        'Bỏ nghỉ phép ngày 19/11?',
        'Hồ Lê Minh Hoàng',
        'Huỷ',
        'Bỏ nghỉ phép',
      ]);

      // From the name to the buttons there is the one gap the layout leaves, and no strip.
      final name = tester.getBottomLeft(find.text('Hồ Lê Minh Hoàng'));
      expect(tester.getTopLeft(_cancel()).dy - name.dy, closeTo(20, 1));
      // The buttons are at the right, as a dialog's are, "Huỷ" first.
      expect(
        tester.getTopRight(_confirm()).dx,
        greaterThan(tester.getTopRight(_cancel()).dx),
      );
    });

    testWidgets('"Bỏ nghỉ phép" does it, and "Huỷ" does not', (tester) async {
      final request = _Request();
      final asked = await _open(tester, request, size: _tabletUpright);
      await tester.tap(_cancel());
      await tester.pumpAndSettle();
      expect(asked.answer, isFalse);
      expect(request.calls, 0);

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tap(_confirm());
      await tester.pumpAndSettle();

      expect(request.calls, 1);
      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });

    testWidgets('while the server is answering, not the Back key and not a tap outside', (
      tester,
    ) async {
      final request = _Request();
      final hold = Completer<void>();
      request.hold = hold;
      final asked = await _open(tester, request, size: _tabletUpright);
      await tester.tap(_confirm());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<AzActionButton>(_confirm()).busy, isTrue);

      await _pressBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_question(), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_question(), findsOneWidget);

      hold.complete();
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });

    testWidgets('a refusal is told above the buttons, and the dialog stays', (
      tester,
    ) async {
      final request = _Request()..answer = 'Không làm được.';
      await _open(tester, request, size: _tabletUpright);

      await tester.tap(_confirm());
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      final why = find.text('Không làm được.');
      expect(why, findsOneWidget);
      expect(
        tester.getBottomLeft(why).dy,
        lessThan(tester.getTopLeft(_confirm()).dy),
      );
      expect(tester.widget<Text>(why).style!.color, AppPalette.dangerAlert);
    });
  });

  group('"Bỏ thay đổi?", the question of a form that is closed with something typed in (D112)', () {
    Finder yes() => find.byKey(discardChangesConfirmKey);

    /// Opens the question and records what it answered.
    Future<_Asked> openDiscard(WidgetTester tester, {Size size = _phone}) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = size * 2;
      addTearDown(tester.view.reset);
      final asked = _Asked();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () async {
                    asked.answer = await showDiscardChangesQuestion(context);
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      return asked;
    }

    testWidgets('on a phone it is a sheet with the question and the two answers, and no line that explains', (
      tester,
    ) async {
      await openDiscard(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(_words(tester), ['Bỏ thay đổi?', 'Huỷ', 'Bỏ']);
    });

    testWidgets('"Bỏ" is the red one, as in the staff form\'s question, and the two are side by side and as wide as each other', (
      tester,
    ) async {
      await openDiscard(tester);

      final button = tester.widget<AzActionButton>(yes());
      expect(button.label, 'Bỏ');
      expect(button.kind, AzActionKind.danger);
      expect(tester.widget<AzActionButton>(_cancel()).kind, isNot(AzActionKind.danger));
      final cancel = tester.getRect(_cancel());
      final confirm = tester.getRect(yes());
      expect(cancel.top, confirm.top);
      expect(confirm.left - cancel.right, closeTo(8, 0.01));
      expect(cancel.width, closeTo(confirm.width, 0.01));
    });

    testWidgets('"Bỏ" answers yes and "Huỷ" answers no, and each closes it', (tester) async {
      final asked = await openDiscard(tester);
      await tester.tap(_cancel());
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);
      expect(asked.answer, isFalse);

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });

    testWidgets('the Back key, a tap on the dim and a pull of the sheet are "Huỷ": nothing is being sent, so nothing holds it', (
      tester,
    ) async {
      final asked = await openDiscard(tester);

      await _pressBack(tester);
      expect(_question(), findsNothing);
      expect(asked.answer, isFalse);

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);

      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Bỏ thay đổi?'), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(_question(), findsNothing);
      expect(asked.answer, isFalse);
    });

    testWidgets('on a tablet it is a dialog with the title and the two answers at the right, and no strip between', (
      tester,
    ) async {
      await openDiscard(tester, size: _tabletUpright);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(AzDialogFrame), findsNothing);
      expect(_words(tester), ['Bỏ thay đổi?', 'Huỷ', 'Bỏ']);
      final title = tester.getBottomLeft(find.text('Bỏ thay đổi?'));
      expect(tester.getTopLeft(_cancel()).dy - title.dy, closeTo(20, 1));
      expect(
        tester.getTopRight(yes()).dx,
        greaterThan(tester.getTopRight(_cancel()).dx),
      );
    });

    testWidgets('at 360 dp with the text at 1.3 the words of the buttons are not cut', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openDiscard(tester, size: const Size(360, 800));

      for (final label in ['Huỷ', 'Bỏ']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.widgetWithText(AzActionButton, label),
            matching: find.text(label),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      }
    });
  });

  group('a question with no request to make', () {
    testWidgets('the yes closes it with true at once, whatever the words are, and a pull of its sheet is no', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = _phone * 2;
      addTearDown(tester.view.reset);
      final asked = _Asked();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () async {
                    asked.answer = await showDayQuestion(
                      context,
                      title: 'Hỏi gì đó?',
                      subtitle: 'Một người',
                      cancelLabel: 'Không',
                      confirmLabel: 'Có',
                    );
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(_words(tester), ['Hỏi gì đó?', 'Một người', 'Không', 'Có']);

      await tester.tap(find.widgetWithText(AzActionButton, 'Có'));
      await tester.pumpAndSettle();

      expect(_question(), findsNothing);
      expect(asked.answer, isTrue);
    });
  });
}
