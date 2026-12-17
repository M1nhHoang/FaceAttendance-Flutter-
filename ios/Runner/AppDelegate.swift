import DeviceCheck
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // Registered the same way as the generated plugins above, so it reaches the
    // same engine whether or not the app runs under UIScene.
    if let registrar = self.registrar(forPlugin: "AppAttestPlugin") {
      AppAttestPlugin.register(with: registrar)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// App Attest (DCAppAttestService) for the Dart side (`attest_platform.dart`).
///
/// Four calls, each a thin pass-through:
///  - `isSupported`: false on a device without the Secure Enclave support App
///    Attest needs, and on the simulator;
///  - `generateKey`: a new key in the Secure Enclave; answers its id (base64);
///  - `attestKey(keyId, clientDataHash)`: Apple's attestation of that key, bound
///    to the hash; answers the attestation object as base64. Takes seconds and
///    is done once per key, after sign-in, never on the check path;
///  - `generateAssertion(keyId, clientDataHash)`: a signature over the hash with
///    the attested key, one per check; answers it as base64.
///
/// A failure is answered with the name of its `DCError.Code`, which is what the
/// server's failure log shows HR. DeviceCheck calls its completion handlers on a
/// queue of its own, and a Flutter result must be answered on the main thread, so
/// every answer is sent back there.
///
/// It lives in this file rather than one of its own so the Xcode project needs
/// no new file reference: the project is only ever built on a remote Mac.
final class AppAttestPlugin: NSObject, FlutterPlugin {
  static let channelName = "ai.azvision.faceattendance/app_attest"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(AppAttestPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let service = DCAppAttestService.shared
    let arguments = call.arguments as? [String: Any]

    switch call.method {
    case "isSupported":
      result(service.isSupported)

    case "generateKey":
      service.generateKey { keyId, error in
        DispatchQueue.main.async {
          if let keyId = keyId {
            result(keyId)
          } else {
            result(AppAttestPlugin.failure(error))
          }
        }
      }

    case "attestKey", "generateAssertion":
      guard let keyId = arguments?["keyId"] as? String,
            let hash = (arguments?["clientDataHash"] as? FlutterStandardTypedData)?.data
      else {
        result(FlutterError(code: "invalidInput", message: "keyId and clientDataHash are required", details: nil))
        return
      }
      let answer: (Data?, Error?) -> Void = { data, error in
        DispatchQueue.main.async {
          if let data = data {
            result(data.base64EncodedString())
          } else {
            result(AppAttestPlugin.failure(error))
          }
        }
      }
      if call.method == "attestKey" {
        service.attestKey(keyId, clientDataHash: hash, completionHandler: answer)
      } else {
        service.generateAssertion(keyId, clientDataHash: hash, completionHandler: answer)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The error as the name of its DCError code ("serverUnavailable").
  private static func failure(_ error: Error?) -> FlutterError {
    var name = "unknownSystemFailure"
    if let error = error as? DCError {
      switch error.code {
      case .unknownSystemFailure: name = "unknownSystemFailure"
      case .featureUnsupported: name = "featureUnsupported"
      case .invalidInput: name = "invalidInput"
      case .invalidKey: name = "invalidKey"
      case .serverUnavailable: name = "serverUnavailable"
      @unknown default: name = "dcError\(error.code.rawValue)"
      }
    }
    return FlutterError(code: name, message: error?.localizedDescription, details: nil)
  }
}
