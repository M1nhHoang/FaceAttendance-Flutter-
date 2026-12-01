import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_dimens.dart';
import '../../theme/app_layout.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_type.dart';
import 'az_icon_tile.dart';
import 'az_icons.dart';
import 'az_keep_focus.dart';

/// A sheet rising from the bottom of the screen: white, 24 radius on the top
/// corners, a small handle, content 20 in from each side.
///
/// This is only the frame. Wrapped around whatever the sheet says, it supplies
/// what the boards draw the same way on every phone sheet: the handle, the
/// padding, scrolling when the content is taller than the window, and room for
/// the keyboard and the home indicator below. Use [showAzSheet] to open one.
class AzSheetFrame extends StatelessWidget {
  const AzSheetFrame({super.key, required this.child});

  /// Laid out in a column that stretches it to the sheet's width. Put the gaps
  /// the board has (16 between blocks) in it yourself: `Column(spacing: 16)`.
  final Widget child;

  static const double radius = 24;

  /// The board's empty strip under the last row (boards 9 and 17).
  static const double bottomGap = 24;

  @override
  Widget build(BuildContext context) {
    // What is below the content: the board's 24, or the system's own inset when
    // that is more. A phone's gesture bar is drawn in that strip and takes none
    // of it, so the two are not added; a three-button bar, at 48, is taller
    // than the strip and leaves the rows clear of itself. It is the rule of the
    // bottom bar (decision D19). The keyboard is a different case: it sits
    // under the whole sheet, so the sheet rises by its height and keeps the 24.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final system = MediaQuery.viewPaddingOf(context).bottom;
    final below = keyboard > 0
        ? bottomGap + keyboard
        : math.max(bottomGap, system);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, 8, 20, below),
      decoration: const BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppPalette.lineStrong,
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Flexible(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}

/// Opens a bottom sheet around whatever [builder] returns.
///
/// The dim behind it is the boards' (`#101828` at 45%), not Material's default,
/// and the sheet is no wider than a reading column, so on a tablet that is shown
/// one it does not stretch across the whole screen.
///
/// [enableDrag] false keeps the sheet from being pulled down to close it. A pull
/// closes the route with a plain `Navigator.pop`, which a `PopScope` does not see,
/// so a sheet that must not close for a while (a question whose answer the server
/// is giving) cannot be held open by one and says so here instead. The barrier and
/// the Back key still go through `maybePop`, which a `PopScope` does hold back.
Future<T?> showAzSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: AppPalette.scrim,
    enableDrag: enableDrag,
    showDragHandle: false,
    // The theme's sheet shape has a 30 radius and would clip the 24 this frame
    // draws, so the shape is restated at 24.
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzSheetFrame.radius),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: AppBreakpoint.maxContentWidth),
    builder: (context) => AzSheetFrame(child: builder(context)),
  );
}

/// A dialog's content: a white header with the title, a body on the page colour,
/// and a white footer of buttons.
///
/// The close button is part of the header. It closes the dialog unless [onClose]
/// says otherwise, which a form with unsaved changes would.
class AzDialogFrame extends StatelessWidget {
  const AzDialogFrame({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.onClose,
    this.compactWhenLow = false,
    this.scrollsHeader = false,
  });

  final String title;

  /// Under the title: whose password this is, for one.
  final String? subtitle;

  /// Scrolls when the dialog is taller than the window.
  final Widget body;

  /// The footer's buttons, right-aligned with 8 between them. No footer when
  /// empty.
  final List<Widget> actions;
  final VoidCallback? onClose;

  /// For a form with boxes to type in. A tablet held sideways is 601 dp high and its
  /// keyboard takes 300 of them or more, and the header (82) and the footer (76) keep
  /// their height: what scrolls between them is left about 30, which shows half of
  /// the box that is being typed in. A dialog with this on and less than [lowHeight]
  /// to stand in drops the subtitle and uses less padding above, below and around
  /// the body, and the body keeps about 100. It is the same widgets in the same
  /// places, so what was typed and the focus stay when the keyboard comes and goes.
  /// Off by default: the boards draw one dialog, and a list in a dialog never meets
  /// the keyboard.
  final bool compactWhenLow;

  /// Under this much room (what the window leaves the dialog) [compactWhenLow]
  /// takes effect. A dialog on a tablet 601 dp high has 513 without the keyboard.
  static const double lowHeight = 360;

  /// For a form with boxes to type in, another answer to the keyboard of a tablet held
  /// sideways than [compactWhenLow]: the header is the first thing in the part that
  /// scrolls, so that only the footer keeps its place, and the box that has the focus
  /// is kept in sight while the keyboard comes and goes ([AzKeepFocusInView]).
  ///
  /// The office tablet on its side with its keyboard up leaves a dialog about 240 dp. A
  /// header of 85 and a footer of 77 that stay put leave the boxes about 80, less than
  /// one box with its label and its error; with the header in the part that scrolls,
  /// they have all that the footer leaves. Where the window has room for everything
  /// nothing scrolls, and the dialog is drawn exactly as without it. It is the frame the
  /// forms of S5 were given on their own (decision D116), as an option of this one; it
  /// takes the place of [compactWhenLow] when both are set. Off by default.
  final bool scrollsHeader;

  @override
  Widget build(BuildContext context) {
    if (scrollsHeader) return AzKeepFocusInView(child: _scrolling(context));
    if (!compactWhenLow) return _frame(context, compact: false);
    return LayoutBuilder(
      builder: (context, constraints) =>
          _frame(context, compact: constraints.maxHeight < lowHeight),
    );
  }

  Widget _frame(BuildContext context, {required bool compact}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: compact
              ? const EdgeInsets.fromLTRB(24, 12, 24, 8)
              : const EdgeInsets.fromLTRB(24, 20, 24, 16),
          decoration: const BoxDecoration(
            color: AppPalette.surface,
            border: Border(bottom: BorderSide(color: AppPalette.line)),
          ),
          child: Row(
            // Alone, the title is 28 high beside a button of 36: it is centred on it.
            crossAxisAlignment: compact
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppType.dialogTitle),
                    if (!compact && subtitle != null && subtitle!.isNotEmpty)
                      Text(subtitle!, style: AppType.dialogSubtitle),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AzIconTile(
                icon: AzIcons.close,
                label: 'Đóng',
                style: AzIconTileStyle.filled,
                onPressed: onClose ?? () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: compact
                ? const EdgeInsets.fromLTRB(24, 8, 24, 12)
                : const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: body,
          ),
        ),
        if (actions.isNotEmpty)
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: compact ? 8 : 16,
            ),
            decoration: const BoxDecoration(
              color: AppPalette.surface,
              border: Border(top: BorderSide(color: AppPalette.line)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            ),
          ),
      ],
    );
  }

  /// The frame of [scrollsHeader]: the header and the body in one scroll view, the
  /// footer under it. The header, the body's padding and the footer are those of
  /// [_frame] when it is not compact, so that a window with room draws the same dialog.
  Widget _scrolling(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  decoration: const BoxDecoration(
                    color: AppPalette.surface,
                    border: Border(bottom: BorderSide(color: AppPalette.line)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: AppType.dialogTitle),
                            if (subtitle != null && subtitle!.isNotEmpty)
                              Text(subtitle!, style: AppType.dialogSubtitle),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AzIconTile(
                        icon: AzIcons.close,
                        label: 'Đóng',
                        style: AzIconTileStyle.filled,
                        onPressed:
                            onClose ?? () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                  child: body,
                ),
              ],
            ),
          ),
        ),
        if (actions.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              color: AppPalette.surface,
              border: Border(top: BorderSide(color: AppPalette.line)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Opens a dialog in the middle of the screen around whatever [builder] returns,
/// usually an [AzDialogFrame].
///
/// [width] is the board's: 440 for a short form, 560 for a long one. On a window
/// narrower than that it gives way, keeping 24 clear at each side and 32 above
/// and below.
///
/// [tightWithKeyboard] keeps 8 above and below instead of 32 while the keyboard is
/// up, for a form: the keyboard of a tablet held sideways leaves the dialog a few
/// hundred dp, and the 48 that this gives back go to the body (see
/// [AzDialogFrame.compactWhenLow]).
Future<T?> showAzDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double width = 440,
  bool tightWithKeyboard = false,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: AppPalette.scrim,
    builder: (context) {
      // Asked here and not inside the Dialog, which takes the insets off for what
      // it holds.
      final tight =
          tightWithKeyboard && MediaQuery.viewInsetsOf(context).bottom > 0;
      return Dialog(
        // The Dialog itself is invisible and square; the box inside draws the
        // colour, the 20 radius and the shadow. The theme's dialog shape (24) is
        // overridden so that nothing clips the box to a different corner.
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        clipBehavior: Clip.none,
        insetPadding: EdgeInsets.symmetric(
          horizontal: 24,
          vertical: tight ? 8 : 32,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppPalette.page,
              borderRadius: BorderRadius.circular(20),
              boxShadow: AppPalette.dialog,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: builder(context),
            ),
          ),
        ),
      );
    },
  );
}

/// Opens [dialog] on a tablet and [sheet] on a phone.
///
/// The two are separate builders because the boards draw them differently, not
/// only in a different frame: a phone's sheet puts the title inline and ends in
/// one full-width button, a tablet's dialog has a header with a close button and
/// a footer with two. [asDialog] overrides the choice for the case where the
/// screen already knows better; a list and its detail that cannot stand side by
/// side pass `false` on a tablet and open the detail as a sheet, the way a phone
/// does. [enableDrag] is the sheet's (see [showAzSheet]); a dialog has nothing to
/// pull.
Future<T?> showAzSheetOrDialog<T>({
  required BuildContext context,
  required WidgetBuilder sheet,
  required WidgetBuilder dialog,
  double dialogWidth = 440,
  bool? asDialog,
  bool enableDrag = true,
}) {
  final useDialog = asDialog ?? AppLayout.of(context).usesDialogs;
  return useDialog
      ? showAzDialog<T>(context: context, builder: dialog, width: dialogWidth)
      : showAzSheet<T>(
          context: context,
          builder: sheet,
          enableDrag: enableDrag,
        );
}
