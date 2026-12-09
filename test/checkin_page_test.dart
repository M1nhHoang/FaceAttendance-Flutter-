import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/checkin_page.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

/// The Chấm công tab: what it says about today's checks.
///
/// Since 2026-12-09 the latest check is "Gần nhất" and never "Ra": while the day
/// is open it may be lunch or the early-afternoon check, and the departure is
/// only known once the day closes, which is what the web page and the Lịch sử tab
/// say too.

/// The app's own fonts: with the test framework's default one, where every glyph is
/// a square as wide as it is tall, the card's date line overflows by a pixel.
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

const _me = {
  'id': 1,
  'employee_code': 'NV0001',
  'full_name': 'Trần Quang Dương',
  'role': 'employee',
  'status': 'active',
};

/// Today with a check at each of [times] ("07:52"), all from the phone.
Map<String, dynamic> _today(List<String> times) => {
  'work_date': '2026-12-09',
  'status': times.isEmpty
      ? 'not_started'
      : (times.length == 1 ? 'working' : 'stepped_out'),
  'first_check': times.isEmpty ? null : '2026-12-09T${times.first}:00',
  'last_check': times.length < 2 ? null : '2026-12-09T${times.last}:00',
  'check_count': times.length,
  'minutes_so_far': 0,
  'checks': [
    for (final (i, t) in times.indexed)
      {
        'id': 100 + i,
        'logged_at': '2026-12-09T$t:00',
        'source': 'mobile',
        'has_photo': false,
      },
  ],
  'expected_start': '08:00:00',
  'expected_end': '17:30:00',
  'min_worked_minutes': 480,
};

Future<void> _pump(WidgetTester tester, List<String> times) async {
  ApiClient.instance.httpClient = MockClient((request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    final data = switch (path) {
      '/me' => _me,
      '/checks' || '/checks/today' => _today(times),
      _ => null,
    };
    if (data == null) return http.Response('{"ok":false,"error":"x"}', 404);
    return http.Response.bytes(
      utf8.encode(jsonEncode({'ok': true, 'data': data})),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = const Size(390, 844) * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.build(), home: const Scaffold(body: CheckinPage())),
  );
  // The clock ticks every second, so the page never settles: pump a few frames.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(_loadFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Session.instance.save('test-token', Employee.fromJson(_me));
    addTearDown(Session.instance.clear);
  });

  for (final times in [
    ['07:52', '12:05'],
    ['07:52', '12:05', '13:28'],
    ['07:52', '12:05', '13:28', '15:10', '17:36'],
  ]) {
    testWidgets('${times.length} checks: the latest is "Gần nhất", nothing is "Ra"', (
      tester,
    ) async {
      await _pump(tester, times);

      expect(find.text('Gần nhất'), findsOneWidget);
      expect(find.text('Ra'), findsNothing);
      // Only the arrival carries a label in the list.
      expect(find.text('Vào'), findsNWidgets(2)); // the summary's and the row's
      expect(find.text('${times.last}:00'), findsWidgets);
    });
  }

  testWidgets('one check: "Gần nhất" is still to come, and the day says so', (
    tester,
  ) async {
    await _pump(tester, ['07:52']);

    expect(find.text('Gần nhất'), findsOneWidget);
    expect(find.text('Ra'), findsNothing);
    expect(find.text('Chưa có lượt chấm ra'), findsOneWidget);
  });
}
