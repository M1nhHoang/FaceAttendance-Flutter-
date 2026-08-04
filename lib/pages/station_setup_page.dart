import 'package:flutter/material.dart';

import '../api/api.dart';
import 'home_page.dart';

/// Provision this installation as a kiosk.
///
/// Kiosk mode is a device-local setting now, not a login. v1 entered it by typing
/// the username `station`, and there is no station account any more: a kiosk is a
/// `devices` row, and the check it submits is authenticated by the shared station
/// key plus the device code naming that row.
///
/// Both values are provisioned per unit and belong to the installation rather
/// than to a person, which is why they are entered here once and stored on the
/// device.
class StationSetupPage extends StatefulWidget {
  const StationSetupPage({super.key});

  @override
  State<StationSetupPage> createState() => _StationSetupPageState();
}

class _StationSetupPageState extends State<StationSetupPage> {
  final _keyController = TextEditingController();
  final _codeController = TextEditingController();
  bool _showKey = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _keyController.text = StationConfig.instance.stationKey ?? '';
    _codeController.text = StationConfig.instance.deviceCode ?? '';
  }

  @override
  void dispose() {
    _keyController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _keyController.text.trim();
    final code = _codeController.text.trim();
    if (key.isEmpty || code.isEmpty) {
      setState(() => _error = 'Cần cả station key và device code');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    await StationConfig.instance.save(stationKey: key, deviceCode: code);

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const MyHomePage(title: 'Kiosk')),
    );
  }

  Future<void> _disable() async {
    await StationConfig.instance.clear();
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chế độ máy chấm công'),
        backgroundColor: Colors.purple.shade100,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Máy chấm công không đăng nhập bằng tài khoản. Nhập khoá dùng chung '
            'của server và mã thiết bị đã được đăng ký trong mục Thiết bị.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _keyController,
            obscureText: !_showKey,
            decoration: InputDecoration(
              labelText: 'Station key',
              helperText: 'Giá trị STATION_SHARED_KEY trên server',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Device code',
              helperText: 'Ví dụ: STATION-LOBBY-01',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.point_of_sale),
            label: const Text('Bật chế độ máy chấm công'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.purple.shade400,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          if (StationConfig.instance.kioskMode) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _disable,
              icon: const Icon(Icons.logout, color: Colors.red),
              label: const Text(
                'Tắt chế độ máy chấm công',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
