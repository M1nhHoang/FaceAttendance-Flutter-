import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:package_info_plus/package_info_plus.dart';

/// The version this install is: the version name the stores show ("1.0.6").
///
/// It is read from the installed package once, at start ([load]), and from then
/// on it is what the app says it is everywhere: the `X-App-Version` header on
/// every request, the comparison with the server's minimum (`AppUpdate`), and
/// the line at the foot of the settings tab. Before 2026-12-10 that line printed
/// a constant "1.0.0" that no build had ever been.
abstract final class AppVersion {
  static String? _name;

  /// "1.0.6", or null when the platform could not say (or [load] has not run).
  static String? get name => _name;

  /// Reads the version name of the installed package. Never throws: a platform
  /// that cannot answer leaves [name] null, and the app then sends no version,
  /// which a server with a minimum treats as too old.
  static Future<void> load({
    Future<PackageInfo> Function() read = PackageInfo.fromPlatform,
  }) async {
    try {
      _name = versionName((await read()).version);
    } catch (_) {
      _name = null;
    }
  }

  @visibleForTesting
  static set name(String? value) => _name = value;

  /// [raw] without a build suffix ("1.0.6+22" is "1.0.6") and trimmed, or null
  /// when nothing is left. The stores' version name has no suffix; this only
  /// makes sure one never reaches the header.
  static String? versionName(String raw) {
    final name = raw.trim().split('+').first.trim();
    return name.isEmpty ? null : name;
  }
}

/// "1.0.6" as `[1, 0, 6]`, or null when it is not a version: every dotted part
/// must be a whole number. A build suffix ("+22") is ignored, as the server does.
List<int>? parseVersion(String? text) {
  if (text == null) return null;
  final name = AppVersion.versionName(text);
  if (name == null) return null;
  final parts = name.split('.');
  final numbers = <int>[];
  for (final part in parts) {
    // ASCII digits only: int.tryParse would also take "+1" or " 1".
    if (part.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(part)) return null;
    numbers.add(int.parse(part));
  }
  return numbers;
}

/// Compares two parsed versions part by part as numbers, a missing part
/// counting as 0: 1.0.10 is newer than 1.0.9 (which comparing the strings gets
/// wrong), and 1.1 is the same as 1.1.0. Negative when [a] is older.
int compareVersions(List<int> a, List<int> b) {
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  return 0;
}

/// Whether an app of version [installed] is older than the server's [minimum].
///
/// No minimum, or one that is not a version, asks nothing of anybody. An app
/// that cannot say its own version counts as older, as it does on the server:
/// it would be refused there anyway.
bool isBelowMinimum(String? installed, String? minimum) {
  final floor = parseVersion(minimum);
  if (floor == null) return false;
  final mine = parseVersion(installed);
  if (mine == null) return true;
  return compareVersions(mine, floor) < 0;
}
