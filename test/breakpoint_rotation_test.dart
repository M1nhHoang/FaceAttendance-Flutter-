import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/employee_list_page.dart';
import 'package:flutter_application_1/pages/staff/staff_profile.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

/// Regression cover for the roster going blank when a phone is turned sideways.
///
/// Reproduced on a Redmi Note 9 on 2026-08-07: scroll the employee list down,
/// rotate to landscape, and the list area is empty apart from the tail of one
/// card. It was never a crash -- no exception is thrown either way -- so a test
/// that only asserts "nothing threw" passes while the screen is blank. What
/// broke was classification: [AppBreakpoint.isTablet] read width alone, and a
/// phone in landscape is 851 logical pixels wide, so the roster switched to the
/// two-column tablet layout inside a 393-pixel-tall window.
const _phonePortrait = Size(1080, 2340);
const _phoneLandscape = Size(2340, 1080);
const _phoneDpr = 2.75;

/// Galaxy Tab A9 class, the HR tablet this app is normally run on. Both
/// orientations have to keep the tablet layout or the fix has cost more than the
/// bug did.
const _tabletPortrait = Size(1200, 2000);
const _tabletLandscape = Size(2000, 1200);
const _tabletDpr = 2.0;

const _teams = ['BIM', 'AZ', 'Hành chính'];

String _rosterBody({int count = 50, int total = 50}) => jsonEncode({
  'ok': true,
  'data': [
    for (var i = 0; i < count; i++)
      {
        'id': i + 1,
        'employee_code': 'NV${(i + 1).toString().padLeft(3, '0')}',
        'full_name': 'Nguyễn Thị Thanh Nhân Viên ${i + 1}',
        'position': 'Kỹ sư',
        'team': _teams[i % _teams.length],
        'face_enrolled': i.isEven,
        'role': 'employee',
        'status': 'active',
      },
  ],
  'total': total,
  'limit': 50,
  'offset': 0,
});

/// Rows the user can actually see, not rows that exist in the tree.
///
/// A `ListView` keeps a cacheExtent of built-but-off-screen children, so
/// counting finders reports a healthy roster while the window shows nothing.
/// Only an intersection with the viewport rect distinguishes the two, and that
/// distinction is the whole bug. A row is found by its "chức vụ · mã" line.
int _visibleCards(WidgetTester tester) {
  final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  var seen = 0;
  for (final element in find.textContaining(' · NV').evaluate()) {
    final box = element.renderObject as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.overlaps(screen)) seen++;
  }
  return seen;
}

/// Two-column mode is the only thing that draws a [StaffProfile] on this page: it
/// is the column beside the list, and a phone opens it as a page of its own. So
/// its presence is a direct read of the layout taken.
bool _isTwoColumn(WidgetTester tester) =>
    find.byType(StaffProfile).evaluate().isNotEmpty;

Widget _harness() => MaterialApp(
  theme: AppTheme.build(),
  home: const Scaffold(
    backgroundColor: AppColors.canvas,
    extendBody: true,
    body: EmployeeListPage(),
  ),
);

Future<void> _signInAsHr() => Session.instance.save(
  'test-token',
  Employee.fromJson({
    'id': 999,
    'employee_code': 'NV999',
    'full_name': 'HR Người Dùng',
    'role': 'hr',
    'status': 'active',
  }),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.client.httpClient = MockClient(
      (req) async => http.Response(
        _rosterBody(),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
  });

  group('AppBreakpoint.isTablet', () {
    Future<bool> ask(WidgetTester tester, Size physical, double dpr) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = physical;
      addTearDown(tester.view.reset);

      late bool answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              answer = AppBreakpoint.isTablet(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return answer;
    }

    testWidgets('a phone is not a tablet in either orientation', (tester) async {
      expect(await ask(tester, _phonePortrait, _phoneDpr), isFalse);
      // The regression. 2340/2.75 = 851 logical pixels wide clears the 600
      // breakpoint, but only 393 of them are tall.
      expect(await ask(tester, _phoneLandscape, _phoneDpr), isFalse);
    });

    testWidgets('a tablet stays a tablet in either orientation', (tester) async {
      expect(await ask(tester, _tabletPortrait, _tabletDpr), isTrue);
      expect(await ask(tester, _tabletLandscape, _tabletDpr), isTrue);
    });
  });

  testWidgets('roster survives scroll then rotate on a phone', (tester) async {
    await _signInAsHr();

    tester.view.devicePixelRatio = _phoneDpr;
    tester.view.physicalSize = _phonePortrait;
    tester.view.padding = const FakeViewPadding(top: 66, bottom: 66);
    tester.view.viewPadding = const FakeViewPadding(top: 66, bottom: 66);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    expect(_visibleCards(tester), greaterThan(0), reason: 'nothing drew at all');
    expect(_isTwoColumn(tester), isFalse, reason: 'phone portrait is one column');

    // Far enough down that the preserved pixel offset lands past the end of the
    // shorter two-column content -- which is what emptied the screen.
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();

    tester.view.physicalSize = _phoneLandscape;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      _isTwoColumn(tester),
      isFalse,
      reason: 'a phone in landscape must not take the two-column tablet layout',
    );
    expect(
      _visibleCards(tester),
      greaterThan(0),
      reason: 'the roster went blank in landscape',
    );

    tester.view.physicalSize = _phonePortrait;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      _visibleCards(tester),
      greaterThan(0),
      reason: 'the roster went blank on the way back to portrait',
    );
  });
}
