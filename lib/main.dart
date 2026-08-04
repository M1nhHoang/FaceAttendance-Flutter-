import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api/api.dart';
import 'login_page/login_page.dart';
import 'pages/home_page.dart';
import 'pages/server_config_page.dart';
import 'services/server_config_service.dart';
import 'config/app_config.dart';
import 'utils/app_logger.dart';
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

/// Needed so the API layer can return to the login screen from outside a widget:
/// the session can end mid-request, when a token expires or an account is
/// deactivated, and there is no BuildContext at that point.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const String kNotificationChannelId = 'face_channel_04'; // MỚI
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

  // Load server configuration
  await AppConfig.reloadServerConfig();

  // Restore the stored session and any kiosk credentials, and route back to the
  // login screen if a request is ever answered with 401. One place handles that,
  // so no screen has to inspect a status code to notice it has been signed out.
  await Api.bootstrap(
    onSignedOut: () => navigatorKey.currentState
        ?.pushNamedAndRemoveUntil('/login', (route) => false),
  );

  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const AppInitializer(),
      routes: {
        '/login': (context) => LoginPage(),
        '/server-config': (context) => const ServerConfigPage(),
      },
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Widget để kiểm tra cấu hình server và điều hướng
class AppInitializer extends StatefulWidget {
  const AppInitializer({Key? key}) : super(key: key);

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  bool _isChecking = true;
  bool _isConfigured = false;

  @override
  void initState() {
    super.initState();
    _checkServerConfig();
  }

  Future<void> _checkServerConfig() async {
    // Kiểm tra xem đã cấu hình server chưa
    final isConfigured = await ServerConfigService.isConfigured();

    setState(() {
      _isConfigured = isConfigured;
      _isChecking = false;
    });
  }

  /// Where to start.
  ///
  /// A provisioned kiosk goes straight to the station screen and never sees a
  /// login: it has no account to sign in with. Everyone else lands on the login
  /// screen -- a stored session is not trusted here, because only the server can
  /// say whether the token is still good, and it will answer 401 if it is not.
  Widget _startScreen() {
    if (Api.isKiosk) return const MyHomePage(title: 'Kiosk');
    return const LoginPage();
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      // Hiển thị loading trong khi kiểm tra
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // Điều hướng dựa trên trạng thái cấu hình
    if (_isConfigured) {
      return _startScreen();
    } else {
      return const ServerConfigPage();
    }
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

    // Tạo Notification Channel mới với sound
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

    // Lắng nghe foreground messages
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
