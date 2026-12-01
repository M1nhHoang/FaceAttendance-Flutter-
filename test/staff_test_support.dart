import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

/// What the tests of the profile of the Nhân sự tab share: the fonts, a server that
/// answers the routes the profile uses and keeps a log of what it was asked, and a
/// few windows. Not a test itself (no `_test` in the name).

const phoneWindow = Size(390, 844);
const phoneSideways = Size(844, 390);
const tabletUpright = Size(834, 1194);
const tabletSideways = Size(1194, 834);

// 800 x 1340 at 213 dpi, which is 600.9 x 1006.6 logical: the office tablet.
const officeUpright = Size(600.9, 1006.6);
const officeSideways = Size(1006.6, 600.9);

/// The narrowest phone the app is made for, and the most the app lets the system's text
/// grow to (`main.dart` caps it).
const narrowPhone = Size(360, 740);
const biggestText = 1.3;

/// Sets the system's text size to [biggestText] for the test.
void growText(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = biggestText;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The text under [root] that was cut: every paragraph with a limit on its lines that
/// did not fit in it, which is a "..." at the end of a line or a line that was clipped.
/// It is a measurement with the real fonts, which a picture can only suggest. Empty
/// when nothing is cut.
List<String> cutText(WidgetTester tester, Finder root) {
  final cut = <String>[];
  void visit(RenderObject object) {
    if (object is RenderParagraph && object.didExceedMaxLines) {
      cut.add(object.text.toPlainText());
    }
    object.visitChildren(visit);
  }

  visit(tester.renderObject(root.first));
  return cut;
}

/// The fonts the pages are drawn in. The test font is a box a whole em wide for every
/// letter, which makes any test about the width of text meaningless.
Future<void> loadStaffFonts() async {
  Future<void> load(String family, List<int> weights) async {
    final loader = FontLoader(family);
    for (final weight in weights) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
    }
    await loader.load();
  }

  await load('Inter', [400, 500, 600, 700]);
  await load('BalooDa2', [400, 500, 600, 700]);
  await load('Outfit', [200, 400, 500, 600]);
}

/// A row of `GET /employees` as the server sends it to HR or admin: the whole
/// record and `face_enrolled`.
Map<String, dynamic> staffRow(
  int id,
  String name, {
  String? code,
  String? position,
  String? team,
  int? groupId,
  bool active = true,
  bool face = true,
  String role = 'employee',
  String? login = 'login',
  String? phone,
  String? email,
}) => {
  'id': id,
  'employee_code': code ?? 'NV${id.toString().padLeft(4, '0')}',
  'full_name': name,
  'login_name': login,
  'role': role,
  'status': active ? 'active' : 'inactive',
  'email': email,
  'phone': phone,
  'position': position,
  'team': team,
  'group_id': groupId,
  'face_enrolled': face,
};

/// The groups the test database has: the default one and three of the company's. The
/// form lists all four, the default one last.
List<Map<String, dynamic>> staffGroups() => [
  {'id': 1, 'name': 'Default', 'is_default': true, 'members': 0},
  {'id': 2, 'name': 'BIM', 'is_default': false, 'members': 9},
  {'id': 3, 'name': 'AZ', 'is_default': false, 'members': 2},
  {'id': 4, 'name': 'Hành chính', 'is_default': false, 'members': 2},
];

http.Response staffJson(Map<String, dynamic> body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// A server that answers what the profile asks, and changes its people the way the
/// real one does, so that a roster read after a change shows the change.
///
/// `log` has one line for each request, "METHOD /path?query", in order. `bodies`
/// has the JSON body of each PATCH, so a test can say exactly which fields were
/// sent: the point of an edit that sends only what changed.
class StaffFakeServer {
  StaffFakeServer(
    this.people, {
    List<Map<String, dynamic>>? groups,
    this.sorted = false,
  }) : groups = groups ?? staffGroups();

  final List<Map<String, dynamic>> people;
  final List<Map<String, dynamic>> groups;

  /// Answers the roster in the order the real server does: by group name, then by
  /// name, the people with no group last. Off, the people come back in the order the
  /// test listed them, and a change does not move anybody. On, somebody whose group is
  /// changed is in their new group at the next reading, and the first person of the
  /// list can be somebody else: the case the list has to hold the profile steady for.
  final bool sorted;

  final log = <String>[];
  final bodies = <Map<String, dynamic>>[];

  /// While set, a request of the kind answers this instead: the status and the
  /// message of an error the server would send. Keyed "PATCH", "DELETE", "POST" or
  /// "GET /groups".
  final Map<String, ({int status, String error})> refusals = {};

  /// Holds every answer until it is completed.
  Completer<void>? hold;

  List<String> get rosterRequests =>
      log.where((line) => line.startsWith('GET /employees?')).toList();

  List<String> get changes => log
      .where(
        (line) =>
            line.startsWith('PATCH ') ||
            line.startsWith('DELETE ') ||
            line.startsWith('POST '),
      )
      .toList();

  Map<String, dynamic>? person(int id) {
    for (final person in people) {
      if (person['id'] == id) return person;
    }
    return null;
  }

  /// A face enrolled for [id] by something other than a request this fake sees: the
  /// stand-in for the camera screen of a test does it, as the real screen's request
  /// does it on the real server.
  void enrol(int id) {
    log.add('POST /employees/$id/face');
    person(id)!['face_enrolled'] = true;
  }

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    log.add(
      '${request.method} $path${request.url.query.isEmpty ? '' : '?${request.url.query}'}',
    );
    await hold?.future;

    final refusal = refusals[request.method] ?? refusals['${request.method} $path'];
    if (refusal != null) {
      return staffJson({
        'ok': false,
        'error': refusal.error,
      }, status: refusal.status);
    }

    if (request.method == 'GET' && path == '/employees') {
      final params = request.url.queryParameters;
      final includeInactive = params['include_inactive'] == 'true';
      final wanted = [
        for (final person in people)
          if (includeInactive || person['status'] == 'active') person,
      ];
      if (sorted) wanted.sort(_serverOrder);
      final limit = math.min(int.parse(params['limit'] ?? '200'), 1000);
      final offset = int.parse(params['offset'] ?? '0');
      return staffJson({
        'ok': true,
        'data': wanted.skip(offset).take(limit).toList(),
        'total': wanted.length,
        'limit': limit,
        'offset': offset,
      });
    }
    if (request.method == 'GET' && path == '/groups') {
      return staffJson({'ok': true, 'data': groups});
    }

    final employee = RegExp(r'^/employees/(\d+)(/.*)?$').firstMatch(path);
    if (employee != null) {
      final id = int.parse(employee.group(1)!);
      final rest = employee.group(2) ?? '';
      final target = person(id);
      if (target == null) {
        return staffJson({'ok': false, 'error': 'not found'}, status: 404);
      }
      if (request.method == 'GET' && rest == '/face') {
        return staffJson({'ok': false, 'error': 'no enrolled image'}, status: 404);
      }
      if (request.method == 'PATCH' && rest.isEmpty) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        for (final field in ['full_name', 'email', 'phone', 'position']) {
          if (body.containsKey(field)) target[field] = body[field];
        }
        if (body.containsKey('group_id')) {
          final groupId = body['group_id'] as int?;
          target['group_id'] = groupId;
          target['team'] = groupId == null
              ? null
              : groups.firstWhere((g) => g['id'] == groupId)['name'];
        }
        if (body['role'] != null) target['role'] = body['role'];
        return staffJson({'ok': true, 'data': _withoutFace(target)});
      }
      if (request.method == 'DELETE' && rest.isEmpty) {
        target['status'] = 'inactive';
        target['face_enrolled'] = false;
        return staffJson({
          'ok': true,
          'data': {
            'employee_id': id,
            'status': 'inactive',
            'face_rows_removed': 1,
          },
        });
      }
      if (request.method == 'POST' && rest == '/reactivate') {
        target['status'] = 'active';
        return staffJson({'ok': true, 'data': _withoutFace(target)});
      }
    }
    return staffJson({'ok': false, 'error': 'not found'}, status: 404);
  }

  /// `ORDER BY team, full_name` of the real server: no group sorts last.
  static int _serverOrder(Map<String, dynamic> a, Map<String, dynamic> b) {
    final teamA = a['team'] as String?;
    final teamB = b['team'] as String?;
    if (teamA != teamB) {
      if (teamA == null) return 1;
      if (teamB == null) return -1;
      return teamA.compareTo(teamB);
    }
    return (a['full_name'] as String).compareTo(b['full_name'] as String);
  }

  static Map<String, dynamic> _withoutFace(Map<String, dynamic> row) => {
    for (final entry in row.entries)
      if (entry.key != 'face_enrolled') entry.key: entry.value,
  };
}

/// Sets up what every test of these pages needs and tears it down: an empty store
/// of preferences, the app's client pointed at [server], and nobody signed in.
void useStaffServer(StaffFakeServer Function() make, {void Function(StaffFakeServer)? onMade}) {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final server = make();
    ApiClient.instance.httpClient = MockClient(server.handle);
    onMade?.call(server);
  });
  tearDown(() async {
    ApiClient.instance.httpClient = http.Client();
    await Session.instance.clear();
  });
}

/// Signs in as somebody with [role], who is [id].
Future<void> signInAs(String role, {int id = 999}) => Session.instance.save(
  'test-token',
  Employee.fromJson({
    'id': id,
    'employee_code': 'NV$id',
    'full_name': 'Người Dùng',
    'role': role,
    'status': 'active',
  }),
);

/// A window of [size] with the app's theme and the page as the body of a scaffold.
Widget staffApp(Widget home) =>
    MaterialApp(theme: AppTheme.build(), home: Scaffold(body: home));

void setWindow(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
}

/// The Back key of the system: the host tells the app to pop the topmost route, as
/// Android does. A route holds it back with a `PopScope`. Settles the frames after it
/// unless [settle] is false (a test that has a request on hold cannot settle).
Future<void> pressSystemBack(WidgetTester tester, {bool settle = true}) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  if (settle) await tester.pumpAndSettle();
}

/// Every piece of text on screen, joined, for "this word is nowhere".
String allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text, skipOffstage: false)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join('\n');
