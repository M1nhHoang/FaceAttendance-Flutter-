import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_typography.dart';

class AzNavItem {
  const AzNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// The bottom bar from the Figma frames: a white sheet with 30pt top corners,
/// lifted off the content, three or four tabs, active tab in [AppColors.accent].
///
/// It takes its items as a list and reports the index *into that list*. The v1
/// bars hard-coded four items and then gated the taps, so an employee could
/// highlight a tab that did nothing; building the list per role instead means
/// the index and the destination cannot drift apart.
class AzBottomNav extends StatelessWidget {
  const AzBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<AzNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    // The home-indicator inset. Without it the labels sit under the gesture bar
    // on a modern handset.
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.only(
            top: AppSpace.md,
            bottom: AppSpace.sm + bottomInset,
          ),
          decoration: const BoxDecoration(
            // Near-opaque rather than opaque: the attendance tab sits on a
            // photograph and a hard white edge cuts the image in half.
            color: Color(0xF2FFFFFF),
            border: Border(top: BorderSide(color: AppColors.borderFaint)),
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _Tab(
                    item: items[i],
                    selected: i == currentIndex,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.selected, required this.onTap});

  final AzNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : AppColors.inkDisabled;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? item.activeIcon : item.icon,
                size: 24,
                color: color,
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: selected ? AppText.navLabelActive : AppText.navLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
