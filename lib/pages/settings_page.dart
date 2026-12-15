import 'package:flutter/material.dart';

import '../api/api.dart';
import '../config/app_config.dart';
import '../config/app_version.dart';
import '../config/server_config.dart';
import '../login_page/login_page.dart';
import '../widgets/widgets.dart';
import 'config_time_page.dart';
import 'my_password_page.dart';
import 'profile_edit_page.dart';
import 'server_config_page.dart';
import 'station_setup_page.dart';

/// The line at the foot of the settings tab: the app's name and the installed
/// version, as the stores show it ("1.0.6"). It printed a constant "1.0.0" until
/// 2026-12-10. Without a version (the platform could not say) it keeps the name
/// alone.
class AppVersionLine extends StatelessWidget {
  const AppVersionLine({super.key});

  @override
  Widget build(BuildContext context) {
    final version = AppVersion.name;
    return Text(
      version == null ? 'AZ Vision' : 'AZ Vision · phiên bản $version',
      style: AppText.meta,
    );
  }
}

/// The third tab: who you are, what you can reach, and the way out.
///
/// New in this design. v1 had a "Cài đặt" tab that did nothing for an ordinary
/// employee and opened the policy editor for HR, and put the only sign-out
/// behind an unlabelled return-arrow in the attendance header -- so the one
/// control every user needs was the hardest one to find.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    // The shell keeps this tab alive and builds it once, so a change of the person
    // made elsewhere (the staff tab edits its own signed-in person) has to be heard.
    Session.instance.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.employee;
    final role = Session.instance.role;

    return AzPage(
      title: 'Cài đặt',
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _profile(me, role),
          // Offered to everyone, unlike every other section here. Both routes
          // behind these rows are the caller's own account -- `PATCH /me` and
          // `POST /me/password` -- so there is no role to gate them on, and
          // before they existed an ordinary employee could neither correct their
          // own phone number nor change their own password from anywhere in the
          // app.
          AzSection(
            title: 'Tài khoản',
            padding: EdgeInsets.zero,
            children: [
              _row(
                icon: Icons.badge_outlined,
                title: 'Thông tin cá nhân',
                subtitle: 'Họ tên, số điện thoại, email',
                onTap: () => _editProfile(),
              ),
              const Divider(indent: AppSpace.lg + 36),
              _row(
                icon: Icons.password_outlined,
                title: 'Đổi mật khẩu',
                subtitle: 'Cần nhập mật khẩu hiện tại',
                onTap: () => _changePassword(),
              ),
            ],
          ),
          if (role.canManage)
            AzSection(
              title: 'Quản trị',
              padding: EdgeInsets.zero,
              children: [
                _row(
                  icon: Icons.rule_outlined,
                  title: 'Quy định chấm công',
                  subtitle: 'Giờ làm, thời gian cho phép, ngày làm việc',
                  onTap: () => _open(const ConfigTimePage()),
                ),
                const Divider(indent: AppSpace.lg + 36),
                _row(
                  icon: Icons.devices_other_outlined,
                  title: 'Thiết bị chấm công',
                  subtitle: 'Danh sách máy chấm công đã đăng ký',
                  onTap: () => _open(const ConfigTimePage(initialTab: 1)),
                ),
              ],
            ),
          // Provisioning is an installer's job, not an employee's. Turning a
          // handset into a station points it at a shared key and a device code
          // and takes it out of personal use, so it is offered only to the
          // roles that manage devices in the first place. The server refuses
          // an unregistered device either way -- this is the courtesy, not the
          // control.
          if (role.canManage)
            AzSection(
              title: 'Thiết bị này',
              padding: EdgeInsets.zero,
              children: [
                _row(
                  icon: Icons.point_of_sale_outlined,
                  title: 'Chế độ máy chấm công',
                  subtitle: StationConfig.instance.isProvisioned
                      ? 'Đã cấu hình · ${StationConfig.instance.deviceCode}'
                      : 'Biến thiết bị này thành máy chấm công',
                  onTap: () async {
                    await _open(const StationSetupPage());
                    if (mounted) setState(() {});
                  },
                ),
                // Same section, same audience: this points the handset at a
                // different server, which is an installer's decision and not an
                // employee's. It is reachable from the sign-in screen by anyone
                // regardless -- it has to be, or a wrongly-addressed app could
                // never be corrected -- so this row is the convenience, not the
                // control.
                _row(
                  icon: Icons.dns_outlined,
                  title: 'Cấu hình máy chủ',
                  subtitle: ServerConfig.instance.isOverridden
                      ? 'Tự đặt · ${AppConfig.serverUrl}'
                      : 'Mặc định · ${AppConfig.serverUrl}',
                  onTap: () async {
                    await _open(const ServerConfigPage());
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          const SizedBox(height: AppSpace.section),
          AzButton.secondary(
            label: 'Đăng xuất',
            icon: Icons.logout,
            onPressed: _confirmLogout,
          ),
          const SizedBox(height: AppSpace.lg),
          const Center(child: AppVersionLine()),
        ],
      ),
    );
  }

  Widget _profile(Employee? me, Role role) {
    return AzSection(
      children: [
        Row(
          children: [
            AzAvatar(employeeId: me?.id, name: me?.displayName ?? '', size: 64),
            const SizedBox(width: AppSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    me?.displayName ?? 'Chưa đăng nhập',
                    style: AppText.headingSm,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (me != null && me.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      me.subtitle,
                      style: AppText.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: AppSpace.xs,
                    children: [
                      AzChip(label: role.label, tone: AzTone.info),
                      if (me != null) AzChip(label: 'Mã: ${me.employeeCode}'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        height: 36,
        width: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.subtle,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Icon(icon, size: 20, color: AppColors.inkMuted),
      ),
      title: Text(title, style: AppText.bodyStrong),
      subtitle: subtitle == null ? null : Text(subtitle, style: AppText.meta),
      trailing: const Icon(Icons.chevron_right, color: AppColors.border),
    );
  }

  Future<void> _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  /// Both of these confirm here rather than on the screen that did the work: a
  /// message shown while a route is closing itself is one the reader may never
  /// see. The profile edit also rebuilds this page, because the header above
  /// carries the name that was just changed.
  Future<void> _editProfile() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ProfileEditPage()));
    if (!mounted) return;
    if (saved == true) {
      setState(() {});
      _say('Đã lưu thông tin');
    }
  }

  Future<void> _changePassword() async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const MyPasswordPage()));
    if (!mounted) return;
    if (changed == true) _say('Đã đổi mật khẩu');
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _confirmLogout() async {
    // Signing out on a shared handset is one tap from the tab bar, and it
    // discards nothing the server has -- but it does make the next person type
    // a password, so it asks first.
    //
    // It costs more than it used to. Signing out is now the one thing that
    // withdraws "Ghi nhớ đăng nhập": it deletes the saved password and puts the
    // app back to opening on this screen rather than straight into the shell.
    // See `Api.auth.logout` for why a 401 does not do the same.
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc muốn đăng xuất khỏi thiết bị này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    await Api.auth.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }
}
