/// The pieces both camera screens draw, in one copy.
///
/// `home_page.dart` and `identification_page.dart` each carried their own
/// `_CameraInk`, their own `FaceBoundingBox` and their own `_FacePainter`,
/// line-for-line identical in the parts that mattered. Keeping two copies is
/// what let them drift: the same bug had to be found and fixed twice, four
/// separate times in one afternoon -- the stretched preview, the painter's
/// scaling, the lifecycle handler, the re-entrancy guard -- and a fifth
/// divergence shipped, where one screen wrote Vietnamese and the other printed
/// the server's English straight to the operator.
library;

import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../theme/app_colors.dart';

/// The two colours a camera screen is allowed to invent.
///
/// Everything on these screens is drawn on live video, and a frame can be any
/// colour at all: `AppColors.ink` on a night shot and `AppColors.surface` on a
/// window are both invisible. Pure white and pure black are the only values that
/// hold contrast against an arbitrary sensor frame, which is the camera-overlay
/// exception the design system documents. Type, radii and every status colour
/// still come from the tokens -- only these alphas are literal, and they are
/// confined here so nobody has to guess whether the next `Colors.black38` was
/// deliberate.
abstract final class CameraInk {
  static const Color on = Colors.white;
  static final Color onFaint = Colors.white.withValues(alpha: 0.78);
  static final Color hairline = Colors.white.withValues(alpha: 0.20);

  /// The pill behind the hint text and the back button.
  static final Color chip = Colors.black.withValues(alpha: 0.48);

  /// The result card.
  static final Color card = Colors.black.withValues(alpha: 0.58);

  /// Darkens the top and bottom bands only, so the middle of the frame -- where
  /// the face has to be -- stays as bright as the sensor gave it.
  static final LinearGradient scrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.black.withValues(alpha: 0.55),
      Colors.transparent,
      Colors.transparent,
      Colors.black.withValues(alpha: 0.72),
    ],
    stops: const [0.0, 0.18, 0.52, 1.0],
  );
}

/// The sensor frame in the orientation the screen is actually showing it.
///
/// `previewSize` is the sensor's own landscape frame. Whether the axes swap
/// depends on how the device is being held, and this mirrors exactly what
/// `CameraPreview` does internally (`camera_preview.dart`, `_isLandscape()`) so
/// that the widget, this box and the bracket painter cannot disagree.
///
/// Getting this from a hardcoded swap was wrong in landscape and wrong in a big
/// way: on a 1340x800 screen, forcing the portrait aspect made `BoxFit.cover`
/// scale by 2.79 instead of 2.09 and crop roughly 490px off the top AND bottom
/// of the frame -- over half the field of view, with no way for the operator to
/// reframe out of it. Nothing in this app locks orientation, so a phone in a
/// hand reaches that state simply by being turned.
Size rotatedPreviewSize(CameraController controller) {
  final preview = controller.value.previewSize ?? const Size(640, 480);
  final value = controller.value;
  final orientation = value.isRecordingVideo
      ? value.recordingOrientation!
      : (value.previewPauseOrientation ??
            value.lockedCaptureOrientation ??
            value.deviceOrientation);
  final landscape =
      orientation == DeviceOrientation.landscapeLeft ||
      orientation == DeviceOrientation.landscapeRight;
  return landscape ? preview : Size(preview.height, preview.width);
}

/// The live preview, filling its box by cropping and never by stretching.
///
/// The screens used to hand `CameraPreview` the tight constraints of an expanded
/// `Stack`. `CameraPreview` wraps itself in an `AspectRatio` and the calling code
/// wrapped it in another, but neither can do anything under tight constraints,
/// so both were inert and the sensor frame was pulled to the shape of the screen
/// -- 26% too tall on the 800x1340 tablet, 47% on a 1080x2124 handset.
///
/// A [SizedBox] at the sensor's own rotated dimensions gives the preview the
/// loose box it needs, and [BoxFit.cover] scales that box up on ONE factor until
/// it covers. What does not fit is clipped, which is the right trade at a camera:
/// losing a strip of the edges costs nothing, and the face in the middle keeps
/// its proportions.
///
/// [FaceBoundingBox] reproduces exactly this transform. The two must change
/// together or the brackets slide off the faces.
class CameraPreviewBox extends StatelessWidget {
  const CameraPreviewBox({super.key, required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final rotated = rotatedPreviewSize(controller);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        alignment: Alignment.center,
        child: SizedBox(
          width: rotated.width,
          height: rotated.height,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}

/// Corner brackets around every face the detector found, pulsing while they are
/// on screen.
class FaceBoundingBox extends StatefulWidget {
  final List<Face> faces;
  final CameraController cameraController;
  final bool isFrontCamera;

  const FaceBoundingBox({
    super.key,
    required this.faces,
    required this.cameraController,
    this.isFrontCamera = true,
  });

  @override
  State<FaceBoundingBox> createState() => _FaceBoundingBoxState();
}

class _FaceBoundingBoxState extends State<FaceBoundingBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _glowAnimation = Tween<double>(
      begin: 0.2,
      end: 0.6,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.cameraController.value.isInitialized) {
      return const SizedBox.shrink();
    }

    if (widget.cameraController.value.previewSize == null) {
      return const SizedBox.shrink();
    }

    // Nothing here reads MediaQuery. The painter is handed the box it is
    // actually laid out in -- `size` inside `paint` -- so it never has to
    // reconcile a full-screen measurement against a SafeArea canvas, which is
    // what the two hand-measured offsets it used to carry were doing.
    final rotated = rotatedPreviewSize(widget.cameraController);

    // The brackets repaint every vsync while a face is in frame. The boundary
    // keeps that off the layer the result card is drawn into.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _glowAnimation,
        builder: (context, child) {
          return CustomPaint(
            painter: _FacePainter(
              faces: widget.faces,
              previewSize: rotated,
              isFrontCamera: widget.isFrontCamera,
              glowOpacity: _glowAnimation.value,
            ),
          );
        },
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  final List<Face> faces;

  /// The sensor frame in the orientation the screen shows it, and the space the
  /// face boxes are expressed in.
  final Size previewSize;

  final bool isFrontCamera;
  final double glowOpacity;

  _FacePainter({
    required this.faces,
    required this.previewSize,
    this.isFrontCamera = true,
    this.glowOpacity = 0.3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      // Pure white: the bracket has to read against whatever the sensor sees,
      // and no palette colour survives both a night shot and a bright window.
      ..color = CameraInk.on
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // One hue, and a cool one. This pulses at 1Hz for as long as a face is in
    // frame, and the brand magenta it used to fade through reads as a red flash
    // over skin tones -- on a door terminal a blinking red anything says
    // "rejected", which is the opposite of what a detected face means.
    final glowPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          AppColors.accent.withValues(alpha: glowOpacity * 0.7),
          AppColors.accent.withValues(alpha: glowOpacity),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLength = 20.0;
    const cornerCurve = 6.0;

    // The same transform [CameraPreviewBox] applies, derived rather than
    // measured. One factor for both axes -- that is what stops the frame being
    // stretched -- taking whichever of the two is larger so the frame covers the
    // box, and the overflow split evenly because the FittedBox is centred.
    final scale = math.max(
      size.width / previewSize.width,
      size.height / previewSize.height,
    );
    final dx = (size.width - previewSize.width * scale) / 2;
    final dy = (size.height - previewSize.height * scale) / 2;

    for (var face in faces) {
      double left = face.boundingBox.left * scale + dx;
      double top = face.boundingBox.top * scale + dy;
      double right = face.boundingBox.right * scale + dx;
      double bottom = face.boundingBox.bottom * scale + dy;

      if (isFrontCamera) {
        // Mirrored about the middle of the box, not of the screen: with the
        // preview centred these are the same number, and using the box keeps it
        // true if this is ever laid out anywhere but full width.
        double tmpLeft = left;
        left = size.width - right;
        right = size.width - tmpLeft;
      }

      void drawCorner(Offset start, Offset mid, Offset end) {
        final path = Path();
        path.moveTo(start.dx, start.dy);
        path.quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
        canvas.drawPath(path, basePaint);
        canvas.drawPath(path, glowPaint);
      }

      // Top-left
      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top),
        Offset(left + cornerCurve, top),
      );
      drawCorner(
        Offset(left + cornerCurve, top),
        Offset(left + cornerLength, top),
        Offset(left + cornerLength, top),
      );

      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top + cornerLength),
        Offset(left, top + cornerLength),
      );

      // Top-right
      drawCorner(
        Offset(right - cornerCurve, top),
        Offset(right, top),
        Offset(right, top + cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, top),
        Offset(right - cornerLength, top),
        Offset(right - cornerCurve, top),
      );

      // Bottom-left
      drawCorner(
        Offset(left, bottom - cornerCurve),
        Offset(left, bottom),
        Offset(left + cornerCurve, bottom),
      );
      drawCorner(
        Offset(left + cornerCurve, bottom),
        Offset(left + cornerLength, bottom),
        Offset(left + cornerLength, bottom),
      );

      // Bottom-right
      drawCorner(
        Offset(right - cornerCurve, bottom),
        Offset(right, bottom),
        Offset(right, bottom - cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, bottom),
        Offset(right - cornerLength, bottom),
        Offset(right - cornerCurve, bottom),
      );
    }
  }

  // The glow alpha changes on every vsync while a face is on screen, so there is
  // never a frame where the previous painting is still valid.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
