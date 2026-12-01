import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/pages/staff/staff_roster.dart';

/// What the Nhân sự list does with the roster, with no screen: the search that
/// ignores tone marks, the filters, the groups and the counts on the chips.
///
/// The people are the roster of the boards (board 14, phone: 16 people, two of
/// them gone) with one person who has no face and one who has no group, so that
/// every chip has something to count.

Employee _person(
  int id,
  String name, {
  String? code,
  String? position,
  String? team,
  bool active = true,
  bool? face = true,
}) => Employee.fromJson({
  'id': id,
  'employee_code': code ?? 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'position': position,
  'team': team,
  'status': active ? 'active' : 'inactive',
  'role': 'employee',
  'face_enrolled': face,
});

/// In the order the server sends them: by group, then by name.
final _board = <Employee>[
  _person(2, 'Hồ Lê Minh Hoàng', position: 'IT', team: 'AZ'),
  _person(14, 'Lý Thanh Hằng', position: 'QA', team: 'AZ', active: false),
  _person(1, 'Trần Quang Dương', position: 'IT', team: 'AZ'),
  _person(15, 'Bùi Gia Khánh', position: 'BIM', team: 'BIM', active: false),
  _person(6, 'Châu Đoàn Anh Thư', position: 'BIM', team: 'BIM'),
  _person(7, 'Đặng Nguyễn Khánh Quỳnh', position: 'BIM', team: 'BIM'),
  _person(10, 'Nguyễn Chương Hoà', position: 'BIM', team: 'BIM'),
  _person(11, 'nguyễn văn tuấn', position: 'BIM', team: 'BIM', face: false),
  _person(12, 'Võ Ngọc Đức', position: 'BIM', team: 'BIM'),
  _person(4, 'Nguyễn Ngọc Kỳ Duyên', position: 'Kế toán', team: 'Hành chính'),
  _person(
    3,
    'Nguyễn Thị Như Ý',
    position: 'Hành chính đào tạo',
    team: 'Hành chính',
  ),
  _person(99, 'Administrator 1', code: 'ADMIN'),
];

List<String> _names(List<StaffGroup> groups) => [
  for (final group in groups)
    for (final person in group.people) person.fullName,
];

void main() {
  // How a name and a search are folded (no tone marks, no capitals, đ as d, a
  // letter written in pieces as the letter) is `foldName` of `name_search.dart`,
  // which the Lịch sử lists use too, and is tested in `name_search_test.dart`.
  // The searches below are the roster's own use of it.

  group('what a row says', () {
    test('is the position and the code, with a dot between them', () {
      expect(staffSubtitle(_board[0]), 'IT · NV0002');
    });

    test('is the code alone when there is no position', () {
      expect(staffSubtitle(_board.last), 'ADMIN');
      expect(staffSubtitle(_person(5, 'A', position: '   ')), 'NV0005');
    });

    test('a blank team is no team', () {
      expect(staffTeam(_person(5, 'A', team: '   ')), isNull);
      expect(staffTeam(_person(5, 'A', team: '')), isNull);
      expect(staffTeam(_person(5, 'A')), isNull);
      expect(staffTeam(_person(5, 'A', team: ' AZ ')), 'AZ');
    });
  });

  group('the chips', () {
    final roster = StaffRoster(_board);

    test(
      'are everybody, each group, no group, no face, gone, in that order',
      () {
        expect(
          [for (final chip in roster.chips) '${chip.label} ${chip.count}'],
          [
            'Tất cả 10',
            'AZ 2',
            'BIM 5',
            'Hành chính 2',
            'Chưa phân nhóm 1',
            'Chưa có khuôn mặt 1',
            'Đã vô hiệu hoá 2',
          ],
        );
      },
    );

    test(
      'count the people who are still employed, never those who have left',
      () {
        // 12 people, 2 of them gone.
        expect(roster.people, hasLength(12));
        expect(roster.active, hasLength(10));
        expect(roster.inactive, hasLength(2));
        expect(roster.chips.first.count, 10);
      },
    );

    test('keep the order the server listed the groups in', () {
      final reversed = StaffRoster([
        _person(1, 'A', team: 'Zeta'),
        _person(2, 'B', team: 'Alpha'),
      ]);
      expect(
        [for (final chip in reversed.chips) chip.label],
        ['Tất cả', 'Zeta', 'Alpha'],
      );
    });

    test('are left out when they would count nobody, but "Tất cả" stays', () {
      final plain = StaffRoster([_person(1, 'A', team: 'AZ')]);
      expect([for (final chip in plain.chips) chip.label], ['Tất cả', 'AZ']);

      final empty = StaffRoster(const []);
      expect([for (final chip in empty.chips) chip.label], ['Tất cả']);
      expect(empty.chips.single.count, 0);
    });

    test('count a group that has only people who left as no chip at all', () {
      final gone = StaffRoster([
        _person(1, 'A', team: 'AZ'),
        _person(2, 'B', team: 'QA', active: false),
      ]);
      expect(
        [for (final chip in gone.chips) chip.label],
        ['Tất cả', 'AZ', 'Đã vô hiệu hoá'],
      );
    });

    test('count a face the server did not mention as a face', () {
      // `face_enrolled` null: the server did not say, which is not "no face".
      final unknown = StaffRoster([_person(1, 'A', team: 'AZ', face: null)]);
      expect([for (final chip in unknown.chips) chip.label], ['Tất cả', 'AZ']);
    });

    test('say whether a filter is one of them', () {
      expect(roster.offers(StaffFilter.all), isTrue);
      expect(roster.offers(const StaffFilter.group('BIM')), isTrue);
      expect(roster.offers(const StaffFilter.group('QA')), isFalse);
      expect(roster.offers(StaffFilter.noFace), isTrue);
      expect(
        StaffRoster([_person(1, 'A')]).offers(StaffFilter.noFace),
        isFalse,
      );
    });

    test('two filters that ask the same thing are equal', () {
      expect(const StaffFilter.group('AZ'), const StaffFilter.group('AZ'));
      expect(
        const StaffFilter.group('AZ'),
        isNot(const StaffFilter.group('BIM')),
      );
      expect(StaffFilter.all, isNot(StaffFilter.inactive));
      expect(
        const StaffFilter.group('AZ').hashCode,
        const StaffFilter.group('AZ').hashCode,
      );
    });
  });

  group('the groups', () {
    final roster = StaffRoster(_board);

    test('show everybody still employed, by group, in the server order', () {
      final groups = roster.view(StaffFilter.all, '');
      expect(
        [for (final g in groups) '${g.title} ${g.count}'],
        ['AZ 2', 'BIM 5', 'Hành chính 2', 'Chưa phân nhóm 1'],
      );
      expect(_names(groups), [
        'Hồ Lê Minh Hoàng',
        'Trần Quang Dương',
        'Châu Đoàn Anh Thư',
        'Đặng Nguyễn Khánh Quỳnh',
        'Nguyễn Chương Hoà',
        'nguyễn văn tuấn',
        'Võ Ngọc Đức',
        'Nguyễn Ngọc Kỳ Duyên',
        'Nguyễn Thị Như Ý',
        'Administrator 1',
      ]);
    });

    test('hide the people who left until their own chip is chosen', () {
      expect(
        _names(roster.view(StaffFilter.all, '')),
        isNot(contains('Lý Thanh Hằng')),
      );
      expect(_names(roster.view(StaffFilter.inactive, '')), [
        'Lý Thanh Hằng',
        'Bùi Gia Khánh',
      ]);
      expect(
        [for (final g in roster.view(StaffFilter.inactive, '')) g.title],
        ['AZ', 'BIM'],
      );
    });

    test('a group chip keeps one group', () {
      final groups = roster.view(const StaffFilter.group('Hành chính'), '');
      expect(groups, hasLength(1));
      expect(groups.single.title, 'Hành chính');
      expect(_names(groups), ['Nguyễn Ngọc Kỳ Duyên', 'Nguyễn Thị Như Ý']);
    });

    test('"Chưa phân nhóm" keeps the people with no group', () {
      final groups = roster.view(StaffFilter.ungrouped, '');
      expect(groups.single.team, isNull);
      expect(groups.single.title, 'Chưa phân nhóm');
      expect(_names(groups), ['Administrator 1']);
    });

    test(
      '"Chưa có khuôn mặt" keeps the people with no face, under their group',
      () {
        final groups = roster.view(StaffFilter.noFace, '');
        expect(groups.single.title, 'BIM');
        expect(_names(groups), ['nguyễn văn tuấn']);
      },
    );

    test(
      'the people with no group come last, wherever the server put them',
      () {
        final first = StaffRoster([
          _person(1, 'Không Nhóm'),
          _person(2, 'Có Nhóm', team: 'AZ'),
        ]);
        expect(
          [for (final g in first.view(StaffFilter.all, '')) g.title],
          ['AZ', 'Chưa phân nhóm'],
        );
      },
    );
  });

  group('the search', () {
    final roster = StaffRoster(_board);

    List<String> find(String query, [StaffFilter filter = StaffFilter.all]) =>
        _names(roster.view(filter, query));

    test('finds a name typed with its tone marks', () {
      expect(find('Hoàng'), ['Hồ Lê Minh Hoàng']);
      expect(find('Quỳnh'), ['Đặng Nguyễn Khánh Quỳnh']);
    });

    test('finds a name typed without them', () {
      expect(find('hoang'), ['Hồ Lê Minh Hoàng']);
      expect(find('quynh'), ['Đặng Nguyễn Khánh Quỳnh']);
      expect(find('duc'), ['Võ Ngọc Đức']);
    });

    test('does not mind the case or the extra spaces', () {
      expect(find('  HOANG  '), ['Hồ Lê Minh Hoàng']);
      expect(find('NGUYỄN VĂN'), ['nguyễn văn tuấn']);
    });

    test('finds "Đ" with "d" and with "đ"', () {
      expect(find('đặng'), ['Đặng Nguyễn Khánh Quỳnh']);
      expect(find('dang'), ['Đặng Nguyễn Khánh Quỳnh']);
      expect(find('Đức'), ['Võ Ngọc Đức']);
    });

    test('finds a name the server stored with its marks in pieces, by either spelling', () {
      // "Hoàng" as H, o, a, a combining grave, n, g, made from the code point so
      // that no editor joins it to the letter. The search folds it the way the
      // Lịch sử lists do (`foldName`).
      final grave = String.fromCharCode(0x0300);
      final pieces = StaffRoster([
        _person(21, 'Lê Văn Hoa${grave}ng', position: 'IT', team: 'AZ'),
      ]);
      List<String> found(String query) =>
          _names(pieces.view(StaffFilter.all, query));
      expect(found('hoang'), ['Lê Văn Hoa${grave}ng']);
      expect(found('Hoàng'), ['Lê Văn Hoa${grave}ng']);
      expect(found('van hoang'), ['Lê Văn Hoa${grave}ng']);
    });

    test('finds a tone mark written the other way round, as people do', () {
      // "Hoà" is the roster's spelling; "Hòa" is the other one in use.
      expect(find('chương hòa'), ['Nguyễn Chương Hoà']);
      expect(find('chương hoà'), ['Nguyễn Chương Hoà']);
      expect(find('chuong hoa'), ['Nguyễn Chương Hoà']);
    });

    test('finds a person by code, in any case', () {
      expect(find('NV0012'), ['Võ Ngọc Đức']);
      expect(find('nv0012'), ['Võ Ngọc Đức']);
      expect(find('0012'), ['Võ Ngọc Đức']);
      expect(find('admin'), ['Administrator 1']);
    });

    test('wants every word, in any order', () {
      expect(find('minh hoang'), ['Hồ Lê Minh Hoàng']);
      expect(find('hoang minh'), ['Hồ Lê Minh Hoàng']);
      expect(find('minh duc'), isEmpty);
    });

    test('finds a part of a word', () {
      expect(find('nguy'), [
        'Đặng Nguyễn Khánh Quỳnh',
        'Nguyễn Chương Hoà',
        'nguyễn văn tuấn',
        'Nguyễn Ngọc Kỳ Duyên',
        'Nguyễn Thị Như Ý',
      ]);
    });

    test('an empty search finds everybody the chip keeps', () {
      expect(find(''), hasLength(10));
      expect(find('   '), hasLength(10));
    });

    test('looks only in the chip that is chosen', () {
      expect(find('hoang', const StaffFilter.group('AZ')), [
        'Hồ Lê Minh Hoàng',
      ]);
      expect(find('hoang', const StaffFilter.group('BIM')), isEmpty);
      // Somebody who has left is found under their own chip and not under "Tất cả".
      expect(find('hang'), isEmpty);
      expect(find('hang', StaffFilter.inactive), ['Lý Thanh Hằng']);
    });

    test('a group with nobody left is not drawn', () {
      final groups = roster.view(StaffFilter.all, 'hoang');
      expect(groups, hasLength(1));
      expect(groups.single.title, 'AZ');
      expect(groups.single.count, 1);
    });

    test('says no group for no match', () {
      expect(roster.view(StaffFilter.all, 'khong co ai ten nhu vay'), isEmpty);
    });
  });

  group('the positions the form lists (decision D88)', () {
    Employee held(
      int id,
      String? position, {
      String role = 'employee',
      bool active = true,
    }) => Employee.fromJson({
      'id': id,
      'employee_code': 'NV$id',
      'full_name': 'Người $id',
      'position': position,
      'role': role,
      'status': active ? 'active' : 'inactive',
    });

    test('are the ones the people still employed hold, each once', () {
      // The board: IT twice, BIM five times, Kế toán, Hành chính đào tạo; "QA"
      // belongs to somebody who has left and is not offered.
      expect(StaffRoster(_board).positions, [
        'BIM',
        'Hành chính đào tạo',
        'IT',
        'Kế toán',
      ]);
      expect(staffPositionsInUse(_board), StaffRoster(_board).positions);
    });

    test('are in the order of the letters, without regard to the tone marks', () {
      final roster = StaffRoster([
        held(1, 'Đào tạo'),
        held(2, 'Điều phối'),
        held(3, 'Kế toán'),
        held(4, 'An ninh'),
        held(5, 'Ế'),
      ]);
      // "dao tao" < "dieu phoi" < "e" < "ke toan" with "an ninh" before them all.
      expect(roster.positions, ['An ninh', 'Đào tạo', 'Điều phối', 'Ế', 'Kế toán']);
    });

    test('count the position of an admin for nobody', () {
      final roster = StaffRoster([
        held(1, 'Giám đốc', role: 'admin'),
        held(2, 'Kế toán'),
      ]);
      expect(roster.positions, ['Kế toán']);
    });

    test('leave out a position that is empty or only spaces, and trim the rest', () {
      final roster = StaffRoster([
        held(1, null),
        held(2, ''),
        held(3, '   '),
        held(4, '  IT '),
        held(5, 'IT'),
      ]);
      expect(roster.positions, ['IT']);
    });

    test('keep two spellings that differ in case apart, the same way every time', () {
      final roster = StaffRoster([held(1, 'it'), held(2, 'IT')]);
      expect(roster.positions, ['IT', 'it']);
    });

    test('are none for a roster nobody has a position in', () {
      expect(StaffRoster([held(1, null)]).positions, isEmpty);
      expect(StaffRoster(const []).positions, isEmpty);
    });
  });

  group('a roster with one person shown as the server just answered', () {
    final roster = StaffRoster(_board);

    test('has the same people in the same places, and the new one in place of the old', () {
      final answered = Employee.fromJson({
        'id': 6,
        'employee_code': 'NV0006',
        'full_name': 'Châu Đoàn Anh Thư (đã sửa)',
        'position': 'BIM',
        'team': 'BIM',
        'status': 'active',
        'role': 'employee',
        'face_enrolled': true,
      });
      final next = roster.withPerson(answered);
      expect([for (final person in next.people) person.id], [
        for (final person in roster.people) person.id,
      ]);
      expect(next.byId(6)!.fullName, 'Châu Đoàn Anh Thư (đã sửa)');
      expect(roster.byId(6)!.fullName, 'Châu Đoàn Anh Thư');
      expect(next.byId(7), same(roster.byId(7)));
    });

    test('counts a person who was just deactivated under their own chip', () {
      final gone = roster.byId(6)!.copyWith(
        status: EmployeeStatus.inactive,
        faceEnrolled: false,
      );
      final next = roster.withPerson(gone);
      final chips = {for (final chip in next.chips) chip.label: chip.count};
      final before = {for (final chip in roster.chips) chip.label: chip.count};
      expect(chips['Tất cả'], before['Tất cả']! - 1);
      expect(chips['BIM'], before['BIM']! - 1);
      expect(chips['Đã vô hiệu hoá'], before['Đã vô hiệu hoá']! + 1);
      // Somebody who has left is not counted among those with no face.
      expect(chips['Chưa có khuôn mặt'], before['Chưa có khuôn mặt']);
    });

    test('is the same roster when the person is not on it', () {
      final stranger = Employee.fromJson({
        'id': 500,
        'employee_code': 'NV0500',
        'full_name': 'Người Lạ',
        'status': 'active',
        'role': 'employee',
      });
      final next = roster.withPerson(stranger);
      expect(next.people, hasLength(roster.people.length));
      expect(next.byId(500), isNull);
    });
  });
}
