/// Stand-ins for the attestation's three outside parties: the server's
/// `/attest` and check routes (through `MockClient`, so the real endpoints,
/// headers and multipart forms are exercised), Play Integrity, and App Attest.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'package:flutter_application_1/services/attestation/attest_platform.dart';
import 'package:flutter_application_1/services/attestation/attestation.dart';

import 'multipart.dart';

http.Response jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// A challenge answer, as `GET /attest/challenge` sends it.
Map<String, dynamic> challengeData(
  String challenge, {
  bool android = true,
  bool ios = true,
  bool bypass = false,
  int expiresIn = 600,
}) => {
  'challenge': challenge,
  'expires_in': expiresIn,
  'android': android,
  'ios': ios,
  'bypass': bypass,
};

/// A 428 refusal with the server's own words.
http.Response refusal(String attest, {int status = 428}) => jsonResponse({
  'ok': false,
  'error': switch (attest) {
    'missing' => 'Thiếu mã xác thực',
    'unsupported' => 'Thiết bị không được hỗ trợ xác thực',
    'challenge' => 'Mã xác thực đã hết hạn. Hãy thử lại.',
    'register' => 'Thiết bị chưa đăng ký khoá xác thực. Hãy thử lại.',
    'session' => 'Máy chấm công chưa được xác thực',
    _ => 'Không kết nối được Google',
  },
  'attest': attest,
}, status: status);

/// What a check route answers when it records the check.
http.Response recorded() => jsonResponse({
  'ok': true,
  'data': {
    'recorded': true,
    'log_id': 77,
    'work_date': '2026-12-16',
    'logged_at': '2026-12-16T08:01:02',
  },
});

/// The server. Each route answers from its queue, in order; when a queue is
/// down to its last answer, that one is repeated.
class FakeAttestServer {
  /// For `GET /attest/challenge` and `GET /attest/station/challenge`: a map
  /// (the data of a challenge), an int (an error status), or 'network' (no
  /// connection).
  final List<Object> challenges = [];

  /// For `POST /checks/mobile` and `POST /checks/station`.
  final List<http.Response Function()> checkAnswers = [];

  /// For `POST /attest/ios/keys` (and its kiosk twin).
  final List<http.Response Function()> keyAnswers = [];

  /// For `POST /attest/station/session`.
  final List<http.Response Function()> sessionAnswers = [];

  final List<http.Request> challengeRequests = [];
  final List<http.Request> checks = [];
  final List<Map<String, dynamic>> registeredKeys = [];
  final List<Map<String, String>> sessionForms = [];
  final List<http.Request> sessionRequests = [];
  final List<Map<String, dynamic>> reports = [];
  final List<String> reportPaths = [];
  final List<String> log = [];

  int get challengeCalls => challengeRequests.length;

  /// The text fields of the [index]th check.
  Map<String, String> checkFields(int index) => multipartFields(checks[index]);

  T _next<T>(List<T> queue, T fallback) {
    if (queue.isEmpty) return fallback;
    return queue.length == 1 ? queue.first : queue.removeAt(0);
  }

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add('${request.method} $path');
    switch (path) {
      case '/attest/challenge':
      case '/attest/station/challenge':
        challengeRequests.add(request);
        final answer = _next<Object>(challenges, 404);
        if (answer == 'network') {
          throw const SocketException('Connection refused');
        }
        if (answer is int) {
          return jsonResponse({'ok': false, 'error': 'nope'}, status: answer);
        }
        return jsonResponse({'ok': true, 'data': answer});
      case '/checks/mobile':
      case '/checks/station':
        checks.add(request);
        return _next(checkAnswers, recorded)();
      case '/attest/ios/keys':
      case '/attest/station/ios/keys':
        registeredKeys.add(
          (jsonDecode(utf8.decode(request.bodyBytes)) as Map)
              .cast<String, dynamic>(),
        );
        return _next(
          keyAnswers,
          () => jsonResponse({
            'ok': true,
            'data': {'registered': true},
          }),
        )();
      case '/attest/station/session':
        sessionRequests.add(request);
        sessionForms.add(Uri.splitQueryString(utf8.decode(request.bodyBytes)));
        return _next(
          sessionAnswers,
          () => jsonResponse({
            'ok': true,
            'data': {'session': 'sess-${sessionForms.length}', 'expires_in': 900},
          }),
        )();
      case '/attest/failures':
      case '/attest/station/failures':
        reportPaths.add(path);
        reports.add(
          (jsonDecode(utf8.decode(request.bodyBytes)) as Map)
              .cast<String, dynamic>(),
        );
        return jsonResponse({'ok': true, 'data': <String, dynamic>{}});
    }
    return jsonResponse({'ok': false, 'error': 'not found'}, status: 404);
  }
}

/// Play Integrity. Tokens name the request they answer: `token-1`, `token-2`.
class FakePlayIntegrity implements PlayIntegrity {
  final List<int> projects = [];
  final List<bool> forces = [];
  final List<String> requests = [];

  /// Thrown by every prepare while set.
  AttestPlatformError? prepareError;

  /// For each request, in order: an [AttestPlatformError] to throw, a
  /// [Completer] whose future to wait on, or nothing (a token).
  final List<Object> requestAnswers = [];

  IntegrityAvailability available = const IntegrityAvailability(
    playStore: true,
    playServices: true,
  );

  int get prepares => projects.length;

  @override
  Future<IntegrityAvailability> availability() async => available;

  @override
  Future<void> prepare(int cloudProjectNumber, {bool force = false}) async {
    projects.add(cloudProjectNumber);
    forces.add(force);
    if (prepareError != null) throw prepareError!;
  }

  @override
  Future<String> request(String requestHash) async {
    requests.add(requestHash);
    final answer = requestAnswers.isEmpty ? null : requestAnswers.removeAt(0);
    if (answer is AttestPlatformError) throw answer;
    if (answer is Completer<String>) return answer.future;
    return 'token-${requests.length}';
  }
}

/// App Attest. Keys are `key-1`, `key-2`; attestations and assertions name the
/// key that made them.
class FakeAppAttest implements AppAttest {
  bool supported = true;
  int keys = 0;
  final List<(String, Uint8List)> attested = [];
  final List<(String, Uint8List)> asserted = [];

  /// For each assertion, in order: an [AttestPlatformError] to throw, or
  /// nothing (an assertion).
  final List<Object> assertionAnswers = [];
  AttestPlatformError? attestError;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<String> generateKey() async => 'key-${++keys}';

  @override
  Future<String> attestKey(String keyId, Uint8List clientDataHash) async {
    attested.add((keyId, clientDataHash));
    if (attestError != null) throw attestError!;
    return 'attestation-of-$keyId';
  }

  @override
  Future<String> generateAssertion(
    String keyId,
    Uint8List clientDataHash,
  ) async {
    asserted.add((keyId, clientDataHash));
    final answer = assertionAnswers.isEmpty
        ? null
        : assertionAnswers.removeAt(0);
    if (answer is AttestPlatformError) throw answer;
    return 'assertion-by-$keyId-${asserted.length}';
  }
}

class MemoryKeyStore implements AttestKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Lets fire-and-forget requests (the failure reports) reach the server.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));
