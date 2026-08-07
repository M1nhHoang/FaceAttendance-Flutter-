import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';

/// The translucent panels that sit on the photographic background.
///
/// Two weights, and they are not interchangeable:
///
/// * [AzGlassCard] — white at 40%, no blur of its own. The auth card. Text on
///   it is dark and the photograph stays legible through it.
/// * [AzGlassPanel] — `#EFEFF0` at 80% over a real backdrop blur. The app bar
///   and the clock card on the attendance screen: nearly opaque, because a
///   readout has to be readable over whatever the camera happened to see.
class AzGlassCard extends StatelessWidget {
  const AzGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.xxl),
    this.radius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final r =
        radius ??
        (AppBreakpoint.isTablet(context) ? AppRadius.xl : AppRadius.lg);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.glassCard,
        borderRadius: BorderRadius.circular(r),
      ),
      child: child,
    );
  }
}

/// A frosted panel with its own backdrop blur.
///
/// The blur is real work on every frame, so this clips to its own rounded rect
/// and nothing wider: a `BackdropFilter` without a clip samples the whole layer
/// beneath it and gets noticeably expensive on the attendance screen, which
/// already rebuilds once a second.
class AzGlassPanel extends StatelessWidget {
  const AzGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.xl),
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.xxl)),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: AppColors.glassBlur,
          sigmaY: AppColors.glassBlur,
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: AppColors.glassPanel,
            borderRadius: borderRadius,
          ),
          child: child,
        ),
      ),
    );
  }
}
