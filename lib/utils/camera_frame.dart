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
    this.bgra,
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

  /// Set on iOS, where the stream is BGRA8888 rather than planar YUV. When it
  /// is present the three plane views below are empty and unused.
  final Uint8List? bgra;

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
  final planes = image.planes;

  // NV21, which is what every Android screen now streams: one plane holding the
  // luma rows followed by interleaved chroma, already destriped by the plugin.
  // The detector cannot be given anything else -- see `utils/camera_input.dart`
  // -- and this encoder reads the same frame, so it has to understand the same
  // layout or enrolment trades a gate that never opens for an upload that never
  // encodes.
  //
  // Expressed as the y/u/v views the encoder already expects rather than by
  // teaching it a second addressing scheme. NV21 stores Cr before Cb, so `v`
  // begins at the chroma base and `u` one byte after it, and both are walked
  // with a pixel stride of 2.
  if (planes.length == 1) {
    final bytes = planes.first.bytes;
    final luma = image.width * image.height;

    // iOS streams BGRA8888: one plane, four bytes a pixel.
    //
    // The previous guard here tried to catch it by length and could not --
    // BGRA is FOUR times the luma size, so `bytes.length < luma + 2` was never
    // true and the frame was read as NV21 with a row stride of 4*width. The
    // encoder then indexed past the end of the luma view and threw, the whole
    // encode returned null, and the check-in screen uploaded nothing at all,
    // silently, for ever. Android never saw it because Android streams NV21.
    if (bytes.length >= luma * 4) {
      return _FrameJob(
        bgra: bytes,
        y: Uint8List(0),
        u: Uint8List(0),
        v: Uint8List(0),
        width: image.width,
        height: image.height,
        yRowStride: planes.first.bytesPerRow,
        uvRowStride: 0,
        uvPixelStride: 0,
        rotation: rotation % 360,
        quality: quality,
      );
    }

    // Anything else single-plane that is too short to be NV21 is not a frame
    // this encoder understands.
    if (bytes.length < luma + 2) return null;
    return _FrameJob(
      y: Uint8List.sublistView(bytes, 0, luma),
      u: Uint8List.sublistView(bytes, luma + 1),
      v: Uint8List.sublistView(bytes, luma),
      width: image.width,
      height: image.height,
      yRowStride: planes.first.bytesPerRow,
      uvRowStride: image.width,
      uvPixelStride: 2,
      rotation: rotation % 360,
      quality: quality,
    );
  }

  // The three-plane YUV the stream used to deliver. iOS hands over BGRA and has
  // never run this screen -- a kiosk is a wall-mounted Android tablet -- so
  // rather than carry an untested second path, that case returns null and the
  // caller skips the frame.
  if (planes.length < 3) return null;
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
  var out = 0;

  final bgra = job.bgra;
  if (bgra != null) {
    // Four bytes a pixel, blue first, and the row stride is read off the plane
    // rather than assumed: iOS pads rows to a 16-byte boundary on some devices,
    // so width*4 is not always the distance between rows.
    for (var y = 0; y < job.height; y++) {
      var i = y * job.yRowStride;
      for (var x = 0; x < job.width; x++) {
        rgb[out++] = bgra[i + 2];
        rgb[out++] = bgra[i + 1];
        rgb[out++] = bgra[i];
        i += 4;
      }
    }
    return _jpeg(job, rgb);
  }

  final uvLimit = job.u.length - 1;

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

  return _jpeg(job, rgb);
}

/// The shared tail: pack the RGB, turn it upright, encode.
Uint8List _jpeg(_FrameJob job, Uint8List rgb) {
  final frame = img.Image.fromBytes(
    width: job.width,
    height: job.height,
    bytes: rgb.buffer,
    numChannels: 3,
  );
  final upright = job.rotation == 0
      ? frame
      : img.copyRotate(frame, angle: job.rotation);
  return img.encodeJpg(upright, quality: job.quality);
}
