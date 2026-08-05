import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../auth_image.dart';

/// An employee's face, or their initials when there is no photo.
///
/// Wraps [AuthImage] rather than replacing it: the photo lives behind an
/// authenticated endpoint and only [AuthImage] attaches the Bearer header. What
/// this adds is the fallback — initials on a tinted disc read as a person,
/// where the bare grey person-glyph made every unenrolled employee look like a
/// loading failure.
class AzAvatar extends StatelessWidget {
  const AzAvatar({
    super.key,
    required this.employeeId,
    required this.name,
    this.size = 44,
    this.hasPhoto = true,
  });

  /// Null renders the initials without ever hitting the network — for a person
  /// who is known not to have an enrolled face.
  final int? employeeId;

  /// Used for the initials and for the semantic label.
  final String name;

  final double size;

  /// False skips the request entirely. Cheaper than letting it 404 per row.
  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    if (employeeId == null || !hasPhoto) return _initials();

    return AuthImage.face(
      employeeId!,
      size: size,
      fallback: _initials(),
    );
  }

  Widget _initials() {
    return Container(
      height: size,
      width: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.subtle,
        shape: BoxShape.circle,
      ),
      child: Text(
        _initialsOf(name),
        style: AppText.headingSm.copyWith(
          fontSize: size * 0.36,
          color: AppColors.inkFaint,
        ),
      ),
    );
  }

  /// Last two words, which for a Vietnamese name is the given name and the
  /// middle name — the part people are actually addressed by. "Nguyễn Văn An"
  /// gives "VA", not "NV".
  static String _initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts[parts.length - 2].characters.first +
            parts.last.characters.first)
        .toUpperCase();
  }
}
