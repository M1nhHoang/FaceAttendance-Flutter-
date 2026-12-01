import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';

/// Two or more views of the same data, as one control: a grey track with the
/// chosen half lifted out of it in white. "Lịch sử" and "Vi phạm" at the top of
/// the history tab are one.
///
/// It is as wide as it is given. On a phone that is the page; on a tablet the
/// boards put it in a 280 wide box next to the title. Each half is 38 tall inside
/// a 3 pixel track, so the control is 44.
class AzSegmented extends StatelessWidget {
  const AzSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  static const double segmentHeight = 38;
  static const double trackPadding = 3;
  static const double gap = 2;

  /// The whole control: a segment and the track around it.
  static const double height = segmentHeight + trackPadding * 2;

  static const double _trackRadius = 12;
  static const double _segmentRadius = 9;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(trackPadding),
      decoration: BoxDecoration(
        color: AppPalette.track,
        borderRadius: BorderRadius.circular(_trackRadius),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: gap),
            Expanded(
              child: _Segment(
                label: labels[i],
                selected: i == selected,
                onTap: () => onChanged(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AzSegmented._segmentRadius);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            height: AzSegmented.segmentHeight,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppPalette.surface : null,
              borderRadius: radius,
              boxShadow: selected ? AppPalette.segment : null,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: selected ? AppType.segmentSelected : AppType.segment,
            ),
          ),
        ),
      ),
    );
  }
}
