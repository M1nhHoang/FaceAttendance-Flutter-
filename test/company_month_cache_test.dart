import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/company_month_cache.dart';

import 'support/company_fixture.dart';

/// The months of the company that the admin's tab has read, kept so that its two halves
/// read each one once (decision D100).

CompanyMonth _grid(int month, {int year = 2026, String name = 'Trần Quang Dương'}) =>
    CompanyMonth.fromJson(
      companyJson(
        people: [personJson(1, name, 'AZ', year: year, month: month)],
        year: year,
        month: month,
      ),
    );

void main() {
  group('the months the tab has read', () {
    test('has nothing before a month has been put in it', () {
      final cache = CompanyMonthCache();

      expect(cache.of(DateTime(2026, 11)), isNull);
      expect(cache.length, 0);
    });

    test('gives a month back by the month, whatever day it is asked with', () {
      final cache = CompanyMonthCache();
      final november = _grid(11);
      cache.put(november);

      expect(cache.of(DateTime(2026, 11)), same(november));
      expect(cache.of(DateTime(2026, 11, 17, 9, 30)), same(november));
      expect(cache.of(DateTime(2026, 10)), isNull);
    });

    test('keeps each month apart, and the same month of another year too', () {
      final cache = CompanyMonthCache();
      final november = _grid(11);
      final october = _grid(10);
      final lastNovember = _grid(11, year: 2025);
      cache
        ..put(november)
        ..put(october)
        ..put(lastNovember);

      expect(cache.of(DateTime(2026, 11)), same(november));
      expect(cache.of(DateTime(2026, 10)), same(october));
      expect(cache.of(DateTime(2025, 11)), same(lastNovember));
      expect(cache.length, 3);
    });

    test('putting a month again replaces what was there', () {
      final cache = CompanyMonthCache();
      final before = _grid(11);
      final after = _grid(11, name: 'Trần Quang Dương (đã đổi)');
      cache
        ..put(before)
        ..put(after);

      expect(cache.of(DateTime(2026, 11)), same(after));
      expect(cache.length, 1);
    });

    test('keeps no more months than it is told to, and forgets the one put away longest ago', () {
      final cache = CompanyMonthCache(keep: 3);
      for (final month in [1, 2, 3, 4]) {
        cache.put(_grid(month));
      }

      expect(cache.length, 3);
      expect(cache.of(DateTime(2026, 1)), isNull);
      for (final month in [2, 3, 4]) {
        expect(cache.of(DateTime(2026, month)), isNotNull, reason: 'month $month');
      }
    });

    test('a month that was put again is the newest, and so the last to go', () {
      final cache = CompanyMonthCache(keep: 2);
      cache
        ..put(_grid(1))
        ..put(_grid(2))
        ..put(_grid(1))
        ..put(_grid(3));

      expect(cache.of(DateTime(2026, 2)), isNull);
      expect(cache.of(DateTime(2026, 1)), isNotNull);
      expect(cache.of(DateTime(2026, 3)), isNotNull);
    });

    test('keeps six months unless it is told otherwise', () {
      final cache = CompanyMonthCache();
      for (var month = 1; month <= 8; month++) {
        cache.put(_grid(month));
      }

      expect(cache.length, 6);
      expect(cache.of(DateTime(2026, 2)), isNull);
      expect(cache.of(DateTime(2026, 3)), isNotNull);
    });
  });
}
