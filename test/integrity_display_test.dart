import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/check_text.dart';
import 'package:flutter_application_1/pages/history/day_detail.dart';
import 'package:flutter_application_1/pages/history/day_facts.dart';
import 'package:flutter_application_1/pages/history/day_roster.dart';
import 'package:flutter_application_1/pages/history/month_calendar.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/widgets.dart';

import 'support/company_fixture.dart';

/// What the attestation verdict looks like in Lịch sử (contract section 9): the
/// labels beside a check, the yellow corner on a day that may have been faked
/// (which wins over the red one), the sentences read out with the tile, and the
/// "Nghi gian lận" kind of the day list.

const _appNote = 'Ứng dụng chấm công của người này có thể đã bị sửa để gian lận';
const _deviceNote =
    'Thiết bị của người này có thể đã bị chỉnh sửa để gian lận và can thiệp vào '
    'kết quả chấm công';
const _mockNote = 'Người này đã dùng ứng dụng giả vị trí khi chấm công';

TimeCheck _check({
  int id = 1,
  String? integrity,
  bool? mocked,
  bool? outside,
  bool? noLocation,
  String time = '07:52:10',
}) => TimeCheck.fromJson({
  'id': id,
  'logged_at': '2026-12-02T$time',
  'source': 'mobile',
  'latitude': 16.054512,
  'longitude': 108.202301,
  'location_accuracy': 12,
  'location_mocked': mocked,
  'outside': outside,
  'no_location': noLocation,
  'integrity': ?integrity,
});

final TimesheetDay _row = TimesheetDay.fromJson({
  'employee_id': 1,
  'work_date': '2026-12-02',
  'status': 'present',
  'first_check': '2026-12-02T07:52:10',
  'last_check': '2026-12-02T17:35:00',
  'check_count': 2,
  'worked_minutes': 583,
  'late_minutes': 0,
  'early_minutes': 0,
  'late_penalty': 'none',
  'early_penalty': 'none',
  'attendance_penalty': 'none',
  'is_final': true,
});

DayFacts _day({
  bool suspect = false,
  String suspectNote = '',
  bool outside = false,
  String locationNote = '',
}) => DayFacts(
  date: DateTime(2026, 12, 2),
  today: DateTime(2026, 12, 16),
  row: _row,
  sheet: SheetDay(
    date: DateTime(2026, 12, 2),
    credit: '1',
    dayOff: false,
    outside: outside,
    locationNote: locationNote,
    suspect: suspect,
    suspectNote: suspectNote,
  ),
);

void main() {
  group('a check\'s verdict', () {
    test('is read as the server says it, and is null on an older server', () {
      expect(_check(integrity: 'app_not_genuine').integrity, 'app_not_genuine');
      expect(_check(integrity: 'pending').integrity, 'pending');
      expect(_check().integrity, isNull);
    });

    test('becomes the labels of the contract, in their colours', () {
      String? only(String? integrity) {
        final tags = _check(integrity: integrity).tags;
        return tags.isEmpty ? null : '${tags.single.label}/${tags.single.tone.name}';
      }

      expect(only('app_not_genuine'), 'Ứng dụng không hợp lệ/warn');
      expect(only('device_failed'), 'Thiết bị không hợp lệ/warn');
      expect(only('device_basic'), 'Máy bảo mật thấp/neutral');
      expect(only('missing'), 'Thiếu mã xác thực/neutral');
      expect(only('ok'), isNull);
      expect(only('pending'), isNull);
      expect(only(null), isNull);
      // A value this build does not know shows nothing.
      expect(only('unavailable'), isNull);
    });

    test('"Vị trí giả" is yellow now, and the red ones stay red', () {
      expect(_check(mocked: true).tags, [
        const DayChip('Vị trí giả', DayChipTone.warn),
      ]);
      expect(_check(outside: true).tags, [
        const DayChip('Ngoài phạm vi', DayChipTone.bad),
      ]);
      expect(_check(noLocation: true).tags, [
        const DayChip('Không có vị trí', DayChipTone.bad),
      ]);
    });

    test('several at once: red, then yellow, then grey', () {
      expect(
        _check(integrity: 'device_failed', mocked: true, outside: true)
            .tags
            .map((t) => t.label),
        ['Ngoài phạm vi', 'Thiết bị không hợp lệ', 'Vị trí giả'],
      );
    });
  });

  group('the day panel', () {
    Future<void> show(WidgetTester tester, List<TimeCheck> checks) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(390, 844) * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayDetail(
                facts: _day(),
                checks: checks,
                loading: false,
                error: null,
                onRetry: () {},
                style: DayDetailStyle.phone,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    AzTagTone toneOf(WidgetTester tester, String label) => tester
        .widget<AzTag>(find.widgetWithText(AzTag, label))
        .tone;

    testWidgets('draws each label beside its check, yellow or grey', (tester) async {
      await show(tester, [
        _check(id: 1, integrity: 'app_not_genuine', mocked: true),
        _check(id: 2, integrity: 'device_basic', time: '17:35:00'),
      ]);

      expect(toneOf(tester, 'Ứng dụng không hợp lệ'), AzTagTone.yellow);
      expect(toneOf(tester, 'Vị trí giả'), AzTagTone.yellow);
      expect(toneOf(tester, 'Máy bảo mật thấp'), AzTagTone.gray);
      expect(find.text('Thiết bị không hợp lệ'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a missing attestation is grey, a failed device yellow', (tester) async {
      await show(tester, [
        _check(id: 1, integrity: 'missing'),
        _check(id: 2, integrity: 'device_failed', time: '17:35:00'),
      ]);

      expect(toneOf(tester, 'Thiếu mã xác thực'), AzTagTone.gray);
      expect(toneOf(tester, 'Thiết bị không hợp lệ'), AzTagTone.yellow);
    });

    testWidgets('a check that is fine has no label at all', (tester) async {
      await show(tester, [_check(integrity: 'ok'), _check(id: 2, integrity: 'pending')]);
      expect(find.byType(AzTag), findsNothing);
    });
  });

  group('the month\'s grid', () {
    test('a cell says whether a check of the day may have been faked, and why', () {
      final cell = SheetCell.fromJson({
        ...blankCell(2, month: 12),
        ...finalDay('07:52', '17:35'),
        'suspect': true,
        'suspect_note': '$_appNote\n$_mockNote',
      });
      expect(cell.suspect, isTrue);
      expect(cell.suspectNote, '$_appNote\n$_mockNote');
      expect(cell.toSheetDay().suspect, isTrue);
      expect(cell.toSheetDay().suspectNote, '$_appNote\n$_mockNote');

      final plain = SheetCell.fromJson(blankCell(3, month: 12));
      expect(plain.suspect, isFalse);
      expect(plain.suspectNote, isEmpty);
    });

    test('an employee\'s own month reads it too', () {
      final day = SheetDay.fromJson({
        'date': '2026-12-02',
        'text': '1',
        'day_off': false,
        'suspect': true,
        'suspect_note': _deviceNote,
      });
      expect(day.suspect, isTrue);
      expect(day.suspectNote, _deviceNote);
      expect(SheetDay.fromJson({'date': '2026-12-02'}).suspect, isFalse);
    });
  });

  group('a day', () {
    test('the yellow corner wins over the red one', () {
      expect(_day().cornerMark, isNull);
      expect(_day(outside: true).cornerMark, CornerMark.place);
      expect(_day(suspect: true, suspectNote: _appNote).cornerMark, CornerMark.suspect);
      expect(
        _day(suspect: true, suspectNote: _appNote, outside: true).cornerMark,
        CornerMark.suspect,
      );
    });

    test('is read out with what may have been faked first, then where', () {
      final day = _day(
        suspect: true,
        suspectNote: '$_appNote\n$_mockNote',
        outside: true,
        locationNote: 'Chấm công ngoài phạm vi công ty',
      );
      expect(
        day.description,
        endsWith(
          ', ứng dụng chấm công của người này có thể đã bị sửa để gian lận'
          ', người này đã dùng ứng dụng giả vị trí khi chấm công'
          ', chấm công ngoài phạm vi công ty',
        ),
      );
    });

    test('a list of the day\'s people labels it the way the panel labels the check', () {
      expect(
        _day(suspect: true, suspectNote: '$_appNote\n$_deviceNote\n$_mockNote')
            .suspectChips
            .map((c) => c.label),
        ['Ứng dụng không hợp lệ', 'Thiết bị không hợp lệ', 'Vị trí giả'],
      );
      expect(
        _day(suspect: true, suspectNote: _deviceNote).suspectChips,
        [const DayChip('Thiết bị không hợp lệ', DayChipTone.warn)],
      );
      // A sentence this build does not know: the kind's own name.
      expect(
        _day(suspect: true, suspectNote: 'Một lý do mới').suspectChips,
        [const DayChip('Nghi gian lận', DayChipTone.warn)],
      );
      expect(_day().suspectChips, isEmpty);
    });
  });

  group('the calendar tile', () {
    List<DayFacts> month({required bool suspect, required bool outside}) => [
      for (var d = 1; d <= 31; d++)
        d == 2
            ? _day(
                suspect: suspect,
                suspectNote: suspect ? _appNote : '',
                outside: outside,
                locationNote: outside ? 'Chấm công ngoài phạm vi công ty' : '',
              )
            : DayFacts(date: DateTime(2026, 12, d), today: DateTime(2026, 12, 16)),
    ];

    Future<List<Color>> corners(WidgetTester tester, List<DayFacts> days) async {
      tester.view.devicePixelRatio = 2.0;
      tester.view.physicalSize = const Size(390, 844) * 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MonthCalendar(
                days: days,
                scale: CalendarScale.phone,
                selected: null,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return [
        for (final paint in tester.widgetList<CustomPaint>(
          find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.foregroundPainter.runtimeType.toString() == '_CornerMark',
          ),
        ))
          (paint.foregroundPainter as dynamic).color as Color,
      ];
    }

    testWidgets('is yellow for a day that may have been faked', (tester) async {
      expect(
        await corners(tester, month(suspect: true, outside: false)),
        [AppPalette.warnLine],
      );
    });

    testWidgets('one corner only, yellow, when the day is both', (tester) async {
      expect(
        await corners(tester, month(suspect: true, outside: true)),
        [AppPalette.warnLine],
      );
    });

    testWidgets('red as before for a check made outside the office', (tester) async {
      expect(
        await corners(tester, month(suspect: false, outside: true)),
        [AppPalette.dangerAlert],
      );
    });
  });

  group('the day list\'s filter', () {
    CompanyMonth company() => CompanyMonth.fromJson({
      'year': 2026,
      'month': 12,
      'today': '2026-12-16',
      'policies': samplePolicies,
      'rows': [
        personJson(1, 'Trần Quang Dương', 'AZ', month: 12, days: {
          2: {
            ...finalDay('07:52', '17:35'),
            'suspect': true,
            'suspect_note': '$_appNote\n$_mockNote',
          },
        }),
        personJson(13, 'Đinh Quốc Tuấn', 'AZ', month: 12, days: {
          2: finalDay('07:58', '17:31'),
        }),
      ],
    });

    test('"Nghi gian lận" keeps the people whose day may have been faked', () {
      final roster = DayRoster.of(company(), DateTime(2026, 12, 2));

      expect(DayFilter.suspect.label, 'Nghi gian lận');
      expect(
        roster.chips.map((c) => '${c.label} ${c.count}'),
        contains('Nghi gian lận 1'),
      );
      expect(
        roster.visible(DayFilter.suspect, '').map((p) => p.name),
        ['Trần Quang Dương'],
      );
    });

    test('is not offered on a day nobody is suspect', () {
      final roster = DayRoster.of(company(), DateTime(2026, 12, 3));
      expect(roster.chips.map((c) => c.filter), isNot(contains(DayFilter.suspect)));
    });
  });
}
