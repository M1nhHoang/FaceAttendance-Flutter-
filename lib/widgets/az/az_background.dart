import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// The photographic backdrop from the Figma auth and attendance frames: a
/// full-bleed photograph under a 50% `#916FFF` wash and a 10px blur.
///
/// Only the screens the design actually draws this way should use it — the auth
/// screens and the attendance tab. A list or a form gets [AppColors.canvas]
/// instead, because a frosted panel over a photograph is the point and a
/// frosted panel over a white page is just grey.
class AzBackground extends StatelessWidget {
  const AzBackground({
    super.key,
    required this.child,
    this.dim = 0,
  });

  final Widget child;

  /// Extra black laid over the wash, 0..1. The attendance screen reads white
  /// text directly on the photo in places, and a bright photograph does not
  /// always give that enough contrast on its own.
  final double dim;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      // Behind the photograph, so the flat brand colour shows for the frame or
      // two before the asset decodes rather than a white flash.
      decoration: const BoxDecoration(color: AppColors.brandDeep),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/brand/auth_bg.jpg',
            fit: BoxFit.cover,
            // The wash and the blur make detail irrelevant, so let the decoder
            // throw most of the pixels away instead of holding a full-size
            // bitmap for a background nobody looks at.
            cacheWidth: 828,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          ),
          BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: AppColors.glassBlur,
              sigmaY: AppColors.glassBlur,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(
                  alpha: AppColors.bgWashOpacity,
                ),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          if (dim > 0)
            ColoredBox(color: Colors.black.withValues(alpha: dim)),
          child,
        ],
      ),
    );
  }
}
