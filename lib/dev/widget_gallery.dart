// A catalogue of the shared redesign widgets, laid out like the boards they come
// from, for looking at on a device or an emulator.
//
// It is a second entry point and nothing in the app imports it:
//
//   flutter build apk --debug --target lib/dev/widget_gallery.dart ...
//
// builds an app that opens on a list of pages, each of which puts the widgets
// together the way one board does, so the result can be held against the board's
// picture at every window size. It needs no server and no sign-in. It is a
// development aid and is not part of the shipped app.
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

void main() => runApp(const GalleryApp());

class GalleryApp extends StatelessWidget {
  const GalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Thư viện widget',
      theme: AppTheme.build(),
      debugShowCheckedModeBanner: false,
      home: const _Home(),
    );
  }
}

typedef _PageBuilder = Widget Function(BuildContext context);

class _Entry {
  const _Entry(this.title, this.build);
  final String title;
  final _PageBuilder build;
}

final _entries = <_Entry>[
  _Entry('Khung điều hướng', (_) => const _FramePage()),
  _Entry('Đầu trang', (_) => const _HeaderPage()),
  _Entry('Chi tiết ngày', (_) => const _DetailPage()),
  _Entry('Danh sách và chi tiết', (_) => const _MasterDetailPage()),
  _Entry('Giữ danh sách khi xoay', (_) => const _KeepPage()),
  _Entry('Hồ sơ', (_) => const _ProfilePage()),
  _Entry('Hộp thoại và sheet', (_) => const _ModalPage()),
  _Entry('Màu và biểu tượng', (_) => const _SwatchPage()),
];

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.page,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Thư viện widget', style: AppType.pageTitle),
            const SizedBox(height: 16),
            for (final entry in _entries) ...[
              AzActionButton(
                label: entry.title,
                expand: true,
                size: AzActionSize.large,
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: entry.build)),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

/// The page a sample sits on: the page colour, under the status bar.
class _Page extends StatelessWidget {
  const _Page({required this.child, this.scroll = true});

  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.page,
      body: SafeArea(
        bottom: false,
        child: scroll ? SingleChildScrollView(child: child) : child,
      ),
    );
  }
}

// --------------------------------------------------------------------- frame

class _FramePage extends StatefulWidget {
  const _FramePage();

  @override
  State<_FramePage> createState() => _FramePageState();
}

class _FramePageState extends State<_FramePage> {
  int _index = 1;

  @override
  Widget build(BuildContext context) {
    return AzShellFrame(
      items: _adminTabs,
      currentIndex: _index,
      onSelect: (i) => setState(() => _index = i),
      body: const SizedBox.expand(),
    );
  }
}

/// The four destinations, as the shell lists them for an admin.
const _adminTabs = [
  AzNavItem(icon: AzIcons.checkCircle, label: 'Chấm công'),
  AzNavItem(icon: AzIcons.history, label: 'Lịch sử'),
  AzNavItem(icon: AzIcons.users, label: 'Nhân sự'),
  AzNavItem(icon: AzIcons.settings, label: 'Cài đặt'),
];

// -------------------------------------------------------------------- header

/// Board 10, down to the filter chips, then two cards in its style.
class _HeaderPage extends StatefulWidget {
  const _HeaderPage();

  @override
  State<_HeaderPage> createState() => _HeaderPageState();
}

class _HeaderPageState extends State<_HeaderPage> {
  int _tab = 1;
  int _chip = 0;

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    final tablet = layout.isTablet;
    // The tablet arrangement of the boards (the switch beside the title, the
    // search box in the header) needs the width of a two-pane page. The HR tablet
    // held upright is a tablet that does not have it, and draws the phone's
    // arrangement at its own type sizes.
    final roomy = layout.hasRoomForTwoPanes;
    final gutter = layout.gutter;

    return _Page(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AzPageHeader(
            title: 'Lịch sử',
            beside: roomy
                ? [
                    SizedBox(
                      width: 280,
                      child: AzSegmented(
                        labels: const ['Lịch sử', 'Vi phạm'],
                        selected: _tab,
                        onChanged: (i) => setState(() => _tab = i),
                      ),
                    ),
                  ]
                : const [],
            actions: [
              if (roomy)
                SizedBox(
                  width: 240,
                  child: AzSearchField(
                    controller: TextEditingController(),
                    hint: 'Tìm theo tên',
                  ),
                )
              else
                AzIconTile(
                  icon: AzIcons.search,
                  label: 'Tìm theo tên',
                  onPressed: () {},
                ),
              if (roomy)
                AzActionButton(
                  label: 'Xuất Excel',
                  icon: AzIcons.download,
                  onPressed: () {},
                )
              else
                AzIconTile(
                  icon: AzIcons.download,
                  label: 'Xuất Excel',
                  onPressed: () {},
                ),
            ],
          ),
          if (!roomy)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: AzSegmented(
                labels: const ['Lịch sử', 'Vi phạm'],
                selected: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
            child: roomy
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: AzMonthButton(
                      label: 'Tháng 11/2026',
                      onPressed: null,
                    ),
                  )
                : AzMonthBar(
                    label: 'Tháng 11/2026',
                    onPrevious: () {},
                    onNext: () {},
                  ),
          ),
          const SizedBox(height: 12),
          AzFilterChipRow(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            children: [
              for (final (i, label) in [
                'Tất cả',
                'Đi trễ',
                'Về sớm',
                'Vắng',
                'Thiếu giờ ra',
              ].indexed)
                AzFilterChip(
                  label: label,
                  count: tablet ? [27, 1, 0, 3, 3][i] : null,
                  selected: _chip == i,
                  onTap: () => setState(() => _chip = i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: const _ViolationCard(),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: const _PersonCard(
              name: 'Phạm Thành Trung',
              group: 'Nhóm AZ',
              tag: '12 ngày vắng',
            ),
          ),
        ],
      ),
    );
  }
}

class _ViolationCard extends StatelessWidget {
  const _ViolationCard();

  @override
  Widget build(BuildContext context) {
    Widget row(String day, String times, String tag, AzTagTone tone) =>
        AzCardRow(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(day, style: AppType.bodyStrong),
                    Text(
                      times,
                      style: AppType.tileCaption.copyWith(height: 16 / 12),
                    ),
                  ],
                ),
              ),
              AzTag(tag, tone: tone),
            ],
          ),
        );

    return AzCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        children: [
          const _PersonRow(
            name: 'Trần Quang Dương',
            group: 'Nhóm AZ',
            tag: '3 vi phạm',
            open: true,
          ),
          row('Thứ 3, 03/11', '07:46 → 16:53', 'Về sớm 37p', AzTagTone.red),
          row('Thứ 6, 06/11', 'Không có lượt chấm công', 'Vắng', AzTagTone.red),
          row('Thứ 4, 18/11', '07:49', 'Thiếu giờ ra', AzTagTone.yellow),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.name,
    required this.group,
    required this.tag,
  });

  final String name;
  final String group;
  final String tag;

  @override
  Widget build(BuildContext context) => AzCard(
    padding: EdgeInsets.zero,
    clip: true,
    child: _PersonRow(name: name, group: group, tag: tag, open: false),
  );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.name,
    required this.group,
    required this.tag,
    required this.open,
  });

  final String name;
  final String group;
  final String tag;
  final bool open;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppType.bodyStrong),
                Text(group, style: AppType.caption),
              ],
            ),
          ),
          AzTag(tag, tone: AzTagTone.red),
          const SizedBox(width: 12),
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: open ? AppPalette.accentSoft : AppPalette.fill,
              shape: BoxShape.circle,
            ),
            child: AzIcon(
              open ? AzIcons.chevronUp : AzIcons.chevronDown,
              size: 18,
              color: open ? AppPalette.accentInk : AppPalette.ink3,
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------------- detail

/// What a day opens: board 9's sheet, board 11's side panel.
class _DayDetail extends StatelessWidget {
  const _DayDetail();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Đinh Quốc Tuấn', style: AppType.detailTitle),
            Text('Thứ 5, 19/11/2026 · Nhóm BIM', style: AppType.subtitle),
          ],
        ),
        const AzTimePair(
          first: AzTimeCell(label: 'Giờ vào', value: '08:03'),
          second: AzTimeCell(label: 'Giờ ra', value: null),
        ),
        Row(
          children: [
            const AzFaceTile(ring: AppPalette.okRing),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text('Vào · 08:03:00', style: AppType.bodyStrong),
                  Text(
                    'STATION-01',
                    style: AppType.subtitle.copyWith(height: 18 / 13),
                  ),
                  Text(
                    'Chưa có vị trí',
                    style: AppType.subtitle.copyWith(
                      height: 18 / 13,
                      color: AppPalette.warn,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: AzActionButton(
                label: 'Sửa giờ vào',
                icon: AzIcons.logIn,
                size: AzActionSize.large,
                expand: true,
                onPressed: () {},
              ),
            ),
            Expanded(
              child: AzActionButton(
                label: 'Sửa giờ ra',
                icon: AzIcons.logOut,
                size: AzActionSize.large,
                expand: true,
                onPressed: () {},
              ),
            ),
          ],
        ),
        AzActionButton(
          label: 'Ghi nghỉ phép',
          icon: AzIcons.badgeCheck,
          kind: AzActionKind.accent,
          size: AzActionSize.large,
          expand: true,
          onPressed: () {},
        ),
      ],
    );
  }
}

class _DetailPage extends StatelessWidget {
  const _DetailPage();

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    return _Page(
      scroll: false,
      child: layout.isTablet
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: layout.isLandscape ? 460 : 386,
                  child: const AzCard(
                    padding: EdgeInsets.all(20),
                    child: _DayDetail(),
                  ),
                ),
              ),
            )
          : const Align(
              alignment: Alignment.bottomCenter,
              child: AzSheetFrame(child: _DayDetail()),
            ),
    );
  }
}

// ------------------------------------------------------------- master/detail

class _MasterDetailPage extends StatefulWidget {
  const _MasterDetailPage();

  @override
  State<_MasterDetailPage> createState() => _MasterDetailPageState();
}

class _MasterDetailPageState extends State<_MasterDetailPage> {
  static const _people = [
    ('Võ Ngọc Đức', 'Nhóm BIM', '07:38', false),
    ('nguyễn văn tuấn', 'Nhóm BIM', '07:49', false),
    ('Nguyễn Chương Hoà', 'Nhóm BIM', '07:55', false),
    ('Đinh Quốc Tuấn', 'Nhóm BIM', '08:03', false),
    ('Hoàng Quang Hiếu', 'Nhóm AZ', '08:09', true),
    ('An Nhật Quang', 'Nhóm AZ', '07:52', false),
    ('Phạm Thành Trung', 'Nhóm AZ', '', false),
    ('Lê Bảo Minh', 'Nhóm BIM', '', false),
  ];

  int _selected = 3;

  Widget _table(BuildContext context, bool twoPane) {
    return AzCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppPalette.surface3,
              border: Border(bottom: BorderSide(color: AppPalette.line)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thứ 5, 19/11',
                  style: AppType.bodyStrong.copyWith(fontSize: 13),
                ),
                Text(
                  'Giờ làm 08:00 - 17:30',
                  style: AppType.body.copyWith(
                    fontSize: 13,
                    color: AppPalette.ink3,
                  ),
                ),
              ],
            ),
          ),
          for (final (i, p) in _people.indexed)
            InkWell(
              onTap: () {
                setState(() => _selected = i);
                if (!twoPane) {
                  showAzSheet<void>(
                    context: context,
                    builder: (_) => const _DayDetail(),
                  );
                }
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: twoPane && i == _selected
                      ? AppPalette.accentTint
                      : AppPalette.surface,
                  border: i == 0
                      ? null
                      : const Border(
                          top: BorderSide(color: AppPalette.lineSoft),
                        ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodyStrong,
                          ),
                          Text(p.$2, style: AppType.caption),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        p.$3,
                        textAlign: TextAlign.right,
                        style: AppType.timeRow.copyWith(
                          color: p.$4 ? AppPalette.warn : AppPalette.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = AppLayout.of(context);
    final roomy = layout.hasRoomForTwoPanes;
    final gutter = layout.gutter;

    return _Page(
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AzPageHeader(
            title: 'Lịch sử',
            beside: roomy
                ? [
                    SizedBox(
                      width: 280,
                      child: AzSegmented(
                        labels: const ['Lịch sử', 'Vi phạm'],
                        selected: 0,
                        onChanged: (_) {},
                      ),
                    ),
                  ]
                : const [],
            actions: roomy
                ? [
                    SizedBox(
                      width: 240,
                      child: AzSearchField(
                        controller: TextEditingController(),
                        hint: 'Tìm theo tên',
                      ),
                    ),
                    AzActionButton(
                      label: 'Xuất Excel',
                      icon: AzIcons.download,
                      onPressed: () {},
                    ),
                  ]
                : [
                    AzIconTile(
                      icon: AzIcons.search,
                      label: 'Tìm theo tên',
                      onPressed: () {},
                    ),
                    AzIconTile(
                      icon: AzIcons.download,
                      label: 'Xuất Excel',
                      onPressed: () {},
                    ),
                  ],
          ),
          if (!roomy)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 12),
              child: AzSegmented(
                labels: const ['Lịch sử', 'Vi phạm'],
                selected: 0,
                onChanged: (_) {},
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: AzMonthButton(label: 'Tháng 11/2026', onPressed: null),
            ),
          ),
          const SizedBox(height: 12),
          AzFilterChipRow(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            children: [
              for (final (i, label) in [
                'Tất cả',
                'Chưa có giờ ra',
                'Đi trễ',
                'Chưa chấm công',
                'Vắng',
              ].indexed)
                AzFilterChip(
                  label: label,
                  count: [27, 23, 1, 3, 3][i],
                  selected: i == 0,
                  onTap: () {},
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AzMasterDetail(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
              masterBuilder: (context, twoPane) => SingleChildScrollView(
                padding: twoPane
                    ? EdgeInsets.zero
                    : EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                child: _table(context, twoPane),
              ),
              detailBuilder: (context) => const AzCard(
                padding: EdgeInsets.all(20),
                child: _DayDetail(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ keep on turning

/// A search box over a long list, in the list of an `AzMasterDetail`: what the
/// office tablet is turned with. The list keeps its scroll position, and the box
/// what was typed in it, when the window crosses the line between one column and
/// two (601 wide upright, over 720 sideways). `tools/keep_list_check.py` drives
/// this page on an emulator and reads both back after every turn.
///
/// The box owns its text and the list its scroll position, so both live in the
/// list's own subtree: a list that is built again loses them, which is what the
/// page is there to show it does not.
class _KeepPage extends StatelessWidget {
  const _KeepPage();

  @override
  Widget build(BuildContext context) {
    final gutter = AppLayout.of(context).gutter;

    return _Page(
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 12),
            child: Text('Giữ danh sách khi xoay', style: AppType.pageTitle),
          ),
          Expanded(
            child: AzMasterDetail(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
              masterBuilder: (context, twoPane) {
                // One pane is drawn without the pair's padding, so the list
                // brings its own at the sides.
                final side = twoPane ? 0.0 : gutter;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 12),
                      child: const _KeepSearchBox(),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: EdgeInsets.fromLTRB(side, 0, side, 24),
                        itemCount: 60,
                        itemExtent: 64,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AzCard(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Nhân viên ${(i + 1).toString().padLeft(2, '0')}',
                                style: AppType.bodyStrong,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
              detailBuilder: (context) => AzCard(
                padding: const EdgeInsets.all(20),
                child: Text('Chi tiết', style: AppType.cardTitle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search box of [_KeepPage], with the controller in its own state.
class _KeepSearchBox extends StatefulWidget {
  const _KeepSearchBox();

  @override
  State<_KeepSearchBox> createState() => _KeepSearchBoxState();
}

class _KeepSearchBoxState extends State<_KeepSearchBox> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AzSearchField(controller: _controller, hint: 'Tìm theo tên');
}

// ------------------------------------------------------------------- profile

class _ProfilePage extends StatefulWidget {
  const _ProfilePage();

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  bool _appLogin = true;

  @override
  Widget build(BuildContext context) {
    final tablet = AppLayout.of(context).isTablet;
    final gutter = tablet ? 24.0 : 16.0;

    return _Page(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AzBackHeader(title: 'Hồ sơ nhân viên'),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                AzCard(
                  child: Row(
                    children: [
                      const AzFaceTile(
                        radius: 18,
                        background: AppPalette.avatar,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            Text(
                              'Hồ Lê Minh Hoàng',
                              style: AppType.profileName,
                            ),
                            const Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                AzTag('NV0002', compact: true),
                                AzTag(
                                  'AZ',
                                  tone: AzTagTone.blue,
                                  compact: true,
                                ),
                                AzTag('IT', compact: true),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AzTitledCard(
                  title: 'Thông tin',
                  trailing: AzActionButton(
                    label: 'Sửa',
                    icon: AzIcons.pencil,
                    size: AzActionSize.compact,
                    onPressed: () {},
                  ),
                  children: const [
                    AzKeyValueRow(
                      label: 'Số điện thoại',
                      value: '0901 234 567',
                    ),
                    AzKeyValueRow(label: 'Email', value: 'hoang@example.com'),
                    AzKeyValueRow(label: 'Chức vụ', value: 'IT'),
                    AzKeyValueRow(label: 'Nhóm', value: 'AZ'),
                  ],
                ),
                AzTitledCard(
                  title: 'Khuôn mặt',
                  trailing: AzActionButton(
                    label: 'Đăng ký lại',
                    icon: AzIcons.refresh,
                    size: AzActionSize.compact,
                    onPressed: () {},
                  ),
                  children: const [
                    AzCardRow(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          AzFaceTile(
                            size: 48,
                            radius: 12,
                            background: AppPalette.avatar,
                            ring: AppPalette.okRing,
                          ),
                          SizedBox(width: 12),
                          AzIcon(
                            AzIcons.checkCircle,
                            size: 18,
                            color: AppPalette.ok,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Đã đăng ký',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: AppPalette.ok,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                AzTitledCard(
                  title: 'Tài khoản',
                  trailing: AzActionButton(
                    label: 'Đặt lại mật khẩu',
                    icon: AzIcons.key,
                    size: AzActionSize.compact,
                    onPressed: () {},
                  ),
                  children: [
                    AzSwitchRow(
                      label: 'Cho phép đăng nhập trên ứng dụng',
                      value: _appLogin,
                      onChanged: (v) => setState(() => _appLogin = v),
                    ),
                    const AzKeyValueRow(
                      label: 'Tên đăng nhập',
                      value: 'hoanghlm',
                    ),
                    const AzKeyValueRow(label: 'Vai trò', value: 'Nhân viên'),
                  ],
                ),
                AzActionButton(
                  label: 'Vô hiệu hoá',
                  icon: AzIcons.ban,
                  kind: AzActionKind.danger,
                  size: AzActionSize.block,
                  expand: true,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- modal

class _ModalPage extends StatelessWidget {
  const _ModalPage();

  Widget _fields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        AzTextBox(
          label: 'Mật khẩu mới',
          icon: AzIcons.lock,
          obscure: true,
          trailing: AzIconTile(
            icon: AzIcons.eye,
            label: 'Hiện mật khẩu',
            style: AzIconTileStyle.plain,
            color: AppPalette.ink4,
            onPressed: () {},
          ),
        ),
        AzTextBox(
          label: 'Nhập lại mật khẩu mới',
          icon: AzIcons.lock,
          obscure: true,
          trailing: AzIconTile(
            icon: AzIcons.eye,
            label: 'Hiện mật khẩu',
            style: AzIconTileStyle.plain,
            color: AppPalette.ink4,
            onPressed: () {},
          ),
        ),
        Row(
          spacing: 8,
          children: [
            AzActionButton(
              label: 'Tạo ngẫu nhiên',
              icon: AzIcons.refresh,
              size: AzActionSize.compact,
              onPressed: () {},
            ),
            AzActionButton(
              label: 'Sao chép',
              icon: AzIcons.copy,
              size: AzActionSize.compact,
              onPressed: () {},
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _open(BuildContext context, {bool? asDialog}) {
    return showAzSheetOrDialog<void>(
      context: context,
      asDialog: asDialog,
      sheet: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Đặt lại mật khẩu', style: AppType.detailTitle),
              Text('Hồ Lê Minh Hoàng', style: AppType.subtitle),
            ],
          ),
          _fields(),
          AzActionButton(
            label: 'Cập nhật',
            kind: AzActionKind.primary,
            size: AzActionSize.hero,
            expand: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      dialog: (context) => AzDialogFrame(
        title: 'Đặt lại mật khẩu',
        subtitle: 'Hồ Lê Minh Hoàng',
        body: _fields(),
        actions: [
          AzActionButton(
            label: 'Huỷ',
            size: AzActionSize.dialog,
            onPressed: () => Navigator.of(context).pop(),
          ),
          AzActionButton(
            label: 'Cập nhật',
            kind: AzActionKind.primary,
            size: AzActionSize.dialog,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            AzActionButton(
              label: 'Đặt lại mật khẩu',
              size: AzActionSize.large,
              expand: true,
              onPressed: () => _open(context),
            ),
            AzActionButton(
              label: 'Đặt lại mật khẩu, bắt buộc sheet',
              size: AzActionSize.large,
              expand: true,
              onPressed: () => _open(context, asDialog: false),
            ),
            const SizedBox(height: 8),
            AzTextBox(
              label: 'Họ tên',
              required: true,
              icon: AzIcons.user,
              errorText: 'Vui lòng nhập họ tên.',
            ),
            const SizedBox(height: 8),
            AzSelectBox(
              label: 'Chức vụ',
              hint: 'Chọn chức vụ',
              icon: AzIcons.briefcase,
              onTap: () {},
            ),
            AzSelectBox(
              label: 'Nhóm',
              value: 'Chưa phân nhóm',
              icon: AzIcons.users,
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- swatches

class _SwatchPage extends StatelessWidget {
  const _SwatchPage();

  @override
  Widget build(BuildContext context) {
    const icons = {
      'arrowLeft': AzIcons.arrowLeft,
      'user': AzIcons.user,
      'phone': AzIcons.phone,
      'mail': AzIcons.mail,
      'briefcase': AzIcons.briefcase,
      'chevronDown': AzIcons.chevronDown,
      'chevronUp': AzIcons.chevronUp,
      'users': AzIcons.users,
      'shield': AzIcons.shield,
      'search': AzIcons.search,
      'chevronRight': AzIcons.chevronRight,
      'plus': AzIcons.plus,
      'checkCircle': AzIcons.checkCircle,
      'history': AzIcons.history,
      'settings': AzIcons.settings,
      'pencil': AzIcons.pencil,
      'refresh': AzIcons.refresh,
      'key': AzIcons.key,
      'ban': AzIcons.ban,
      'lock': AzIcons.lock,
      'eye': AzIcons.eye,
      'copy': AzIcons.copy,
      'download': AzIcons.download,
      'logIn': AzIcons.logIn,
      'logOut': AzIcons.logOut,
      'badgeCheck': AzIcons.badgeCheck,
      'chevronLeft': AzIcons.chevronLeft,
      'close': AzIcons.close,
    };

    return _Page(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Text('Nhãn', style: AppType.cardTitle),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AzTag('3 vi phạm', tone: AzTagTone.red),
                AzTag('Thiếu giờ ra', tone: AzTagTone.yellow),
                AzTag(
                  'Chưa có khuôn mặt',
                  tone: AzTagTone.amber,
                  compact: true,
                ),
                AzTag('Đã đăng ký', tone: AzTagTone.green),
                AzTag('AZ', tone: AzTagTone.blue, compact: true),
                AzTag('NV0002', compact: true),
              ],
            ),
            Text('Chip', style: AppType.cardTitle),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AzFilterChip(
                  label: 'Tất cả',
                  count: 27,
                  selected: true,
                  onTap: () {},
                ),
                AzFilterChip(
                  label: 'Đi trễ',
                  count: 1,
                  selected: false,
                  onTap: () {},
                ),
                AzFilterChip(label: 'Vắng', selected: false, onTap: () {}),
              ],
            ),
            Text('Sáu loại ngày', style: AppType.cardTitle),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kind in DayKind.values) _DayTile(kind: kind),
              ],
            ),
            Text('Nút', style: AppType.cardTitle),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kind in AzActionKind.values)
                  AzActionButton(
                    label: kind.name,
                    kind: kind,
                    onPressed: () {},
                  ),
              ],
            ),
            Text('Logo ở thanh bên, 40 và 80', style: AppType.cardTitle),
            Row(
              spacing: 16,
              children: [
                Image.asset(
                  AzNavRail.markAsset,
                  width: AzNavRail.markSize,
                  height: AzNavRail.markSize,
                  filterQuality: FilterQuality.high,
                ),
                Image.asset(
                  AzNavRail.markAsset,
                  width: AzNavRail.markSize * 2,
                  height: AzNavRail.markSize * 2,
                  filterQuality: FilterQuality.high,
                ),
              ],
            ),
            Text('Biểu tượng, 24 và 18', style: AppType.cardTitle),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final entry in icons.entries)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AzIcon(entry.value, size: 24, strokeWidth: 1.8),
                      const SizedBox(height: 4),
                      AzIcon(entry.value, size: 18),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.kind});

  final DayKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = kind.colors;
    return Container(
      width: 46,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        kind.name,
        style: AppType.caption.copyWith(color: colors.ink),
      ),
    );
  }
}
