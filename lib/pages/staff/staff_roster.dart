import '../../api/models/employee.dart';
import '../../api/models/enums.dart';
import '../history/name_search.dart';

/// What the Nhân sự list does with the people the server sent: which of them a
/// filter keeps, which of those a search finds, how they fall into groups, and the
/// counts the chips carry.
///
/// All of it is done here, in the app, because `GET /employees` can do none of it
/// (it takes `include_inactive`, `limit` and `offset` and nothing else). The page
/// therefore reads the whole roster once and works on it. This file has no widget
/// in it, so the rules can be tested without a screen.
///
/// A search folds names and codes the way the Lịch sử lists do ([foldName] and
/// [searchWords] of `name_search.dart`), so "hoang" finds the same people on both
/// tabs.

/// The positions people hold, each once, in the order a person reads a list of them:
/// what the position box of the form offers (decision D88).
///
/// It is the admin web page's `positionsInUse` (`web/admin/app.js`): the position of
/// everybody who is still employed and is not an admin, with the spaces round it
/// taken off and the empty ones left out, in alphabetical order without regard to
/// tone marks or case. The server has no list of positions of its own.
List<String> staffPositionsInUse(Iterable<Employee> people) {
  final found = <String>{};
  for (final person in people) {
    if (!person.isActive || person.role == Role.admin) continue;
    final position = person.position?.trim();
    if (position != null && position.isNotEmpty) found.add(position);
  }
  return found.toList()..sort((a, b) {
    final byLetters = foldName(a).compareTo(foldName(b));
    return byLetters != 0 ? byLetters : a.compareTo(b);
  });
}

/// "IT · NV0002": the position, when the person has one, and the code. The dot is
/// the boards'. A person with no position is the code alone.
String staffSubtitle(Employee employee) => [
  employee.position?.trim(),
  employee.employeeCode.trim(),
].whereType<String>().where((part) => part.isNotEmpty).join(' · ');

/// The team a person is listed under, or null for none. A blank team is none: the
/// server keeps `team` as a free text column, and "" and null both mean the person
/// has no group.
String? staffTeam(Employee employee) {
  final team = employee.team?.trim();
  return team == null || team.isEmpty ? null : team;
}

/// The kinds of filter the chips offer.
enum StaffFilterKind {
  /// Everybody who is still employed.
  all,

  /// One group.
  team,

  /// Nobody's group.
  ungrouped,

  /// Employed, and the server has no enrolled face for them.
  noFace,

  /// No longer employed.
  inactive,
}

/// One chip's question. Two filters are equal when they ask the same thing, so a
/// chip can be found again after the list has been read anew.
class StaffFilter {
  const StaffFilter._(this.kind) : team = null;

  /// The people of the group called [name].
  const StaffFilter.group(String name)
    : kind = StaffFilterKind.team,
      team = name;

  static const StaffFilter all = StaffFilter._(StaffFilterKind.all);
  static const StaffFilter ungrouped = StaffFilter._(StaffFilterKind.ungrouped);
  static const StaffFilter noFace = StaffFilter._(StaffFilterKind.noFace);
  static const StaffFilter inactive = StaffFilter._(StaffFilterKind.inactive);

  final StaffFilterKind kind;

  /// The group, for [StaffFilterKind.team] only.
  final String? team;

  @override
  bool operator ==(Object other) =>
      other is StaffFilter && other.kind == kind && other.team == team;

  @override
  int get hashCode => Object.hash(kind, team);

  @override
  String toString() => 'StaffFilter($kind${team == null ? '' : ', $team'})';
}

/// A chip: what it asks, what it says, and how many people it would leave.
class StaffChip {
  const StaffChip(this.filter, this.label, this.count);

  final StaffFilter filter;
  final String label;
  final int count;
}

/// People of one group, in the order the server sent them.
class StaffGroup {
  const StaffGroup({required this.team, required this.people});

  /// Null for the people who have no group.
  final String? team;
  final List<Employee> people;

  /// What the section is called.
  String get title => team ?? StaffRoster.ungroupedLabel;

  int get count => people.length;
}

/// The whole roster as the server sent it, and the ways the page looks at it.
class StaffRoster {
  StaffRoster(List<Employee> people)
    : people = List.unmodifiable(people),
      _keys = {for (final person in people) person.id: _keyOf(person)};

  /// Everyone, active or not, in the server's order: by group, then by name.
  /// That order is kept. Sorting it again here would quietly reorder the list
  /// HR is used to reading.
  final List<Employee> people;

  /// What the search looks in, by employee id: the folded name and code.
  final Map<int, String> _keys;

  late final Map<int, Employee> _byId = {
    for (final person in people) person.id: person,
  };

  /// The person with this id, whoever they are (active or not), or null.
  Employee? byId(int id) => _byId[id];

  /// The positions the people of the roster hold, for the form's position box.
  late final List<String> positions = staffPositionsInUse(people);

  /// The same people, in the same places, with [person] as the server now has them.
  /// A change that has just been made is shown from this at once, and the next
  /// reading of the roster corrects it if the server says otherwise.
  StaffRoster withPerson(Employee person) => StaffRoster([
    for (final other in people) other.id == person.id ? person : other,
  ]);

  static const String ungroupedLabel = 'Chưa phân nhóm';

  static String _keyOf(Employee person) =>
      '${foldName(person.fullName)} ${foldName(person.employeeCode)}';

  /// Still employed. Only these are in "Tất cả" and in the group chips.
  late final List<Employee> active = [
    for (final person in people)
      if (person.isActive) person,
  ];

  /// No longer employed: shown only under their own chip.
  late final List<Employee> inactive = [
    for (final person in people)
      if (!person.isActive) person,
  ];

  /// The chips, in the order they are shown: everybody, each group in the order
  /// the server listed it, the people with no group, the people with no face, the
  /// people who have left. A chip that would leave nobody is not offered, except
  /// the first: it would only lead to an empty list.
  ///
  /// The counts are of the roster, not of what a search leaves. They say how many
  /// people each chip stands for, and typing in the box does not change that.
  late final List<StaffChip> chips = _buildChips();

  List<StaffChip> _buildChips() {
    final teams = <String, int>{};
    var ungrouped = 0;
    var noFace = 0;
    for (final person in active) {
      final team = staffTeam(person);
      if (team == null) {
        ungrouped++;
      } else {
        teams[team] = (teams[team] ?? 0) + 1;
      }
      if (_lacksFace(person)) noFace++;
    }
    return [
      StaffChip(StaffFilter.all, 'Tất cả', active.length),
      for (final entry in teams.entries)
        StaffChip(StaffFilter.group(entry.key), entry.key, entry.value),
      if (ungrouped > 0)
        StaffChip(StaffFilter.ungrouped, ungroupedLabel, ungrouped),
      if (noFace > 0)
        StaffChip(StaffFilter.noFace, 'Chưa có khuôn mặt', noFace),
      if (inactive.isNotEmpty)
        StaffChip(StaffFilter.inactive, 'Đã vô hiệu hoá', inactive.length),
    ];
  }

  /// `== false` on purpose: null means the server did not say, and that must not
  /// read as a missing face.
  static bool _lacksFace(Employee person) => person.faceEnrolled == false;

  /// Whether [filter] is one of the chips. After the roster is read again a chip
  /// can be gone (the last person with no face has been given one), and a page
  /// that was on it goes back to everybody.
  bool offers(StaffFilter filter) => chips.any((chip) => chip.filter == filter);

  /// The people [filter] keeps, in the server's order.
  List<Employee> keep(StaffFilter filter) {
    return switch (filter.kind) {
      StaffFilterKind.all => active,
      StaffFilterKind.team => [
        for (final person in active)
          if (staffTeam(person) == filter.team) person,
      ],
      StaffFilterKind.ungrouped => [
        for (final person in active)
          if (staffTeam(person) == null) person,
      ],
      StaffFilterKind.noFace => [
        for (final person in active)
          if (_lacksFace(person)) person,
      ],
      StaffFilterKind.inactive => inactive,
    };
  }

  /// Whether [person] answers a search: every word of it is somewhere in the name
  /// or the code, without tone marks and without regard to case. An empty search
  /// finds everybody.
  bool matches(Employee person, List<String> words) {
    if (words.isEmpty) return true;
    final key = _keys[person.id] ?? _keyOf(person);
    return words.every(key.contains);
  }

  /// What the list shows: [filter]'s people who answer [query], in sections. The
  /// sections are the groups in the order the server listed them, and the people
  /// with no group come last. A group none of whose people are left is not there.
  List<StaffGroup> view(StaffFilter filter, String query) {
    final words = searchWords(query);
    final byTeam = <String, List<Employee>>{};
    final ungrouped = <Employee>[];
    for (final person in keep(filter)) {
      if (!matches(person, words)) continue;
      final team = staffTeam(person);
      if (team == null) {
        ungrouped.add(person);
      } else {
        byTeam.putIfAbsent(team, () => []).add(person);
      }
    }
    return [
      for (final entry in byTeam.entries)
        StaffGroup(team: entry.key, people: entry.value),
      if (ungrouped.isNotEmpty) StaffGroup(team: null, people: ungrouped),
    ];
  }
}
