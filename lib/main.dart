import 'dart:io'; // for Platform

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'SplashScreen.dart';

/// ---------- BACKGROUND HANDLER (separate isolate) ----------
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Required in background isolate
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // ⚠️ DUPLICATE GUARD (Android):
  // If FCM has a 'notification' payload, Android system already shows it in background.
  // To avoid duplicates, do NOT show a local notification here.
  if (Platform.isAndroid && message.notification != null) {
    return;
  }

  // Show local notif ONLY for data-only messages (recommended).
  final bgPlugin = FlutterLocalNotificationsPlugin();

  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await bgPlugin.initialize(initSettings);

  // Ensure channel exists (idempotent)
  const channel = AndroidNotificationChannel(
    'default_channel',
    'Default Channel',
    description: 'Used for general notifications.',
    importance: Importance.high,
  );
  final bgAndroid = bgPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await bgAndroid?.createNotificationChannel(channel);

  final String? title = message.data['title'] ?? message.notification?.title;
  final String? body = message.data['body'] ?? message.notification?.body;

  if (title == null && body == null) return; // nothing to show

  const details = NotificationDetails(
    android: AndroidNotificationDetails(
      'default_channel',
      'Default Channel',
      channelDescription: 'Used for general notifications.',
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher', // unified icon
      playSound: true,
    ),
  );

  await bgPlugin.show(message.hashCode, title, body, details);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
// 🔥 PRINT FCM TOKEN
  String? token = await FirebaseMessaging.instance.getToken();
  print("🔥 FCM TOKEN: $token");

  // MUST be registered BEFORE runApp
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Note:
  // - No extra local-notification bootstrap here.
  //   SplashScreen._initLocalNotifications() will handle permissions + channel.
  // - This avoids double prompts / double init.

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SplashScreen(),
    );
  }
}

// import 'package:firebase_core/firebase_core.dart';
// import 'package:firebase_messaging/firebase_messaging.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_local_notifications/flutter_local_notifications.dart';
//
// import 'SplashScreen.dart';
//
// // ---------- BG HANDLER (separate isolate) ----------
// @pragma('vm:entry-point')
// Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
//   WidgetsFlutterBinding.ensureInitialized();
//   await Firebase.initializeApp();
//
//   // Use a NEW plugin instance in BG isolate
//   final bgPlugin = FlutterLocalNotificationsPlugin();
//
//   const initSettings = InitializationSettings(
//     android: AndroidInitializationSettings('@drawable/launcher_icon'),
//   );
//   await bgPlugin.initialize(initSettings);
//
//   const channel = AndroidNotificationChannel(
//     'default_channel',
//     'Default Channel',
//     description: 'Used for general notifications.',
//     importance: Importance.high,
//   );
//   final bgAndroid = bgPlugin
//       .resolvePlatformSpecificImplementation<
//         AndroidFlutterLocalNotificationsPlugin
//       >();
//   await bgAndroid?.createNotificationChannel(channel);
//
//   final title = message.notification?.title ?? message.data['title'];
//   final body = message.notification?.body ?? message.data['body'];
//
//   const details = NotificationDetails(
//     android: AndroidNotificationDetails(
//       'default_channel',
//       'Default Channel',
//       channelDescription: 'Used for general notifications.',
//       importance: Importance.max,
//       priority: Priority.high,
//       icon: '@drawable/launcher_icon', // <-- must exist
//       playSound: true,
//     ),
//   );
//
//   await bgPlugin.show(message.hashCode, title, body, details);
// }
//
// Future<void> _bootstrapLocalNotifications() async {
//   final plugin = FlutterLocalNotificationsPlugin();
//
//   const initSettings = InitializationSettings(
//     android: AndroidInitializationSettings('@mipmap/ic_launcher'),
//   );
//   await plugin.initialize(initSettings);
//
//   const channel = AndroidNotificationChannel(
//     'default_channel',
//     'Default Channel',
//     description: 'Used for general notifications.',
//     importance: Importance.high,
//   );
//   final android = plugin
//       .resolvePlatformSpecificImplementation<
//         AndroidFlutterLocalNotificationsPlugin
//       >();
//   await android?.createNotificationChannel(channel);
//   await android?.requestNotificationsPermission(); // Android 13+
// }
//
// void main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   await Firebase.initializeApp();
//
//   // MUST be registered BEFORE runApp
//   FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
//
//   await _bootstrapLocalNotifications();
//
//   runApp(const MyApp());
// }
//
// class MyApp extends StatelessWidget {
//   const MyApp({super.key});
//   @override
//   Widget build(BuildContext context) {
//     return const MaterialApp(
//       debugShowCheckedModeBanner: false,
//       home: SplashScreen(),
//     );
//   }
// }
