import 'package:shared_preferences/shared_preferences.dart';

/// Kiosk credentials, held on the device.
///
/// A kiosk is no longer a login. v1 entered station mode by comparing the typed
/// username to `"station"` and then sent a hardcoded `user_id="BaoLan"` with no
/// key at all; there is no station account any more, so the mode cannot be
/// reached by signing in as anything.
///
/// `POST /checks/station` now needs two headers:
///   * `X-Station-Key` -- the shared secret, which authenticates "a kiosk";
///   * `X-Device-Code` -- which kiosk, naming a registered and enabled `devices`
///     row. The database rejects a station check that carries no device.
///
/// Both are provisioned per unit and belong to the installation, not to a person,
/// which is why they live here and not in [Session]. Enabling [kioskMode] is what
/// makes this build start at the station screen.
class StationConfig {
  StationConfig._();

  static final StationConfig instance = StationConfig._();

  static const _keyStationKey = 'fa_station_key';
  static const _keyDeviceCode = 'fa_station_device_code';
  static const _keyKioskMode = 'fa_kiosk_mode';

  String? _stationKey;
  String? _deviceCode;
  bool _kioskMode = false;

  String? get stationKey => _stationKey;
  String? get deviceCode => _deviceCode;

  /// This installation runs as a kiosk rather than as somebody's phone.
  bool get kioskMode => _kioskMode;

  /// Whether a station check can even be attempted. Without both values the
  /// server answers 401 or 403, so it is better to say so on this screen.
  bool get isProvisioned =>
      (_stationKey?.isNotEmpty ?? false) && (_deviceCode?.isNotEmpty ?? false);

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _stationKey = prefs.getString(_keyStationKey);
    _deviceCode = prefs.getString(_keyDeviceCode);
    _kioskMode = prefs.getBool(_keyKioskMode) ?? false;
  }

  Future<void> save({
    required String stationKey,
    required String deviceCode,
    bool kioskMode = true,
  }) async {
    _stationKey = stationKey.trim();
    _deviceCode = deviceCode.trim();
    _kioskMode = kioskMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStationKey, _stationKey!);
    await prefs.setString(_keyDeviceCode, _deviceCode!);
    await prefs.setBool(_keyKioskMode, kioskMode);
  }

  Future<void> setKioskMode(bool enabled) async {
    _kioskMode = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKioskMode, enabled);
  }

  Future<void> clear() async {
    _stationKey = null;
    _deviceCode = null;
    _kioskMode = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyStationKey);
    await prefs.remove(_keyDeviceCode);
    await prefs.remove(_keyKioskMode);
  }

  /// The two headers `require_station` checks. Empty when not provisioned, so the
  /// request fails at the server with a message rather than silently succeeding
  /// as some other unit.
  Map<String, String> get headers => isProvisioned
      ? {'X-Station-Key': _stationKey!, 'X-Device-Code': _deviceCode!}
      : const {};
}
