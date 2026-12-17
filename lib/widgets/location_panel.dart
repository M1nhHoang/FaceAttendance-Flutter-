import 'package:flutter/material.dart';

import '../services/check_location.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import 'az/az_button.dart' show AzButton;
import 'camera_scene.dart';

/// What the location panel says: the message, and the button's label, or null
/// where there is no button (iOS cannot open its location services page).
@immutable
class LocationPanelCopy {
  const LocationPanelCopy(this.message, this.button);

  final String message;
  final String? button;

  @override
  bool operator ==(Object other) =>
      other is LocationPanelCopy &&
      other.message == message &&
      other.button == button;

  @override
  int get hashCode => Object.hash(message, button);

  @override
  String toString() => 'LocationPanelCopy($message, $button)';
}

/// The panel's words for [state] on [platform], or null when [state] does not
/// block a check. The words were set by the user (2026-12-10), the Settings
/// paths included: the app is "AZ Vision" in Android's list of apps and "Face
/// Attendance" in iOS's Settings.
LocationPanelCopy? locationPanelCopy(
  CheckLocationState state,
  TargetPlatform platform,
) {
  final iOS = platform == TargetPlatform.iOS;
  return switch (state) {
    CheckLocationState.denied => const LocationPanelCopy(
      'Ứng dụng chưa được cấp quyền vị trí.',
      'Cho phép',
    ),
    CheckLocationState.deniedForever when iOS => const LocationPanelCopy(
      'Bạn đang từ chối quyền vị trí cho ứng dụng này. Để chấm công, hãy vào '
          'Cài đặt → Face Attendance → Vị trí và chọn Khi dùng ứng dụng.',
      'Mở Cài đặt',
    ),
    CheckLocationState.deniedForever => const LocationPanelCopy(
      'Bạn đang từ chối quyền vị trí cho ứng dụng này. Để chấm công, hãy vào '
          'Cài đặt → Ứng dụng → AZ Vision → Quyền → Vị trí và cho phép.',
      'Mở Cài đặt',
    ),
    CheckLocationState.serviceOff when iOS => const LocationPanelCopy(
      'Định vị đang tắt. Để chấm công, hãy vào Cài đặt → Quyền riêng tư & '
          'Bảo mật → Dịch vụ định vị và bật lên.',
      null,
    ),
    CheckLocationState.serviceOff => const LocationPanelCopy(
      'Định vị đang tắt. Hãy bật định vị để chấm công.',
      'Bật định vị',
    ),
    CheckLocationState.settingsRefused => const LocationPanelCopy(
      'Độ chính xác vị trí của Google đang tắt. Hãy bật để chấm công.',
      'Bật',
    ),
    CheckLocationState.idle ||
    CheckLocationState.ready ||
    CheckLocationState.unknown => null,
  };
}

/// The panel a check screen shows in place of its hint while location is not
/// ready: what is missing, and under it the one button that fixes it. Nothing
/// is sent while it is up.
///
/// Drawn on live video like the screens' result card, on the same dark glass,
/// with the amber of the employee screen's warning hint around it: nobody did
/// anything wrong, but nothing can be recorded until it is dealt with.
///
/// The same panel says why a check could not be attested ([icon] then shows a
/// shield): the same situation, a check that cannot go until something changes.
class LocationPanel extends StatelessWidget {
  const LocationPanel({
    super.key,
    required this.copy,
    required this.onPressed,
    this.busy = false,
    this.isTablet = false,
    this.icon = Icons.location_off_outlined,
  });

  final LocationPanelCopy copy;
  final VoidCallback onPressed;

  /// The button is at work (a dialog asked for by it has not answered yet).
  final bool busy;
  final bool isTablet;

  /// The mark in front of the message.
  final IconData icon;

  /// The app's primary pill ([AppTheme.primaryButtonStyle]: its height, shape
  /// and type) in the camera screens' inverted colours. The primary colour
  /// itself is a near-black (`AppColors.action`) that disappears into the dark
  /// glass this panel is drawn on, as the first emulator shot showed. Busy, it
  /// is disabled and holds a spinner at the label's place, as [AzButton] does.
  Widget _button(String label) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: AppTheme.primaryButtonStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? CameraInk.onFaint
                : CameraInk.on,
          ),
          foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
        ),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.ink,
                ),
              )
            : Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppText.button.copyWith(color: AppColors.ink),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = AppText.scaled(AppText.prose, isTablet);
    final button = copy.button;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoint.maxContentWidth,
        ),
        child: Container(
          padding: EdgeInsets.all(isTablet ? AppSpace.xl : AppSpace.lg),
          decoration: BoxDecoration(
            color: CameraInk.card,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.warning, width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Boxed to one line of the type, so the marker sits on the
                  // first line of a message that wraps.
                  SizedBox(
                    height: (text.fontSize ?? 16) * (text.height ?? 1.3),
                    child: Icon(
                      icon,
                      size: (text.fontSize ?? 16) + 4,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      copy.message,
                      style: text.copyWith(color: CameraInk.on),
                    ),
                  ),
                ],
              ),
              if (button != null) ...[
                SizedBox(height: isTablet ? AppSpace.lg : AppSpace.md),
                _button(button),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
