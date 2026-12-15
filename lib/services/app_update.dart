/// The forced update: when the server says this version of the app is too old,
/// a dialog that leads only to the store, and nothing else can be done.
///
/// The server holds one minimum version (`MIN_APP_VERSION`, empty by default)
/// and answers it at `GET /app/version`. The app asks when it starts and every
/// time it comes back to the foreground; a version below the minimum opens the
/// dialog. The server also refuses every check from such a version with a 426,
/// and that opens the same dialog (`ApiClient.onUpgradeRequired`), so an app
/// that missed the question still ends up in front of it.
///
/// The dialog cannot be closed: no tap beside it, no back button. "Cập nhật"
/// opens the store page and leaves the dialog where it is, so coming back
/// without updating finds it still there. Only an answer from the server that
/// this version is acceptable after all (the minimum lowered or removed) takes
/// it away; an updated app is a new process and starts without it.
///
/// When the question cannot be asked (no network, the server down) or the
/// server sets no minimum, nothing happens: a dialog that blocked everybody
/// whenever the server was unreachable would be worse than none.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../api/api.dart';
import '../config/app_version.dart';

/// The words of the dialog. Kept here so the tests read the same strings.
const String updateDialogTitle = 'Đã có phiên bản mới';
const String updateDialogText = 'Hãy cập nhật ứng dụng để tiếp tục chấm công.';
const String updateDialogButton = 'Cập nhật';

/// Where "Cập nhật" goes. Android tries the Play Store app first and falls
/// back to its web page (a phone without the Play Store, an emulator).
final Uri playStoreApp = Uri.parse(
  'market://details?id=ai.azvision.faceattendance',
);
final Uri playStoreWeb = Uri.parse(
  'https://play.google.com/store/apps/details?id=ai.azvision.faceattendance',
);
final Uri appStorePage = Uri.parse('https://apps.apple.com/app/id6759900650');

class AppUpdate with WidgetsBindingObserver {
  AppUpdate({
    Future<String?> Function()? minVersion,
    String? Function()? installed,
  }) : _minVersion = minVersion ?? Api.app.minVersion,
       _installed = installed ?? (() => AppVersion.name);

  /// The one the app uses; tests make their own.
  static final AppUpdate instance = AppUpdate();

  final Future<String?> Function() _minVersion;
  final String? Function() _installed;

  GlobalKey<NavigatorState>? _navigator;

  /// The dialog's route while it is on the navigator.
  DialogRoute<void>? _dialog;
  bool _checking = false;

  /// The app went to the background since the last question, so coming back
  /// asks again. A system dialog over the app (permission, Play services) makes
  /// it inactive and back without going away, and asks nothing.
  bool _wentAway = false;
  bool _attached = false;
  bool _retryAfterFrame = false;

  /// Whether the dialog is on screen.
  bool get isShowing => _dialog?.isActive ?? false;

  /// Starts listening to the app's lifecycle and asks the server once the first
  /// frame is up. [navigator] is the app's own: the dialog is shown over
  /// whatever screen is in front.
  void attach(GlobalKey<NavigatorState> navigator) {
    _navigator = navigator;
    if (!_attached) {
      _attached = true;
      WidgetsBinding.instance.addObserver(this);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(check()));
  }

  /// Stops listening. For tests: the app never detaches.
  void detach() {
    if (_attached) WidgetsBinding.instance.removeObserver(this);
    _attached = false;
    _navigator = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _wentAway = true;
      case AppLifecycleState.resumed:
        if (!_wentAway) return;
        _wentAway = false;
        unawaited(check());
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Asks the server for its minimum and shows the dialog when this version is
  /// below it. A failed question changes nothing.
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final minimum = await _minVersion();
      if (isBelowMinimum(_installed(), minimum)) {
        show();
      } else {
        // The minimum was lowered or removed while the dialog was up: this
        // version is acceptable again.
        _close();
      }
    } catch (error) {
      // Offline, or the server down or older than the question: nothing is
      // known, so nothing is shown and nothing is taken away.
      if (kDebugMode) print('version check failed: $error');
    } finally {
      _checking = false;
    }
  }

  /// A check was answered 426: the server takes no checks from this version.
  void upgradeRequired() => show();

  /// Shows the dialog, once: a second call while it is up does nothing.
  void show() {
    if (isShowing) return;
    final navigator = _navigator?.currentState;
    if (navigator == null) {
      // Before the first frame there is nothing to show it on yet: tried again
      // after it, once.
      if (_navigator != null && !_retryAfterFrame) {
        _retryAfterFrame = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _retryAfterFrame = false;
          if (_navigator?.currentState != null) show();
        });
      }
      return;
    }
    final route = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(onUpdate: openStore),
    );
    _dialog = route;
    unawaited(navigator.push(route));
  }

  void _close() {
    final route = _dialog;
    if (route == null || !route.isActive) return;
    _dialog = null;
    final navigator = route.navigator;
    if (navigator == null) return;
    // Popped when it is on top, so the screen under it hears `didPopNext` and
    // takes its camera back; a removed route tells nobody.
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  /// Opens this app's page in the store: the Play Store app on Android, or its
  /// web page when there is no Play Store; the App Store on iOS.
  Future<void> openStore() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _open(appStorePage);
      return;
    }
    if (await _open(playStoreApp)) return;
    await _open(playStoreWeb);
  }

  static Future<bool> _open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Exception {
      // Android says that no app takes the address with an exception.
      return false;
    }
  }
}

/// The dialog itself: a title, one sentence, one button. Back does nothing
/// ([PopScope]) and the route is made with no dismissing tap outside.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({super.key, required this.onUpdate});

  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text(updateDialogTitle),
        content: const Text(updateDialogText),
        actions: [
          TextButton(onPressed: onUpdate, child: const Text(updateDialogButton)),
        ],
      ),
    );
  }
}
