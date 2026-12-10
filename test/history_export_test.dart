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
import 'package:flutter_application_1/api/endpoints/report_endpoints.dart'
    show ReportEndpoints;
import 'package:flutter_application_1/pages/history/admin_history_page.dart';
import 'package:flutter_application_1/pages/history/day_question.dart';
import 'package:flutter_application_1/pages/history/day_strip.dart';
import 'package:flutter_application_1/pages/history/employee_history_page.dart';
import 'package:flutter_application_1/pages/history/history_export.dart';
import 'package:flutter_application_1/pages/history/history_export_form.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/company_fixture.dart';

/// The export of the Lịch sử tab (slice S6): the button at the top of both pages, the
/// form it opens, and what the form asks the server for.
///
/// The server's rules are the ones these tests hold the form to (`report_api.py`):
/// HR and admin choose the people and the address; anybody else is mailed their own
/// record at their own address; a list of people that is present and empty is a 400;
/// a day nobody has anything on is a 404; the shared administrator login has no
/// address the server falls back to.
///
/// The month is November 2026 and "today" is Monday the 23rd, the five people of
/// `support/company_fixture.dart`: today three have arrived and two have not; on the
/// 19th one left early past the allowance, one has no departure and one is absent.

const _phone = Size(390, 844);
const _narrowPhone = Size(360, 800);
const _tabletUpright = Size(834, 1194);
const _tabletSideways = Size(1194, 834);

final _now = DateTime(2026, 11, 23, 9, 30);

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

/// One judged day, as `GET /timesheets/violations` sends it.
Map<String, dynamic> _violation(
  int employee,
  String date, {
  String status = 'present',
  String? first = '08:00',
  String? last = '17:30',
  int early = 0,
  String earlyPenalty = 'none',
  String attendance = 'none',
}) => {
  'employee_id': employee,
  'work_date': date,
  'status': status,
  'first_check': first == null ? null : '${date}T$first:00',
  'last_check': last == null ? null : '${date}T$last:00',
  'check_count': first == null ? 0 : (last == null ? 1 : 2),
  'worked_minutes': null,
  'late_minutes': 0,
  'early_minutes': early,
  'late_penalty': 'none',
  'early_penalty': earlyPenalty,
  'attendance_penalty': attendance,
  'first_source': first == null ? null : 'station',
  'last_source': last == null ? null : 'station',
  'is_final': true,
  'excused_by': null,
  'excuse_reason': null,
};

/// The violations of November in the five people's grid: the 19th's early departure of
/// Dương, missing departure of Đức and absence of Duyên.
final _violations = [
  _violation(1, '2026-11-19', first: '07:46', last: '16:53', early: 37, earlyPenalty: 'violation'),
  _violation(12, '2026-11-19', status: 'missing_check', first: '08:01', last: null, attendance: 'violation'),
  _violation(4, '2026-11-19', status: 'absent', first: null, last: null, attendance: 'violation'),
];

class _FakeServer {
  final log = <String>[];

  /// What each export was asked: the path with its query, and the body.
  final exports = <(String, Map<String, dynamic>)>[];

  /// The answer of an export, when a test wants a refusal.
  http.Response? exportAnswer;

  /// Holds the answer of an export until it is completed.
  Completer<void>? hold;

  /// How long an export takes to answer, on the test's clock: a mail server that is
  /// slow, which the server waits for (D137).
  Duration? answerAfter;

  /// The days `GET /timesheets/violations` answers with.
  List<Map<String, dynamic>> violations = _violations;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('${request.method} $path?${request.url.query}');
    if (request.method == 'POST' && path.startsWith('/reports/')) {
      exports.add((
        '$path?${request.url.query}',
        jsonDecode(request.body) as Map<String, dynamic>,
      ));
      await hold?.future;
      final wait = answerAfter;
      if (wait != null) await Future<void>.delayed(wait);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      return exportAnswer ??
          _json({
            'ok': true,
            'data': {
              'sent_to': [body['to'] ?? 'nhanvien@congty.vn'],
              'period': 'tháng 11/2026',
            },
          });
    }
    switch (path) {
      case '/reports/monthly':
        final id = request.url.queryParameters['employee_id'];
        if (id == 'all') {
          return _json({'ok': true, 'data': companyJson()});
        }
        // The employee's own month: their row of the grid.
        return _json({
          'ok': true,
          'data': companyJson(
            people: [personJson(12, 'Võ Ngọc Đức', 'BIM')],
          ),
        });
      case '/timesheets/violations':
        return _json({'ok': true, 'data': violations});
      case '/timesheets':
        return _json({
          'ok': true,
          'data': <Object>[],
          'total': 0,
          'limit': 500,
          'offset': 0,
        });
      case '/timesheets/allowances':
        return _json({
          'ok': true,
          'data': {
            'late_used': 0,
            'late_total': 3,
            'late_remaining': 3,
            'early_used': 0,
            'early_total': 2,
            'early_remaining': 2,
            'violations': 0,
          },
        });
      case '/checks':
        final date = request.url.queryParameters['work_date'] ?? '2026-11-23';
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

Future<void> _signInAs(
  String role, {
  int id = 99,
  String name = 'Người Dùng Thử',
  String? email = 'nguoidung@congty.vn',
  String? code,
}) async {
  await Session.instance.save(
    'test-token',
    Employee.fromJson({
      'id': id,
      'employee_code': code ?? 'NV$id',
      'full_name': name,
      'role': role,
      'status': 'active',
      'email': email,
    }),
  );
  addTearDown(Session.instance.clear);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  bool employee = false,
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
  final Widget page = employee
      ? EmployeeHistoryPage(clock: () => _now)
      : AdminHistoryPage(clock: () => _now);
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

/// Choose a kind for the day list: its filter button opens the list of kinds
/// (2026-12-08: one button in place of the row of chips), and the row whose spoken
/// label is `<kind>, <n> người` chooses it and closes the list.
Future<void> _chooseDayFilter(WidgetTester tester, String kind) async {
  await _tap(tester, find.byType(AzFilterButton));
  await _tap(
    tester,
    find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          (widget.properties.label ?? '').startsWith('$kind, ') &&
          (widget.properties.label ?? '').endsWith(' người'),
    ),
  );
}

/// The header's button, in whichever form the window has it.
Finder _exportButton() => find.byWidgetPredicate(
  (w) =>
      w is HistoryExportTile ||
      (w is AzActionButton && w.label == 'Xuất Excel'),
);

Future<void> _openExport(WidgetTester tester) => _tap(tester, _exportButton());

Finder _send() => find.widgetWithText(AzActionButton, 'Gửi');

/// The line of the form that says [label]: its semantics, which carry the choice.
Semantics? _line(WidgetTester tester, String label) {
  final found = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.inMutuallyExclusiveGroup == true,
    ),
  );
  if (found.evaluate().isEmpty) return null;
  return tester.widget<Semantics>(found.first);
}

bool? _chosen(WidgetTester tester, String label) =>
    _line(tester, label)?.properties.checked;

bool? _choosable(WidgetTester tester, String label) =>
    _line(tester, label)?.properties.enabled;

/// How strongly the line that says [label] is drawn: 1, or 0.5 for a choice the
/// server would refuse. The nearest [Opacity] over the words is the line's own.
double _strength(WidgetTester tester, String label) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text(label), matching: find.byType(Opacity)).first,
    )
    .opacity;

Future<void> _search(WidgetTester tester, String text) async {
  if (find.byType(AzSearchField).evaluate().isEmpty) {
    await tester.tap(
      find.byWidgetPredicate((w) => w is AzIconTile && w.label == 'Tìm theo tên'),
    );
    await tester.pumpAndSettle();
  }
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pumpAndSettle();
  // The keyboard down, as a person closes it before reaching for the header.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Finder _stripDay(int d) => find.byKey(ValueKey('strip-$d'));

/// Choose a day in the strip of the Lịch sử half, as `admin_history_page_test.dart`
/// does: the strip builds only the days that show, so a day further away is brought
/// into view by moving the strip towards it.
Future<void> _chooseDay(WidgetTester tester, int d) async {
  for (var i = 0; i < 12 && _stripDay(d).evaluate().isEmpty; i++) {
    final shown = [
      for (var n = 1; n <= 31; n++)
        if (_stripDay(n).evaluate().isNotEmpty) n,
    ];
    // An earlier day is to the left: the finger goes right.
    final earlier = shown.isNotEmpty && d < shown.first;
    await tester.drag(find.byType(DayStrip), Offset(earlier ? 150 : -150, 0));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(_stripDay(d));
  await tester.pumpAndSettle();
  await tester.tap(_stripDay(d));
  await tester.pumpAndSettle();
}

/// Lets the bar that says where the file went go away, so that no timer is left.
Future<void> _waitOutTheBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiClient.instance.httpClient = http.Client());

  group('the rules, without a screen', () {
    const hr = ExportCaller(role: Role.hr, id: 99, name: 'Nhân Sự', email: 'ns@congty.vn');
    const employee = ExportCaller(
      role: Role.employee,
      id: 12,
      name: 'Võ Ngọc Đức',
      email: 'duc@congty.vn',
    );
    // Somebody with no row today: the day of the list has nothing on them.
    const manager = ExportCaller(role: Role.manager, id: 7, name: 'Quản Lý');
    final day = ExportScene(
      reports: const [ExportReport.day, ExportReport.month],
      month: DateTime(2026, 11),
      day: DateTime(2026, 11, 23),
      shown: const [1],
      everyone: 5,
      narrowed: true,
      withRow: const {2, 6, 12},
    );

    test('the names of the workbooks are the words of their mails', () {
      expect(exportReportLabel(ExportReport.day, day), 'Chấm công ngày 23/11/2026');
      expect(exportReportLabel(ExportReport.month, day), 'Bảng chấm công tháng 11/2026');
      expect(exportReportLabel(ExportReport.violations, day), 'Vi phạm tháng 11/2026');
      expect(exportShownLine(day), 'Đang hiện 1/5 nhân viên');
    });

    test('a day nobody of the list has anything on is not offered, and the month is', () {
      // Dương (1) has not checked in today.
      expect(day.offers(ExportReport.day, ExportPeople.shown, hr), isFalse);
      expect(day.offers(ExportReport.month, ExportPeople.shown, hr), isTrue);
      expect(day.offers(ExportReport.day, ExportPeople.everyone, hr), isTrue);
    });

    test('an empty list is never sent: the server answers it with a 400', () {
      final nobody = ExportScene(
        reports: const [ExportReport.violations, ExportReport.month],
        month: DateTime(2026, 11),
        everyone: 3,
        narrowed: true,
      );
      expect(nobody.offers(ExportReport.month, ExportPeople.shown, hr), isFalse);
      expect(nobody.offers(ExportReport.violations, ExportPeople.shown, hr), isFalse);
      expect(nobody.offers(ExportReport.month, ExportPeople.everyone, hr), isTrue);
    });

    test('somebody who does not choose has the day only when they have a row on it', () {
      expect(day.offers(ExportReport.day, ExportPeople.everyone, manager), isFalse);
      expect(day.offers(ExportReport.day, ExportPeople.everyone, employee), isTrue);
    });

    test('the narrowed list sends its people and its kind, everybody sends neither', () {
      final violations = ExportScene(
        reports: const [ExportReport.violations, ExportReport.month],
        month: DateTime(2026, 11, 14),
        shown: const [4],
        everyone: 3,
        narrowed: true,
        kind: 'absent',
      );
      final narrowed = exportRequest(
        scene: violations,
        report: ExportReport.violations,
        people: ExportPeople.shown,
        caller: hr,
        address: '  ketoan@congty.vn ',
      );
      expect(narrowed.employeeIds, [4]);
      expect(narrowed.kind, 'absent');
      expect(narrowed.to, 'ketoan@congty.vn');
      expect(narrowed.firstDay, DateTime(2026, 11, 1));
      expect(narrowed.lastDay, DateTime(2026, 11, 30));

      final all = exportRequest(
        scene: violations,
        report: ExportReport.violations,
        people: ExportPeople.everyone,
        caller: hr,
        address: 'ketoan@congty.vn',
      );
      expect(all.employeeIds, isNull);
      expect(all.kind, isNull);

      // The kind is the violations' alone: the month of the narrowed list is its people.
      final month = exportRequest(
        scene: violations,
        report: ExportReport.month,
        people: ExportPeople.shown,
        caller: hr,
        address: 'ketoan@congty.vn',
      );
      expect(month.employeeIds, [4]);
      expect(month.kind, isNull);
    });

    test('an employee sends no people, no kind and no address', () {
      final request = exportRequest(
        scene: day,
        report: ExportReport.month,
        people: ExportPeople.shown,
        caller: employee,
        address: 'somebody@else.vn',
      );
      expect(request.employeeIds, isNull);
      expect(request.kind, isNull);
      expect(request.to, isNull);
    });

    test('the shared administrator login starts with no address', () {
      const shared = ExportCaller(
        role: Role.admin,
        email: 'admin@azvision.ai',
        code: 'ADMIN',
      );
      expect(shared.startAddress, '');
      expect(hr.startAddress, 'ns@congty.vn');
      expect(const ExportCaller(role: Role.hr).startAddress, '');
    });

    test('an address is one address', () {
      expect(exportAddressProblem(''), 'Nhập email.');
      expect(exportAddressProblem('   '), 'Nhập email.');
      expect(exportAddressProblem('ketoan'), 'Email không hợp lệ.');
      expect(exportAddressProblem('a@b'), 'Email không hợp lệ.');
      expect(exportAddressProblem('a@b.c, d@e.vn'), 'Email không hợp lệ.');
      expect(exportAddressProblem(' ketoan@congty.vn '), isNull);
    });

    test('the refusals a person can meet are short sentences', () {
      String said(String raw, int status) =>
          exportFailureText(ApiException(raw, statusCode: status));
      expect(said('gửi mail thất bại: [Errno 111] Connection refused', 502), 'Không gửi được email.');
      expect(said('email chưa được cấu hình trên máy chủ', 503), 'Máy chủ chưa cài đặt gửi email.');
      expect(
        said('tài khoản của bạn chưa có email; nhờ HR cập nhật giúp', 400),
        'Tài khoản của bạn chưa có email.',
      );
      expect(said('không có dữ liệu cho tháng này', 404), 'Tháng này không có dữ liệu.');
      expect(said('ngày này không có lượt chấm công nào', 404), 'Ngày này không có lượt chấm công nào.');
      // Anything else is the translation every screen uses.
      expect(
        said('insufficient privileges', 403),
        const ApiException('insufficient privileges').message,
      );
    });
  });

  group('the button', () {
    testWidgets('is the icon on a phone, on both pages', (tester) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer());
      expect(find.byType(HistoryExportTile), findsOneWidget);
      expect(find.widgetWithText(AzActionButton, 'Xuất Excel'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _signInAs('employee', id: 12, name: 'Võ Ngọc Đức');
      await _pump(tester, _FakeServer(), employee: true);
      expect(find.byType(HistoryExportTile), findsOneWidget);
    });

    testWidgets('is the icon on a tablet held upright', (tester) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletUpright);
      expect(find.byType(HistoryExportTile), findsOneWidget);
      expect(find.widgetWithText(AzActionButton, 'Xuất Excel'), findsNothing);
    });

    testWidgets('is "Xuất Excel" on a tablet held sideways, at the end of the header', (
      tester,
    ) async {
      await _signInAs('admin');
      await _pump(tester, _FakeServer(), window: _tabletSideways, rail: true);
      final button = find.widgetWithText(AzActionButton, 'Xuất Excel');
      expect(button, findsOneWidget);
      expect(find.byType(HistoryExportTile), findsNothing);
      // 40 tall, right of the search box, 24 from the edge of the page.
      expect(tester.getSize(button).height, 40);
      expect(
        tester.getRect(button).left,
        greaterThan(tester.getRect(find.byType(AzSearchField)).right),
      );
      expect(tester.getRect(button).right, closeTo(_tabletSideways.width - 24, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not make the month arrow of the calendar the first tile of the page', (
      tester,
    ) async {
      await _signInAs('employee', id: 12, name: 'Võ Ngọc Đức');
      await _pump(tester, _FakeServer(), employee: true);
      expect(
        tester.widget<AzIconTile>(find.byType(AzIconTile).first).label,
        'Tháng trước',
      );
    });
  });

  group('HR and admin', () {
    testWidgets('mail the day on screen to their own address by default', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);

      await _openExport(tester);

      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(_chosen(tester, 'Chấm công ngày 23/11/2026'), isTrue);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isFalse);
      expect(find.text('Toàn bộ nhân viên'), findsOneWidget);
      expect(find.text('Danh sách đã lọc'), findsNothing);
      expect(find.widgetWithText(TextField, 'admin@congty.vn'), findsOneWidget);

      await _tap(tester, _send());

      expect(server.exports, hasLength(1));
      final (path, body) = server.exports.single;
      expect(path, '/reports/daily/email?');
      expect(body, {'work_date': '2026-11-23', 'to': 'admin@congty.vn'});
      expect(find.text('Xuất Excel'), findsNothing);
      expect(find.text('Đã gửi báo cáo tới admin@congty.vn'), findsOneWidget);
      await _waitOutTheBar(tester);
    });

    testWidgets('choose the month instead, and another address', (tester) async {
      await _signInAs('hr', email: 'ns@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      await _openExport(tester);

      await _tap(tester, find.text('Bảng chấm công tháng 11/2026'));
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isTrue);
      await tester.enterText(find.byType(TextField).last, 'ketoan@congty.vn');
      await tester.pumpAndSettle();
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/monthly/email?month=2026-11');
      expect(body, {'to': 'ketoan@congty.vn'});
      await _waitOutTheBar(tester);
    });

    testWidgets('are asked, as on the web page, when a search narrows the list; a day the '
        'list has nothing on is not offered', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      // Dương has not checked in today.
      await _search(tester, 'duong');

      await _openExport(tester);

      expect(_chosen(tester, 'Danh sách đã lọc'), isTrue);
      expect(find.text('Đang hiện 1/5 nhân viên'), findsOneWidget);
      expect(_chosen(tester, 'Toàn bộ nhân viên'), isFalse);
      expect(_choosable(tester, 'Chấm công ngày 23/11/2026'), isFalse);
      expect(_strength(tester, 'Chấm công ngày 23/11/2026'), 0.5);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isTrue);

      // Everybody has the day again.
      await _tap(tester, find.text('Toàn bộ nhân viên'));
      expect(_choosable(tester, 'Chấm công ngày 23/11/2026'), isTrue);
      expect(_strength(tester, 'Chấm công ngày 23/11/2026'), 1);
      await _tap(tester, find.text('Danh sách đã lọc'));
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/monthly/email?month=2026-11');
      expect(body, {
        'to': 'admin@congty.vn',
        'employee_ids': [1],
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('go back to the month when the narrowed list is chosen again over the day', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      // Dương has not checked in today.
      await _search(tester, 'duong');
      await _openExport(tester);

      await _tap(tester, find.text('Toàn bộ nhân viên'));
      await _tap(tester, find.text('Chấm công ngày 23/11/2026'));
      expect(_chosen(tester, 'Chấm công ngày 23/11/2026'), isTrue);

      // The day of the narrowed list is a 404 at the server: the month is chosen for it.
      await _tap(tester, find.text('Danh sách đã lọc'));
      expect(_chosen(tester, 'Danh sách đã lọc'), isTrue);
      expect(_chosen(tester, 'Chấm công ngày 23/11/2026'), isFalse);
      expect(_choosable(tester, 'Chấm công ngày 23/11/2026'), isFalse);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isTrue);
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/monthly/email?month=2026-11');
      expect(body, {
        'to': 'admin@congty.vn',
        'employee_ids': [1],
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('mail the people a chip of the day leaves as the narrowed list, in its order', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      // The three who have arrived today, earliest first: Đức, Thư, Hoàng.
      await _chooseDayFilter(tester, 'Chưa có giờ ra');

      await _openExport(tester);
      expect(_chosen(tester, 'Danh sách đã lọc'), isTrue);
      expect(find.text('Đang hiện 3/5 nhân viên'), findsOneWidget);
      expect(_chosen(tester, 'Chấm công ngày 23/11/2026'), isTrue);
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/daily/email?');
      expect(body, {
        'work_date': '2026-11-23',
        'to': 'admin@congty.vn',
        'employee_ids': [12, 6, 2],
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('a chip of the day that has nobody on the day chosen next narrows nothing, '
        'as the list shows everybody', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      // Today's "Chưa có giờ ra", then the 19th, a day that is over: nobody on it is
      // waiting for a departure, so the list shows everybody again.
      await _chooseDayFilter(tester, 'Chưa có giờ ra');
      await _chooseDay(tester, 19);
      expect(
        tester.widget<AzFilterButton>(find.byType(AzFilterButton)).label,
        isNull,
      );

      await _openExport(tester);
      expect(_chosen(tester, 'Chấm công ngày 19/11/2026'), isTrue);
      expect(find.text('Danh sách đã lọc'), findsNothing);
      expect(find.text('Toàn bộ nhân viên'), findsOneWidget);
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/daily/email?');
      expect(body, {'work_date': '2026-11-19', 'to': 'admin@congty.vn'});
      await _waitOutTheBar(tester);
    });

    testWidgets('mail the violations of a chip with its kind, and everybody with none', (
      tester,
    ) async {
      await _signInAs('hr', email: 'ns@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.widgetWithText(InkWell, 'Vi phạm'));
      await _tap(tester, find.widgetWithText(AzFilterChip, 'Vắng'));

      await _openExport(tester);
      expect(_chosen(tester, 'Vi phạm tháng 11/2026'), isTrue);
      expect(find.text('Đang hiện 1/3 nhân viên'), findsOneWidget);
      await _tap(tester, _send());

      var (path, body) = server.exports.single;
      expect(path, '/reports/violations/email?');
      expect(body, {
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'kind': 'absent',
        'to': 'ns@congty.vn',
        'employee_ids': [4],
      });
      await _waitOutTheBar(tester);

      await _openExport(tester);
      await _tap(tester, find.text('Toàn bộ nhân viên'));
      await _tap(tester, _send());
      (path, body) = server.exports.last;
      expect(body, {
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'to': 'ns@congty.vn',
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('mail the days of "Thiếu lượt chấm công" with a kind of their own, and not the '
        '"missing" that has the absences too', (tester) async {
      await _signInAs('hr', email: 'ns@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      await _tap(tester, find.widgetWithText(InkWell, 'Vi phạm'));
      await _tap(tester, find.widgetWithText(AzFilterChip, 'Thiếu lượt chấm công'));

      await _openExport(tester);
      expect(_chosen(tester, 'Vi phạm tháng 11/2026'), isTrue);
      expect(_chosen(tester, 'Danh sách đã lọc'), isTrue);
      expect(find.text('Đang hiện 1/3 nhân viên'), findsOneWidget);
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/violations/email?');
      expect(body, {
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'kind': 'missing_check',
        'to': 'ns@congty.vn',
        'employee_ids': [12],
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('a chip of "Vi phạm" that leaves everybody still narrows the file to its '
        'days (D132)', (tester) async {
      await _signInAs('hr', email: 'ns@congty.vn');
      // Duyên's absence is the month's only violation: "Vắng" leaves the whole list.
      final server = _FakeServer()..violations = [_violations.last];
      await _pump(tester, server);
      await _tap(tester, find.widgetWithText(InkWell, 'Vi phạm'));
      await _tap(tester, find.widgetWithText(AzFilterChip, 'Vắng'));

      await _openExport(tester);
      expect(_chosen(tester, 'Danh sách đã lọc'), isTrue);
      expect(find.text('Đang hiện 1/1 nhân viên'), findsOneWidget);
      await _tap(tester, _send());

      expect(server.exports.single.$2, {
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'kind': 'absent',
        'to': 'ns@congty.vn',
        'employee_ids': [4],
      });
      await _waitOutTheBar(tester);
    });

    testWidgets('the shared administrator login is asked for an address, and a wrong one '
        'is refused before anything is sent', (tester) async {
      await _signInAs('admin', email: 'admin@azvision.ai', code: 'ADMIN');
      final server = _FakeServer();
      await _pump(tester, server);
      await _openExport(tester);

      final box = find.byType(TextField).last;
      expect(tester.widget<TextField>(box).controller!.text, isEmpty);
      await _tap(tester, _send());
      expect(find.text('Nhập email.'), findsOneWidget);
      expect(server.exports, isEmpty);

      await tester.enterText(box, 'ketoan');
      await tester.pumpAndSettle();
      expect(find.text('Nhập email.'), findsNothing);
      await _tap(tester, _send());
      expect(find.text('Email không hợp lệ.'), findsOneWidget);
      expect(server.exports, isEmpty);

      await tester.enterText(box, 'ketoan@congty.vn');
      await tester.pumpAndSettle();
      await _tap(tester, _send());
      expect(server.exports.single.$2['to'], 'ketoan@congty.vn');
      await _waitOutTheBar(tester);
    });

    testWidgets('a refusal of the server stays in the form, in a short sentence', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer()
        ..exportAnswer = _json({
          'ok': false,
          'error': 'gửi mail thất bại: [Errno 111] Connection refused',
        }, status: 502);
      await _pump(tester, server);
      await _openExport(tester);

      await _tap(tester, _send());

      expect(find.text('Không gửi được email.'), findsOneWidget);
      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(find.textContaining('Đã gửi'), findsNothing);
    });

    testWidgets('cannot close the form while it sends, by Back or by a tap outside', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer()..hold = Completer<void>();
      await _pump(tester, server);
      await _openExport(tester);

      await tester.tap(_send());
      // The button turns while the server is answering: no settling until it has.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _pressBack(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(server.exports, hasLength(1));

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Xuất Excel'), findsNothing);
      expect(server.exports, hasLength(1));
      await _waitOutTheBar(tester);
    });

    testWidgets('the sheet is not pulled down, before or while it sends (D106)', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer()..hold = Completer<void>();
      await _pump(tester, server);
      await _openExport(tester);

      await tester.drag(find.text('Xuất Excel'), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.text('Xuất Excel'), findsOneWidget);

      await tester.tap(_send());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<AzActionButton>(_send()).busy, isTrue);
      await tester.drag(find.text('Xuất Excel'), const Offset(0, 500));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Xuất Excel'), findsOneWidget);

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Xuất Excel'), findsNothing);
      expect(server.exports, hasLength(1));
      await _waitOutTheBar(tester);
    });

    testWidgets('while it sends, the lines do not answer a tap and are not drawn pale: '
        'only "Gửi" turns', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer()..hold = Completer<void>();
      await _pump(tester, server);
      await _openExport(tester);

      await tester.tap(_send());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<AzActionButton>(_send()).busy, isTrue);
      for (final label in ['Chấm công ngày 23/11/2026', 'Bảng chấm công tháng 11/2026']) {
        expect(_strength(tester, label), 1, reason: label);
        expect(_choosable(tester, label), isFalse, reason: label);
      }
      await tester.tap(find.text('Bảng chấm công tháng 11/2026'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_chosen(tester, 'Chấm công ngày 23/11/2026'), isTrue);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isFalse);

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(server.exports.single.$1, '/reports/daily/email?');
      await _waitOutTheBar(tester);
    });

    testWidgets('wait 45 seconds for the mail, three times an ordinary request (D137), '
        'and say so when it is longer', (tester) async {
      expect(ReportEndpoints.mailWait, const Duration(seconds: 45));
      expect(ApiClient.instance.timeout, const Duration(seconds: 15));
      await _signInAs('admin', email: 'admin@congty.vn');
      // A slow mail server: the answer comes after 40 seconds, past the 15 of any
      // other request.
      final server = _FakeServer()..answerAfter = const Duration(seconds: 40);
      await _pump(tester, server);
      await _openExport(tester);

      await tester.tap(_send());
      await tester.pump();
      await tester.pump(const Duration(seconds: 20));
      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(tester.widget<AzActionButton>(_send()).busy, isTrue);
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(find.text('Xuất Excel'), findsNothing);
      expect(find.text('Đã gửi báo cáo tới admin@congty.vn'), findsOneWidget);
      await _waitOutTheBar(tester);

      // An answer later than 45 seconds is a failure, said in the form, which stays.
      server.answerAfter = const Duration(seconds: 50);
      await _openExport(tester);
      await tester.tap(_send());
      await tester.pump();
      await tester.pump(const Duration(seconds: 46));
      await tester.pumpAndSettle();
      final noAnswer = const ApiException('the server did not answer in time').message;
      expect(find.text(noAnswer), findsOneWidget);
      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(tester.widget<AzActionButton>(_send()).busy, isFalse);

      // The answer that comes after it changes nothing.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Xuất Excel'), findsOneWidget);
      expect(find.textContaining('Đã gửi'), findsNothing);
      expect(server.exports, hasLength(2));
    });

    testWidgets('the month and the violations wait 45 seconds as well (D137)', (tester) async {
      await _signInAs('hr', email: 'ns@congty.vn');
      final server = _FakeServer()..answerAfter = const Duration(seconds: 40);
      await _pump(tester, server);

      // Sends the form and lets the slow answer come, past the 15 seconds of any other
      // request.
      Future<void> sendSlowly() async {
        await tester.tap(_send());
        await tester.pump();
        await tester.pump(const Duration(seconds: 41));
        await tester.pumpAndSettle();
        expect(find.text('Xuất Excel'), findsNothing);
        expect(find.text('Đã gửi báo cáo tới ns@congty.vn'), findsOneWidget);
        await _waitOutTheBar(tester);
      }

      await _openExport(tester);
      await _tap(tester, find.text('Bảng chấm công tháng 11/2026'));
      await sendSlowly();

      await _tap(tester, find.widgetWithText(InkWell, 'Vi phạm'));
      await _openExport(tester);
      expect(_chosen(tester, 'Vi phạm tháng 11/2026'), isTrue);
      await sendSlowly();

      expect([for (final (path, _) in server.exports) path], [
        '/reports/monthly/email?month=2026-11',
        '/reports/violations/email?',
      ]);
    });

    testWidgets('an address typed over asks "Bỏ thay đổi?" before the form closes', (
      tester,
    ) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      await _openExport(tester);
      await tester.enterText(find.byType(TextField).last, 'ketoan@congty.vn');
      await tester.pumpAndSettle();

      await _pressBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(AzActionButton, 'Huỷ'));
      expect(find.widgetWithText(TextField, 'ketoan@congty.vn'), findsOneWidget);

      await _pressBack(tester);
      await _tap(tester, find.byKey(discardChangesConfirmKey));
      expect(find.text('Xuất Excel'), findsNothing);
      expect(server.exports, isEmpty);
    });

    testWidgets('a form that was not changed closes at once', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      await _pump(tester, _FakeServer());
      await _openExport(tester);

      await _pressBack(tester);
      expect(find.text('Bỏ thay đổi?'), findsNothing);
      expect(find.text('Xuất Excel'), findsNothing);
    });

    testWidgets('on a tablet the form is a dialog, with "Huỷ" and "Gửi"', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server, window: _tabletSideways, rail: true);
      await _openExport(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.widgetWithText(AzActionButton, 'Huỷ'), findsOneWidget);
      await _tap(tester, _send());
      expect(server.exports, hasLength(1));
      expect(find.byType(Dialog), findsNothing);
      await _waitOutTheBar(tester);
    });
  });

  group('somebody who does not choose', () {
    testWidgets('a manager is mailed their own month at their own address, and the day '
        'they have nothing on is not offered', (tester) async {
      await _signInAs('manager', name: 'Quản Lý Thử', email: 'quanly@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server);
      await _search(tester, 'duong');

      await _openExport(tester);

      // No question of people, and no box: the server answers them for themselves.
      expect(find.text('Danh sách đã lọc'), findsNothing);
      expect(find.text('Quản Lý Thử'), findsOneWidget);
      expect(find.text('quanly@congty.vn'), findsOneWidget);
      expect(find.byType(AzTextBox), findsNothing);
      expect(_choosable(tester, 'Chấm công ngày 23/11/2026'), isFalse);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isTrue);

      await _tap(tester, _send());
      final (path, body) = server.exports.single;
      expect(path, '/reports/monthly/email?month=2026-11');
      expect(body, isEmpty);
      await _waitOutTheBar(tester);
    });

    testWidgets('an employee is mailed the month of the calendar, and nothing is asked', (
      tester,
    ) async {
      await _signInAs('employee', id: 12, name: 'Võ Ngọc Đức', email: 'duc@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server, employee: true);

      await _openExport(tester);

      expect(find.text('Bảng chấm công tháng 11/2026'), findsOneWidget);
      // One workbook, so no choice: a value, with no dot.
      expect(_line(tester, 'Bảng chấm công tháng 11/2026'), isNull);
      expect(find.text('Võ Ngọc Đức'), findsOneWidget);
      expect(find.text('duc@congty.vn'), findsOneWidget);
      expect(find.byType(AzTextBox), findsNothing);

      await _tap(tester, _send());
      final (path, body) = server.exports.single;
      expect(path, '/reports/monthly/email?month=2026-11');
      expect(body, isEmpty);
      expect(find.text('Đã gửi báo cáo tới nhanvien@congty.vn'), findsOneWidget);
      await _waitOutTheBar(tester);
    });

    testWidgets('an employee on "Vi phạm" has the violations of the month first', (
      tester,
    ) async {
      await _signInAs('employee', id: 12, name: 'Võ Ngọc Đức', email: 'duc@congty.vn');
      final server = _FakeServer();
      await _pump(tester, server, employee: true);
      await _tap(tester, find.widgetWithText(InkWell, 'Vi phạm'));

      await _openExport(tester);
      expect(_chosen(tester, 'Vi phạm tháng 11/2026'), isTrue);
      expect(_chosen(tester, 'Bảng chấm công tháng 11/2026'), isFalse);
      await _tap(tester, _send());

      final (path, body) = server.exports.single;
      expect(path, '/reports/violations/email?');
      expect(body, {'date_from': '2026-11-01', 'date_to': '2026-11-30'});
      await _waitOutTheBar(tester);
    });

    testWidgets('an employee with no address on record is told by the server\'s answer', (
      tester,
    ) async {
      await _signInAs('employee', id: 12, name: 'Võ Ngọc Đức', email: null);
      final server = _FakeServer()
        ..exportAnswer = _json({
          'ok': false,
          'error': 'tài khoản của bạn chưa có email; nhờ HR cập nhật giúp',
        }, status: 400);
      await _pump(tester, server, employee: true);
      await _openExport(tester);

      // A line with no value is left out (3.2.1).
      expect(find.text('Gửi tới'), findsNothing);
      await _tap(tester, _send());
      expect(find.text('Tài khoản của bạn chưa có email.'), findsOneWidget);
    });
  });

  group('the words and the room', () {
    for (final (name, window, scale) in [
      ('a phone of 360 at the largest text size', _narrowPhone, 1.3),
      ('a phone of 390', _phone, 1.0),
      ('the office tablet held upright', const Size(600.9, 1006.6), 1.3),
    ]) {
      testWidgets('on $name nothing in the form is cut, and nothing overflows', (
        tester,
      ) async {
        await _signInAs('admin', email: 'admin@congty.vn');
        await _pump(tester, _FakeServer(), window: window, textScale: scale);
        await _search(tester, 'duong');
        await _openExport(tester);

        expect(tester.takeException(), isNull);
        final form = find.ancestor(
          of: find.text('Danh sách đã lọc'),
          matching: find.byType(SingleChildScrollView),
        );
        final texts = find.descendant(of: form.first, matching: find.byType(RichText));
        expect(texts, findsWidgets);
        for (final element in texts.evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: 'cut: "${paragraph.text.toPlainText()}"',
          );
        }
      });
    }

    testWidgets('say nothing the user\'s rules forbid (3.2)', (tester) async {
      await _signInAs('admin', email: 'admin@congty.vn');
      await _pump(tester, _FakeServer());
      await _search(tester, 'duong');
      await _openExport(tester);

      final words = [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          text.data ?? text.textSpan?.toPlainText() ?? '',
      ].join('\n');
      expect(words, isNot(contains('—')));
      expect(words, isNot(contains('–')));
      expect(words.toLowerCase(), isNot(contains('check')));
      expect(RegExp(r'chấm(?! công)').hasMatch(words), isFalse);
    });
  });
}
