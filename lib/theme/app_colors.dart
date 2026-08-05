import 'package:flutter/material.dart';

/// The AZ Vision palette, read off the Figma file rather than invented here.
///
/// Two families live side by side and they are not interchangeable:
///
/// * **Over the photo** -- the auth and attendance screens put a translucent
///   panel on a photographic background. Text there is white or near-black on a
///   frosted panel, and the tokens are the `glass*` ones.
/// * **On a page** -- the list, form and settings screens are ordinary white
///   surfaces. Those use `surface`/`ink*`/`border` and never the glass tokens,
///   because a frosted panel over a white page is just grey.
///
/// Anything not named here does not exist in the design. Reach for the nearest
/// token instead of a one-off `Color(0x...)` at the call site.
abstract final class AppColors {
  // ---------------------------------------------------------------- brand
  /// The wash laid over the background photograph, at [bgWashOpacity].
  static const Color brand = Color(0xFF916FFF);

  /// Flat brand background for surfaces that carry no photograph.
  static const Color brandDeep = Color(0xFF0D2EB4);

  /// Opacity of [brand] over the photo. The photo has to stay readable as a
  /// photo -- it is the only thing distinguishing this app from a form.
  static const double bgWashOpacity = 0.5;

  /// Links, the selected navigation tab, and any "this is tappable text".
  static const Color accent = Color(0xFF0088FF);

  // ------------------------------------------------------------- actions
  /// The primary button. Black, not brand-coloured -- the design leans on the
  /// photograph for colour and keeps the call to action neutral.
  static const Color action = Color(0xFF18191A);
  static const Color actionPressed = Color(0xFF303030);
  static const Color onAction = Color(0xFFFFFFFF);

  // -------------------------------------------------------------- glass
  /// The auth card: white at 40%, sitting directly on the photograph.
  static const Color glassCard = Color(0x66FFFFFF);

  /// The heavier frosted panels -- app bar and the clock card -- which are
  /// `#EFEFF0` at 80% behind a blur.
  static const Color glassPanel = Color(0xCCEFEFF0);

  /// Blur sigma behind [glassPanel] and the background wash.
  static const double glassBlur = 10;

  // ------------------------------------------------------------ surfaces
  static const Color surface = Color(0xFFFFFFFF);

  /// Page background for the ordinary (non-photo) screens.
  static const Color canvas = Color(0xFFF6F7F9);

  /// Filled rows, chips and disabled fields on a white page.
  static const Color subtle = Color(0xFFEFEFF0);

  // ------------------------------------------------------------------ ink
  /// Primary reading colour.
  static const Color ink = Color(0xFF19191B);

  /// Numerals and headline weight text on the glass panels.
  static const Color inkStrong = Color(0xFF141414);

  /// Field labels.
  static const Color inkLabel = Color(0xFF414651);

  /// Secondary body text.
  static const Color inkMuted = Color(0xFF535862);

  /// Placeholders and de-emphasised metadata.
  static const Color inkFaint = Color(0xFF717680);

  /// Inactive navigation icons and the "no value yet" dashes.
  static const Color inkDisabled = Color(0xFF777778);

  static const Color onBrand = Color(0xFFFFFFFF);

  // -------------------------------------------------------------- borders
  static const Color border = Color(0xFFD5D7DA);
  static const Color borderFaint = Color(0xFFF3F7F8);

  // ------------------------------------------------------------- statuses
  /// Attendance verdicts. These are the only colours allowed to carry meaning
  /// on their own, and every one of them is paired with a label in the UI --
  /// a red dot with no word next to it tells a colour-blind user nothing.
  static const Color danger = Color(0xFFFF383C);
  static const Color warning = Color(0xFFF5A524);
  static const Color success = Color(0xFF17B26A);
  static const Color info = Color(0xFF0088FF);

  /// Tinted backgrounds for the status chips.
  static const Color dangerSoft = Color(0x1AFF383C);
  static const Color warningSoft = Color(0x1AF5A524);
  static const Color successSoft = Color(0x1A17B26A);
  static const Color infoSoft = Color(0x1A0088FF);

  /// A value the server explicitly refuses to claim -- an unknown departure, an
  /// unjudged day. Grey, never zero-coloured, because "unknown" is not "none".
  static const Color unknown = Color(0xFF98A2B3);
  static const Color unknownSoft = Color(0x1A98A2B3);
}
