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

  const AuthImage({
    super.key,
    required this.url,
    this.size = 48,
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.person,
    this.circle = true,
    this.fallback,
  });

  /// The enrolled face of one employee.
  factory AuthImage.face(
    int employeeId, {
    Key? key,
    double size = 48,
    bool circle = true,
    Widget? fallback,
  }) =>
      AuthImage(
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
  }) =>
      AuthImage(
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
  }) =>
      AuthImage(
        key: key,
        url: Api.attendance.checkPhotoUrl(logId),
        size: size,
        circle: circle,
        fallbackIcon: Icons.photo_camera_outlined,
        fallback: fallback,
      );

  @override
  Widget build(BuildContext context) {
    final image = Image.network(
      url.toString(),
      headers: Api.client.imageHeaders,
      width: size,
      height: size,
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
      return SizedBox(width: size, height: size, child: fallback);
    }
    return Container(
      width: size,
      height: size,
      // Opaque on purpose: these sit on lavender and photographic backgrounds,
      // and a translucent disc lets the backdrop show through behind the
      // spinner.
      color: AppColors.subtle,
      alignment: Alignment.center,
      child: spinning
          ? SizedBox(
              width: size * 0.4,
              height: size * 0.4,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(fallbackIcon, size: size * 0.6, color: AppColors.inkFaint),
    );
  }
}
