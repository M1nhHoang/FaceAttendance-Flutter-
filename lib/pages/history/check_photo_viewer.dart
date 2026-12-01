import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../theme/app_system_bars.dart';
import '../../widgets/widgets.dart';
import 'check_text.dart';

/// Opens the picture of a check at a size somebody can judge it by, over the page
/// (decision D108). It is the web page's `openLightbox`: the whole frame when the check
/// kept one, the face alone when it did not or the frame cannot be read, and a short
/// sentence when neither can.
///
/// [label] is what the check is called where it was tapped ("Vào", "Ra", "Lượt chấm
/// công") and [workDate] the day it belongs to, so that a check made after midnight
/// carries its small "+1".
///
/// The page is not opaque, though it paints black over everything. An opaque page turns
/// off the tickers of the pages under it, and the lists read their month again when
/// their tickers come back, which they take for the tab being shown again: closing a
/// picture would have read the month (the grid is 185 KB) and the checks of the open day
/// again, and a small picture would have flashed (verifier, S4 and S5).
Future<void> showCheckPhoto(
  BuildContext context, {
  required TimeCheck check,
  required String label,
  required DateTime workDate,
}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) =>
          CheckPhotoViewer(check: check, label: label, workDate: workDate),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// The picture of one check on a black page, with what the check is called and the
/// time it was made above it, and a button that closes it.
///
/// Nothing but the picture and that: no score and no caption. The picture can be
/// pinched and moved, because what tells an honest check from a staged one is often at
/// the edge of the frame.
class CheckPhotoViewer extends StatelessWidget {
  const CheckPhotoViewer({
    super.key,
    required this.check,
    required this.label,
    required this.workDate,
  });

  final TimeCheck check;
  final String label;
  final DateTime workDate;

  /// Light icons on the black page, whatever page set the style last: in the status
  /// bar, and in the system's navigation bar, which the page runs under on every
  /// Android ([AppSystemBars.navigationOnDark], decision D145). The frame below asks
  /// for dark buttons again when the page closes.
  static final SystemUiOverlayStyle _systemBars = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor:
        AppSystemBars.navigationOnDark.systemNavigationBarColor,
    systemNavigationBarIconBrightness:
        AppSystemBars.navigationOnDark.systemNavigationBarIconBrightness,
  );

  /// The pictures to try, in order: the whole frame, when the check has one, then the
  /// face.
  List<Uri> get _sources => [
    if (check.hasFrame) Api.attendance.checkFrameUrl(check.id),
    Api.attendance.checkPhotoUrl(check.id),
  ];

  @override
  Widget build(BuildContext context) {
    final titleStyle = AppType.bodyStrong.copyWith(color: Colors.white);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _systemBars,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: '$label · ${check.timeShort}',
                          children: [
                            if (check.isNextDay(workDate))
                              AzClock.markSpan(titleStyle),
                          ],
                        ),
                        style: titleStyle,
                      ),
                    ),
                    AzIconTile(
                      icon: AzIcons.close,
                      label: 'Đóng',
                      style: AzIconTileStyle.plain,
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Semantics(
                  image: true,
                  label: 'Ảnh khuôn mặt lúc chấm công',
                  child: InteractiveViewer(
                    maxScale: 5,
                    // Expand, so that `contain` enlarges a small picture to the room
                    // there is instead of drawing it at its own size in the middle.
                    child: SizedBox.expand(child: _Photo(sources: _sources)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first of [sources] that can be read, or a sentence when none can.
class _Photo extends StatelessWidget {
  const _Photo({required this.sources});

  final List<Uri> sources;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) {
      return Center(
        child: Text(
          'Không tải được ảnh.',
          style: AppType.body.copyWith(color: Colors.white),
        ),
      );
    }
    return Image.network(
      sources.first.toString(),
      headers: Api.client.imageHeaders,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(
              child: SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.white,
                ),
              ),
            ),
      // The next one, or the sentence. A picture that is not there (a check from
      // before the frame was kept) is not worth more than that.
      errorBuilder: (context, error, stack) =>
          _Photo(sources: sources.sublist(1)),
    );
  }
}
