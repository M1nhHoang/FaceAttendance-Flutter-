import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The three families the Figma file uses, and the rule for choosing between
/// them.
///
/// * [display] -- Baloo Da 2. Headings, buttons, anything conversational. It is
///   the voice of the product and it carries Vietnamese diacritics well, which
///   is most of what this app prints.
/// * [ui] -- Inter. Labels, table text, navigation. Neutral on purpose: it has
///   to disappear behind the data.
/// * [numeric] -- Outfit. The clock and large figures only.
///
///   Outfit ships no Vietnamese diacritics, so it must never be applied to a
///   sentence. Every style below that names it prints digits and separators
///   and nothing else. Putting a Vietnamese word in Outfit silently falls back
///   to another face mid-string, which looks like a rendering bug.
abstract final class AppFonts {
  static const String display = 'BalooDa2';
  static const String ui = 'Inter';
  static const String numeric = 'Outfit';
}

/// Named text styles. Screens use these; they do not build `TextStyle` inline.
///
/// Sizes come from the Figma frames at the 375pt phone width. [AppText.scaled]
/// lifts them for tablets, where the same design is drawn ~15% larger.
abstract final class AppText {
  // ------------------------------------------------------- display (Baloo)
  /// Screen titles and the greeting on the attendance screen.
  static const TextStyle headingLg = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w500,
    fontSize: 24,
    height: 1.25,
    color: AppColors.ink,
  );

  static const TextStyle headingMd = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w500,
    fontSize: 20,
    height: 1.3,
    color: AppColors.ink,
  );

  static const TextStyle headingSm = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 1.35,
    letterSpacing: 0.16,
    color: AppColors.ink,
  );

  /// The tagline over the photograph, and other prose on glass.
  static const TextStyle prose = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w400,
    fontSize: 16,
    height: 1.35,
    color: AppColors.onBrand,
  );

  /// Primary button label.
  static const TextStyle button = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 1.25,
    letterSpacing: 0.36,
    color: AppColors.onAction,
  );

  /// Caption under a figure, e.g. the "--" beneath a check time.
  static const TextStyle caption = TextStyle(
    fontFamily: AppFonts.display,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 1.3,
    color: AppColors.inkDisabled,
  );

  // ------------------------------------------------------------ ui (Inter)
  /// Field labels, and the default for anything in a form.
  static const TextStyle label = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 20 / 14,
    color: AppColors.inkLabel,
  );

  static const TextStyle labelStrong = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w600,
    fontSize: 14,
    height: 20 / 14,
    color: AppColors.inkLabel,
  );

  /// Body copy on a white page.
  static const TextStyle body = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.45,
    color: AppColors.ink,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w600,
    fontSize: 15,
    height: 1.45,
    color: AppColors.ink,
  );

  /// Metadata: timestamps, secondary rows, helper text under a field.
  static const TextStyle meta = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w400,
    fontSize: 13,
    height: 1.4,
    color: AppColors.inkFaint,
  );

  /// Status chips and other all-caps micro-labels.
  static const TextStyle chip = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w600,
    fontSize: 12,
    height: 1.3,
    letterSpacing: 0.2,
  );

  /// Bottom navigation label.
  static const TextStyle navLabel = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w300,
    fontSize: 12,
    height: 1.3,
    color: AppColors.inkDisabled,
  );

  static const TextStyle navLabelActive = TextStyle(
    fontFamily: AppFonts.ui,
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.3,
    color: AppColors.accent,
  );

  // ------------------------------------------------------- numeric (Outfit)
  /// The live clock. Digits and colons only -- see the note on [AppFonts].
  static const TextStyle clock = TextStyle(
    fontFamily: AppFonts.numeric,
    fontWeight: FontWeight.w500,
    fontSize: 40,
    height: 1.15,
    color: AppColors.inkStrong,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A check time under the clock, or any figure in a two-column readout.
  static const TextStyle figure = TextStyle(
    fontFamily: AppFonts.numeric,
    fontWeight: FontWeight.w500,
    fontSize: 24,
    height: 1.2,
    letterSpacing: 0.16,
    color: AppColors.ink,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A figure inside a list row or a summary tile.
  static const TextStyle figureSm = TextStyle(
    fontFamily: AppFonts.numeric,
    fontWeight: FontWeight.w500,
    fontSize: 18,
    height: 1.2,
    color: AppColors.ink,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Scale a style for the tablet layout. The Figma iPad frame draws the same
  /// design about 15% larger; one factor keeps that relationship instead of a
  /// second set of hand-tuned sizes that would drift from the first.
  static TextStyle scaled(TextStyle base, bool isTablet) =>
      isTablet ? base.copyWith(fontSize: (base.fontSize ?? 14) * 1.15) : base;
}
