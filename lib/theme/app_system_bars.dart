import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// How Android draws its system navigation bar over the app (decision D145).
///
/// Android 15 and later draw an app that targets them, as this one does, under a
/// transparent navigation bar (seen on the Android 16 emulator). Android 14 and
/// earlier draw the bar themselves, in the colour the app last asked for, and
/// `MaterialApp` asks for black ([SystemUiOverlayStyle.dark]) each time it builds
/// its theme: a black strip under the white bottom bar on every screen of a phone
/// on Android 13. So the app asks every Android for what Android 16 shows: the app
/// drawn under the bar, the bar transparent, its buttons dark against the white
/// pages and bars. The bottom bar and every page already keep clear of the system's
/// inset, which is how they look on Android 16.
///
/// Flutter takes the bar's style from the `AnnotatedRegion` nearest the bar. [region]
/// lies around every screen and gives [navigation] to the screens that ask for
/// nothing (the sign-in page and the other screens outside the frame of the
/// signed-in app). The camera screens of the kiosk and of a check ask for a black
/// bar with light buttons ([SystemUiOverlayStyle.light]), the large photograph of a
/// check for light buttons ([navigationOnDark]), and the frame of the signed-in app
/// for [navigation] over the status-bar regions of its tabs (`AzShellFrame`).
abstract final class AppSystemBars {
  /// The navigation bar over the app's own white bars and pages: transparent, with
  /// dark buttons. It says nothing about the status bar, which each page sets for
  /// itself (decisions D75 and D76).
  static const SystemUiOverlayStyle navigation = SystemUiOverlayStyle(
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  /// The navigation bar over a black page (the large photograph of a check):
  /// transparent, with light buttons.
  static const SystemUiOverlayStyle navigationOnDark = SystemUiOverlayStyle(
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
  );

  /// Draws the app under the system bars. Called once, before the first frame.
  /// Android only: an iPhone has no navigation bar to colour.
  ///
  /// The bar's colour is not asked for here: `MaterialApp` asks for black as soon
  /// as it builds, after this call, and a style asked for once is kept only until
  /// the next one. [region] asks for it at every frame.
  static void apply() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  /// [navigation] under every screen that has no region of its own over the
  /// system's bar. A screen's own region is nearer the bar and wins.
  ///
  /// Android only. On an iPhone, Flutter reads only the region under the status
  /// bar, and this one would take the place of the style `MaterialApp` asks for
  /// there.
  static Widget region({required Widget child}) {
    if (defaultTargetPlatform != TargetPlatform.android) return child;
    return AnnotatedRegion<SystemUiOverlayStyle>(value: navigation, child: child);
  }
}
