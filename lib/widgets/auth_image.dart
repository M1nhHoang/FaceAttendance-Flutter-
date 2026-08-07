import 'package:flutter/material.dart';

import '../api/api.dart';
import '../theme/app_colors.dart';

/// An image served by an authenticated endpoint.
///
/// Photos are their own endpoints in v2 -- `GET /checks/<id>/photo` and
/// `GET /employees/<id>/face` answer with `image/jpeg`. They need the Bearer
/// header like every other route, and the token is deliberately not accepted in
/// the query string, so a bare `Image.network(url)` gets a 401.
///
/// A 404 here is normal and not an error to shout about: a check may have no
/// photo, and five real employees have a face enrolled with no stored image at
/// all. Both fall back to [fallbackIcon].
class AuthImage extends StatelessWidget {
  final Uri url;
  final double size;
  final BoxFit fit;
  final IconData fallbackIcon;
  final bool circle;

  /// Shown instead of [fallbackIcon] when there is no photo -- initials, say.
  /// It replaces only the "no image" state; the loading state stays a spinner
  /// either way, so a slow network does not flash a wrong-looking identity.
  final Widget? fallback;

  /// Take the space given instead of a [size]-square box.
  ///
  /// Every other use here is a thumbnail with a width the row has already
  /// budgeted for, which is why [size] is normally both dimensions. A frame
  /// being examined is the opposite case: its own proportions are the content,
  /// and the parent decides how much room that gets.
  final bool expand;

  const AuthImage({
    super.key,
    required this.url,
    this.size = 48,
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.person,
    this.circle = true,
    this.fallback,
    this.expand = false,
  });

  /// The enrolled face of one employee.
  factory AuthImage.face(
    int employeeId, {
    Key? key,
    double size = 48,
    bool circle = true,
    Widget? fallback,
  }) => AuthImage(
    key: key,
    url: Api.employees.faceImageUrl(employeeId),
    size: size,
    circle: circle,
    fallback: fallback,
  );

  /// The enrolled face of somebody a kiosk has just checked in.
  ///
  /// Same picture as [AuthImage.face], reached by the one route a station's
  /// credentials open -- see `AttendanceEndpoints.stationFaceUrl`.
  factory AuthImage.stationFace(
    int employeeId, {
    Key? key,
    double size = 48,
    bool circle = true,
    Widget? fallback,
  }) => AuthImage(
    key: key,
    url: Api.attendance.stationFaceUrl(employeeId),
    size: size,
    circle: circle,
    fallback: fallback,
  );

  /// The evidence photo behind one check.
  factory AuthImage.check(
    int logId, {
    Key? key,
    double size = 48,
    bool circle = true,
    Widget? fallback,
  }) => AuthImage(
    key: key,
    url: Api.attendance.checkPhotoUrl(logId),
    size: size,
    circle: circle,
    fallbackIcon: Icons.photo_camera_outlined,
    fallback: fallback,
  );

  /// The whole scene behind one check, drawn to fit whatever space it is given.
  ///
  /// [expand] rather than a [size], because this one is looked AT rather than
  /// glanced at in a row: the point of keeping the background is that somebody
  /// can study it, and squaring a 4:3 frame into a 48-pixel disc would throw
  /// away the same edges the crop already threw away once.
  factory AuthImage.checkFrame(
    int logId, {
    Key? key,
    Widget? fallback,
  }) => AuthImage(
    key: key,
    url: Api.attendance.checkFrameUrl(logId),
    expand: true,
    fit: BoxFit.contain,
    circle: false,
    fallbackIcon: Icons.image_not_supported_outlined,
    fallback: fallback,
  );

  @override
  Widget build(BuildContext context) {
    final image = Image.network(
      url.toString(),
      headers: Api.client.imageHeaders,
      width: expand ? null : size,
      height: expand ? null : size,
      fit: fit,
      // Not an error state the user needs to see: there is simply no photo.
      errorBuilder: (context, error, stack) => _placeholder(),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(spinning: true),
    );
    return circle ? ClipOval(child: image) : image;
  }

  Widget _placeholder({bool spinning = false}) {
    if (!spinning && fallback != null) {
      // Sized by the caller. It still gets clipped by the ClipOval above, so a
      // square fallback cannot poke out of a round avatar.
      return expand
          ? Center(child: fallback)
          : SizedBox(width: size, height: size, child: fallback);
    }
    // In [expand] mode the box has no size of its own to draw, so the glyph is
    // given a fixed one rather than a fraction of a `size` that is not in use.
    final glyph = expand ? 48.0 : size * 0.6;
    final spinner = expand ? 32.0 : size * 0.4;
    return Container(
      width: expand ? null : size,
      height: expand ? null : size,
      // Opaque on purpose: these sit on lavender and photographic backgrounds,
      // and a translucent disc lets the backdrop show through behind the
      // spinner.
      color: AppColors.subtle,
      alignment: Alignment.center,
      child: spinning
          ? SizedBox(
              width: spinner,
              height: spinner,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(fallbackIcon, size: glyph, color: AppColors.inkFaint),
    );
  }
}
