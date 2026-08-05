import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Turning a live preview frame into a JPEG the server can read.
///
/// This exists to keep the camera screens off `CameraController.takePicture()`.
///
/// A still capture is not a snapshot of the preview. It drives a separate
/// request through the camera HAL -- an AE precapture, a capture on the
/// still-image reader, then a cancel -- while the preview surface is still
/// streaming, and on the tablets this ships to about one such capture in twenty
/// hands the preview one mis-decoded buffer. The whole preview paints solid red
/// for a frame or two. On a door terminal that reads as a rejection, and the
/// kiosk was firing a still capture every second for as long as anybody stood
/// in front of it.
///
/// The frame is already in hand -- the detector has just read it -- so encoding
/// that instead removes the still capture entirely, and with it the flash, the
/// focus hunt, the exposure re-metering and a round trip through a temp file.
///
/// The conversion runs on a worker isolate. It is a per-pixel loop over a
/// VGA-ish frame, which is a few tens of milliseconds of arithmetic, and the UI
/// thread on this screen is already drawing live video.

/// One frame's planes, flattened so they can cross an isolate boundary.
///
/// Built synchronously from the [CameraImage] before any await: the plugin is
/// entitled to recycle those buffers the moment the stream callback returns.
class _FrameJob {
  const _FrameJob({
    required this.y,
    required this.u,
    required this.v,
    required this.width,
    required this.height,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotation,
    required this.quality,
  });

  final Uint8List y;
  final Uint8List u;
  final Uint8List v;
  final int width;
  final int height;
  final int yRowStride;
  final int uvRowStride;

  /// 1 on a planar frame, 2 on a semi-planar one where U and V are interleaved
  /// in the same buffer. Reading it off the plane rather than assuming either
  /// is what makes this work on both.
  final int uvPixelStride;

  /// Degrees clockwise to bring the sensor's orientation upright.
  final int rotation;
  final int quality;
}

/// A preview frame encoded as an upright JPEG, or null if it could not be.
///
/// [rotation] is the sensor orientation -- the same value the detector is given
/// as metadata. The detector only needs to be told; a JPEG has to actually be
/// turned, because the server decodes it with no idea which way up the camera
/// was bolted to the wall.
Future<Uint8List?> encodePreviewFrame(
  CameraImage image, {
  required int rotation,
  int quality = 85,
}) async {
  final job = _describe(image, rotation, quality);
  if (job == null) return null;
  try {
    return await compute(_encode, job);
  } catch (e) {
    if (kDebugMode) print("Could not encode the preview frame: $e");
    return null;
  }
}

_FrameJob? _describe(CameraImage image, int rotation, int quality) {
  // Only the three-plane YUV the Android stream delivers. iOS hands over BGRA
  // and has never run this screen -- a kiosk is a wall-mounted Android tablet --
  // so rather than carry an untested second path, that case returns null and
  // the caller skips the frame.
  if (image.planes.length < 3) return null;
  final planes = image.planes;
  return _FrameJob(
    y: planes[0].bytes,
    u: planes[1].bytes,
    v: planes[2].bytes,
    width: image.width,
    height: image.height,
    yRowStride: planes[0].bytesPerRow,
    uvRowStride: planes[1].bytesPerRow,
    uvPixelStride: planes[1].bytesPerPixel ?? 1,
    rotation: rotation % 360,
    quality: quality,
  );
}

Uint8List _encode(_FrameJob job) {
  final rgb = Uint8List(job.width * job.height * 3);
  final uvLimit = job.u.length - 1;
  var out = 0;

  for (var y = 0; y < job.height; y++) {
    final yRow = y * job.yRowStride;
    final uvRow = (y >> 1) * job.uvRowStride;
    for (var x = 0; x < job.width; x++) {
      final luma = job.y[yRow + x];
      // Clamped because a device may report a stride that runs the last row
      // past the end of the chroma plane, and one wrong pixel is not worth
      // losing the frame over.
      var uv = uvRow + (x >> 1) * job.uvPixelStride;
      if (uv > uvLimit) uv = uvLimit;
      final cb = job.u[uv] - 128;
      final cr = job.v[uv] - 128;

      // BT.601, in fixed point. The floating-point form of this runs three
      // multiplications per pixel over three hundred thousand pixels.
      final r = luma + ((91881 * cr) >> 16);
      final g = luma - ((22554 * cb + 46802 * cr) >> 16);
      final b = luma + ((116130 * cb) >> 16);

      rgb[out++] = r < 0 ? 0 : (r > 255 ? 255 : r);
      rgb[out++] = g < 0 ? 0 : (g > 255 ? 255 : g);
      rgb[out++] = b < 0 ? 0 : (b > 255 ? 255 : b);
    }
  }

  final frame = img.Image.fromBytes(
    width: job.width,
    height: job.height,
    bytes: rgb.buffer,
    numChannels: 3,
  );
  final upright =
      job.rotation == 0 ? frame : img.copyRotate(frame, angle: job.rotation);
  return img.encodeJpg(upright, quality: job.quality);
}
