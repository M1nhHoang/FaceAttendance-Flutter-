import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/widgets.dart';
import 'admin_day_view.dart';
import 'admin_violations_view.dart';
import 'attendance_changes.dart';
import 'company_month_cache.dart';
import 'history_export.dart';
import 'history_export_form.dart';

/// The Lịch sử tab of whoever may see the whole company: admin, HR and managers
/// (boards 8, 9, 10, 11 and 12).
///
/// "Lịch sử" is everybody's attendance for one day, chosen from the days of a month,
/// with the detail of one person's day beside it or over it (`AdminDayView`).
/// "Vi phạm" is the other half of the switch at the top: the people who broke a rule in
/// a month, with their days (`AdminViolationsView`, slice S4). Both are kept alive behind
/// each other once they have been opened, and a change made to a day from either one
/// (slice S5) is announced to both through [AttendanceChanges].
///
/// The header is the boards': the title, the switch, a search for a person by name,
/// which narrows whichever half is on screen, and the button that mails a workbook of
/// what is on screen (slice S6, `history_export_form.dart`). On a tablet with room the
/// switch stands beside the title and the search is a box at the right; on a phone, and
/// on the office tablet held upright, the switch is a row of its own and the search is a
/// button that opens its box under it. The export is the download icon, and "Xuất
/// Excel" with it on a tablet held sideways.
///
/// The header stays where it is while the list scrolls under it. When the window is
/// too low for that (a phone held sideways with the keyboard up leaves less than the
/// header itself), the header and the half on screen are one column of one scroll view,
/// which moves them together: the header goes up with the list, and comes back when the
/// list is pulled down.
class AdminHistoryPage extends StatefulWidget {
  const AdminHistoryPage({super.key, this.clock});

  /// What "now" is, so a test can pin the date the page opens on. Production code
  /// leaves it null.
  @visibleForTesting
  final DateTime Function()? clock;

  @override
  State<AdminHistoryPage> createState() => _AdminHistoryPageState();
}

class _AdminHistoryPageState extends State<AdminHistoryPage> {
  /// The least room the header leaves the list while it is pinned. With less than
  /// this (about three lines of the day's table) the header and the list are one
  /// column and scroll together.
  static const double _minListRoom = 160;

  /// Dark icons on the page's light background, whatever page set the style last.
  static const SystemUiOverlayStyle _statusBar = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  int _tab = 0;
  bool _violationsOpened = false;

  /// The two scrolling areas of the day list: the list's, and the person's day
  /// beside it. The header above them is pinned, and what scrolls under it is cut off
  /// at its lower edge, so the header draws a hairline there once something is under
  /// it (decision D30). They are read, not listened for in a state of their own, so
  /// that an area that has gone cannot leave a line behind.
  final ScrollController _masterScroll = ScrollController();
  final ScrollController _detailScroll = ScrollController();

  /// The same two areas of the violations half.
  final ScrollController _violationsScroll = ScrollController();
  final ScrollController _violationDetailScroll = ScrollController();

  /// What a change made to a day says to both halves (slice S5).
  final AttendanceChanges _changes = AttendanceChanges();

  /// The month grids the day list reads, which the violations use too: a month is read
  /// once for the two of them (decision D100).
  final CompanyMonthCache _months = CompanyMonthCache();

  /// Where each half says what it has on screen, for the export (slice S6).
  final ExportSceneSource _dayExport = ExportSceneSource();
  final ExportSceneSource _violationsExport = ExportSceneSource();

  /// The narrowest page that has room for "Xuất Excel" written out beside the title,
  /// the switch and the search box of a tablet held sideways: 24 either side, the title,
  /// 16, the switch (280), 16, the search (240), 16 and the button (about 130), with
  /// room for the title at the largest text size. Below it the button is the icon, as
  /// on a tablet held upright.
  static const double _labelledExportWidth = 860;

  /// What the search box says. The box is the header's, and the list that is
  /// searched is the half on screen's, so the page holds the text and gives it to both.
  final TextEditingController _search = TextEditingController();
  String _query = '';

  /// A phone's search box is closed until its button is pressed.
  bool _searchOpen = false;

  /// The phone's box. The keyboard comes up when the button opens the box and at no
  /// other time: a box built again (the person went to "Vi phạm" and came back) must
  /// not bring it up.
  final FocusNode _searchFocus = FocusNode();

  /// The window is too low to pin the header and the day is one column that the page
  /// scrolls with it. It is known when the window is laid out, which is too late to
  /// say to the header in the same frame, so the layout leaves the answer in
  /// [_wantsFlowing] and the frame after it moves it into this, which the header
  /// listens to: a header that is not pinned has nothing passing under it, and so
  /// draws no line.
  final ValueNotifier<bool> _flowing = ValueNotifier<bool>(false);
  bool _wantsFlowing = false;

  @override
  void dispose() {
    _masterScroll.dispose();
    _detailScroll.dispose();
    _violationsScroll.dispose();
    _violationDetailScroll.dispose();
    _changes.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _flowing.dispose();
    super.dispose();
  }

  /// The half on screen has been scrolled, so its content passes under the header.
  bool get _scrolledUnder =>
      !_flowing.value &&
      [
        if (_tab == 0) ...[_masterScroll, _detailScroll] else ...[
          _violationsScroll,
          _violationDetailScroll,
        ],
      ].any((c) => c.hasClients && c.offset > 0.5);

  /// Called by the layout, which knows whether the window is too low, to hand the
  /// answer on to the header after the frame.
  void _noteFlowing(bool flowing) {
    _wantsFlowing = flowing;
    if (_flowing.value == flowing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _flowing.value = _wantsFlowing;
    });
  }

  void _setTab(int index) {
    setState(() {
      _tab = index;
      // The violations are read when the half is built, so it is built the first time
      // it is asked for and kept after that.
      if (index == 1) _violationsOpened = true;
    });
  }

  void _onQuery(String text) => setState(() => _query = text);

  /// Opens the export for the half on screen, with what that half shows now.
  void _export() {
    final scene = (_tab == 0 ? _dayExport : _violationsExport).read();
    if (scene == null) return;
    showHistoryExport(context, scene);
  }

  /// The phone's box is on screen: opened by its button, or kept because something is
  /// typed in it. A search that narrows the list must always have its box in view,
  /// whatever turned the window since it was typed: on a tablet with room the box is
  /// always there, and when the window turns to one without room the text goes into
  /// the phone's box and not nowhere.
  bool get _phoneBoxShown => _searchOpen || _query.isNotEmpty;

  /// Opens the search box, or closes it and forgets what was typed: a search nobody
  /// can see must not go on narrowing the list.
  void _toggleSearch() {
    final closing = _phoneBoxShown;
    setState(() {
      _searchOpen = !closing;
      if (closing) {
        _search.clear();
        _query = '';
      }
    });
    if (!closing) {
      // The box is built by the frame this call asked for, so it can take the focus
      // once that frame is done.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _searchOpen) _searchFocus.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    final roomy = layout.hasRoomForTwoPanes;
    final gutter = layout.gutter;

    final switcher = AzSegmented(
      labels: const ['Lịch sử', 'Vi phạm'],
      selected: _tab,
      onChanged: _setTab,
    );

    final header = ListenableBuilder(
      listenable: Listenable.merge([
        _masterScroll,
        _detailScroll,
        _violationsScroll,
        _violationDetailScroll,
        _flowing,
      ]),
      builder: (context, content) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _scrolledUnder ? AppPalette.line : Colors.transparent,
            ),
          ),
        ),
        child: content,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AzPageHeader(
            title: 'Lịch sử',
            beside: roomy ? [SizedBox(width: 280, child: switcher)] : const [],
            actions: [
              roomy
                  ? SizedBox(
                      width: 240,
                      child: AzSearchField(
                        controller: _search,
                        hint: 'Tìm theo tên',
                        onChanged: _onQuery,
                      ),
                    )
                  : AzIconTile(
                      icon: AzIcons.search,
                      label: 'Tìm theo tên',
                      onPressed: _toggleSearch,
                    ),
              historyExportButton(
                labelled:
                    layout.usesRail &&
                    roomy &&
                    layout.contentWidth >= _labelledExportWidth,
                onPressed: _export,
              ),
            ],
          ),
          if (!roomy)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: switcher,
            ),
          if (!roomy && _phoneBoxShown)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
              child: AzSearchField(
                controller: _search,
                hint: 'Tìm theo tên',
                onChanged: _onQuery,
                focusNode: _searchFocus,
              ),
            ),
          // The space between the header and what is under it is the header's, not
          // padding of the scrolling area, so that the cut-off falls 12 below it and
          // not against it.
          if (!roomy) const SizedBox(height: 12),
        ],
      ),
    );

    // The header and the body are the two slivers of one scroll view. The header's
    // own height is read from the layout, not worked out here. While the header
    // leaves the body room (at least [_minListRoom]) the body is given exactly what
    // is left: the two together are the window, nothing scrolls, and the header is
    // pinned as before. When it does not (D56), the body is as tall as what is in it
    // and has no scrolling of its own, so that this one scroll view moves header and
    // list together and pulling the list down brings the header back. That goes for
    // both halves alike (D103): the violations are laid out the way the day is.
    //
    // The header and the two halves keep their place in the tree whichever way it is,
    // so what was typed, the day, the chip and the keyboard are not lost when the
    // window goes through the mark. The mark is only for a window with no room for two
    // columns: a tablet with room has a header of one row, and its columns scroll by
    // themselves.
    //
    // The style of the status bar is set here, outside the safe area, because the
    // engine reads it from the middle of the status bar itself, and a page that does
    // not set it takes whatever the last page set (the face enrolment's light icons
    // on this page's light background).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBar,
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          // Not the primary scroll view: the lists under it have controllers of
          // their own.
          primary: false,
          slivers: [
            SliverToBoxAdapter(child: header),
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final window = constraints.viewportMainAxisExtent;
                final room = window - constraints.precedingScrollExtent;
                // The bar of the shell is laid over the bottom of the window, and
                // what the person sees of the list is what is above it.
                final bar = MediaQuery.paddingOf(context).bottom;
                final seen = room - bar;
                final flowing = !roomy && seen < _minListRoom;
                _noteFlowing(flowing);
                return SliverToBoxAdapter(
                  child: SizedBox(
                    height: flowing ? null : math.max(0.0, room),
                    child: Stack(
                      fit: flowing ? StackFit.loose : StackFit.expand,
                      children: [
                        Offstage(
                          offstage: _tab != 0,
                          child: AdminDayView(
                            query: _query,
                            active: _tab == 0,
                            flowing: flowing,
                            masterScroll: _masterScroll,
                            detailScroll: _detailScroll,
                            changes: _changes,
                            cache: _months,
                            clock: widget.clock,
                            exportScene: _dayExport,
                          ),
                        ),
                        Offstage(
                          offstage: _tab != 1,
                          child: _violationsOpened
                              ? AdminViolationsView(
                                  query: _query,
                                  active: _tab == 1,
                                  flowing: flowing,
                                  masterScroll: _violationsScroll,
                                  detailScroll: _violationDetailScroll,
                                  changes: _changes,
                                  cache: _months,
                                  clock: widget.clock,
                                  exportScene: _violationsExport,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
