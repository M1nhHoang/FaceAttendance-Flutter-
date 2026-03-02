import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'login_page/login_page.dart';
import 'pages/server_config_page.dart';
import 'services/server_config_service.dart';
import 'config/app_config.dart';
import 'globals.dart' as globals;
import 'utils/app_logger.dart';
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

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

  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      return LoginPage();
    } else {
      return const ServerConfigPage();
    }
  }
}

class FCMService {
  static Future<void> initFCM() async {
    // Token
    String? token = await FirebaseMessaging.instance.getToken();
    globals.gFcmToken = token!;
    AppLogger.fcm("FCM Token: $token");

    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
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
