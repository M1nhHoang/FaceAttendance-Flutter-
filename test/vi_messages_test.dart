import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/api/vi_messages.dart';

/// What a person is told when the app cannot get an answer.
///
/// The client words these failures in English (`ApiClient`), and a screen prints
/// `ApiException.message`, so they are translated at the same boundary as the
/// server's own messages. Before this, a month that could not be loaded said
/// "cannot reach the server at http://..." (found on the Lịch sử page, 3.2.6).
void main() {
  group('the failures of the connection', () {
    test('an unreachable server is told without its address', () {
      final said = viMessage('cannot reach the server at http://10.0.2.2:5080');
      expect(said, 'Không kết nối được tới máy chủ.');
      expect(said, isNot(contains('http')));
    });

    test('the others the client can word', () {
      expect(viMessage('the server did not answer in time'), 'Máy chủ không trả lời.');
      expect(
        viMessage('the connection was interrupted: Connection closed'),
        'Kết nối bị ngắt.',
      );
      expect(
        viMessage('the secure connection to the server was refused'),
        'Không tạo được kết nối bảo mật tới máy chủ.',
      );
      expect(
        viMessage('unexpected response from the server: <html>502</html>'),
        'Không đọc được câu trả lời của máy chủ.',
      );
      expect(viMessage('request failed'), 'Yêu cầu không thành công.');
      expect(viMessage('could not load image'), 'Không tải được ảnh.');
    });

    test('a message nobody has translated is still returned as it came', () {
      expect(viMessage('something new the server says'), 'something new the server says');
    });
  });

  group('what a manual check can be refused with (S5)', () {
    test('a time that has not come, which the database refuses', () {
      expect(
        viMessage(
          'the database refused that check: new row for relation "time_logs" '
          'violates check constraint "ck_time_logs_not_in_future"',
        ),
        'Giờ này chưa tới.',
      );
    });

    test('any other row the database refuses', () {
      expect(
        viMessage(
          'the database refused that check: new row for relation "time_logs" '
          'violates check constraint "ck_time_logs_source_provenance"',
        ),
        'Không ghi được lượt chấm công.',
      );
    });

    test('somebody who has left, with the date the way the page writes it', () {
      expect(
        viMessage(
          'nhân viên đã nghỉ việc từ 2026-11-10; '
          'không thể chấm công cho ngày sau đó',
        ),
        'Nhân viên đã nghỉ việc từ 10/11/2026, '
        'không thể chấm công cho ngày sau đó.',
      );
    });

    test('a check within a minute of another, and the separation of duties, were already told', () {
      expect(
        viMessage('a check already exists within 60 seconds of that time'),
        'Đã có lượt chấm công khác trong vòng 60 giây quanh giờ đó.',
      );
      expect(
        viMessage('you cannot record your own attendance'),
        'Bạn không thể tự chấm công cho mình.',
      );
      expect(viMessage('a reason is required'), 'Nhập lý do.');
    });
  });

  group('every sentence ends with one full stop (decision D144)', () {
    // Every message the file translates, one example for each pattern. A sentence a
    // person reads ends with a full stop, as the app's own error sentences do; a
    // short label, a button, a chip and a title do not, and none of these is one.
    const messages = [
      'no face detected',
      'face not recognised',
      'no face enrolled for this account',
      'the face does not match the signed-in account',
      'an image file is required',
      'no photo',
      'no enrolled image',
      'account is not active',
      'account is inactive',
      'authentication required',
      'incorrect username or password',
      'invalid or expired token',
      'insufficient privileges',
      'not found',
      'no such employee',
      'login_name and password are required',
      'current password is incorrect',
      'current_password and new_password are required',
      'the new password is the same as the current one',
      "only an admin may set another person's password",
      'this person has no login name to set a password for',
      'only an admin may change a role',
      'only an admin may create an admin',
      'only an admin may deactivate an admin',
      'you cannot change your own role',
      'you cannot deactivate your own account',
      'full_name is required',
      'full_name cannot be empty',
      'name is required',
      'name cannot be empty',
      'phone is required',
      'a reason is required',
      'you cannot record your own attendance',
      'you cannot excuse your own day; ask another approver',
      'you cannot alter the excusal on your own day',
      'no timesheet for that employee and date',
      'no policy governs that employee on that date',
      'employee_id and an ISO-8601 logged_at are required',
      'checks are per employee; give a numeric employee_id',
      'allowances are per employee; give a numeric employee_id',
      'invalid date range',
      'invalid date range; use ?month=YYYY-MM or ?from=&to=',
      'month must be YYYY-MM',
      'work_date must be YYYY-MM-DD',
      'start_time must be before end_time',
      "group_id must be an integer or 'default'",
      'device_code is required',
      'invalid station key',
      'station access is not configured on this server',
      'kind must be station or mobile',
      "variant must be 'normal' or 'masked'",
      'the server did not answer in time',
      'the secure connection to the server was refused',
      'request failed',
      'could not load image',
      'cannot reach the server at http://10.0.2.2:5080',
      'the connection was interrupted: Connection reset by peer',
      'unexpected response from the server: <html>502</html>',
      'a check was already recorded within 60 seconds',
      'a check already exists within 60 seconds of that time',
      'the database refused that check: new row violates check constraint '
          '"ck_time_logs_not_in_future"',
      'the database refused that check: something else',
      'nhân viên đã nghỉ việc từ 2026-11-10; không thể chấm công cho ngày sau đó',
      '2 faces detected; enrolment needs exactly one',
      'this face is already enrolled to Võ Ngọc Đức (NV0012), matched at 97.5%',
      "employee_code 'NV0099' already exists",
      "login_name 'moivao' already exists",
      "group 'BIM' already exists",
      'unknown group_id 99',
      'group_id must be an integer, got abc',
      'no employee 99',
      'employee_code is required',
      'start_time must be HH:MM',
      'limit must be an integer',
      'enrolment failed: no embedding',
      'a value is out of range: phone',
    ];

    for (final message in messages) {
      test(message, () {
        final said = viMessage(message);
        // Translated: the English is gone.
        expect(said, isNot(message));
        expect(said, endsWith('.'));
        expect(said, isNot(endsWith('..')));
      });
    }

    test('the debounce is told as reassurance, ending with its stop', () {
      expect(
        viMessage('a check was already recorded within 60 seconds'),
        'Bạn vừa chấm công xong rồi.',
      );
    });

    test('a pattern that ends with a value says it before the stop', () {
      expect(
        viMessage('this face is already enrolled to Võ Ngọc Đức (NV0012), matched at 97.5%'),
        'Khuôn mặt này đã được đăng ký cho Võ Ngọc Đức (NV0012), trùng khớp 97.5%.',
      );
      expect(
        viMessage('employee_code is required'),
        'Thiếu thông tin bắt buộc: employee_code.',
      );
    });
  });

  group('ApiException.message', () {
    test('is in Vietnamese when the request never reached the server', () async {
      ApiClient.instance.httpClient = MockClient(
        (request) => throw const SocketException('Connection refused'),
      );
      addTearDown(() => ApiClient.instance.httpClient = http.Client());

      await expectLater(
        Api.timesheets.allowances(month: DateTime(2026, 11)),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isNetwork, 'isNetwork', isTrue)
              .having((e) => e.message, 'message', 'Không kết nối được tới máy chủ.')
              .having(
                (e) => e.rawMessage,
                'rawMessage',
                startsWith('cannot reach the server'),
              ),
        ),
      );
    });
  });
}
