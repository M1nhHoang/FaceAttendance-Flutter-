import 'attest_platform.dart';

/// What the check screens say when a check cannot be attested, and so is not
/// sent. In one place so the tests read the same strings.
///
/// Short, and with the cause when it is one the person can act on (their
/// connection, Google Play); otherwise they try again, or tell HR, who sees the
/// failure in "Lịch sử lỗi chấm công" and can record the check by hand.
abstract final class AttestText {
  /// The phone, when no cause is known.
  static const String failed =
      'Không lấy được mã xác thực. Hãy thử lại hoặc báo HR.';

  /// The phone, when Google Play is too old to give a token.
  static const String updatePlay =
      'Không lấy được mã xác thực. Hãy cập nhật Google Play rồi thử lại.';

  /// The phone, without a connection.
  static const String network =
      'Không lấy được mã xác thực do mất kết nối mạng. Hãy thử lại.';

  /// A device that cannot attest at all, phone or kiosk. The user's words.
  static const String unsupported = 'Thiết bị không được hỗ trợ xác thực';

  /// The button that tries again.
  static const String retry = 'Thử lại';

  /// The kiosk, when no cause is known.
  static const String kioskFailed =
      'Không xác thực được máy chấm công. Hãy báo HR.';

  /// The kiosk, without a connection.
  static const String kioskNetwork =
      'Không xác thực được máy chấm công do mất kết nối mạng.';

  /// The kiosk, when Google Play is too old to give a token.
  static const String kioskUpdatePlay =
      'Không xác thực được máy chấm công. Hãy cập nhật Google Play.';

  /// The kiosk, when the server could not reach Google to check its token.
  static const String kioskGoogle =
      'Không xác thực được máy chấm công do máy chủ không kết nối được Google.';

  /// The phone's message for [cause].
  static String phone(AttestCause cause) => switch (cause) {
    AttestCause.network => network,
    AttestCause.updatePlay => updatePlay,
    AttestCause.unsupported => unsupported,
    AttestCause.other => failed,
  };

  /// The kiosk's message for [cause].
  static String kiosk(AttestCause cause) => switch (cause) {
    AttestCause.network => kioskNetwork,
    AttestCause.updatePlay => kioskUpdatePlay,
    AttestCause.unsupported => unsupported,
    AttestCause.other => kioskFailed,
  };
}
