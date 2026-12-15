import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/history/check_text.dart';

/// How a check says where it was made, and how the model reads what the server
/// now sends about it.
///
/// The words are the web page's timeline (`timelineHtml` and `gpsOf` in
/// `web/admin/app.js`) with the boards' "Chưa có vị trí" for a check with no
/// coordinates (decision D7), and the machine and the position on two lines
/// (3.2.4).

TimeCheck _check(Map<String, dynamic> extra) => TimeCheck.fromJson({
  'id': 7,
  'logged_at': '2026-11-19T07:52:00',
  'source': 'mobile',
  ...extra,
});

void main() {
  group('outside the office, and without a position', () {
    test('how far a check outside the office was, in the web page\'s words', () {
      final away = _check({
        'latitude': 16.03,
        'longitude': 108.22,
        'outside': true,
        'distance_m': 1234,
      });
      expect(away.isOutside, isTrue);
      expect(away.distanceLine, 'Cách văn phòng 1.2 km');
    });

    test('a check inside the office, or not judged, says no distance', () {
      expect(
        _check({'outside': false, 'distance_m': 40}).distanceLine,
        isNull,
      );
      expect(_check({}).distanceLine, isNull);
      expect(_check({}).isOutside, isFalse);
    });

    test('only an explicit true is a check without a position', () {
      expect(_check({'no_location': true}).isNoLocation, isTrue);
      expect(_check({'no_location': false}).isNoLocation, isFalse);
      expect(_check({}).isNoLocation, isFalse);
      // The old name is not read.
      expect(_check({'location_off': true}).isNoLocation, isFalse);
    });

    test('distances are the page\'s distanceText', () {
      expect(distanceText(850), '850 m');
      expect(distanceText(999), '999 m');
      expect(distanceText(1000), '1 km');
      expect(distanceText(1234), '1.2 km');
      expect(distanceText(2980), '3 km');
      expect(distanceText(9960), '10 km');
      expect(distanceText(12345), '12 km');
    });
  });

  group('TimeCheck reads the new fields', () {
    test('accuracy, whether the position was mocked, and the kiosk\'s label', () {
      final check = _check({
        'source': 'station',
        'device_id': 1,
        'device_label': 'Máy chấm công tầng 3',
        'latitude': 16.054512,
        'longitude': 108.202301,
        'location_accuracy': 12.0,
        'location_mocked': false,
      });
      expect(check.deviceLabel, 'Máy chấm công tầng 3');
      expect(check.locationAccuracy, 12.0);
      expect(check.locationMocked, isFalse);
    });

    test('NUMERIC reaches Dart as a string, an int or a double', () {
      expect(_check({'location_accuracy': '8.0'}).locationAccuracy, 8.0);
      expect(_check({'location_accuracy': 60}).locationAccuracy, 60.0);
      expect(_check({'location_accuracy': 35.5}).locationAccuracy, 35.5);
    });

    test('a build that sent nothing leaves all three null, not false and not zero', () {
      final check = _check({});
      expect(check.locationAccuracy, isNull);
      expect(check.locationMocked, isNull);
      expect(check.deviceLabel, isNull);
    });

    test('only an explicit true or false is read as the mocked flag', () {
      expect(_check({'location_mocked': true}).locationMocked, isTrue);
      expect(_check({'location_mocked': false}).locationMocked, isFalse);
      expect(_check({'location_mocked': null}).locationMocked, isNull);
      // `asBool` would call these false, and false is an answer.
      expect(_check({'location_mocked': 'no'}).locationMocked, isNull);
      expect(_check({'location_mocked': 0}).locationMocked, isNull);
    });

    test('an empty label is no label', () {
      expect(_check({'device_label': ''}).deviceLabel, isNull);
    });

    test('where the kiosk stands comes with a kiosk check', () {
      final check = _check({
        'source': 'station',
        'device_id': 1,
        'device_label': 'Máy chấm công phòng hành chính',
        'device_location': 'Tầng 1, sảnh chính',
      });
      expect(check.deviceLocation, 'Tầng 1, sảnh chính');
      expect(_check({'source': 'station'}).deviceLocation, isNull);
      expect(_check({'device_location': ''}).deviceLocation, isNull);
    });

    test('a day summary carries them through to each check', () {
      final day = DaySummary.fromJson({
        'work_date': '2026-11-13',
        'status': 'stepped_out',
        'first_check': '2026-11-13T07:50:00',
        'last_check': '2026-11-13T18:30:00',
        'check_count': 2,
        'minutes_so_far': 640,
        'checks': [
          {
            'id': 1,
            'logged_at': '2026-11-13T07:50:00',
            'source': 'station',
            'device_label': 'Máy chấm công phòng hành chính',
          },
          {
            'id': 2,
            'logged_at': '2026-11-13T18:30:00',
            'source': 'mobile',
            'latitude': 16.03491,
            'longitude': 108.22134,
            'location_accuracy': 60.0,
            'location_mocked': true,
          },
        ],
      });
      expect(day.checks.first.deviceLabel, 'Máy chấm công phòng hành chính');
      expect(day.checks.last.locationMocked, isTrue);
      expect(day.checks.last.locationAccuracy, 60.0);
    });
  });

  group('the machine, on the first line', () {
    test('a kiosk is named as its owner named it', () {
      expect(
        _check({'source': 'station', 'device_label': 'Máy chấm công tầng 3'}).machineName,
        'Máy chấm công tầng 3',
      );
    });

    test('a kiosk with no label is "Máy chấm công"', () {
      expect(_check({'source': 'station'}).machineName, 'Máy chấm công');
    });

    test('a phone is "Điện thoại"', () {
      expect(_check({'source': 'mobile'}).machineName, 'Điện thoại');
    });

    test('a check HR typed in keeps its name', () {
      expect(_check({'source': 'manual'}).machineName, 'Nhân sự nhập');
    });
  });

  group('the position, on the second line', () {
    test('coordinates to five places, then the accuracy in whole metres', () {
      final check = _check({
        'latitude': 16.054512,
        'longitude': 108.202301,
        'location_accuracy': 12.0,
      });
      expect(check.coordinatesText, '16.05451, 108.20230 (±\u00A012m)');
      expect(check.positionText, '16.05451, 108.20230 (±\u00A012m)');
    });

    test('the accuracy is rounded the way the page rounds it', () {
      expect(
        _check({'latitude': 1.0, 'longitude': 2.0, 'location_accuracy': 12.4}).coordinatesText,
        '1.00000, 2.00000 (±\u00A012m)',
      );
      expect(
        _check({'latitude': 1.0, 'longitude': 2.0, 'location_accuracy': 12.5}).coordinatesText,
        '1.00000, 2.00000 (±\u00A013m)',
      );
      expect(
        _check({'latitude': 1.0, 'longitude': 2.0, 'location_accuracy': 0.3}).coordinatesText,
        '1.00000, 2.00000 (±\u00A00m)',
      );
    });

    test('"(± 12m)" is one piece, with no space a line may break at', () {
      final text = _check({
        'latitude': 16.054512,
        'longitude': 108.202301,
        'location_accuracy': 12.0,
      }).coordinatesText!;
      final bracket = text.substring(text.indexOf('('));
      expect(bracket, '(± 12m)');
      // A plain space anywhere in it is a place to end a line, which is how "(±" was
      // left at the end of one line and "12m)" began the next.
      expect(bracket.contains(' '), isFalse);
      // The bracket as a whole still comes after a plain space, so a line can end
      // before it and the accuracy goes to the next line in one piece.
      expect(text.contains(' (±'), isTrue);
    });

    test('coordinates with no accuracy say only the coordinates', () {
      expect(
        _check({'latitude': 16.054299, 'longitude': 108.202076}).coordinatesText,
        '16.05430, 108.20208',
      );
    });

    test('no coordinates says "Chưa có vị trí", even from a phone', () {
      final check = _check({'source': 'mobile'});
      expect(check.coordinatesText, isNull);
      expect(check.positionText, 'Chưa có vị trí');
      expect(
        _check({'source': 'station'}).positionText,
        'Chưa có vị trí',
      );
    });

    // A check HR typed in was made nowhere: no machine, no fix. The page prints no
    // place for it, and a line with no value is left out (decision D35).
    group('the line printed under the machine', () {
      test('a manual check with no place has none', () {
        expect(_check({'source': 'manual'}).placeLine, isNull);
      });

      test('a manual check that does carry coordinates prints them', () {
        final check = _check({
          'source': 'manual',
          'latitude': 16.0,
          'longitude': 108.0,
        });
        expect(check.placeLine, '16.00000, 108.00000');
      });

      test('every other check with no place says so', () {
        expect(_check({'source': 'station'}).placeLine, 'Chưa có vị trí');
        expect(_check({'source': 'mobile'}).placeLine, 'Chưa có vị trí');
      });

      test('a place is the line, whoever made the check', () {
        expect(
          _check({'source': 'station', 'device_location': 'Tầng 1, sảnh chính'})
              .placeLine,
          'Tầng 1, sảnh chính',
        );
        expect(
          _check({'source': 'mobile', 'latitude': 1.0, 'longitude': 2.0})
              .placeLine,
          '1.00000, 2.00000',
        );
      });
    });

    test('half a pair is not a position', () {
      expect(_check({'latitude': 16.0}).positionText, 'Chưa có vị trí');
      expect(_check({'longitude': 108.0}).positionText, 'Chưa có vị trí');
    });

    test('an accuracy with no coordinates is not shown on its own', () {
      expect(_check({'location_accuracy': 12.0}).positionText, 'Chưa có vị trí');
    });

    // A kiosk takes no GPS fix; the place it is in is the web page's second line
    // under its name (`device_location`), and the boards' "Chưa có vị trí" is for a
    // kiosk nobody placed (decision D29).
    group('a kiosk', () {
      test('says where it stands', () {
        final check = _check({
          'source': 'station',
          'device_location': 'Tầng 1, sảnh chính',
        });
        expect(check.placeText, 'Tầng 1, sảnh chính');
        expect(check.hasPlace, isTrue);
        expect(check.positionText, 'Tầng 1, sảnh chính');
      });

      test('with no placement, or one of blank spaces, has no position', () {
        for (final stands in [null, '', '   ']) {
          final check = _check({
            'source': 'station',
            'device_location': stands,
          });
          expect(check.hasPlace, isFalse, reason: 'placement $stands');
          expect(check.positionText, 'Chưa có vị trí');
        }
      });

      test('keeps the placement to itself: a phone has no use for one', () {
        final check = _check({
          'source': 'mobile',
          'device_location': 'Tầng 1, sảnh chính',
        });
        expect(check.positionText, 'Chưa có vị trí');
        expect(check.hasPlace, isFalse);
        // What a phone says is its own fix.
        final fixed = _check({
          'source': 'mobile',
          'device_location': 'Tầng 1, sảnh chính',
          'latitude': 16.0,
          'longitude': 108.0,
        });
        expect(fixed.positionText, '16.00000, 108.00000');
      });

      test('a placement outranks coordinates a kiosk should not have', () {
        final check = _check({
          'source': 'station',
          'device_location': 'Tầng 1, sảnh chính',
          'latitude': 16.0,
          'longitude': 108.0,
        });
        expect(check.positionText, 'Tầng 1, sảnh chính');
      });
    });

    test('only an explicit true is flagged as a mocked position', () {
      expect(_check({'location_mocked': true}).hasMockedPosition, isTrue);
      expect(_check({'location_mocked': false}).hasMockedPosition, isFalse);
      expect(_check({}).hasMockedPosition, isFalse);
    });

    test('the machine and the position are never one line joined by a dot', () {
      for (final source in ['station', 'mobile', 'manual']) {
        final check = _check({
          'source': source,
          'latitude': 16.0,
          'longitude': 108.0,
          'location_accuracy': 10.0,
        });
        expect(check.machineName, isNot(contains('·')));
        expect(check.positionText, isNot(contains('·')));
      }
    });
  });

  group('the address that opens the map (decision D147)', () {
    test('Google Maps\' search at the point, to the six places the server keeps', () {
      final check = _check({'latitude': 16.054512, 'longitude': 108.202301});
      expect(
        check.mapUrl.toString(),
        'https://www.google.com/maps/search/?api=1&query=16.054512,108.202301',
      );
      expect(check.mapUrl!.queryParameters, {
        'api': '1',
        'query': '16.054512,108.202301',
      });
    });

    test('latitude first, and the signs kept', () {
      expect(
        _check({'latitude': -33.8688, 'longitude': 151.2093}).mapUrl.toString(),
        'https://www.google.com/maps/search/?api=1&query=-33.868800,151.209300',
      );
      expect(
        _check({'latitude': 40.7128, 'longitude': -74.006}).mapUrl!.queryParameters['query'],
        '40.712800,-74.006000',
      );
    });

    test('NUMERIC as a string reads the same, and a value near zero is no "1e-7"', () {
      expect(
        _check({'latitude': '16.054512', 'longitude': '108.202301'}).mapUrl!.queryParameters['query'],
        '16.054512,108.202301',
      );
      final nearZero = _check({'latitude': 0.0000001, 'longitude': 108.0}).mapUrl!;
      expect(nearZero.queryParameters['query'], '0.000000,108.000000');
      expect(nearZero.toString(), isNot(contains('e-')));
    });

    test('none for a check with no coordinates, or with only one of the two', () {
      expect(_check({}).mapUrl, isNull);
      expect(_check({'source': 'manual'}).mapUrl, isNull);
      expect(_check({'latitude': 16.0}).mapUrl, isNull);
      expect(_check({'longitude': 108.0}).mapUrl, isNull);
    });
  });

  group('who entered a check', () {
    test('only a check HR typed in says so, on a line of its own', () {
      final typed = _check({
        'source': 'manual',
        'created_by_name': 'Nguyễn Thị Như Ý',
      });
      expect(typed.authorLine, 'Nhập bởi Nguyễn Thị Như Ý');
    });

    test('a check of a machine or of a phone never does, whoever the server names', () {
      // The server sends `created_by_name` for any check that has a `created_by`; a
      // kiosk or a phone has no one who typed it in.
      for (final source in ['station', 'mobile']) {
        final check = _check({
          'source': source,
          'created_by_name': 'Nguyễn Thị Như Ý',
        });
        expect(check.authorLine, isNull, reason: source);
      }
    });

    test('a typed-in check with no name has no line', () {
      expect(_check({'source': 'manual'}).authorLine, isNull);
      expect(
        _check({'source': 'manual', 'created_by_name': '  '}).authorLine,
        isNull,
      );
    });
  });

  group('the time of a check', () {
    final day = DateTime(2026, 11, 19);

    test('short for a phone, with seconds for a tablet', () {
      final check = _check({'logged_at': '2026-11-19T08:06:07'});
      expect(check.timeShort, '08:06');
      expect(check.timeWithSeconds, '08:06:07');
      expect(check.isNextDay(day), isFalse);
    });

    test('a check after midnight belongs to the day before: a flag, no words', () {
      final check = _check({'logged_at': '2026-11-20T01:15:30'});
      // The page draws the small "+1" from the flag; the time carries no words.
      expect(check.timeShort, '01:15');
      expect(check.timeWithSeconds, '01:15:30');
      expect(check.isNextDay(day), isTrue);
      expect(check.isNextDay(DateTime(2026, 11, 20)), isFalse);
    });
  });
}
