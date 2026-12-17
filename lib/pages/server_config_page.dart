import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../config/server_config.dart';
import '../widgets/widgets.dart';

/// Point this installation at a server.
///
/// The address is a build-time constant by default, which is right for a build
/// made for one site and wrong for an APK handed to several. This screen is the
/// override: the value is stored on the device and every request follows it from
/// the moment it is saved.
///
/// Reachable from the sign-in screen on purpose. An app aimed at the wrong host
/// cannot sign in, so a setting reachable only from inside the app would be
/// locked behind the failure it exists to fix.
///
/// The reader is an installer. Nothing here belongs to an employee, and the
/// wording says so.
class ServerConfigPage extends StatefulWidget {
  const ServerConfigPage({super.key});

  @override
  State<ServerConfigPage> createState() => _ServerConfigPageState();
}

/// What answered at the address, which is not the same question as whether
/// anything answered at all.
enum _ProbeResult { compatible, wrongVersion, unrecognised, unreachable }

class _ServerConfigPageState extends State<ServerConfigPage> {
  final _hostController = TextEditingController();
  final _portController = TextEditingController();

  bool _saving = false;
  bool _testing = false;
  String? _error;

  _ProbeResult? _probe;
  String? _probeDetail;

  @override
  void initState() {
    super.initState();
    // Seeded from the address in force, not from the default: an operator
    // re-opening this screen has to see where the app is actually pointed.
    // `Api.bootstrap()` awaited `ServerConfig.restore()` before the first frame,
    // so this synchronous read is safe.
    final parts = ServerConfig.split(AppConfig.serverUrl);
    _hostController.text = parts.host;
    _portController.text = parts.port;
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  /// The address the two fields currently describe. Not what the app is using --
  /// that only changes on save.
  /// What the two fields address. The company's own server, typed as its old IP
  /// or with another port, comes out as its HTTPS address
  /// (`ServerConfig.canonical`), and that is what is tested and saved.
  String get _typedUrl => ServerConfig.canonical(
    ServerConfig.compose(host: _hostController.text, port: _portController.text),
  );

  /// Returns the message to show, or null when the fields are usable.
  String? _validate() {
    final host = _hostController.text.trim();
    final port = _portController.text.trim();
    if (host.isEmpty) return 'Chưa nhập địa chỉ máy chủ';
    if (port.isEmpty) return 'Chưa nhập cổng';
    final number = int.tryParse(port);
    if (number == null) return 'Cổng phải là một số';
    if (number < 1 || number > 65535) {
      return 'Cổng phải nằm trong khoảng 1–65535';
    }
    // Uri is the thing that will actually have to parse this on every request, so
    // it is the thing that decides whether the address is usable.
    final uri = Uri.tryParse(_typedUrl);
    if (uri == null || uri.host.isEmpty) return 'Địa chỉ máy chủ không hợp lệ';
    return null;
  }

  /// Ask the address what it is.
  ///
  /// `GET /` is a liveness route on both server generations and needs no
  /// credentials, so it can be called from a screen with no session. The two
  /// generations answer differently, and telling them apart here is the point:
  /// this client speaks only the v2 contract, and a v1 server accepts the
  /// connection and then 404s every route the app uses. Without this the operator
  /// would find that out as "sai tài khoản hoặc mật khẩu" on the login screen.
  Future<void> _test() async {
    final problem = _validate();
    if (problem != null) {
      setState(() {
        _error = problem;
        _probe = null;
      });
      return;
    }

    setState(() {
      _testing = true;
      _error = null;
      _probe = null;
      _probeDetail = null;
    });

    final url = _typedUrl;
    _ProbeResult result;
    String? detail;

    try {
      final response = await http
          .get(Uri.parse('$url/'))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        result = _ProbeResult.unrecognised;
        detail = 'Máy chủ trả về mã ${response.statusCode}.';
      } else {
        // Decoded from bodyBytes, like ApiClient: response.body follows the
        // charset header and falls back to latin-1.
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final body = decoded is Map<String, dynamic> ? decoded : null;

        if (body == null) {
          result = _ProbeResult.unrecognised;
          detail =
              'Địa chỉ có phản hồi nhưng không phải máy chủ FaceAttendance.';
        } else if (body['schema'] == 'v2') {
          result = _ProbeResult.compatible;
          detail = 'FaceAttendance schema v2 · API ${body['api'] ?? '/api/v1'}';
        } else if (body['version'] != null || body['api_base'] != null) {
          result = _ProbeResult.wrongVersion;
          detail =
              'Máy chủ này là bản cũ (v${body['version'] ?? '1'}). '
              'Ứng dụng chỉ làm việc được với schema v2.';
        } else {
          result = _ProbeResult.unrecognised;
          detail =
              'Địa chỉ có phản hồi nhưng không nhận ra là máy chủ FaceAttendance.';
        }
      }
    } catch (e) {
      result = _ProbeResult.unreachable;
      // The platform's own message is worth surfacing: "CLEARTEXT communication
      // not permitted" and "Connection refused" send the installer to entirely
      // different places, and collapsing both into "không kết nối được" hides
      // which one happened.
      detail = e.toString();
    }

    if (!mounted) return;
    setState(() {
      _testing = false;
      _probe = result;
      _probeDetail = detail;
    });
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    await ServerConfig.instance.save(_typedUrl);

    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Đã lưu máy chủ: $_typedUrl')));
    Navigator.of(context).pop();
  }

  Future<void> _reset() async {
    await ServerConfig.instance.reset();
    if (!mounted) return;
    final parts = ServerConfig.split(AppConfig.defaultServerUrl);
    setState(() {
      _hostController.text = parts.host;
      _portController.text = parts.port;
      _error = null;
      _probe = null;
      _probeDetail = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã khôi phục mặc định: ${AppConfig.defaultServerUrl}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzPage(
      title: 'Cấu hình máy chủ',
      subtitle: 'Địa chỉ hệ thống chấm công',
      // Two fields and a result panel, typed on with the soft keyboard up.
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.lg),
          _intro(isTablet),
          AzSection(
            title: 'Địa chỉ máy chủ',
            children: [
              AzField(
                controller: _hostController,
                label: 'Địa chỉ',
                helper: 'IP hoặc tên miền, ví dụ: chamcong.azvision.ai',
                hint: 'chamcong.azvision.ai',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                // Any edit invalidates a result that was measured against the old
                // address; leaving a green tick under a changed field would be a
                // lie about what was tested.
                onChanged: (_) => _clearProbe(),
              ),
              const SizedBox(height: AppSpace.xl),
              AzField(
                controller: _portController,
                label: 'Cổng',
                helper: 'Mặc định của hệ thống là 5000',
                hint: '5000',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                onChanged: (_) => _clearProbe(),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.lg),
                AzBanner(message: _error!),
              ],
              if (_probe != null) ...[
                const SizedBox(height: AppSpace.lg),
                AzBanner(message: _probeMessage, tone: _probeTone),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          AzButton.secondary(
            label: 'Kiểm tra kết nối',
            icon: Icons.wifi_tethering,
            busy: _testing,
            onPressed: _saving ? null : _test,
          ),
          const SizedBox(height: AppSpace.lg),
          AzButton(
            label: 'Lưu',
            icon: Icons.save_outlined,
            busy: _saving,
            onPressed: _testing ? null : _save,
          ),
          const SizedBox(height: AppSpace.xxl),
          Text(
            ServerConfig.instance.isOverridden
                ? 'Máy này đang dùng địa chỉ tự đặt. Mặc định của bản cài đặt là '
                      '${AppConfig.defaultServerUrl}.'
                : 'Máy này đang dùng địa chỉ mặc định của bản cài đặt: '
                      '${AppConfig.defaultServerUrl}.',
            textAlign: TextAlign.center,
            style: AppText.scaled(AppText.meta, isTablet),
          ),
          if (ServerConfig.instance.isOverridden) ...[
            const SizedBox(height: AppSpace.sm),
            Center(
              child: AzButton.danger(
                label: 'Khôi phục mặc định',
                icon: Icons.settings_backup_restore,
                expand: false,
                onPressed: _saving || _testing ? null : _reset,
              ),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
        ],
      ),
    );
  }

  void _clearProbe() {
    if (_probe == null && _error == null) return;
    setState(() {
      _probe = null;
      _probeDetail = null;
      _error = null;
    });
  }

  String get _probeMessage {
    final detail = _probeDetail;
    final head = switch (_probe!) {
      _ProbeResult.compatible => 'Kết nối được, máy chủ hợp lệ.',
      _ProbeResult.wrongVersion => 'Kết nối được, nhưng sai phiên bản.',
      _ProbeResult.unrecognised => 'Kết nối được, nhưng không nhận ra máy chủ.',
      _ProbeResult.unreachable => 'Không kết nối được tới máy chủ.',
    };
    return detail == null ? head : '$head\n$detail';
  }

  AzBannerTone get _probeTone => switch (_probe!) {
    _ProbeResult.compatible => AzBannerTone.info,
    _ProbeResult.wrongVersion => AzBannerTone.warning,
    _ProbeResult.unrecognised => AzBannerTone.warning,
    _ProbeResult.unreachable => AzBannerTone.danger,
  };

  /// The only place anyone is told what this screen is for, and who is meant to
  /// be holding the device while they use it.
  Widget _intro(bool isTablet) {
    return AzSection(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: const Icon(
                Icons.dns_outlined,
                size: 20,
                color: AppColors.info,
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Địa chỉ máy chủ mà ứng dụng này gửi mọi yêu cầu tới. '
                    'Chỉ đổi khi bạn được cấp một máy chủ riêng.',
                    style: AppText.scaled(
                      AppText.body.copyWith(color: AppColors.inkMuted),
                      isTablet,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Dành cho người lắp đặt, không phải cho nhân viên chấm công. '
                    'Địa chỉ này nhận mật khẩu ở lần đăng nhập kế tiếp, nên hãy '
                    'nhập đúng máy chủ của công ty. Giá trị chỉ lưu trên máy này.',
                    style: AppText.scaled(AppText.meta, isTablet),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
