import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';

/// The colour of an [AzTag]. The names are the boards' colours; which one a
/// state gets is the screen's decision.
///
/// Where the boards use each:
///
/// * [red] a violation: "3 vi phạm", "Vắng", "Về sớm 37p".
/// * [yellow] a half-violation: "Thiếu giờ ra".
/// * [amber] a person to look at: "Chưa có khuôn mặt".
/// * [green] a good state: "Đã đăng ký".
/// * [blue] a group: "AZ".
/// * [gray] a plain fact: an employee code, "Đã vô hiệu hoá".
enum AzTagTone { red, yellow, amber, green, blue, gray }

extension on AzTagTone {
  Color get fill => switch (this) {
    AzTagTone.red => AppPalette.dangerFill,
    AzTagTone.yellow => AppPalette.warnFill,
    AzTagTone.amber => AppPalette.warnSoft,
    AzTagTone.green => AppPalette.okSoft,
    AzTagTone.blue => AppPalette.accentSoft,
    AzTagTone.gray => AppPalette.fill,
  };

  Color get ink => switch (this) {
    AzTagTone.red => AppPalette.danger,
    AzTagTone.yellow => AppPalette.warnInk,
    AzTagTone.amber => AppPalette.warn,
    AzTagTone.green => AppPalette.ok,
    AzTagTone.blue => AppPalette.accentInk,
    AzTagTone.gray => AppPalette.ink2,
  };
}

/// A small status label: a tinted pill with a word or two in it.
///
/// Draws nothing for an empty label. The server declines to characterise some days
/// and some people, and a coloured blob with no word in it says nothing; callers
/// can pass the text straight through without checking it.
///
/// Every tone is paired with words and never stands alone, because a red pill and
/// a yellow pill are the same pill to someone who cannot tell the two apart.
class AzTag extends StatelessWidget {
  const AzTag(
    this.label, {
    super.key,
    this.tone = AzTagTone.gray,
    this.compact = false,
  });

  final String label;
  final AzTagTone tone;

  /// 8 either side instead of 10: the tags in a profile header and a list row.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: 2),
      decoration: BoxDecoration(
        color: tone.fill,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppType.tag.copyWith(color: tone.ink),
      ),
    );
  }
}
