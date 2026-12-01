import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/api/api_exception.dart';
import 'package:flutter_application_1/api/vi_messages.dart';
import 'package:flutter_application_1/pages/staff/staff_account_rules.dart';

/// The rules of a login name and a password (slices S9 and S10, decisions D121 and
/// D122): what the server takes, what it answers with a 500, and what the screens say.

void main() {
  group('a login name', () {
    test('has to be there', () {
      expect(StaffAccountRules.loginName(''), StaffAccountRules.loginMissing);
      expect(StaffAccountRules.loginName('   '), StaffAccountRules.loginMissing);
    });

    test('fits the 50 characters of its column, counted after the trim', () {
      expect(StaffAccountRules.loginName('a' * 50), isNull);
      expect(StaffAccountRules.loginName('  ${'a' * 50}  '), isNull);
      expect(
        StaffAccountRules.loginName('a' * 51),
        StaffAccountRules.loginTooLong,
      );
      // Characters, not bytes: the column is `varchar(50)`.
      expect(StaffAccountRules.loginName('đ' * 50), isNull);
      // Nor the units of a Dart string: an emoji is one character and two units.
      final fifty = '${'a' * 49}😀';
      expect(fifty.length, 51);
      expect(StaffAccountRules.loginName(fifty), isNull);
      expect(
        StaffAccountRules.loginName('${fifty}a'),
        StaffAccountRules.loginTooLong,
      );
    });

    test('anything else the server takes is taken', () {
      for (final name in ['hoanghlm', 'Nhuy', 'nguyen.van-a', 'a b', '12345']) {
        expect(StaffAccountRules.loginName(name), isNull, reason: name);
      }
    });

    test('the words are short, plain and end in a full stop', () {
      for (final words in [
        StaffAccountRules.loginMissing,
        StaffAccountRules.loginTooLong,
        StaffAccountRules.loginTaken,
      ]) {
        expect(words, endsWith('.'));
        expect(words.contains('—') || words.contains('–'), isFalse);
      }
    });
  });

  group('a password', () {
    test('has to be there, and an empty box is told the right thing', () {
      expect(StaffAccountRules.password(''), StaffAccountRules.passwordMissing);
      expect(
        StaffAccountRules.password(
          '',
          missing: StaffAccountRules.newPasswordMissing,
        ),
        StaffAccountRules.newPasswordMissing,
      );
    });

    test('has six characters at the least, the server\'s own rule', () {
      expect(StaffAccountRules.passwordMin, 6);
      expect(
        StaffAccountRules.password('12345'),
        StaffAccountRules.passwordTooShort,
      );
      expect(StaffAccountRules.password('123456'), isNull);
      expect(StaffAccountRules.passwordTooShort, 'Mật khẩu cần ít nhất 6 ký tự.');
      // Characters as the server counts them, one for each code point, and not the
      // units of a Dart string: three emoji are three characters and six units.
      expect(
        StaffAccountRules.password('😀😀😀'),
        StaffAccountRules.passwordTooShort,
      );
      expect(StaffAccountRules.password('😀' * 6), isNull);
    });

    test('a space at either end is refused, and not trimmed away', () {
      // The sign-in screen trims what it sends, so such a password could be set and
      // never used from the app (decision of the main session, 2026-11-27).
      for (final padded in [
        ' abcdef',
        'abcdef ',
        ' abcd ',
        '      ',
        '\tabcdef',
        'abcdef\n',
        ' abcdef',
      ]) {
        expect(
          StaffAccountRules.password(padded),
          StaffAccountRules.passwordSpaces,
          reason: '"$padded"',
        );
      }
      expect(
        StaffAccountRules.passwordSpaces,
        'Mật khẩu không được bắt đầu hay kết thúc bằng dấu cách.',
      );
      // A space inside is a character like any other.
      expect(StaffAccountRules.password('abc def'), isNull);
      expect(StaffAccountRules.password('mat khau 1'), isNull);
      // An empty box is told it is empty, and not that it has spaces.
      expect(StaffAccountRules.password(''), StaffAccountRules.passwordMissing);
    });

    test('has 72 bytes at the most, which bcrypt refuses beyond', () {
      expect(StaffAccountRules.password('a' * 72), isNull);
      expect(
        StaffAccountRules.password('a' * 73),
        StaffAccountRules.passwordTooLong,
      );
      // A Vietnamese letter is more than one byte: 25 of "ế" (3 bytes each) are 75.
      final marked = 'ế' * 25;
      expect(utf8.encode(marked).length, 75);
      expect(
        StaffAccountRules.password(marked),
        StaffAccountRules.passwordTooLong,
      );
      expect(StaffAccountRules.password('ế' * 24), isNull);
    });
  });

  group('the sign-in screen and the password the forms set', () {
    // The forms of S9 and S10 set a password with `POST /employees` and `PATCH
    // /employees/<id>`, exactly as it is typed. The sign-in screen of the app sends what
    // is typed in its password box after `trim()` (and saves the same for the
    // remembered sign-in). The two meet here: a password the forms let through is one
    // the sign-in screen sends unchanged, so the person can sign in with it.
    final source = File('lib/login_page/login_page.dart').readAsStringSync();

    test('the sign-in screen trims the password it sends and the one it keeps', () {
      final sent = RegExp(
        r'password:\s*_passwordController\.text\.trim\(\)',
      ).allMatches(source);
      // `Api.auth.login(...)` and `RememberedLogin.instance.save(...)`. If the screen
      // stops trimming, a padded password would be usable, and the rule against it
      // (StaffAccountRules.passwordSpaces) can be looked at again.
      expect(sent.length, 2);
      expect(
        RegExp(r'password:\s*_passwordController\.text[,)]').hasMatch(source),
        isFalse,
        reason: 'a password sent untrimmed somewhere else on that screen',
      );
    });

    test('every password the forms take is sent by the sign-in screen as it is', () {
      // What the sign-in screen does to the password before it sends it.
      String signInSends(String typed) => typed.trim();
      final random = math.Random(11);
      final samples = [
        'abcdef',
        'abc def',
        'mat khau 1',
        'ế' * 24,
        'a' * 72,
        ' abcdef',
        'abcdef ',
        '      ',
        '\tabcdef',
        for (var i = 0; i < 500; i++) staffRandomPassword(random: random),
      ];
      var taken = 0;
      for (final password in samples) {
        if (StaffAccountRules.password(password) != null) continue;
        taken++;
        expect(signInSends(password), password, reason: '"$password"');
      }
      // The refused ones are refused for their spaces, and nothing else in the list.
      expect(taken, samples.length - 4);
    });
  });

  group('the words of the server that the forms show (rule 3.2.6)', () {
    test('end in a full stop, as the forms\' own do', () {
      for (final refusal in [
        // POST /employees, and the route guard of both routes.
        'insufficient privileges',
        'authentication required',
        'invalid or expired token',
        'account is not active',
        'only an admin may create an admin',
        'full_name is required',
        'phone is required',
        'unknown group_id 99',
        "group_id must be an integer, got 'x'",
        // PATCH /employees/<id> with a password.
        "only an admin may set another person's password",
        'this person has no login name to set a password for',
        'not found',
      ]) {
        final words = viMessage(refusal);
        expect(words, isNot(refusal), reason: '"$refusal" is not translated');
        expect(words, endsWith('.'), reason: words);
        expect(words.contains('—') || words.contains('–'), isFalse);
      }
    });
  });

  group('the second box of a new password', () {
    test('has to be typed', () {
      expect(
        StaffAccountRules.confirm('abcdef', ''),
        StaffAccountRules.confirmMissing,
      );
    });

    test('has to be the same, letter for letter', () {
      expect(StaffAccountRules.confirm('abcdef', 'abcdef'), isNull);
      expect(
        StaffAccountRules.confirm('abcdef', 'abcdeF'),
        StaffAccountRules.confirmMismatch,
      );
      expect(
        StaffAccountRules.confirm('abcdef', 'abcdef '),
        StaffAccountRules.confirmMismatch,
      );
    });
  });

  group('a login name the server says is taken', () {
    test('is a 409 about login_name', () {
      expect(
        StaffAccountRules.loginTakenBy(
          const ApiException(
            "login_name 'hoanghlm' already exists",
            statusCode: 409,
          ),
        ),
        isTrue,
      );
    });

    test('and nothing else is', () {
      expect(
        StaffAccountRules.loginTakenBy(
          const ApiException(
            "employee_code 'NV0002' already exists",
            statusCode: 409,
          ),
        ),
        isFalse,
      );
      expect(
        StaffAccountRules.loginTakenBy(
          const ApiException('phone is required', statusCode: 400),
        ),
        isFalse,
      );
      expect(
        StaffAccountRules.loginTakenBy(
          const ApiException.network('cannot reach the server at x'),
        ),
        isFalse,
      );
    });
  });

  group('a password made up (decision D122)', () {
    test('is ten letters of the alphabet, with each kind among them', () {
      final random = math.Random(7);
      for (var i = 0; i < 500; i++) {
        final made = staffRandomPassword(random: random);
        expect(made, hasLength(10));
        expect(
          made.split('').every(staffPasswordAlphabet.contains),
          isTrue,
          reason: made,
        );
        expect(made, contains(RegExp('[a-z]')));
        expect(made, contains(RegExp('[A-Z]')));
        expect(made, contains(RegExp('[0-9]')));
        // What the screens would say of it: nothing.
        expect(StaffAccountRules.password(made), isNull);
      }
    });

    test('has none of the letters that are read for one another', () {
      for (final letter in ['0', 'O', 'o', '1', 'l', 'I']) {
        expect(staffPasswordAlphabet.contains(letter), isFalse, reason: letter);
      }
    });

    test('is not the same twice', () {
      final made = {for (var i = 0; i < 50; i++) staffRandomPassword()};
      expect(made, hasLength(50));
    });
  });
}
