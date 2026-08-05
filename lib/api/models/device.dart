import '../local_time.dart';
import 'enums.dart';
import 'json_read.dart';

/// A registered kiosk.
///
/// A station is a device, not an employee. v1 kept a `station` login among the
/// staff, so every query over people had to filter it back out and the kiosk was
/// entered by typing the username `station`. Here the unit is a row with its own
/// [isActive] switch, and the database rejects a station check that names no
/// device at all.
class Device {
  final int id;
  final String deviceCode;
  final DeviceKind kind;
  final String? label;
  final String? location;

  /// Per-unit control the shared kiosk secret cannot give: a retired or
  /// compromised kiosk is refused here without rotating the secret and
  /// restarting every other one.
  final bool isActive;

  /// Last accepted request from this unit. Every station check touches it.
  final DateTime? lastSeenAt;

  const Device({
    required this.id,
    required this.deviceCode,
    required this.kind,
    required this.isActive,
    this.label,
    this.location,
    this.lastSeenAt,
  });

  factory Device.fromJson(Map<String, dynamic> json) => Device(
        id: asInt(json['id']),
        deviceCode: asString(json['device_code']),
        kind: DeviceKind.parse(json['kind']),
        label: asStringOrNull(json['label']),
        location: asStringOrNull(json['location']),
        isActive: asBool(json['is_active'], fallback: true),
        lastSeenAt: LocalTime.parse(json['last_seen_at']),
      );

  String get displayName => label ?? deviceCode;

  bool get hasEverReported => lastSeenAt != null;
}

/// `GET /devices/health` -- which kiosks have gone quiet.
///
/// Worth watching now that a day with a single check counts as a violation: an
/// unnoticed outage at the door people leave by looks exactly like everybody
/// forgetting to check out.
class DeviceHealth {
  final int thresholdMinutes;
  final List<Device> silent;

  const DeviceHealth({required this.thresholdMinutes, required this.silent});

  factory DeviceHealth.fromJson(Map<String, dynamic> json) => DeviceHealth(
        thresholdMinutes: asInt(json['threshold_minutes']),
        silent: asObjectList(json['silent']).map(Device.fromJson).toList(),
      );

  bool get allReporting => silent.isEmpty;
}
