import 'package:flutter/material.dart';

import '../api/api.dart';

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

  const AuthImage({
    super.key,
    required this.url,
    this.size = 48,
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.person,
    this.circle = true,
  });

  /// The enrolled face of one employee.
  factory AuthImage.face(
    int employeeId, {
    Key? key,
    double size = 48,
    bool circle = true,
  }) =>
      AuthImage(
        key: key,
        url: Api.employees.faceImageUrl(employeeId),
        size: size,
        circle: circle,
      );

  /// The evidence photo behind one check.
  factory AuthImage.check(
    int logId, {
    Key? key,
    double size = 48,
    bool circle = true,
  }) =>
      AuthImage(
        key: key,
        url: Api.attendance.checkPhotoUrl(logId),
        size: size,
        circle: circle,
        fallbackIcon: Icons.photo_camera_outlined,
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

  Widget _placeholder({bool spinning = false}) => Container(
        width: size,
        height: size,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: spinning
            ? SizedBox(
                width: size * 0.4,
                height: size * 0.4,
                child: const CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(fallbackIcon, size: size * 0.6, color: Colors.grey.shade500),
      );
}
