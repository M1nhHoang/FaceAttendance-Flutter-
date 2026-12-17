import '../../api/api.dart';
import 'day_facts.dart';

/// What a check says about where it was made, in the words of the day panel.
///
/// The machine and the position are two lines and never one joined by a dot
/// (3.2.4). The position reads the way the web page's timeline does: for a kiosk,
/// where it stands (`device_location`); for a phone, the coordinates to five places
/// (`gpsOf` in `app.js`) then the accuracy in whole metres in brackets, and labels
/// for what the check may say about itself ([tags]). A check with neither says
/// "Chưa có vị trí", as the boards do (decisions D7 and D29).
extension CheckText on TimeCheck {
  /// The first line: which machine took the check.
  ///
  /// A kiosk is named as its owner named it, "Máy chấm công tầng 3", the web
  /// page's `device_label`, and plainly "Máy chấm công" when it has no label. A
  /// phone is "Điện thoại"; a check HR typed in keeps the name the app already
  /// gave it, "Nhân sự nhập".
  String get machineName => switch (source) {
    CheckSource.station => deviceLabel ?? source.label,
    CheckSource.mobile => 'Điện thoại',
    CheckSource.manual => source.label,
  };

  /// "16.05428, 108.20188 (± 12m)", or null when the check has no coordinates.
  /// The accuracy is left off when the build that sent the check did not report
  /// one.
  ///
  /// The space inside the brackets is a no-break space, so that "(± 12m)" is one
  /// piece of text. On a 360 dp phone at a text size of 1.3 the line is full at that
  /// point, and a plain space let it end in "(±" and start the next line with
  /// "12m)" (seen on the S1 pictures).
  String? get coordinatesText {
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null) return null;
    final accuracy = locationAccuracy;
    final fix = '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
    return accuracy == null ? fix : '$fix (±$_noBreakSpace${accuracy.round()}m)';
  }

  /// U+00A0, which a line break cannot fall on.
  static const String _noBreakSpace = ' ';

  /// The address that opens Google Maps at the check's coordinates, or null when the
  /// check has none: Google's documented form for a point,
  /// `https://www.google.com/maps/search/?api=1&query=<lat>,<lng>`, which the Maps app
  /// answers when the phone has it and the browser when it does not (decision D147).
  /// Six decimal places, the precision the server stores (`NUMERIC(9, 6)`), so the
  /// address is the recorded point and not the five places [coordinatesText] prints.
  /// `toStringAsFixed`, because `toString` writes a value near zero as "1e-7".
  Uri? get mapUrl {
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null) return null;
    return Uri.parse(
      'https://www.google.com/maps/search/?api=1'
      '&query=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
    );
  }

  /// Where the check was made, when that is known: for a kiosk, where it stands
  /// ("Tầng 1, sảnh chính"), the line the web page prints under the machine's name
  /// (`device_location` in its timeline); for a phone, the coordinates. A kiosk
  /// takes no GPS fix, so for it the placement is the only position there is.
  String? get placeText {
    if (source == CheckSource.station) {
      final stands = deviceLocation?.trim();
      if (stands != null && stands.isNotEmpty) return stands;
    }
    return coordinatesText;
  }

  /// Whether [placeText] has anything to say.
  bool get hasPlace => placeText != null;

  /// The second line: [placeText], or "Chưa có vị trí".
  String get positionText => placeText ?? 'Chưa có vị trí';

  /// The second line as it is printed under the machine's name, or null when there
  /// is none. A check HR typed in was made nowhere, with no machine and no fix, and
  /// the web page prints no place for it; a line that has no value is left out
  /// (3.2.1), and "Chưa có vị trí" in amber would say something is missing where
  /// nothing could be (decision D35). Every other check without a place keeps it.
  String? get placeLine =>
      placeText ?? (source == CheckSource.manual ? null : positionText);

  /// The phone reported the fix as coming from a mock provider. Only an explicit
  /// true counts: a null is an older build.
  bool get hasMockedPosition => locationMocked == true;

  /// The server measured the check as made outside the group's office. Only an
  /// explicit true counts: false is inside, null is not judged.
  bool get isOutside => outside == true;

  /// A phone check sent without a position, in a group with an office. Only an
  /// explicit true counts: false has a position, null is not judged.
  bool get isNoLocation => noLocation == true;

  /// The labels beside the check's place, the web page's chips, in the order
  /// they are drawn: where it was made (red: "Ngoài phạm vi", "Không có vị
  /// trí"), then what may have been faked (yellow: "Ứng dụng không hợp lệ",
  /// "Thiết bị không hợp lệ", "Vị trí giả"), then what is only worth knowing
  /// (grey: "Máy bảo mật thấp", "Thiếu mã xác thực"). Everybody who can see the
  /// check sees them, the employee included (the user's decision, 2026-12-16).
  List<DayChip> get tags => [
    if (isOutside) const DayChip('Ngoài phạm vi', DayChipTone.bad),
    if (isNoLocation) const DayChip('Không có vị trí', DayChipTone.bad),
    if (integrity == 'app_not_genuine')
      const DayChip('Ứng dụng không hợp lệ', DayChipTone.warn),
    if (integrity == 'device_failed')
      const DayChip('Thiết bị không hợp lệ', DayChipTone.warn),
    if (hasMockedPosition) const DayChip('Vị trí giả', DayChipTone.warn),
    if (integrity == 'device_basic')
      const DayChip('Máy bảo mật thấp', DayChipTone.neutral),
    if (integrity == 'missing')
      const DayChip('Thiếu mã xác thực', DayChipTone.neutral),
  ];

  /// "Cách văn phòng 1.2 km", under the coordinates of a check made outside the
  /// office, as the web page prints it; null for every other check.
  String? get distanceLine {
    final metres = distanceM;
    if (!isOutside || metres == null) return null;
    return 'Cách văn phòng ${distanceText(metres)}';
  }

  /// What was written about the check, on a line of its own, or null when nothing
  /// was. Only HR and admin are sent it, so an employee's own day never has one.
  String? get noteLine {
    final text = note?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  /// "Nhập bởi Nguyễn Thị Như Ý", on the line after the note, for a check HR typed
  /// in; null for any other and when the server did not say who. The web page's
  /// own words and its own order (the note, then the author), and the two are lines
  /// of their own, never joined by a dot (3.2.4).
  String? get authorLine {
    if (source != CheckSource.manual) return null;
    final who = createdByName?.trim();
    return who == null || who.isEmpty ? null : 'Nhập bởi $who';
  }

  /// "08:06:00", for the detail panel of a tablet. Whether the check was made on the
  /// calendar day after [workDate] is [isNextDay]: the time carries no words for it.
  String get timeWithSeconds {
    final h = loggedAt.hour.toString().padLeft(2, '0');
    final m = loggedAt.minute.toString().padLeft(2, '0');
    final s = loggedAt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  /// "08:06", for the rows on a phone.
  String get timeShort =>
      '${loggedAt.hour.toString().padLeft(2, '0')}:'
      '${loggedAt.minute.toString().padLeft(2, '0')}';

  /// The check was made on the calendar day after [workDate]: overtime past midnight
  /// belongs to the day it started, and the page marks it with the small "+1" of
  /// [AzClock] after the time.
  bool isNextDay(DateTime workDate) =>
      dateOnly(loggedAt).isAfter(dateOnly(workDate));
}

/// 850 -> "850 m", 1234 -> "1.2 km", 2980 -> "3 km", 12345 -> "12 km": the web
/// page's `distanceText`, one decimal under ten kilometres and none above, and no
/// ".0".
String distanceText(int metres) {
  if (metres < 1000) return '$metres m';
  final km = metres / 1000;
  final shown = km < 10 ? (km * 10).round() / 10 : km.roundToDouble();
  final text = shown == shown.roundToDouble()
      ? '${shown.round()}'
      : shown.toStringAsFixed(1);
  return '$text km';
}
