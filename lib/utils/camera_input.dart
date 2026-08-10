import 'dart:io' show Platform;
import 'dart:ui' show Size;

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Degrees clockwise the streamed frame must be turned to stand upright.
///
/// Every call site used to read `CameraDescription.sensorOrientation` directly.
/// On Android that describes something real -- how the sensor sits relative to
/// the device's natural orientation -- and both the detector and the JPEG
/// encoder need it.
///
/// On iOS it describes nothing. The camera plugin reports a hardcoded 90 for
/// every camera on every device, while AVFoundation hands the stream over
/// already upright. Passing that 90 to `img.copyRotate` turned every uploaded
/// frame a quarter turn clockwise: the subject's head against the right edge,
/// their neck against the left. `copyRotate` takes positive angles clockwise,
/// measured rather than assumed, because getting the sign backwards here ships
/// an upside-down face instead of a sideways one.
///
/// That was not a cosmetic fault. The JPEG is what the server runs recognition
/// on, so iOS was enrolling and checking sideways faces against the upright ones
/// captured on Android.
///
/// Read at the point the frame is used, not cached at start-up: the plugin
/// re-orients the stream when the device rotates, so this is only stable for as
/// long as the orientation is.
int uprightRotation(CameraDescription camera) =>
    Platform.isIOS ? 0 : camera.sensorOrientation;

/// A live preview frame packaged for ML Kit.
///
/// Every Android camera screen asks the plugin for [ImageFormatGroup.nv21], and
/// this accepts only the single-plane frame that produces. That is not a
/// preference. `google_mlkit_commons` builds every frame with
/// `InputImage.fromByteArray(..., IMAGE_FORMAT_NV21)` and ignores both the
/// format and the `bytesPerRow` handed to it from Dart, so whatever is passed is
/// read as NV21 regardless of what it actually is.
///
/// What this replaces was a hand-rolled concatenation of the three YUV_420_888
/// planes, repeated in each screen. NV21 stores luma first and ML Kit's detector
/// is luma-driven, so that worked -- on devices whose luma plane happens to be
/// unpadded. Where the camera HAL pads a row (`rowStride > width`, routine on
/// Samsung flagships) every row slipped a little further than the last and the
/// frame arrived at the detector as a diagonal smear: no face found, at any
/// distance, however close the subject leaned in. It cost an enrolment that
/// never once reached the server, because the readiness gate never opened and
/// the shutter never fired.
///
/// Asking the plugin for NV21 moves the destriding into `ImageStreamReader`,
/// which walks the real row and pixel strides and emits one plane with no
/// padding, reporting `bytesPerRow == width`.
///
/// iOS streams BGRA, which is also single-plane, and the iOS bridge does respect
/// the declared format -- so the format is read off the frame rather than
/// assumed, and both platforms go through here unchanged.
/// [frameRotation] comes from [uprightRotation], not from `sensorOrientation`:
/// the detector and the encoder have to agree about which way up the frame is,
/// and reading the raw sensor value was what let them disagree on iOS.
InputImage? inputImageFromCamera(CameraImage image, int frameRotation) {
  // A multi-plane frame means somebody asked for yuv420 again. Refusing it is
  // better than feeding the detector bytes it will silently misread.
  if (image.planes.length != 1) return null;
  final plane = image.planes.first;

  final rotation = InputImageRotationValue.fromRawValue(frameRotation);
  final format = InputImageFormatValue.fromRawValue(image.format.raw);
  if (rotation == null || format == null) return null;

  return InputImage.fromBytes(
    bytes: plane.bytes,
    metadata: InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: rotation,
      format: format,
      bytesPerRow: plane.bytesPerRow,
    ),
  );
}
