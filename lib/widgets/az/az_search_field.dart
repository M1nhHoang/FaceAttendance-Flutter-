import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon.dart';
import 'az_icons.dart';

/// The search box of a tablet's page header: a magnifying glass and a line of
/// text, 40 tall, in a white box with a grey border.
///
/// A phone has a button instead that opens this; see the boards for the history
/// and staff screens. The widget is as wide as it is given.
class AzSearchField extends StatelessWidget {
  const AzSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.focusNode,
    this.autofocus = false,
    this.fieldKey,
  });

  final TextEditingController controller;

  /// The prompt: "Tìm theo tên".
  final String hint;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final bool autofocus;

  /// The key of the text field inside the box. A page that shows a search box in
  /// two places, and swaps one for the other when its window crosses a width,
  /// gives both the same `GlobalKey`, so that the field keeps its focus, its
  /// keyboard and its cursor through the swap (Nhân sự, S7).
  final Key? fieldKey;

  static const double height = 40;

  /// What a search box does with a touch anywhere else on the screen: it lets the
  /// keyboard go.
  ///
  /// Flutter keeps a field's focus, and so the keyboard, when a finger touches
  /// something outside the field on a phone or a tablet; it lets go for a mouse or a
  /// pen only, to follow the platforms. Nothing in the app said otherwise, so a
  /// keyboard opened for a search stayed over the list it narrowed, and only the
  /// keyboard's own search key or Android's back button closed it (2026-12-17). The
  /// touch still reaches what it touched: a person tapped in the list opens as well,
  /// and a drag that scrolls the list starts with this touch too. Another text field
  /// is not "outside": text fields share one tap region, so moving between them does
  /// not drop the keyboard in between.
  static void releaseFocus(PointerDownEvent event) =>
      FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    // The whole box counts as the field for a touch: one on the magnifier or the
    // margin around the text keeps the keyboard.
    return TextFieldTapRegion(
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppPalette.lineStrong),
        ),
        child: Row(
          children: [
            const AzIcon(AzIcons.search, size: 18, color: AppPalette.ink4),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                onChanged: onChanged,
                onTapOutside: releaseFocus,
                textInputAction: TextInputAction.search,
                cursorColor: AppPalette.accent,
                style: AppType.body,
                // Every border is switched off by name. The app's theme gives an
                // input an outline through `enabledBorder`, which wins over
                // `border`, so `InputBorder.none` on its own would still draw it.
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: AppType.body.copyWith(color: AppPalette.ink4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
