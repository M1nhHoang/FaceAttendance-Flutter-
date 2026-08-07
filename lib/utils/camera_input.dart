import 'dart:ui' show Size;

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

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
InputImage? inputImageFromCamera(CameraImage image, int sensorOrientation) {
  // A multi-plane frame means somebody asked for yuv420 again. Refusing it is
  // better than feeding the detector bytes it will silently misread.
  if (image.planes.length != 1) return null;
  final plane = image.planes.first;

  final rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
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
