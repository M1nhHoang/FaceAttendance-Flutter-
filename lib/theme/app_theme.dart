import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';

/// The one `ThemeData` the app installs.
///
/// Its job is to make the *default* widget the right widget. A screen that
/// writes `ElevatedButton`, `TextField` or `Card` with no styling should already
/// look like AZ Vision; per-call-site `styleFrom` is then reserved for the rare
/// deliberate exception rather than being the only thing holding the design
/// together, which is how the v1 screens ended up with four different greens.
abstract final class AppTheme {
  static ThemeData build() {
    const scheme = ColorScheme.light(
      primary: AppColors.accent,
      onPrimary: AppColors.onBrand,
      secondary: AppColors.brand,
      onSecondary: AppColors.onBrand,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
      onError: AppColors.onBrand,
      outline: AppColors.border,
      outlineVariant: AppColors.borderFaint,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.canvas,
      fontFamily: AppFonts.ui,
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.headingMd,
        // Dark glyphs: every app bar in this design sits on either a white page
        // or a light frosted panel. The kiosk and camera screens are the two
        // exceptions and set their own overlay style.
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
      ),
      inputDecorationTheme: _inputTheme(),
      elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButtonStyle),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
          textStyle: AppText.label.copyWith(fontWeight: FontWeight.w500),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(style: secondaryButtonStyle),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.borderFaint),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderFaint,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.subtle,
        labelStyle: AppText.chip.copyWith(color: AppColors.inkMuted),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: AppText.body.copyWith(color: AppColors.onBrand),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        insetPadding: const EdgeInsets.all(AppSpace.lg),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        titleTextStyle: AppText.headingSm,
        contentTextStyle: AppText.body,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: AppColors.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        titleTextStyle: AppText.bodyStrong,
        subtitleTextStyle: AppText.meta,
        iconColor: AppColors.inkFaint,
        contentPadding: EdgeInsets.symmetric(horizontal: AppSpace.lg),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.accent,
        linearTrackColor: AppColors.subtle,
        circularTrackColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.surface
              : AppColors.surface,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.border,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.accent
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.onBrand),
        side: const BorderSide(color: AppColors.border, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: AppText.labelStrong.copyWith(color: AppColors.accent),
        unselectedLabelStyle: AppText.label,
        labelColor: AppColors.accent,
        unselectedLabelColor: AppColors.inkFaint,
        indicatorColor: AppColors.accent,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: AppColors.borderFaint,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: const Color(0x1A0A0D12),
        textStyle: AppText.body,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.action,
        foregroundColor: AppColors.onAction,
        elevation: 4,
        shape: StadiumBorder(),
      ),
    );
  }

  /// The pill call-to-action from the Figma frames: black, fully round, and
  /// 48pt tall so it clears the 44pt minimum touch target with room to spare.
  static final ButtonStyle primaryButtonStyle = ElevatedButton.styleFrom(
    backgroundColor: AppColors.action,
    foregroundColor: AppColors.onAction,
    disabledBackgroundColor: AppColors.border,
    disabledForegroundColor: AppColors.inkFaint,
    textStyle: AppText.button,
    elevation: 0,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.section),
    shape: const StadiumBorder(),
  );

  /// The outlined sibling: used where two actions sit side by side and only one
  /// of them should read as the default.
  static final ButtonStyle secondaryButtonStyle = OutlinedButton.styleFrom(
    foregroundColor: AppColors.ink,
    backgroundColor: Colors.transparent,
    textStyle: AppText.button.copyWith(color: AppColors.ink),
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.section),
    side: const BorderSide(color: AppColors.border),
    shape: const StadiumBorder(),
  );

  /// A destructive action. Kept distinct from [primaryButtonStyle] rather than
  /// recoloured at the call site, so "deactivate" never looks like "save".
  static final ButtonStyle dangerButtonStyle = ElevatedButton.styleFrom(
    backgroundColor: AppColors.danger,
    foregroundColor: AppColors.onBrand,
    textStyle: AppText.button,
    elevation: 0,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.section),
    shape: const StadiumBorder(),
  );

  static TextTheme _textTheme(TextTheme base) => base.copyWith(
    displayLarge: AppText.clock,
    displayMedium: AppText.figure,
    headlineLarge: AppText.headingLg,
    headlineMedium: AppText.headingMd,
    headlineSmall: AppText.headingSm,
    titleLarge: AppText.headingSm,
    titleMedium: AppText.bodyStrong,
    titleSmall: AppText.labelStrong,
    bodyLarge: AppText.body,
    bodyMedium: AppText.body,
    bodySmall: AppText.meta,
    labelLarge: AppText.button.copyWith(color: AppColors.ink),
    labelMedium: AppText.label,
    labelSmall: AppText.chip.copyWith(color: AppColors.inkFaint),
  );

  static InputDecorationTheme _inputTheme() {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 14,
      ),
      hintStyle: AppText.label.copyWith(color: AppColors.inkFaint),
      labelStyle: AppText.label,
      floatingLabelStyle: AppText.label.copyWith(color: AppColors.accent),
      helperStyle: AppText.meta,
      errorStyle: AppText.meta.copyWith(color: AppColors.danger),
      prefixIconColor: AppColors.inkFaint,
      suffixIconColor: AppColors.inkFaint,
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.accent, 1.5),
      errorBorder: border(AppColors.danger),
      focusedErrorBorder: border(AppColors.danger, 1.5),
      disabledBorder: border(AppColors.borderFaint),
    );
  }
}
