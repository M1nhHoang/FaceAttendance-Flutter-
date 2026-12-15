import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:flutter_application_1/api/api.dart';
import 'package:flutter_application_1/config/app_version.dart';
import 'package:flutter_application_1/pages/settings_page.dart';
import 'package:flutter_application_1/services/app_update.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

/// The forced update (2026-12-10): the version every request carries, the
/// comparison with the server's minimum, and the dialog that leads only to the
/// store, opened by the question at start and on return, and by a 426.
void main() {
  group('comparing versions', () {
    test('dotted parts compare as numbers, not as text', () {
      expect(isBelowMinimum('1.0.5', '1.0.6'), isTrue);
      expect(isBelowMinimum('1.0.6', '1.0.6'), isFalse);
      expect(isBelowMinimum('1.0.7', '1.0.6'), isFalse);
      expect(isBelowMinimum('1.0.9', '1.0.10'), isTrue);
      expect(isBelowMinimum('1.0.10', '1.0.9'), isFalse);
      expect(isBelowMinimum('1.1.0', '1.0.99'), isFalse);
      expect(isBelowMinimum('2.0.0', '10.0.0'), isTrue);
    });

    test('a missing part counts as 0', () {
      expect(isBelowMinimum('1.1', '1.1.0'), isFalse);
      expect(isBelowMinimum('1', '1.0.0'), isFalse);
      expect(isBelowMinimum('1.0', '1.0.1'), isTrue);
      expect(isBelowMinimum('1.0.6', '1.0.6.1'), isTrue);
      expect(compareVersions([1, 1], [1, 1, 0]), 0);
    });

    test('a build suffix is ignored, as the server ignores it', () {
      expect(isBelowMinimum('1.0.6+22', '1.0.6'), isFalse);
      expect(isBelowMinimum('1.0.5+99', '1.0.6'), isTrue);
      expect(parseVersion('1.0.6+22'), [1, 0, 6]);
    });

    test('no minimum, or one that is not a version, asks nothing', () {
      expect(isBelowMinimum('1.0.5', null), isFalse);
      expect(isBelowMinimum('1.0.5', ''), isFalse);
      expect(isBelowMinimum('1.0.5', 'soon'), isFalse);
    });

    test('an app that cannot say its version counts as older, as on the server',
        () {
      expect(isBelowMinimum(null, '1.0.6'), isTrue);
      expect(isBelowMinimum('1.0.x', '1.0.6'), isTrue);
      expect(isBelowMinimum(null, null), isFalse);
    });

    test('only whole numbers make a version', () {
      expect(parseVersion('1.0.6'), [1, 0, 6]);
      expect(parseVersion(' 1.0.6 '), [1, 0, 6]);
      expect(parseVersion('1..6'), isNull);
      expect(parseVersion('1.-1.6'), isNull);
      expect(parseVersion('v1.0.6'), isNull);
      expect(parseVersion(''), isNull);
      expect(parseVersion(null), isNull);
    });
  });

  group('the installed version', () {
    tearDown(() => AppVersion.name = null);

    test('is the package\'s version name, without a build suffix', () async {
      await AppVersion.load(read: () async => _info('1.0.6'));
      expect(AppVersion.name, '1.0.6');
      await AppVersion.load(read: () async => _info('1.0.7+23'));
      expect(AppVersion.name, '1.0.7');
    });

    test('a platform that cannot say leaves it unknown, and nothing throws',
        () async {
      AppVersion.name = '1.0.6';
      await AppVersion.load(read: () async => throw StateError('no platform'));
      expect(AppVersion.name, isNull);
    });

    test('the real one is read from the platform\'s package info', () async {
      PackageInfo.setMockInitialValues(
        appName: 'AZ Vision',
        packageName: 'ai.azvision.faceattendance',
        version: '1.0.6',
        buildNumber: '22',
        buildSignature: '',
      );
      await AppVersion.load();
      expect(AppVersion.name, '1.0.6');
    });
  });

  group('every request says which version sent it', () {
    late List<http.BaseRequest> seen;
    late int upgrades;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      seen = [];
      upgrades = 0;
      AppVersion.name = '1.0.6';
      ApiClient.instance.onUpgradeRequired = () => upgrades++;
      ApiClient.instance.httpClient = MockClient((request) async {
        seen.add(request);
        if (request.url.path.endsWith('/photo')) {
          return http.Response.bytes([0xFF, 0xD8, 0xFF], 200);
        }
        return http.Response(
          jsonEncode({'ok': true, 'data': <String, dynamic>{}}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
    });

    tearDown(() {
      AppVersion.name = null;
      ApiClient.instance.onUpgradeRequired = null;
      ApiClient.instance.httpClient = http.Client();
    });

    test('get, post, patch, delete, an image, and both check uploads', () async {
      final client = ApiClient.instance;
      await client.get('/checks');
      await client.post('/login', body: {'login': 'x'});
      await client.patch('/me', body: {'phone': '1'});
      await client.delete('/groups/1');
      await client.getImage('/checks/1/photo');
      await Api.attendance.mobileCheck(bytes: [1, 2, 3]);
      await Api.attendance.stationCheck(bytes: [1, 2, 3]);

      expect(seen, hasLength(7));
      for (final request in seen) {
        expect(
          request.headers['X-App-Version'],
          '1.0.6',
          reason: '${request.method} ${request.url.path}',
        );
      }
      // The two uploads went as multipart, with the image in them.
      expect(seen[5].url.path, endsWith('/checks/mobile'));
      expect(seen[5].headers['content-type'], startsWith('multipart/form-data'));
      expect(seen[6].url.path, endsWith('/checks/station'));
    });

    test('the headers image widgets send carry it too', () {
      expect(ApiClient.instance.imageHeaders['X-App-Version'], '1.0.6');
    });

    test('the question about the minimum carries it, and needs no session',
        () async {
      await Api.app.minVersion();
      expect(seen.single.url.path, endsWith('/api/v1/app/version'));
      expect(seen.single.headers['X-App-Version'], '1.0.6');
      expect(seen.single.headers.containsKey('Authorization'), isFalse);
    });

    test('a version the platform could not say is left out, not made up',
        () async {
      AppVersion.name = null;
      await ApiClient.instance.get('/checks');
      expect(seen.single.headers.containsKey('X-App-Version'), isFalse);
    });

    test('a 426 calls the update hook and still fails the request', () async {
      ApiClient.instance.httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'ok': false,
            'error':
                'Ứng dụng đã cũ. Hãy cập nhật trên CH Play hoặc App Store để '
                'tiếp tục chấm công.',
            'min_version': '1.0.7',
          }),
          426,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await expectLater(
        Api.attendance.mobileCheck(bytes: [1]),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isUpgradeRequired,
            'isUpgradeRequired',
            isTrue,
          ),
        ),
      );
      expect(upgrades, 1);
      await expectLater(
        Api.attendance.stationCheck(bytes: [1]),
        throwsA(isA<ApiException>()),
      );
      expect(upgrades, 2);
    });

    test('the server\'s minimum is read from data.min_version', () async {
      ApiClient.instance.httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'ok': true,
            'data': {'min_version': '1.0.7'},
          }),
          200,
        ),
      );
      expect(await Api.app.minVersion(), '1.0.7');
      ApiClient.instance.httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'ok': true,
            'data': {'min_version': null},
          }),
          200,
        ),
      );
      expect(await Api.app.minVersion(), isNull);
    });
  });

  group('the dialog', () {
    late GlobalKey<NavigatorState> navigator;
    late _Launcher launcher;
    String? minimum;
    Object? failure;
    late int asked;

    AppUpdate make({String? installed = '1.0.5'}) {
      final update = AppUpdate(
        minVersion: () async {
          asked++;
          final error = failure;
          if (error != null) throw error;
          return minimum;
        },
        installed: () => installed,
      );
      addTearDown(update.detach);
      return update;
    }

    Future<AppUpdate> pumpApp(WidgetTester tester, {String? installed = '1.0.5'})
        async {
      final update = make(installed: installed);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.build(),
          home: const Scaffold(body: Center(child: Text('Màn hình chính'))),
        ),
      );
      update.attach(navigator);
      // The question is asked after the first frame.
      await tester.pump();
      await tester.pumpAndSettle();
      return update;
    }

    setUp(() {
      navigator = GlobalKey<NavigatorState>();
      minimum = null;
      failure = null;
      asked = 0;
      final original = UrlLauncherPlatform.instance;
      launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = original);
    });

    Finder dialog() => find.text(updateDialogTitle);

    testWidgets('a version below the minimum: the dialog, at start', (
      tester,
    ) async {
      minimum = '1.0.6';
      final update = await pumpApp(tester);
      expect(asked, 1);
      expect(dialog(), findsOneWidget);
      expect(find.text(updateDialogText), findsOneWidget);
      expect(find.text(updateDialogButton), findsOneWidget);
      // One button, nothing else to press.
      expect(find.byType(TextButton), findsOneWidget);
      expect(update.isShowing, isTrue);
    });

    testWidgets('the words are the user\'s, with no dash', (tester) async {
      expect(updateDialogTitle, 'Đã có phiên bản mới');
      expect(updateDialogText, 'Hãy cập nhật ứng dụng để tiếp tục chấm công.');
      expect(updateDialogButton, 'Cập nhật');
      for (final words in [updateDialogTitle, updateDialogText]) {
        expect(words, isNot(contains('—')));
        expect(words, isNot(contains('–')));
      }
    });

    testWidgets('no minimum, or this version at or above it: nothing', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(asked, 1);
      expect(dialog(), findsNothing);

      minimum = '1.0.5';
      final update = make();
      await update.check();
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing);
    });

    testWidgets('the server cannot be reached: nothing', (tester) async {
      failure = const ApiException.network('offline');
      await pumpApp(tester);
      expect(asked, 1);
      expect(dialog(), findsNothing);
    });

    testWidgets('it cannot be closed: not by a tap beside it, not by Back', (
      tester,
    ) async {
      minimum = '1.0.6';
      await pumpApp(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(dialog(), findsOneWidget);
      final popped = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(popped, isTrue, reason: 'the app itself is not closed either');
      expect(dialog(), findsOneWidget);
    });

    testWidgets('"Cập nhật" opens the Play Store app, and leaves the dialog', (
      tester,
    ) async {
      minimum = '1.0.6';
      await pumpApp(tester);
      await tester.tap(find.text(updateDialogButton));
      await tester.pumpAndSettle();
      expect(launcher.asked, [
        (
          'market://details?id=ai.azvision.faceattendance',
          PreferredLaunchMode.externalApplication,
        ),
      ]);
      expect(dialog(), findsOneWidget);
    });

    testWidgets('without the Play Store app it opens the web page', (
      tester,
    ) async {
      minimum = '1.0.6';
      await pumpApp(tester);
      launcher.refuse = {'market'};
      await tester.tap(find.text(updateDialogButton));
      await tester.pumpAndSettle();
      expect(launcher.asked.map((e) => e.$1), [
        'market://details?id=ai.azvision.faceattendance',
        'https://play.google.com/store/apps/details?id=ai.azvision.faceattendance',
      ]);
    });

    testWidgets('on iOS it opens the App Store page', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        minimum = '1.0.6';
        await pumpApp(tester);
        await tester.tap(find.text(updateDialogButton));
        await tester.pumpAndSettle();
        expect(launcher.asked.map((e) => e.$1), [
          'https://apps.apple.com/app/id6759900650',
        ]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('coming back to the app asks again; still too old, it stays, '
        'once', (tester) async {
      minimum = '1.0.6';
      final update = await pumpApp(tester);
      expect(asked, 1);
      // To the store and back, without updating.
      update.didChangeAppLifecycleState(AppLifecycleState.inactive);
      update.didChangeAppLifecycleState(AppLifecycleState.hidden);
      update.didChangeAppLifecycleState(AppLifecycleState.paused);
      update.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(asked, 2);
      expect(dialog(), findsOneWidget);
    });

    testWidgets('a system dialog in front of the app is not a return: nothing '
        'is asked', (tester) async {
      final update = await pumpApp(tester);
      update.didChangeAppLifecycleState(AppLifecycleState.inactive);
      update.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(asked, 1);
    });

    testWidgets('a minimum set while the app was away shows it on return', (
      tester,
    ) async {
      final update = await pumpApp(tester);
      expect(dialog(), findsNothing);
      minimum = '1.0.6';
      update.didChangeAppLifecycleState(AppLifecycleState.hidden);
      update.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(dialog(), findsOneWidget);
    });

    testWidgets('the minimum lowered again: on return the dialog goes, and the '
        'screen under it is in front again', (tester) async {
      minimum = '1.0.6';
      final update = await pumpApp(tester);
      expect(dialog(), findsOneWidget);
      minimum = null;
      update.didChangeAppLifecycleState(AppLifecycleState.hidden);
      update.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing);
      expect(update.isShowing, isFalse);
      expect(find.text('Màn hình chính'), findsOneWidget);
    });

    testWidgets('offline on return: it stays as it was', (tester) async {
      minimum = '1.0.6';
      final update = await pumpApp(tester);
      failure = const ApiException.network('offline');
      update.didChangeAppLifecycleState(AppLifecycleState.hidden);
      update.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(dialog(), findsOneWidget);
    });

    testWidgets('a check answered 426 opens the same dialog, once', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final update = await pumpApp(tester, installed: '1.0.6');
      expect(dialog(), findsNothing);
      ApiClient.instance.onUpgradeRequired = update.upgradeRequired;
      ApiClient.instance.httpClient = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'ok': false,
            'error': 'Ứng dụng đã cũ.',
            'min_version': '1.0.7',
          }),
          426,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      addTearDown(() {
        ApiClient.instance.onUpgradeRequired = null;
        ApiClient.instance.httpClient = http.Client();
      });

      await tester.runAsync(() async {
        for (var i = 0; i < 2; i++) {
          try {
            await Api.attendance.mobileCheck(bytes: [1, 2, 3]);
          } on ApiException catch (error) {
            expect(error.isUpgradeRequired, isTrue);
          }
        }
      });
      await tester.pumpAndSettle();
      expect(dialog(), findsOneWidget);
    });

    testWidgets('an app that cannot say its version is told to update once a '
        'minimum is set', (tester) async {
      minimum = '1.0.6';
      await pumpApp(tester, installed: null);
      expect(dialog(), findsOneWidget);
    });
  });

  group('the settings tab', () {
    tearDown(() => AppVersion.name = null);

    Future<void> pumpLine(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: const Scaffold(body: Center(child: AppVersionLine())),
      ),
    );

    testWidgets('prints the installed version in the line at its foot', (
      tester,
    ) async {
      AppVersion.name = '1.0.6';
      await pumpLine(tester);
      expect(find.text('AZ Vision · phiên bản 1.0.6'), findsOneWidget);
      expect(find.textContaining('1.0.0'), findsNothing);
    });

    testWidgets('without a version the line keeps the name alone', (
      tester,
    ) async {
      AppVersion.name = null;
      await pumpLine(tester);
      expect(find.text('AZ Vision'), findsOneWidget);
    });
  });
}

PackageInfo _info(String version) => PackageInfo(
  appName: 'AZ Vision',
  packageName: 'ai.azvision.faceattendance',
  version: version,
  buildNumber: '1',
);

/// A stand-in for url_launcher's platform side: it keeps what it was asked to
/// open, and throws for the schemes in [refuse], as Android does when no app
/// takes the address.
class _Launcher extends UrlLauncherPlatform {
  final List<(String, PreferredLaunchMode)> asked = [];
  Set<String> refuse = {};

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    asked.add((url, options.mode));
    if (refuse.contains(Uri.parse(url).scheme)) {
      throw Exception('no activity for $url');
    }
    return true;
  }
}
