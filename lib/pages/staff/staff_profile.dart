import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import '../add_users_page.dart';
import 'staff_controls.dart';
import 'staff_deactivate.dart';
import 'staff_directory.dart';
import 'staff_editor.dart';
import 'staff_enrolment.dart';
import 'staff_password.dart';
import 'staff_roster.dart';
import 'staff_rules.dart';
import 'staff_session.dart';

/// Opens a screen about one person that is not the profile's own and answers true
/// when what it was for was done.
typedef StaffScreenOpener =
    Future<bool?> Function(BuildContext context, Employee employee);

/// The camera screen that enrols a face. Slice S9 reuses it for the second step of
/// adding somebody, and the profile reuses it for the first enrolment of a person
/// who has none and for a second one that replaces the first. It is opened with an
/// [EnrolmentProgress], so that a screen left while the photograph is still on its
/// way is waited for until the server has answered.
Future<bool?> _openEnrolment(BuildContext context, Employee employee) =>
    openEnrolmentWith(
      context,
      screen: (progress) => AddUserPage(employee, progress: progress),
    );

/// The form that sets a password (slice S10, boards 17 and 20): a sheet on a phone and
/// a dialog on a tablet, in place of the old screen it was opened as until then
/// (decision D85).
Future<bool?> _openPasswordReset(BuildContext context, Employee employee) =>
    showStaffPasswordReset(context, employee);

/// One person's profile: what the right column of the list shows on a tablet, and
/// what the page opened from a row on a phone shows (boards 15 and 18).
///
/// Five blocks, top to bottom. The card with the face, the name and the tags. The
/// card "Thông tin" with its "Sửa" button (the phone, the email, the position and
/// the group). The card "Khuôn mặt" with "Đăng ký lại", or "Đăng ký" for a person
/// who has none. The card "Tài khoản": the button "Đặt lại mật khẩu", whether the
/// person can sign in to the app, the login name and the role. And a button that
/// ends the page, "Vô hiệu hoá", or "Kích hoạt lại" for a person who has left
/// (decision D9).
///
/// A block, a button or a row the signed-in person may not use or the data does not
/// have is left out and not drawn dimmed or empty (rule 3.2.1), and what the server
/// would refuse is not offered ([StaffCaller] has the rules, decision D80). The
/// card "Khuôn mặt" is not drawn for a person who has left: their face was deleted
/// with the account, and a person who has none is told so and can be given one
/// (decision D81).
///
/// Everything here is drawn from [employee], which is a row of the roster: HR and
/// admin are sent the whole record in it, the login name, the role and whether a
/// face is enrolled, so the profile asks the server for nothing but the photograph.
/// What it changes it changes through the server and then calls [onChanged], which
/// has the page that holds the roster show the person as the server answered and read
/// the roster again; the profile is then drawn from the new row.
///
/// The profile is not the one on screen for as long as the screen it opened takes: a
/// tablet turned while the camera is open draws it again in another place, and a phone
/// closes its page. So each of these takes what it needs from the widget before it
/// waits, and tells the roster when the wait is over whether this profile is still
/// there or not (decision D86). The camera screen can be left while its photograph is
/// still on its way to the server; the wait is then over when the server has answered
/// and not when the screen closes, so that the roster is read after the face is there.
///
/// The switch "Cho phép đăng nhập trên ứng dụng" only shows. The server cannot give
/// an existing person a login (it has no way to write a login name after the person
/// was added) or take one away, so the switch is drawn dimmed, as the control of
/// something that cannot be changed from here (decision D82). It is off for a person
/// who has left, who cannot sign in whatever name they have.
class StaffProfile extends StatefulWidget {
  const StaffProfile({
    super.key,
    required this.employee,
    this.onChanged,
    this.caller,
    this.positions = const [],
    this.openEnrolment,
    this.openPasswordReset,
  });

  final Employee employee;

  /// Told when something about the person was changed on the server. Null for a
  /// profile that has nobody to tell (a test).
  final StaffChanged? onChanged;

  /// Who is looking; the signed-in person when null.
  final StaffCaller? caller;

  /// The positions the form of "Sửa" lists: the ones the roster holds.
  final List<String> positions;

  /// The screen that enrols a face, and the one that sets a password. A widget
  /// test hands in stand-ins: the camera has no plugin there.
  final StaffScreenOpener? openEnrolment;
  final StaffScreenOpener? openPasswordReset;

  @override
  State<StaffProfile> createState() => _StaffProfileState();
}

class _StaffProfileState extends State<StaffProfile> {
  /// How many faces were enrolled while this profile was open. The photograph is
  /// at the same address after it, so the pictures are made again by being given a
  /// new key each time (the cache was cleared by the enrolment itself).
  int _photos = 0;

  bool _reactivating = false;

  /// Whether an enrolment this profile started is still being waited for, which can
  /// be some seconds after its screen was left (see [_enrol]). A second one is not
  /// started over it.
  bool _enrolling = false;

  StaffCaller get _caller => widget.caller ?? staffCaller();

  Future<void> _edit() async {
    final tell = widget.onChanged;
    final saved = await showStaffEdit(
      context,
      widget.employee,
      caller: _caller,
      positions: widget.positions,
    );
    if (saved != null) await tell?.call(person: saved);
  }

  Future<void> _enrol() async {
    if (_enrolling) return;
    _enrolling = true;
    final open = widget.openEnrolment ?? _openEnrolment;
    final tell = widget.onChanged;
    try {
      // Told whatever the screen answers. It answers true only when it ran to its
      // end, a moment after the server had the face, and a person who goes back in
      // that moment (or turns the tablet) has enrolled somebody all the same: only
      // reading the roster says what the server holds. A person who goes back while
      // the photograph is still being sent is answered when the server has taken it
      // ([openEnrolmentWith]), and not before, or the roster is read too early and
      // says the person has no face.
      await open(context, widget.employee);
      if (mounted) setState(() => _photos++);
      await tell?.call(photo: true);
    } finally {
      _enrolling = false;
    }
  }

  Future<void> _resetPassword() async {
    final open = widget.openPasswordReset ?? _openPasswordReset;
    await open(context, widget.employee);
  }

  Future<void> _deactivate() async {
    // The messenger is the app's, so it outlives the profile, which is not the one
    // on screen once the roster has been read again.
    final messenger = ScaffoldMessenger.maybeOf(context);
    final tell = widget.onChanged;
    final employee = widget.employee;
    final done = await showStaffDeactivate(context, employee);
    if (!done) return;
    messenger?.showSnackBar(
      SnackBar(content: Text('Đã vô hiệu hoá ${employee.displayName}')),
    );
    // The server stopped the account and deleted the face rows with it; the roster
    // is read again after this.
    await tell?.call(
      person: employee.copyWith(
        status: EmployeeStatus.inactive,
        faceEnrolled: false,
      ),
    );
  }

  Future<void> _reactivate() async {
    if (_reactivating) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final tell = widget.onChanged;
    final name = widget.employee.displayName;
    setState(() => _reactivating = true);
    try {
      final back = await Api.employees.reactivate(widget.employee.id);
      messenger?.showSnackBar(
        SnackBar(content: Text('Đã kích hoạt lại $name')),
      );
      await tell?.call(person: back);
    } on ApiException catch (error) {
      messenger?.showSnackBar(SnackBar(content: Text(staffErrorText(error))));
    } finally {
      if (mounted) setState(() => _reactivating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final employee = widget.employee;
    final caller = _caller;
    final phone = _clean(employee.phone);
    final email = _clean(employee.email);
    final position = _clean(employee.position);
    final team = staffTeam(employee);
    final canEdit = caller.canEdit(employee);
    // A card of rows with none to show is a title over nothing, unless it has the
    // button that is the way to give it some.
    final hasInformation = [phone, email, position, team].any((v) => v != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _IdentityCard(
          employee: employee,
          position: position,
          team: team,
          photos: _photos,
        ),
        if (canEdit || hasInformation)
          AzTitledCard(
            title: 'Thông tin',
            trailing: canEdit
                ? AzActionButton(
                    label: 'Sửa',
                    icon: AzIcons.pencil,
                    size: AzActionSize.compact,
                    onPressed: _edit,
                  )
                : null,
            children: [
              AzKeyValueRow(label: 'Số điện thoại', value: phone),
              AzKeyValueRow(label: 'Email', value: email),
              AzKeyValueRow(label: 'Chức vụ', value: position),
              AzKeyValueRow(label: 'Nhóm', value: team),
            ],
          ),
        // `faceEnrolled` null is a server that did not say, and saying nothing about
        // the face is better than saying the wrong thing.
        if (employee.isActive && employee.faceEnrolled != null)
          _FaceCard(
            employee: employee,
            photos: _photos,
            onEnrol: caller.canEnrolFace(employee) ? _enrol : null,
          ),
        if (employee.role != null)
          _AccountCard(
            employee: employee,
            onResetPassword: caller.canResetPassword(employee)
                ? _resetPassword
                : null,
          ),
        if (caller.canDeactivate(employee))
          AzActionButton(
            label: 'Vô hiệu hoá',
            icon: AzIcons.ban,
            kind: AzActionKind.danger,
            size: AzActionSize.block,
            expand: true,
            onPressed: _deactivate,
          )
        else if (caller.canReactivate(employee))
          AzActionButton(
            label: 'Kích hoạt lại',
            icon: AzIcons.checkCircle,
            kind: AzActionKind.accent,
            size: AzActionSize.block,
            expand: true,
            busy: _reactivating,
            onPressed: _reactivate,
          ),
      ],
    );
  }

  /// Null for a value that is not there, and for one of nothing but spaces.
  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}

/// The card at the top of the profile: the face in a rounded square, the name, and
/// the person's code, group and position as tags. A person who has left has one
/// more tag, the one their row in the list carries.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.employee,
    required this.position,
    required this.team,
    required this.photos,
  });

  final Employee employee;
  final String? position;
  final String? team;
  final int photos;

  static const double faceSize = 64;

  @override
  Widget build(BuildContext context) {
    // Somebody who has left has no photograph to ask for, and neither has somebody
    // the server says has no face. Everybody else may have one, and the tile shows
    // the person's outline until it arrives or if it never does.
    final hasPhoto = employee.isActive && employee.faceEnrolled != false;

    return AzCard(
      child: Row(
        children: [
          AzFaceTile(
            size: faceSize,
            radius: 18,
            background: AppPalette.avatar,
            child: hasPhoto
                ? AuthImage.face(
                    employee.id,
                    key: ValueKey('identity-photo-${employee.id}-$photos'),
                    size: faceSize,
                    circle: false,
                    fallback: const Center(
                      child: AzIcon(
                        AzIcons.user,
                        size: 32,
                        strokeWidth: 1.4,
                        color: AppPalette.ink5,
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(employee.displayName, style: AppType.profileName),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    AzTag(employee.employeeCode.trim(), compact: true),
                    if (team != null)
                      AzTag(team!, tone: AzTagTone.blue, compact: true),
                    if (position != null) AzTag(position!, compact: true),
                    if (!employee.isActive)
                      const AzTag('Đã vô hiệu hoá', compact: true),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The card "Khuôn mặt": the photograph in a tile ringed in green with "Đã đăng ký",
/// or the person's outline with "Chưa đăng ký" for somebody who has none, and the
/// button that enrols a face: "Đăng ký lại" when there is one to replace, "Đăng ký"
/// when there is not. [onEnrol] null leaves the button out.
class _FaceCard extends StatelessWidget {
  const _FaceCard({
    required this.employee,
    required this.photos,
    required this.onEnrol,
  });

  final Employee employee;
  final int photos;
  final VoidCallback? onEnrol;

  static const double tile = 48;

  @override
  Widget build(BuildContext context) {
    final enrolled = employee.faceEnrolled == true;

    return AzTitledCard(
      title: 'Khuôn mặt',
      trailing: onEnrol == null
          ? null
          : AzActionButton(
              label: enrolled ? 'Đăng ký lại' : 'Đăng ký',
              icon: enrolled ? AzIcons.refresh : AzIcons.plus,
              size: AzActionSize.compact,
              onPressed: onEnrol,
            ),
      children: [
        AzCardRow(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              AzFaceTile(
                size: tile,
                radius: 12,
                background: AppPalette.avatar,
                ring: enrolled ? AppPalette.okRing : null,
                iconSize: 24,
                iconStroke: 1.5,
                child: enrolled
                    ? AuthImage.face(
                        employee.id,
                        key: ValueKey('face-photo-${employee.id}-$photos'),
                        size: tile,
                        circle: false,
                        fallback: const Center(
                          child: AzIcon(
                            AzIcons.user,
                            size: 24,
                            strokeWidth: 1.5,
                            color: AppPalette.ink5,
                          ),
                        ),
                      )
                    : null,
              ),
              if (enrolled)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const AzIcon(
                      AzIcons.checkCircle,
                      size: 18,
                      color: AppPalette.ok,
                    ),
                    Text(
                      'Đã đăng ký',
                      style: AppType.bodyStrong.copyWith(color: AppPalette.ok),
                    ),
                  ],
                )
              else
                Text(
                  'Chưa đăng ký',
                  style: AppType.bodyStrong.copyWith(color: AppPalette.warn),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The card "Tài khoản": whether the person can sign in to the app, with what
/// name, and as what.
///
/// The switch shows what the server holds (a login name means the person can
/// sign in, unless they have left, and the server refuses a sign in from an account
/// that is stopped) and cannot be turned: see [StaffProfile]. The login name is a row
/// only where there is one. The role is the server's, and is changed in the form of
/// "Sửa" by an admin.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.employee, required this.onResetPassword});

  final Employee employee;
  final VoidCallback? onResetPassword;

  @override
  Widget build(BuildContext context) {
    return AzTitledCard(
      title: 'Tài khoản',
      trailing: onResetPassword == null
          ? null
          : AzActionButton(
              label: 'Đặt lại mật khẩu',
              icon: AzIcons.key,
              size: AzActionSize.compact,
              onPressed: onResetPassword,
            ),
      children: [
        AzSwitchRow(
          label: 'Cho phép đăng nhập trên ứng dụng',
          value: employee.isActive && staffHasLogin(employee),
          onChanged: null,
        ),
        AzKeyValueRow(
          label: 'Tên đăng nhập',
          value: staffHasLogin(employee) ? employee.loginName!.trim() : null,
        ),
        AzKeyValueRow(label: 'Vai trò', value: employee.role?.label),
      ],
    );
  }
}

/// The profile as a page of its own, opened from a row where the list has no room
/// for it beside: a phone, and a tablet held upright that is too narrow for two
/// columns. Board 15: a back arrow and "Hồ sơ nhân viên", then the cards.
///
/// The page is drawn from the person the list page holds under [directory], and
/// not from the one it was opened with: a change made here (an edit, a face, a
/// deactivation) has the list page read the roster again, and the page shows the
/// person as that reading has them. With no directory it keeps the person it was
/// given.
class StaffProfilePage extends StatefulWidget {
  const StaffProfilePage({
    super.key,
    required this.employee,
    this.directory,
    this.caller,
    this.openEnrolment,
  });

  final Employee employee;
  final StaffDirectory? directory;
  final StaffCaller? caller;

  /// The screen that enrols a face, in place of the camera's, for a test.
  final StaffScreenOpener? openEnrolment;

  @override
  State<StaffProfilePage> createState() => _StaffProfilePageState();
}

class _StaffProfilePageState extends State<StaffProfilePage> {
  /// The last the roster said about this person, which is what stays on screen if
  /// a reading leaves them out.
  late Employee _shown = widget.employee;

  Widget _page(BuildContext context) {
    final gutter = AppLayout.of(context).gutter;

    // Over the whole page, status bar and all, with dark glyphs: the page it was
    // opened from may have left light ones (see `StaffStatusBar`).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StaffStatusBar.dark,
      child: Scaffold(
        backgroundColor: AppPalette.page,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AzBackHeader(title: 'Hồ sơ nhân viên'),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
                  // A page wider than a reading column is centred, not stretched.
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppBreakpoint.maxContentWidth,
                      ),
                      child: StaffProfile(
                        key: ValueKey(_shown.id),
                        employee: _shown,
                        caller: widget.caller,
                        positions: widget.directory?.positions ?? const [],
                        openEnrolment: widget.openEnrolment,
                        onChanged: widget.directory?.changed,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final directory = widget.directory;
    if (directory == null) return _page(context);
    return ListenableBuilder(
      listenable: directory,
      builder: (context, _) {
        _shown = directory.person(widget.employee.id) ?? _shown;
        return _page(context);
      },
    );
  }
}
