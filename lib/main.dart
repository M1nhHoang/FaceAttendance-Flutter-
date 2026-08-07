import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api/api.dart';
import 'config/remembered_login.dart';
import 'login_page/login_page.dart';
import 'pages/home_page.dart';
import 'shell/app_shell.dart';
import 'theme/app_theme.dart';
import 'utils/app_logger.dart';
import 'utils/route_observer.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

/// Needed so the API layer can return to the login screen from outside a widget:
/// the session can end mid-request, when a token expires or an account is
/// deactivated, and there is no BuildContext at that point.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// Android caches a channel's sound and importance at creation and ignores later
// edits, so changing either means bumping this id rather than editing the
// channel below.
const String kNotificationChannelId = 'face_channel_04';
const String kNotificationChannelName = 'Face Notifications';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  RemoteNotification? notification = message.notification;
  AndroidNotification? android = message.notification?.android;

  if (notification != null && android != null) {
    flutterLocalNotificationsPlugin.show(
      notification.hashCode,
      notification.title,
      notification.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          kNotificationChannelId,
          kNotificationChannelName,
          channelDescription: 'Channel with custom ring.wav',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('ring'),
        ),
      ),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Init FCM + local notifications
  await FCMService.initFCM();

  // Restore the stored session and any kiosk credentials, and route back to the
  // login screen if a request is ever answered with 401. One place handles that,
  // so no screen has to inspect a status code to notice it has been signed out.
  await Api.bootstrap(
    onSignedOut: () => navigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/login',
      (route) => false,
    ),
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      // Without this the camera screens' `didPopNext` never fires and they come
      // back from another route with a dead preview. See `utils/route_observer.dart`.
      navigatorObservers: [routeObserver],
      title: 'AZ Vision',
      theme: AppTheme.build(),
      home: const AppInitializer(),
      routes: {
        '/login': (context) => const LoginPage(),
        '/home': (context) => const AppShell(),
      },
      // The clock readout and the nav labels are drawn at a fixed size and
      // clip past about 1.3x. Capped rather than disabled: someone who needs
      // larger text still gets it, up to the point where the layout breaks.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: child ?? const SizedBox.shrink(),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Decides which screen the app opens on.
///
/// A provisioned kiosk goes straight to the station screen and never sees a
/// login: it has no account to sign in with.
///
/// For everyone else this used to be the sign-in screen unconditionally, on the
/// reasoning that only the server can say whether a stored token is still good.
/// That is true and it is still true -- but it made "Ghi nhớ đăng nhập" mean
/// almost nothing, because the box was ticked and the app still asked for a
/// password on every launch. It now opens on the shell when there is a stored
/// session AND the box asked for it, which is the whole of what the setting was
/// understood to promise.
///
/// The token is still not trusted, only opened on. If it has expired or the
/// account was deactivated, the shell's first request comes back 401, the
/// handler installed by `Api.bootstrap` clears the session and routes to
/// `/login` -- and the saved password is still there to fill the form, because a
/// 401 does not withdraw it. What that costs is a frame or two of the shell
/// before the bounce; what it buys is not retyping a password every morning.
///
/// There is no server-configuration gate in front of this. The address has a
/// build-time default -- see `AppConfig` -- so a fresh install has a server to
/// talk to and nothing has to be asked before the app can start. Changing it is
/// available rather than required: the "Cấu hình máy chủ" screen is reachable
/// from the sign-in screen, which is where an installation aimed at the wrong
/// host discovers it is.
class AppInitializer extends StatelessWidget {
  const AppInitializer({super.key});

  @override
  Widget build(BuildContext context) {
    if (Api.isKiosk) return const MyHomePage(title: 'Máy chấm công');
    // Both, not either. A session alone is not consent to skip the sign-in
    // screen -- signing out clears the flag as well as the token, so an account
    // that was signed out of never walks past this even if a token somehow
    // survived.
    if (Api.isSignedIn && RememberedLogin.instance.enabled) {
      return const AppShell();
    }
    return const LoginPage();
  }
}

class FCMService {
  static Future<void> initFCM() async {
    // Token
    // Nullable, and a null one is not fatal: FCM is unavailable on an emulator
    // without Play Services, and attendance does not depend on it. v1 asserted
    // it with `token!` and took the whole app down at startup instead.
    final String? token = await FirebaseMessaging.instance.getToken();
    // The next sign-in uploads this, and the server stores one push_tokens row
    // per device -- so signing in on a second handset no longer stops the first
    // from receiving anything, as it did when v1 kept a single column per user.
    Session.instance.pushToken = token;
    AppLogger.fcm("FCM Token: $token");

    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      Session.instance.pushToken = newToken;
      AppLogger.fcm("Token refreshed: $newToken");
    });

    // Local notification init
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (details) {
        AppLogger.debug("Notification tapped: ${details.payload}");
      },
    );

    // Create the notification channel with its custom sound.
    final AndroidNotificationChannel channel = AndroidNotificationChannel(
      kNotificationChannelId,
      kNotificationChannelName,
      description: 'Channel with custom ring.wav',
      importance: Importance.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('ring'),
    );

    final androidImplementation = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidImplementation != null) {
      await androidImplementation.createNotificationChannel(channel);
    }

    // Foreground messages: Android does not raise a notification for these on
    // its own, so they are re-posted through the local plugin.
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      AppLogger.fcm("Nhận thông báo: ${message.notification?.title}");

      RemoteNotification? notification = message.notification;
      AndroidNotification? android = message.notification?.android;
      if (notification != null && android != null) {
        flutterLocalNotificationsPlugin.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              kNotificationChannelId,
              kNotificationChannelName,
              channelDescription: channel.description,
              importance: Importance.high,
              priority: Priority.high,
              playSound: true,
              sound: RawResourceAndroidNotificationSound('ring'),
              ticker: 'Face Attendance',
            ),
          ),
        );
      }
    });

    // Background & terminated
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      AppLogger.debug("Notification opened: ${message.notification?.title}");
    });

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  }
}
