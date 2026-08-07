import '../api_client.dart';
import '../models/device.dart';
import '../models/enums.dart';

/// `/devices` -- the kiosk registry. HR or admin throughout.
class DeviceEndpoints {
  const DeviceEndpoints(this._client);

  final ApiClient _client;

  Future<List<Device>> list() async =>
      (await _client.get('/devices')).list.map(Device.fromJson).toList();

  /// Register a unit.
  ///
  /// [deviceCode] is what the kiosk then sends as `X-Device-Code`; give the same
  /// value to that installation's [StationConfig]. Registering an existing code is
  /// a 409 -- use [update] to change one.
  Future<Device> create({
    required String deviceCode,
    DeviceKind kind = DeviceKind.station,
    String? label,
    String? location,
  }) async {
    final envelope = await _client.post(
      '/devices',
      body: {
        'device_code': deviceCode.trim(),
        'kind': kind.wire,
        if (label != null && label.isNotEmpty) 'label': label,
        if (location != null && location.isNotEmpty) 'location': location,
      },
    );
    return Device.fromJson(envelope.object);
  }

  /// Enable or disable one unit, or relabel it.
  ///
  /// Disabling is the per-unit control the shared station secret cannot give: a
  /// retired or compromised kiosk stops being accepted here, without rotating the
  /// secret and restarting every other one.
  Future<Device> update(
    int deviceId, {
    bool? isActive,
    String? label,
    String? location,
  }) async {
    final envelope = await _client.patch(
      '/devices/$deviceId',
      body: {
        if (isActive != null) 'is_active': isActive,
        if (label != null) 'label': label,
        if (location != null) 'location': location,
      },
    );
    return Device.fromJson(envelope.object);
  }

  /// Which kiosks have gone quiet for longer than [minutes].
  ///
  /// Worth a place on the HR dashboard now that a day with a single check counts
  /// as a violation: an unnoticed outage at the door people leave by looks exactly
  /// like everybody forgetting to check out.
  Future<DeviceHealth> health({int minutes = 30}) async {
    final envelope = await _client.get(
      '/devices/health',
      query: {'minutes': minutes},
    );
    return DeviceHealth.fromJson(envelope.object);
  }
}
