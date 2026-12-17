import 'package:flutter/foundation.dart';

/// Which phone platform this build runs on, as the server reads it in the
/// `X-App-Platform` header: "android" or "ios".
///
/// The server decides from it (with `X-App-Version`) whether a check must carry
/// an attestation, and which kind: a Play Integrity token or an App Attest
/// assertion. A web or desktop build has neither and claims nothing: null, and
/// the header is left out.
abstract final class AppPlatform {
  static const String android = 'android';
  static const String ios = 'ios';

  static String? _override;
  static bool _overridden = false;

  /// "android", "ios", or null on any other platform.
  static String? get wire {
    if (_overridden) return _override;
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => null,
    };
  }

  /// Makes [wire] answer [value] (null included) until [debugReset].
  @visibleForTesting
  static void debugOverride(String? value) {
    _override = value;
    _overridden = true;
  }

  @visibleForTesting
  static void debugReset() {
    _override = null;
    _overridden = false;
  }
}
