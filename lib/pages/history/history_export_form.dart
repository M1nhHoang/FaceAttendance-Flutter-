import 'package:flutter/material.dart';

import '../../api/api.dart';
import '../../widgets/widgets.dart';
import 'day_actions.dart';
import 'history_export.dart';

/// The button at the top of the Lịch sử tab that opens the export (slice S6).
///
/// The boards draw it two ways: the download icon in a 40 square on a phone and on a
/// tablet held upright (boards 7, 8, 11 and 13 upright), and "Xuất Excel" with the icon
/// on a tablet held sideways (boards 11 and 13). [labelled] says which.
Widget historyExportButton({
  required bool labelled,
  required VoidCallback onPressed,
}) => labelled
    ? AzActionButton(
        label: 'Xuất Excel',
        icon: AzIcons.download,
        onPressed: onPressed,
      )
    : HistoryExportTile(onPressed: onPressed);

/// The icon form of the export button: an [AzIconTile] with the download icon, which
/// says "Xuất Excel" to a screen reader.
///
/// A type of its own rather than an [AzIconTile] built in place, so that it can be told
/// apart from the other tiles of the page: the tests of the employee's calendar find its
/// month arrow as the first [AzIconTile] of the page, which the header's button would
/// otherwise be.
class HistoryExportTile extends AzIconTile {
  const HistoryExportTile({super.key, required super.onPressed})
    : super(icon: AzIcons.download, label: 'Xuất Excel');
}

/// Opens the export for what [scene] has on screen: a sheet on a phone, a dialog on a
/// tablet. When the server has mailed the file, a bar at the bottom of the page says
/// where it went.
///
/// The form is the web page's question (`app.js`, the export dialog), asked of a mail
/// rather than of a download: which workbook, and, for HR and admin when the list on
/// screen is narrowed, the list or everybody; and where to send it. Somebody else
/// (an employee, a manager) is mailed their own record at their own address, which is
/// all the server does for them (`report_api._export_scope`, `_recipient`), so they
/// are told that and asked nothing about it.
Future<void> showHistoryExport(
  BuildContext context,
  ExportScene scene, {
  ExportCaller? caller,
}) async {
  final who = caller ?? ExportCaller.signedIn();
  Widget form(bool asDialog) =>
      _ExportForm(scene: scene, caller: who, asDialog: asDialog);
  final result = await showAzSheetOrDialog<ExportResult>(
    context: context,
    // Not pulled down, before or while it sends: a pull is not something a `PopScope`
    // can hold back, and whether a sheet can be pulled is settled when it opens (D106).
    enableDrag: false,
    sheet: (context) => form(false),
    dialog: (context) => form(true),
  );
  if (result == null || !context.mounted) return;
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(exportSentText(result))));
}

/// The red of a sentence the server's refusal is said in, under the form's boxes: the
/// forms of a day use the same.
final TextStyle _errorStyle = AppType.dialogSubtitle.copyWith(
  color: AppPalette.dangerAlert,
);

class _ExportForm extends StatefulWidget {
  const _ExportForm({
    required this.scene,
    required this.caller,
    required this.asDialog,
  });

  final ExportScene scene;
  final ExportCaller caller;
  final bool asDialog;

  @override
  State<_ExportForm> createState() => _ExportFormState();
}

class _ExportFormState extends State<_ExportForm> {
  late final TextEditingController _address = TextEditingController(
    text: widget.caller.startAddress,
  );
  final FocusNode _addressFocus = FocusNode();

  /// The sentence the server's refusal is said in, under the boxes.
  final GlobalKey _errorKey = GlobalKey();

  late ExportPeople _people;
  late ExportReport _report;
  String? _addressError;
  String? _error;
  bool _busy = false;

  /// "Bỏ thay đổi?" is on screen.
  bool _asking = false;

  ExportScene get _scene => widget.scene;
  ExportCaller get _caller => widget.caller;

  /// The question of the web page is asked: HR or admin, with a list that a chip or a
  /// search narrows.
  bool get _asksPeople => _caller.choosesPeople && _scene.narrowed;

  @override
  void initState() {
    super.initState();
    // The web page's first answer is the narrowed list, when it has anybody.
    _people = _asksPeople && _scene.shown.isNotEmpty
        ? ExportPeople.shown
        : ExportPeople.everyone;
    _report = _firstOffered() ?? _scene.reports.first;
    // An account with no address of its own (the shared administrator login) is asked
    // for one at once; one that has it is mailed there unless the box is changed.
    if (_caller.choosesAddress && _address.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addressFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  bool _offers(ExportReport report) =>
      _scene.offers(report, _people, _caller);

  ExportReport? _firstOffered() {
    for (final report in _scene.reports) {
      if (_offers(report)) return report;
    }
    return null;
  }

  void _choosePeople(ExportPeople people) {
    if (_busy) return;
    setState(() {
      _people = people;
      // A day nobody of the narrowed list has anything on is not a workbook the server
      // will make; the month is.
      if (!_offers(_report)) _report = _firstOffered() ?? _report;
      _error = null;
    });
  }

  void _chooseReport(ExportReport report) {
    if (_busy) return;
    setState(() {
      _report = report;
      _error = null;
    });
  }

  /// An address was typed over the one the box started with.
  bool get _changed =>
      _caller.choosesAddress && _address.text.trim() != _caller.startAddress;

  /// Every way of closing the form ends here, as in the forms of a day. Nothing is
  /// closed while it is being sent, and an address typed in asks "Bỏ thay đổi?" first.
  Future<void> _close() async {
    if (_busy || _asking) return;
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    _asking = true;
    final discard = await askToDiscardHistoryForm(context);
    _asking = false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _send() async {
    if (_busy || !_offers(_report)) return;
    if (_caller.choosesAddress) {
      final problem = exportAddressProblem(_address.text);
      if (problem != null) {
        setState(() {
          _addressError = problem;
          _error = null;
        });
        // The sentence is under its box, which a low window may have scrolled out of
        // sight: the box has the focus, and is brought in with it.
        _addressFocus.requestFocus();
        revealInHistoryForm();
        return;
      }
    }
    final request = exportRequest(
      scene: _scene,
      report: _report,
      people: _people,
      caller: _caller,
      address: _address.text,
    );
    setState(() {
      _busy = true;
      _addressError = null;
      _error = null;
    });
    try {
      final result = await sendExport(request);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = exportFailureText(error);
      });
      revealInHistoryForm(_errorKey);
    } catch (error, stack) {
      // An answer this code could not read. Reported, so that it is not lost.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'history export',
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Không gửi được.';
      });
      revealInHistoryForm(_errorKey);
    }
  }

  List<_Choice> _reportChoices() {
    final reports = _scene.reports;
    if (reports.length == 1) {
      return [_Choice(exportReportLabel(reports.single, _scene))];
    }
    return [
      for (final report in reports)
        _Choice(
          exportReportLabel(report, _scene),
          selected: report == _report,
          onTap: _offers(report) ? () => _chooseReport(report) : null,
        ),
    ];
  }

  List<_Choice> _peopleChoices() {
    if (!_caller.choosesPeople) {
      // The server answers them for themselves, and nobody else.
      final name = _caller.name.trim();
      return [if (name.isNotEmpty) _Choice(name)];
    }
    if (!_scene.narrowed) return const [_Choice('Toàn bộ nhân viên')];
    return [
      _Choice(
        'Danh sách đã lọc',
        detail: exportShownLine(_scene),
        selected: _people == ExportPeople.shown,
        // An empty list is a 400 at the server: nothing to send.
        onTap: _scene.shown.isEmpty
            ? null
            : () => _choosePeople(ExportPeople.shown),
      ),
      _Choice(
        'Toàn bộ nhân viên',
        selected: _people == ExportPeople.everyone,
        onTap: () => _choosePeople(ExportPeople.everyone),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final people = _peopleChoices();
    final ownAddress = (_caller.email ?? '').trim();

    return HistoryFormFrame(
      title: 'Xuất Excel',
      asDialog: widget.asDialog,
      busy: _busy,
      saveLabel: 'Gửi',
      onSave: _send,
      onClose: _close,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          _Section(
            label: 'Báo cáo',
            choices: _reportChoices(),
            locked: _busy,
          ),
          if (people.isNotEmpty)
            _Section(label: 'Nhân viên', choices: people, locked: _busy),
          if (_caller.choosesAddress)
            AzTextBox(
              label: 'Gửi tới',
              required: true,
              icon: AzIcons.mail,
              controller: _address,
              focusNode: _addressFocus,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              enabled: !_busy,
              errorText: _addressError,
              onChanged: (_) {
                if (_addressError != null) {
                  setState(() => _addressError = null);
                }
              },
              onSubmitted: (_) => _send(),
            )
          else if (ownAddress.isNotEmpty)
            // Where the server sends it, which they cannot change. With no address on
            // record the line is left out, and the server says so if they send.
            _Section(
              label: 'Gửi tới',
              choices: [_Choice(ownAddress)],
              locked: _busy,
            ),
          if (_error != null) Text(_error!, key: _errorKey, style: _errorStyle),
        ],
      ),
    );
  }
}

/// One line of a block of the form: a choice when [selected] is set, a value when not.
class _Choice {
  const _Choice(this.title, {this.detail, this.selected, this.onTap});

  final String title;

  /// A second line, in grey: the count of the narrowed list.
  final String? detail;

  /// Null for a line that is a value and not a choice, which has no dot.
  final bool? selected;

  /// Null for a choice that cannot be made (the server would refuse it), which is
  /// drawn at half strength.
  final VoidCallback? onTap;
}

/// A label over a white card of lines, as a box of a form has its label over it.
class _Section extends StatelessWidget {
  const _Section({
    required this.label,
    required this.choices,
    this.locked = false,
  });

  final String label;
  final List<_Choice> choices;

  /// The form is being sent: no line answers a tap, and none changes how it looks.
  /// A line that turned pale then would read as a choice that was taken away, and
  /// the turning "Gửi" already says what is happening (verifier S6, phase 1).
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AzBoxLabel(label),
        const SizedBox(height: 6),
        AzCard(
          padding: EdgeInsets.zero,
          // A chosen line has a background of its own, which the corners must cut.
          clip: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < choices.length; i++)
                _ChoiceLine(
                  choice: choices[i],
                  first: i == 0,
                  locked: locked,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A line of a [_Section]: the dot of a choice, the words, and the hairline above every
/// line but the first. Nothing is cut: a long label goes onto a second line.
class _ChoiceLine extends StatelessWidget {
  const _ChoiceLine({
    required this.choice,
    required this.first,
    this.locked = false,
  });

  final _Choice choice;
  final bool first;

  /// See [_Section.locked].
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final selected = choice.selected;
    final detail = choice.detail;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: AppPalette.lineSoft)),
      ),
      child: Row(
        children: [
          if (selected != null) ...[_Dot(on: selected), const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(choice.title, style: AppType.bodyMedium),
                if (detail != null) Text(detail, style: AppType.caption),
              ],
            ),
          ),
        ],
      ),
    );
    if (selected == null) return content;

    // Pale only for a choice that cannot be made; a lock while sending takes the tap
    // away and leaves the line as it was.
    final offered = choice.onTap != null;
    final onTap = locked ? null : choice.onTap;
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: detail == null ? choice.title : '${choice.title}, $detail',
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: offered ? 1 : 0.5,
        child: Material(
          color: selected ? AppPalette.accentTint : AppPalette.surface,
          child: InkWell(onTap: onTap, child: content),
        ),
      ),
    );
  }
}

/// The round mark of a choice: a ring, and a blue one with a white middle when chosen.
class _Dot extends StatelessWidget {
  const _Dot({required this.on});

  final bool on;

  static const double size = 20;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppPalette.surface,
        border: Border.all(
          color: on ? AppPalette.accent : AppPalette.lineStrong,
          width: on ? 6 : 1.5,
        ),
      ),
    );
  }
}
