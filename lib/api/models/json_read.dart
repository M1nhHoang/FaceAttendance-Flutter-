/// Small readers used by every model in this layer.
///
/// They exist because JSON is looser than the schema it came from. `match_score`
/// is NUMERIC in PostgreSQL and reaches Dart as either `0.72` or `1` depending on
/// the value, so `json['match_score'] as double` throws on exactly the confident
/// matches; `check_count` is an integer that a `?limit=` echo can render as a
/// string. Reading through one place makes those differences a non-event instead
/// of a crash in a screen that only looked at the happy value.
library;

int asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? asIntOrNull(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? asDoubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final text = value.toLowerCase();
    if (text == 'true' || text == '1' || text == 'yes') return true;
    if (text == 'false' || text == '0' || text == 'no') return false;
  }
  return fallback;
}

String? asStringOrNull(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

String asString(Object? value, {String fallback = ''}) =>
    asStringOrNull(value) ?? fallback;

/// A JSON list, or empty. Never null, so callers do not each write the guard.
List<Map<String, dynamic>> asObjectList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
}

List<int> asIntList(Object? value) {
  if (value is! List) return const [];
  return value.map((e) => asIntOrNull(e)).whereType<int>().toList();
}

Map<String, dynamic> asObject(Object? value) {
  if (value is Map) return value.cast<String, dynamic>();
  return const {};
}
