import '../api_client.dart';
import '../models/json_read.dart';

/// `/app` -- what the server asks of the app itself.
class AppEndpoints {
  const AppEndpoints(this._client);

  final ApiClient _client;

  /// The oldest version the server still takes checks from ("1.0.6"), or null
  /// when it sets no minimum. Asked without a session: the app asks at start,
  /// before anybody has signed in, and a kiosk never does.
  Future<String?> minVersion() async {
    final envelope = await _client.get('/app/version');
    return asStringOrNull(envelope.object['min_version']);
  }
}
