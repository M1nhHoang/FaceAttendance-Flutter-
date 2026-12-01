import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pages/history/name_search.dart';

/// Searching by name with no regard for capitals or tone marks, as the admin web
/// page does (`fold` in `app.js`). The one fold of the app: the Lịch sử lists and
/// the Nhân sự list both use it (slice S11 put the Nhân sự list's own copy,
/// `foldForSearch`, and its tests here).

void main() {
  group('foldName', () {
    test('takes the marks off every Vietnamese letter', () {
      expect(foldName('Hồ Lê Minh Hoàng'), 'ho le minh hoang');
      expect(foldName('Nguyễn Ngọc Kỳ Duyên'), 'nguyen ngoc ky duyen');
      expect(foldName('Đặng Nguyễn Khánh Quỳnh'), 'dang nguyen khanh quynh');
      expect(foldName('Võ Ngọc Đức'), 'vo ngoc duc');
      expect(foldName('Trần Thị Mai'), 'tran thi mai');
      expect(foldName('Nguyễn Thị Như Ý'), 'nguyen thi nhu y');
    });

    test('reads every Vietnamese vowel with every tone', () {
      expect(foldName('àáảãạ ằắẳẵặ ầấẩẫậ'), 'aaaaa aaaaa aaaaa');
      expect(foldName('èéẻẽẹ ềếểễệ'), 'eeeee eeeee');
      expect(foldName('ìíỉĩị'), 'iiiii');
      expect(foldName('òóỏõọ ồốổỗộ ờớởỡợ'), 'ooooo ooooo ooooo');
      expect(foldName('ùúủũụ ừứửữự'), 'uuuuu uuuuu');
      expect(foldName('ỳýỷỹỵ'), 'yyyyy');
    });

    test('is the same for capitals and small letters, and đ is d', () {
      expect(foldName('ĐỨC'), foldName('đức'));
      expect(foldName('ĐỨC'), 'duc');
      expect(foldName('HOÀNG'), 'hoang');
    });

    test('reads a letter whose marks are given by their code points', () {
      // The marks are made from their code points and not typed, so that no
      // editor can join them to the letter and turn this into the tests above.
      final grave = String.fromCharCode(0x0300);
      final circumflex = String.fromCharCode(0x0302);
      final acute = String.fromCharCode(0x0301);
      final dotBelow = String.fromCharCode(0x0323);
      // "Hoàng" as H, o, a, a combining grave, n, g: what some keyboards and some
      // databases produce.
      expect(foldName('Hoa${grave}ng'), 'hoang');
      // "Trế" as T, r, e, a combining circumflex, a combining acute.
      expect(foldName('Tre$circumflex$acute'), 'tre');
      // "Vô Ngọc" in pieces is read as the same name.
      expect(foldName('Vo$circumflex Ngo${dotBelow}c'), 'vo ngoc');
    });

    test('reads a letter written in pieces as the letter', () {
      // "e" followed by the combining circumflex and the combining acute.
      expect(foldName('ế'), 'e');
      expect(foldName('Hoàng'), 'hoang');
    });

    test('leaves digits, spaces and other letters alone', () {
      expect(foldName('NV0012'), 'nv0012');
      expect(foldName('a b'), 'a b');
      expect(foldName('Administrator 1'), 'administrator 1');
    });
  });

  group('searchWords and matchesWords', () {
    test('split on any run of spaces and drop the empty ones', () {
      expect(searchWords('  Minh   HOÀNG '), ['minh', 'hoang']);
      expect(searchWords('   '), isEmpty);
      expect(searchWords(''), isEmpty);
    });

    test('a person is found when every word is in the name or the code', () {
      final words = searchWords('minh hoang');
      expect(matchesWords(words, 'Hồ Lê Minh Hoàng', 'NV0002'), isTrue);
      expect(matchesWords(words, 'Hồ Lê Minh', 'NV0002'), isFalse);
      expect(matchesWords(searchWords('nv0002'), 'Hồ Lê Minh Hoàng', 'NV0002'), isTrue);
    });

    test('no words find everybody', () {
      expect(matchesWords(const [], 'Hồ Lê Minh Hoàng', 'NV0002'), isTrue);
    });

    test('a word is a piece of a name, so "hòa" finds "Hoà" and "Hoàng"', () {
      final words = searchWords('hòa');
      expect(matchesWords(words, 'Nguyễn Chương Hoà', 'NV0010'), isTrue);
      expect(matchesWords(words, 'Hồ Lê Minh Hoàng', 'NV0002'), isTrue);
      expect(matchesWords(words, 'Võ Ngọc Đức', 'NV0012'), isFalse);
    });
  });
}
