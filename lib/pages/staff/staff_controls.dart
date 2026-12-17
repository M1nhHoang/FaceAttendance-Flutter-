import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/widgets.dart';

/// The words in the search box and on the add button, so that the page and the
/// tests say the same thing.
abstract final class StaffText {
  static const String title = 'Nhân sự';
  static const String searchHint = 'Tìm theo tên hoặc mã';
  static const String add = 'Thêm nhân viên';
}

/// The status bar over the Nhân sự pages: dark glyphs on the light page.
///
/// The screens drawn over the camera (the face screen, the old add screen) ask for
/// light glyphs, and nothing asks for them back: the engine changes the style only
/// when it finds an `AnnotatedRegion` under the bar, so a light page that has none
/// is left with white time and icons on its white (found on the emulator after the
/// face screen, 2026-11-25). The list and the profile page say so themselves, in an
/// `AnnotatedRegion` that covers the bar, and not through the shell, which serves
/// tabs that are dark.
abstract final class StaffStatusBar {
  static const SystemUiOverlayStyle dark = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );
}

/// The search box of the list on a phone, as board 14 draws it: full width, 44
/// tall, the text at 15.
///
/// `AzSearchField` is the tablet's, 40 tall with the text at 14, and sits in the
/// page header. This one is a row of its own under the title, and takes the
/// same look at the phone's size.
class StaffSearchBox extends StatelessWidget {
  const StaffSearchBox({
    super.key,
    required this.controller,
    required this.onChanged,
    this.fieldKey,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// The key of the text field inside the box: the same `GlobalKey` as the
  /// tablet's box has, so that a turn of the tablet that swaps the one for the
  /// other keeps the field's focus and keyboard (see `AzSearchField.fieldKey`).
  final Key? fieldKey;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    // A touch outside the box lets the keyboard go, one on the box keeps it, as
    // in `AzSearchField` (see `AzSearchField.releaseFocus`).
    return TextFieldTapRegion(
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppPalette.lineStrong),
        ),
        child: Row(
          children: [
            const AzIcon(AzIcons.search, size: 18, color: AppPalette.ink4),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                onChanged: onChanged,
                onTapOutside: AzSearchField.releaseFocus,
                textInputAction: TextInputAction.search,
                cursorColor: AppPalette.accent,
                style: AppType.field,
                // Every border is switched off by name: the app's theme gives an
                // input an outline through `enabledBorder`, which wins over
                // `border`.
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  hintText: StaffText.searchHint,
                  hintStyle: AppType.field.copyWith(color: AppPalette.ink4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round-cornered square with a plus in it that floats over the list on a
/// phone: 56 across, blue, with the board's shadow. A tablet has the "Thêm nhân
/// viên" button in its page header instead.
class StaffAddButton extends StatelessWidget {
  const StaffAddButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  static const double size = 56;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: StaffText.add,
      onTap: onPressed,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x47101828),
              offset: Offset(0, 6),
              blurRadius: 16,
              spreadRadius: -4,
            ),
            BoxShadow(
              color: Color(0x1A101828),
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: Material(
          color: AppPalette.accent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: const SizedBox(
              width: size,
              height: size,
              child: Center(
                child: AzIcon(
                  AzIcons.plus,
                  size: 24,
                  // The board draws this plus with a stroke of 2.2, a little
                  // heavier than the 2 of the other icons.
                  strokeWidth: 2.2,
                  color: AppPalette.surface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
