import 'package:flutter/material.dart';

import '../api/api.dart';
import '../config/app_config.dart';
import '../login_page/login_page.dart';
import '../widgets/widgets.dart';
import 'home_page.dart';
import 'server_config_page.dart';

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
///
/// The reader is therefore an installer, not an employee, and the page says so:
/// it is reachable from the sign-in screen with no session at all, so nothing
/// about the surrounding chrome tells them what they are looking at.
class StationSetupPage extends StatefulWidget {
  const StationSetupPage({super.key});

  @override
  State<StationSetupPage> createState() => _StationSetupPageState();
}

class _StationSetupPageState extends State<StationSetupPage> {
  final _keyController = TextEditingController();
  final _codeController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Seeded from the singleton rather than handed in as an initial value: a
    // re-visit on a live kiosk has to show the credentials the unit is already
    // running on, and `Api.bootstrap()` awaited `StationConfig.restore()` before
    // the first frame, so this synchronous read is safe.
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
      setState(() => _error = 'Cần cả khoá dùng chung và mã thiết bị');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    // Try the credentials against the server before this unit is allowed to
    // become a kiosk.
    //
    // Saving whatever was typed and going straight to the camera is how a
    // tablet spent a quarter of an hour looking like a working terminal while
    // answering 401 to every face put in front of it: nothing about a wrong
    // shared key is visible until somebody stands there, and by then the error
    // lands on the person checking in rather than on whoever configured it.
    //
    // Written first because the probe reads its headers from the singleton;
    // rolled back below if the server refuses, so a failed attempt cannot leave
    // the unit half-provisioned with credentials that do not work.
    final previousKey = StationConfig.instance.stationKey;
    final previousCode = StationConfig.instance.deviceCode;
    await StationConfig.instance.save(stationKey: key, deviceCode: code);

    final problem = await Api.attendance.stationCredentialProblem();
    if (problem != null) {
      if (previousKey != null && previousCode != null) {
        await StationConfig.instance.save(
          stationKey: previousKey,
          deviceCode: previousCode,
        );
      } else {
        await StationConfig.instance.clear();
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = problem;
      });
      return;
    }

    // The write is a SharedPreferences round trip, so the back arrow is reachable
    // in the gap.
    if (!mounted) return;
    setState(() => _saving = false);
    // pushReplacement, not push: the kiosk screen must not inherit a back route
    // out of kiosk mode.
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const MyHomePage(title: 'Máy chấm công'),
      ),
    );
  }

  Future<void> _disable() async {
    await StationConfig.instance.clear();
    if (!mounted) return;
    // Back to the login screen, and clear the stack behind it: this unit has
    // just stopped being a kiosk, so the route it came from is the kiosk screen
    // it can no longer be. Popping instead left the installer looking at a
    // "not configured yet" prompt with no way to sign in short of restarting
    // the app.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoint.isTablet(context);

    return AzPage(
      title: 'Chế độ máy chấm công',
      subtitle: 'Đăng ký thiết bị',
      // The form is typed on, with a long secret, so it has to survive the soft
      // keyboard covering the lower half.
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.lg),
          _intro(isTablet),
          AzSection(
            title: 'Thông tin cấp phát',
            children: [
              AzField(
                controller: _keyController,
                label: 'Khoá dùng chung',
                helper: 'Giá trị STATION_SHARED_KEY trên server',
                // AzField owns the show/hide toggle in its own State, which is
                // what rebuilds the field -- the eye and the `obscureText` it
                // drives stay in one rebuild scope.
                obscure: true,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpace.xl),
              AzField(
                controller: _codeController,
                label: 'Mã thiết bị',
                helper: 'Ví dụ: STATION-LOBBY-01',
                // Behaviour, not decoration: device codes are uppercase and must
                // match a `devices` row exactly, and nothing else on this screen
                // pushes the operator towards uppercase.
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
              ),
              // One message about both fields, so it sits under the pair rather
              // than inside either field's errorText.
              if (_error != null) ...[
                const SizedBox(height: AppSpace.lg),
                AzBanner(message: _error!),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.xxl),
          AzButton(
            label: 'Bật chế độ máy chấm công',
            icon: Icons.point_of_sale,
            busy: _saving,
            onPressed: _save,
          ),
          // A kiosk never sees the sign-in screen, and that is the only other
          // place the server address can be changed from -- so without this a
          // unit provisioned against the wrong host has no way back except
          // wiping its credentials to reach the login screen. That is a
          // destructive workaround for a settings change, and it is the
          // installation MOST likely to need it: whoever mounts a terminal on a
          // wall is the person typing an address they were given on paper.
          const SizedBox(height: AppSpace.xxl),
          Text(
            'Máy chấm công không có màn hình đăng nhập. '
            'Địa chỉ hiện tại: ${AppConfig.serverUrl}',
            textAlign: TextAlign.center,
            style: AppText.scaled(AppText.meta, isTablet),
          ),
          const SizedBox(height: AppSpace.sm),
          Center(
            child: AzLink(
              label: 'Cấu hình máy chủ',
              icon: Icons.dns_outlined,
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const ServerConfigPage(),
                  ),
                );
                // The line above names the address, and the screen just left is
                // where it changes.
                if (mounted) setState(() {});
              },
            ),
          ),
          // Read fresh on every build: StationConfig is a plain singleton with no
          // Listenable, so hoisting this out of build() would freeze the button
          // in whichever state the unit had when the page first drew.
          if (StationConfig.instance.kioskMode) ...[
            const SizedBox(height: AppSpace.xxl),
            Text(
              'Xoá khoá và mã thiết bị khỏi máy này.',
              textAlign: TextAlign.center,
              style: AppText.scaled(AppText.meta, isTablet),
            ),
            const SizedBox(height: AppSpace.sm),
            Center(
              child: AzButton.danger(
                label: 'Tắt chế độ máy chấm công',
                icon: Icons.logout,
                expand: false,
                onPressed: _disable,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The only place anyone is told what this screen is for. Both paragraphs are
  /// load-bearing: the first names where the two values come from, the second
  /// says who is meant to be holding the device.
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
                Icons.point_of_sale_outlined,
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
                    'Máy chấm công không đăng nhập bằng tài khoản. Nhập khoá dùng chung '
                    'của server và mã thiết bị đã được đăng ký trong mục Thiết bị.',
                    style: AppText.scaled(
                      AppText.body.copyWith(color: AppColors.inkMuted),
                      isTablet,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Dành cho người lắp đặt, không phải cho nhân viên chấm công. '
                    'Hai giá trị dưới đây chỉ được lưu trên máy này.',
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
