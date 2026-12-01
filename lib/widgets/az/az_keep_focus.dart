import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'az_text_box.dart';

/// Keeps the box that has the focus in sight when the window leaves the boxes of a form
/// less room: the keyboard comes up, the tablet is turned, the dialog shrinks.
///
/// Flutter scrolls a box to show its caret when the keyboard rises, and that is not
/// enough in a dialog. The dialog follows the keyboard a moment behind (its padding is
/// animated), so the last time the caret is looked for the dialog still has the room it
/// had, and when it has shrunk nothing looks again: the form opens with its box under
/// the fold (the shots of S5 on the office tablet held sideways, decisions D117 and
/// D118, where this was first worked out, in `day_actions.dart`).
///
/// It looks again in two ways, as that form does:
///
/// * A scroll view under this widget says each time its size changes. When it has
///   become shorter (the dialog follows the keyboard a step a frame) the box goes back
///   to the foot of what is left at once, so it is in view when the dialog has its
///   final size however late the frames come. Only a shorter one moves it: a person who
///   scrolls up to read the header is not pulled back.
/// * A quarter of a second after the window last changed it looks once more, for a
///   scroll view that is not under this widget: the sheet of a phone has its own around
///   what it shows, and says nothing here.
///
/// "The box" is the whole [AzTextBox], its label above and its error under it, and only
/// when it is not wholly in view; when it is taller than the room there is, the field
/// itself. Nothing moves for a box that is in view, nor for a focus outside this widget.
class AzKeepFocusInView extends StatefulWidget {
  const AzKeepFocusInView({super.key, required this.child});

  final Widget child;

  /// How long after the last change of the window it looks once more.
  static const Duration settle = Duration(milliseconds: 250);

  @override
  State<AzKeepFocusInView> createState() => _AzKeepFocusInViewState();
}

class _AzKeepFocusInViewState extends State<AzKeepFocusInView>
    with WidgetsBindingObserver {
  Timer? _settle;

  /// The room the scroll view below had when it last said so.
  double? _room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settle?.cancel();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    _settle?.cancel();
    _settle = Timer(AzKeepFocusInView.settle, () {
      if (mounted) azRevealFocusedBox(context);
    });
  }

  bool _onScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final room = notification.metrics.viewportDimension;
    final before = _room;
    _room = room;
    if (before != null && room < before - 0.5) {
      azRevealFocusedBox(context, animate: false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onScrollMetrics,
      child: widget.child,
    );
  }
}

/// Brings the box that has the focus into view, when the focus is somewhere under
/// [within]: see [AzKeepFocusInView] for what "the box" is. [animate] false moves at
/// once, for a frame that has just been laid out with less room.
void azRevealFocusedBox(BuildContext within, {bool animate = true}) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null || !focused.mounted || !within.mounted) return;
  BuildContext? box;
  var inside = false;
  focused.visitAncestorElements((element) {
    if (box == null && element.widget is AzTextBox) box = element;
    if (identical(element, within)) {
      inside = true;
      return false;
    }
    return true;
  });
  if (!inside) return;
  azReveal(box ?? focused, fallback: focused, animate: animate);
}

/// Brings the first box under [within] that has an error into view, after the frame
/// that draws the error: a form that refused to be sent says why under a box that may
/// be below the fold, or above it.
void azRevealFirstError(BuildContext within) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!within.mounted) return;
    BuildContext? first;
    void visit(Element element) {
      if (first != null) return;
      final widget = element.widget;
      final error = switch (widget) {
        AzTextBox(:final errorText) => errorText,
        AzSelectBox(:final errorText) => errorText,
        _ => null,
      };
      if (error != null && error.isNotEmpty) {
        first = element;
        return;
      }
      element.visitChildElements(visit);
    }

    within.visitChildElements(visit);
    final found = first;
    if (found != null) azReveal(found);
  });
}

/// Scrolls the scroll view that holds [target] so that the whole of it is in view, the
/// least that does it: a target below what shows goes to the foot of it, one above to
/// the top. Nothing moves when it is in view. When [target] is taller than the room
/// there is, [fallback] is brought into view instead, if there is one.
void azReveal(
  BuildContext target, {
  BuildContext? fallback,
  bool animate = true,
}) {
  if (!target.mounted) return;
  final found = target.findRenderObject();
  final scrollable = Scrollable.maybeOf(target);
  if (found is! RenderBox || !found.attached || scrollable == null) return;
  final position = scrollable.position;
  if (!position.hasViewportDimension) return;
  var box = found;
  if (box.size.height > position.viewportDimension && fallback != null) {
    final other = fallback.findRenderObject();
    if (other is RenderBox && other.attached) box = other;
  }
  final viewport = RenderAbstractViewport.maybeOf(box);
  if (viewport == null) return;

  // The offset that puts the top of the box at the top of what shows, and the one that
  // puts its foot at the foot. For a box that fits, it is wholly in view between them.
  final atTop = viewport.getOffsetToReveal(box, 0).offset;
  final atFoot = viewport.getOffsetToReveal(box, 1).offset;
  final now = position.pixels;
  double? to;
  if (atTop <= atFoot) {
    // Taller than the room: its top is what is shown.
    if ((now - atTop).abs() > 0.5) to = atTop;
  } else if (now > atTop + 0.5) {
    to = atTop;
  } else if (now < atFoot - 0.5) {
    to = atFoot;
  }
  if (to == null) return;
  final clamped = to.clamp(position.minScrollExtent, position.maxScrollExtent);
  if ((clamped - now).abs() <= 0.5) return;
  if (animate) {
    position.animateTo(
      clamped,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
    );
  } else {
    position.jumpTo(clamped);
  }
}
