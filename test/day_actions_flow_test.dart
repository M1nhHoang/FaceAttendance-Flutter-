import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/admin_history_page.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_question.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/company_fixture.dart';

/// The buttons that change a day, from the day list (S5): what a sheet shows after the
/// change, which is the month as the server now says it, and who is offered the buttons.
///
/// "Bỏ nghỉ phép" asks before it does anything (decision D106); the question on its own is
/// in `day_question_test.dart`, and here it is in its page, with the real requests.
///
/// The server is the one of `admin_violations_view_test.dart` in miniature: three people
/// on Thursday the 19th of November 2026, which is "today" here so that the page opens on
/// it. One left early, one is absent with leave, one is absent without.

const _phone = Size(390, 844);
const _tabletSideways = Size(1194, 834);

final _now = DateTime(2026, 11, 26, 9, 30);

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }

  await load('Inter', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.ttf',
  ]);
  await load('BalooDa2', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/BalooDa2-$w.ttf',
  ]);
  await load('Outfit', [
    for (final w in [200, 400, 500, 600]) 'assets/fonts/Outfit-$w.ttf',
  ]);
}

class _FakeServer {
  /// Whether the two absent people have leave.
  bool thuExcused = true;
  bool duyenExcused = false;

  final log = <String>[];
  final excuses = <String, Map<String, dynamic>>{};
  final unexcuses = <String>[];

  int count(String prefix) =>
      log.where((line) => line.startsWith(prefix)).length;

  Map<String, dynamic> _absentDay(bool excused) => finalDay(
    null,
    null,
    status: 'absent',
    excused: excused,
    attendance: excused ? 'none' : 'violation',
    credit: '0',
  );

  List<Map<String, dynamic>> people() => [
    personJson(
      1,
      'Trần Quang Dương',
      'AZ',
      days: {
        19: finalDay('07:46', '16:53', early: 37, earlyPenalty: 'violation'),
      },
    ),
    personJson(6, 'Châu Đoàn Anh Thư', 'BIM', days: {19: _absentDay(thuExcused)}),
    personJson(
      4,
      'Nguyễn Ngọc Kỳ Duyên',
      'Hành chính',
      days: {19: _absentDay(duyenExcused)},
    ),
    // One check each: one at 08:01 (an arrival) and one at 18:05 (a departure).
    personJson(
      12,
      'Võ Ngọc Đức',
      'BIM',
      days: {
        19: finalDay(
          '08:01',
          null,
          status: 'missing_check',
          attendance: 'violation',
          credit: '?',
        ),
      },
    ),
    personJson(
      9,
      'Phạm Văn Chiều',
      'AZ',
      days: {
        19: finalDay(
          '18:05',
          null,
          status: 'missing_check',
          attendance: 'violation',
          credit: '?',
        ),
      },
    ),
  ];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('${request.method} $path?${request.url.query}');

    final leave = RegExp(
      r'^/timesheets/(\d+)/(\d{4}-\d{2}-\d{2})/excuse$',
    ).firstMatch(path);
    if (leave != null) {
      final key = '${leave[1]}|${leave[2]}';
      final excused = request.method == 'POST';
      if (excused) {
        excuses[key] = jsonDecode(request.body) as Map<String, dynamic>;
      } else {
        unexcuses.add(key);
      }
      if (leave[1] == '6') thuExcused = excused;
      if (leave[1] == '4') duyenExcused = excused;
      return _json({'ok': true, 'data': <String, dynamic>{}});
    }

    switch (path) {
      case '/reports/monthly':
        return _json({
          'ok': true,
          'data': companyJson(people: people(), today: '2026-11-19'),
        });
      case '/checks':
        final date = request.url.queryParameters['work_date'] ?? '2026-11-19';
        return _json({
          'ok': true,
          'data': {
            'work_date': date,
            'status': 'not_started',
            'first_check': null,
            'last_check': null,
            'check_count': 0,
            'minutes_so_far': 0,
            'checks': <Object>[],
          },
        });
    }
    return _json({'ok': false, 'error': 'not found'}, status: 404);
  }
}

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<void> _signInAs(String role, {int id = 99}) async {
  await Session.instance.save(
    'test-token',
    Employee.fromJson({
      'id': id,
      'employee_code': 'NV$id',
      'full_name': 'Người Dùng Thử',
      'role': role,
      'status': 'active',
    }),
  );
  addTearDown(Session.instance.clear);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  Size window = _phone,
  bool rail = false,
  double textScale = 1.0,
}) async {
  ApiClient.instance.httpClient = MockClient(server.handle);
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = window * 2;
  addTearDown(tester.view.reset);
  if (textScale != 1.0) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final page = AdminHistoryPage(clock: () => _now);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        backgroundColor: AppPalette.page,
        body: rail
            ? Row(
                children: [
                  const SizedBox(width: AppLayout.railWidth),
                  Expanded(child: page),
                ],
              )
            : page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The system's Back key, which goes through `maybePop` as the real one does.
Future<void> _pressBack(WidgetTester tester, {bool settle = true}) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AzActionButton, label);

Finder _formBoxes() =>
    find.descendant(of: find.byType(AzTextBox), matching: find.byType(TextField));

/// Fails for any piece of text under [within] that is cut short, by "…" or by its line
/// count: a label that does not fit has to go on to another line, and not lose its end.
void _expectNothingCut(WidgetTester tester, Finder within) {
  final texts = find.descendant(of: within, matching: find.byType(RichText));
  expect(texts, findsWidgets, reason: 'there is text to measure');
  for (final element in texts.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'cut: "${paragraph.text.toPlainText()}"',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiClient.instance.httpClient = http.Client());

  group('a day that has leave', () {
    testWidgets('offers to take it away, and has nothing to correct on a day with nobody there but the arrival', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Châu Đoàn Anh Thư'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Bỏ nghỉ phép'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsNothing);
      expect(_button('Sửa giờ vào'), findsOneWidget);
      expect(_button('Sửa giờ ra'), findsNothing);
    });

    testWidgets('asks first, and takes nothing away until it is answered (D106)', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));

      await _tap(tester, _button('Bỏ nghỉ phép'));

      // The day, and the two answers. The day sheet is still under it.
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);
      expect(find.byKey(withdrawLeaveConfirmKey), findsOneWidget);
      expect(_button('Huỷ'), findsOneWidget);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(server.unexcuses, isEmpty);
      expect(server.count('GET /reports/monthly'), 1);
    });

    testWidgets('"Huỷ" leaves the leave as it was', (tester) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      await _tap(tester, _button('Bỏ nghỉ phép'));

      await _tap(tester, _button('Huỷ'));

      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsNothing);
      expect(server.unexcuses, isEmpty);
      expect(server.count('GET /reports/monthly'), 1);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Bỏ nghỉ phép'), findsOneWidget);
    });

    testWidgets('the yes takes it away, and the sheet shows the day as it is now', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      await _tap(tester, _button('Bỏ nghỉ phép'));

      await _tap(tester, find.byKey(withdrawLeaveConfirmKey));

      expect(server.unexcuses, ['6|2026-11-19']);
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsNothing);
      // The month was read again, and the sheet follows it: the day has no leave, so the
      // button is the one that writes it.
      expect(server.count('GET /reports/monthly'), 2);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
      expect(_button('Bỏ nghỉ phép'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tells why it could not in the question, which stays, and the buttons have no line of their own', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      ApiClient.instance.httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/excuse')) {
          return _json({
            'ok': false,
            'error': 'you cannot alter the excusal on your own day',
          }, status: 403);
        }
        return server.handle(request);
      });
      await _tap(tester, _button('Bỏ nghỉ phép'));

      await _tap(tester, find.byKey(withdrawLeaveConfirmKey));

      const why = 'Bạn không thể sửa phần duyệt trên ngày của chính mình.';
      expect(find.text(why), findsOneWidget);
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);
      expect(server.count('GET /reports/monthly'), 1);

      // Giving up closes it: the day is as it was, and nothing is said under the buttons.
      await _tap(tester, _button('Huỷ'));
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsNothing);
      expect(find.text(why), findsNothing);
      expect(_button('Bỏ nghỉ phép'), findsOneWidget);
    });

    testWidgets('is not closed while the server is answering, and the sheet under it follows the answer', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      final hold = Completer<void>();
      ApiClient.instance.httpClient = MockClient((request) async {
        if (request.method == 'DELETE') await hold.future;
        return server.handle(request);
      });
      await _tap(tester, _button('Bỏ nghỉ phép'));

      await tester.tap(find.byKey(withdrawLeaveConfirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.widget<AzActionButton>(find.byKey(withdrawLeaveConfirmKey)).busy,
        isTrue,
      );

      // Not the Back key, and not a tap on the dim above it.
      await _pressBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);
      await tester.tapAt(const Offset(195, 30));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);

      hold.complete();
      await tester.pumpAndSettle();

      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsNothing);
      expect(server.unexcuses, ['6|2026-11-19']);
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });

    testWidgets('the sheet of the day and the question cut nothing at 360 dp with the text at 1.3 (TRACKING 5.1, point 3)', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(
        tester,
        _FakeServer(),
        window: const Size(360, 800),
        textScale: 1.3,
      );
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      _expectNothingCut(tester, find.byType(DayDetail));

      await _tap(tester, _button('Bỏ nghỉ phép'));

      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);
      final question = find.ancestor(
        of: find.byKey(withdrawLeaveConfirmKey),
        matching: find.byType(AzSheetFrame),
      );
      _expectNothingCut(tester, question);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the question and its refusal have none of the words a screen of this app never has (TRACKING 5.1, point 12)', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));
      ApiClient.instance.httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/excuse')) {
          return _json({
            'ok': false,
            'error': 'you cannot alter the excusal on your own day',
          }, status: 403);
        }
        return server.handle(request);
      });
      await _tap(tester, _button('Bỏ nghỉ phép'));
      await _tap(tester, find.byKey(withdrawLeaveConfirmKey));

      final text = [
        for (final t in tester.widgetList<Text>(find.byType(Text)))
          t.data ?? t.textSpan?.toPlainText() ?? '',
      ].join('\n').toLowerCase();
      expect(text, contains('bạn không thể sửa phần duyệt'));
      for (final word in ['miễn trừ', '—', '–', '(hôm sau)', 'muộn']) {
        expect(text, isNot(contains(word)), reason: word);
      }
      expect(RegExp(r'\bcheck\b').hasMatch(text), isFalse);
      expect(RegExp(r'chấm(?! công)').hasMatch(text), isFalse);
    });

    testWidgets('on a tablet the question is a dialog, and the column beside the list follows the answer', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);
      await _tap(tester, find.text('Châu Đoàn Anh Thư'));

      await _tap(tester, _button('Bỏ nghỉ phép'));
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Bỏ nghỉ phép ngày 19/11?'), findsOneWidget);
      expect(server.unexcuses, isEmpty);

      await _tap(tester, find.byKey(withdrawLeaveConfirmKey));

      expect(find.byType(Dialog), findsNothing);
      expect(server.unexcuses, ['6|2026-11-19']);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
      expect(_button('Bỏ nghỉ phép'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('a day that has none', () {
    testWidgets('writes it with a reason, and the sheet shows the day with leave', (
      tester,
    ) async {
      await _signInAs('admin');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Nguyễn Ngọc Kỳ Duyên'));

      await _tap(tester, _button('Ghi nghỉ phép'));
      await tester.enterText(_formBoxes(), 'Om');
      await _tap(tester, _button('Lưu'));

      expect(server.excuses, {
        '4|2026-11-19': {'reason': 'Om'},
      });
      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Bỏ nghỉ phép'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsNothing);
    });

    testWidgets('cannot be written without a reason, and the form says so', (
      tester,
    ) async {
      await _signInAs('hr');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.text('Nguyễn Ngọc Kỳ Duyên'));

      await _tap(tester, _button('Ghi nghỉ phép'));
      await tester.enterText(_formBoxes(), '   ');
      await _tap(tester, _button('Lưu'));

      expect(find.text('Nhập lý do.'), findsOneWidget);
      expect(server.excuses, isEmpty);
    });
  });

  group('a day with one check keeps "Sửa giờ ra" and has "Sửa giờ vào" only from the middle of the hours on (D111)', () {
    testWidgets('a check at 08:01 is an arrival: only the departure can be typed in', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Võ Ngọc Đức'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Sửa giờ vào'), findsNothing);
      expect(_button('Sửa giờ ra'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });

    testWidgets('a check at 18:05 may be a departure: both can be typed in', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Phạm Văn Chiều'));

      expect(find.byType(DayDetail), findsOneWidget);
      expect(_button('Sửa giờ vào'), findsOneWidget);
      expect(_button('Sửa giờ ra'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });
  });

  group('who has the buttons', () {
    testWidgets('HR has them for everybody but themselves', (tester) async {
      // Dương is employee 1.
      await _signInAs('hr', id: 1);
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Trần Quang Dương'));
      expect(find.byType(DayDetail), findsOneWidget);
      expect(find.byType(AzActionButton), findsNothing);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Nguyễn Ngọc Kỳ Duyên'));
      expect(_button('Ghi nghỉ phép'), findsOneWidget);
    });

    testWidgets('an admin has the edits for themselves and no leave', (tester) async {
      await _signInAs('admin', id: 1);
      await _pump(tester, _FakeServer());

      await _tap(tester, find.text('Trần Quang Dương'));

      expect(_button('Sửa giờ vào'), findsOneWidget);
      expect(_button('Sửa giờ ra'), findsOneWidget);
      expect(_button('Ghi nghỉ phép'), findsNothing);
      expect(_button('Bỏ nghỉ phép'), findsNothing);
    });

    for (final role in ['manager', 'employee']) {
      testWidgets('$role has none', (tester) async {
        await _signInAs(role);
        await _pump(tester, _FakeServer());

        await _tap(tester, find.text('Châu Đoàn Anh Thư'));

        expect(find.byType(DayDetail), findsOneWidget);
        expect(find.byType(AzActionButton), findsNothing);
      });
    }
  });
}
