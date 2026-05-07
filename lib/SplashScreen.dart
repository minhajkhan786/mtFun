import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get_storage/get_storage.dart';

import 'HomeScreen/HomeScreen.dart';
import 'components/SpiralLoader.dart';
import 'package:funmatka/Login/LoginScreen.dart';
import 'package:funmatka/Login/LoginWithMpinScreen.dart';

final storage = GetStorage();
String? fcmToken;

// Foreground/local notifications (main isolate)
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const String appVersion = "2.7";

  late final AnimationController _blinkCtrl;
  late final Animation<double> _blinkAnim;
  late final AnimationController _loaderCtrl;
  late final Animation<double> _rotateAnim;

  // --- NEW: keep subscriptions so we can cancel to avoid duplicates
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;

  // Optional: avoid re-initializing local notifications across quick remounts
  static bool _localInitDone = false;

  @override
  void initState() {
    super.initState();

    _blinkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _blinkAnim = Tween<double>(
      begin: 0.35,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _blinkCtrl, curve: Curves.easeInOut));

    _loaderCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _rotateAnim = Tween<double>(begin: 0, end: 1).animate(_loaderCtrl);

    _initializeAllDependencies();
  }

  @override
  void dispose() {
    // --- NEW: cancel listeners to prevent multiple firing
    _onMessageSub?.cancel();
    _onMessageOpenedSub?.cancel();
    _onTokenRefreshSub?.cancel();

    _blinkCtrl.dispose();
    _loaderCtrl.dispose();
    super.dispose();
  }

  Future<void> _initializeAllDependencies() async {
    try {
      log("🚀 Starting init...");

      if (!await hasInternetConnection()) {
        log("❌ No internet. Skipping FCM init.");
        await Future.delayed(const Duration(seconds: 3));
        _navigateToNextScreen();
        return;
      }
      log("✅ Internet OK");

      await GetStorage.init();

      // 1) Init local notifications
      if (!_localInitDone) {
        await _initLocalNotifications();
        _localInitDone = true;
      }

      // 2) iOS foreground presentation (safe to call on iOS only)
      if (Platform.isIOS) {
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
              alert: true,
              badge: true,
              sound: true,
            );
      }

      final messaging = FirebaseMessaging.instance;

      // Ask notif permission (Android 13+/iOS) with timeout
      try {
        final settings = await messaging
            .requestPermission(alert: true, badge: true, sound: true)
            .timeout(const Duration(seconds: 4));
        log('🔐 Notification permission: ${settings.authorizationStatus}');
      } on TimeoutException {
        log('⏱️ Permission request timed out (continuing).');
      } catch (e) {
        log('⚠️ requestPermission error: $e');
      }

      // Token + topic (guard with timeouts to avoid splash hang)
      try {
        fcmToken = await messaging.getToken().timeout(
          const Duration(seconds: 4),
        );
        if (fcmToken != null) {
          storage.write('fcmToken', fcmToken);
        }
        log("📲 Token saved => $fcmToken");
      } on TimeoutException {
        log("⏱️ getToken timed out");
      } catch (e) {
        log("⚠️ getToken error: $e");
      }

      try {
        await messaging
            .subscribeToTopic('All')
            .timeout(const Duration(seconds: 3));
        log("✅ Subscribed to 'All'");
      } on TimeoutException {
        log("⏱️ subscribeToTopic timed out");
      } catch (e) {
        log("⚠️ subscribeToTopic error: $e");
      }

      // Token refresh
      _onTokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((
        token,
      ) {
        storage.write('fcmToken', token);
        log("♻️ Token refreshed");
      });

      // --- IMPORTANT: hold on to subs so we can cancel them in dispose()
      _onMessageSub = FirebaseMessaging.onMessage.listen(
        _handleIncomingMessage,
      );

      // Notification tapped from terminated
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) {
        _handleMessageTap(initialMessage);
      }

      // Notification tapped from background
      _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleMessageTap,
      );

      // Device info (optional) — fire & forget
      _getAndSaveDeviceInfo();

      log("🎉 Init complete");
    } catch (e, st) {
      log("🚨 Init error: $e");
      log("$st");
    } finally {
      Future.delayed(const Duration(seconds: 3), _navigateToNextScreen);
    }
  }

  Future<void> _initLocalNotifications() async {
    const initSettings = InitializationSettings(
      // keep consistent icon family
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await flutterLocalNotificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (resp) {
        log("🔗 Local notif tapped: ${resp.payload}");
      },
    );

    final androidImpl = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    // Ensure the same channel exists (idempotent)
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        'default_channel',
        'Default Channel',
        description: 'Used for general notifications.',
        importance: Importance.high,
      ),
    );

    // Android 13+ POST_NOTIFICATIONS
    await androidImpl?.requestNotificationsPermission();
  }

  // --- NEW: single place that decides if we should show a local notification
  Future<void> _handleIncomingMessage(RemoteMessage message) async {
    // iOS duplicate guard: if the message has a "notification" payload,
    // iOS will already show it in foreground due to presentation options.
    if (Platform.isIOS && message.notification != null) {
      log('🍎 iOS foreground: skipping local notif to avoid duplicate.');
      return;
    }

    // Optional Android guard: if your server sends "notification" payload,
    // Android does NOT auto-show in foreground, so it's safe to show local.
    await _showFlutterNotification(message);
  }

  // Foreground display helper
  Future<void> _showFlutterNotification(RemoteMessage message) async {
    final title = message.notification?.title ?? message.data['title'];
    final body = message.notification?.body ?? message.data['body'];

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'default_channel',
        'Default Channel',
        channelDescription: 'Used for general notifications.',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher', // unified icon to avoid resource issues
        playSound: true,
      ),
    );

    await flutterLocalNotificationsPlugin.show(
      message.hashCode,
      title,
      body,
      details,
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    log("👉 Notification tapped with data: ${message.data}");
    // TODO: route using message.data if needed
    final target = HomeScreen();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, a, __) => target,
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _getAndSaveDeviceInfo() async {
    final deviceInfoPlugin = DeviceInfoPlugin();
    String? deviceId;
    String? deviceName;

    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfoPlugin.androidInfo;
        deviceId = androidInfo.id;
        deviceName = androidInfo.model;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfoPlugin.iosInfo;
        deviceId = iosInfo.identifierForVendor;
        deviceName = iosInfo.name;
      }
    } catch (e) {
      log('Error getting device info: $e');
    }

    if (deviceId != null) await storage.write('deviceId', deviceId);
    if (deviceName != null) await storage.write('deviceName', deviceName);
  }

  // void _navigateToNextScreen() {
  //   final target = PermissionScreen();
  //   Navigator.of(context).pushReplacement(
  //     PageRouteBuilder(
  //       pageBuilder: (_, a, __) => target,
  //       transitionsBuilder: (_, a, __, child) =>
  //           FadeTransition(opacity: a, child: child),
  //       transitionDuration: const Duration(milliseconds: 500),
  //     ),
  //   );
  // }

  void _navigateToNextScreen() {
    final isLoggedIn = storage.read('isLoggedIn') ?? false;

    Widget target;
    if (isLoggedIn) {
      target = const LoginWithMpinScreen(); // user already logged in
    } else {
      target = const EnterMobileScreen(); // user not logged in
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, a, __) => target,
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }








  Future<bool> hasInternetConnection() async {
    final result = await Connectivity().checkConnectivity();
    return result != ConnectivityResult.none;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SizedBox.expand(
            child: Column(
              children: [
                const SizedBox(height: 24),
                const Spacer(flex: 3),
                FadeTransition(
                  opacity: _blinkAnim,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset('assets/images/ic_funmatka.png', height: 60),
                    ],
                  ),
                ),
                const Spacer(flex: 4),

                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Text(
                    "App Version : $appVersion",
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.black.withOpacity(.55),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// import 'dart:async'; // <-- added
// import 'dart:developer';
// import 'dart:io';
//
// import 'package:connectivity_plus/connectivity_plus.dart';
// import 'package:device_info_plus/device_info_plus.dart';
// import 'package:firebase_messaging/firebase_messaging.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// import 'package:get_storage/get_storage.dart';
//
// import 'HomeScreen/HomeScreen.dart';
// import 'components/SpiralLoader.dart';
// import 'permissions/PermissionScreen.dart';
//
// final storage = GetStorage();
// String? fcmToken;
//
// // Foreground/local notifications (main isolate)
// final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
//     FlutterLocalNotificationsPlugin();
//
// class SplashScreen extends StatefulWidget {
//   const SplashScreen({super.key});
//   @override
//   State<SplashScreen> createState() => _SplashScreenState();
// }
//
// class _SplashScreenState extends State<SplashScreen>
//     with TickerProviderStateMixin {
//   static const String appVersion = "2.7";
//
//   late final AnimationController _blinkCtrl;
//   late final Animation<double> _blinkAnim;
//   late final AnimationController _loaderCtrl;
//   late final Animation<double> _rotateAnim;
//
//   @override
//   void initState() {
//     super.initState();
//
//     _blinkCtrl = AnimationController(
//       vsync: this,
//       duration: const Duration(milliseconds: 900),
//     )..repeat(reverse: true);
//     _blinkAnim = Tween<double>(
//       begin: 0.35,
//       end: 1.0,
//     ).animate(CurvedAnimation(parent: _blinkCtrl, curve: Curves.easeInOut));
//
//     _loaderCtrl = AnimationController(
//       vsync: this,
//       duration: const Duration(milliseconds: 1400),
//     )..repeat();
//     _rotateAnim = Tween<double>(begin: 0, end: 1).animate(_loaderCtrl);
//
//     _initializeAllDependencies();
//   }
//
//   @override
//   void dispose() {
//     _blinkCtrl.dispose();
//     _loaderCtrl.dispose();
//     super.dispose();
//   }
//
//   Future<void> _initializeAllDependencies() async {
//     try {
//       log("🚀 Starting init...");
//
//       if (!await hasInternetConnection()) {
//         log("❌ No internet. Skipping FCM init.");
//         await Future.delayed(const Duration(seconds: 3));
//         _navigateToNextScreen();
//         return;
//       }
//       log("✅ Internet OK");
//
//       await GetStorage.init();
//
//       // 1) Init local notifications (main isolate)
//       await _initLocalNotifications();
//
//       // 2) FCM (foreground presentation is iOS-only, safe to call)
//       await FirebaseMessaging.instance
//           .setForegroundNotificationPresentationOptions(
//             alert: true,
//             badge: true,
//             sound: true,
//           );
//
//       final messaging = FirebaseMessaging.instance;
//
//       // Ask notif permission (Android 13+/iOS) with timeout — NO dummy NotificationSettings
//       try {
//         final settings = await messaging
//             .requestPermission(
//               alert: true,
//               badge: true,
//               sound: true,
//               // (optional extras) announcement/carPlay/criticalAlert/lockScreen/provisional/timeSensitive
//             )
//             .timeout(const Duration(seconds: 4));
//         log('🔐 Notification permission: ${settings.authorizationStatus}');
//       } on TimeoutException {
//         log('⏱️ Permission request timed out (continuing).');
//       } catch (e) {
//         log('⚠️ requestPermission error: $e');
//       }
//
//       // Token + topic (guard with timeouts to avoid splash hang)
//       try {
//         fcmToken = await messaging.getToken().timeout(
//           const Duration(seconds: 4),
//         );
//         if (fcmToken != null) {
//           storage.write('fcmToken', fcmToken);
//         }
//         log("📲 Token saved => $fcmToken");
//       } on TimeoutException {
//         log("⏱️ getToken timed out");
//       } catch (e) {
//         log("⚠️ getToken error: $e");
//       }
//
//       try {
//         await messaging
//             .subscribeToTopic('All')
//             .timeout(const Duration(seconds: 3));
//         log("✅ Subscribed to 'All'");
//       } on TimeoutException {
//         log("⏱️ subscribeToTopic timed out");
//       } catch (e) {
//         log("⚠️ subscribeToTopic error: $e");
//       }
//
//       // Token refresh
//       FirebaseMessaging.instance.onTokenRefresh.listen((token) {
//         storage.write('fcmToken', token);
//         log("♻️ Token refreshed");
//       });
//
//       // Foreground messages -> show local notification
//       FirebaseMessaging.onMessage.listen(_showFlutterNotification);
//
//       // Notification tapped from terminated
//       final initialMessage = await FirebaseMessaging.instance
//           .getInitialMessage();
//       if (initialMessage != null) {
//         _handleMessageTap(initialMessage);
//       }
//
//       // Notification tapped from background
//       FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);
//
//       // Device info (optional) — fire & forget
//       _getAndSaveDeviceInfo();
//
//       log("🎉 Init complete");
//     } catch (e, st) {
//       log("🚨 Init error: $e");
//       log("$st");
//     } finally {
//       Future.delayed(const Duration(seconds: 3), _navigateToNextScreen);
//     }
//   }
//
//   Future<void> _initLocalNotifications() async {
//     const initSettings = InitializationSettings(
//       android: AndroidInitializationSettings('@mipmap/ic_launcher'),
//     );
//
//     await flutterLocalNotificationsPlugin.initialize(
//       initSettings,
//       onDidReceiveNotificationResponse: (resp) {
//         log("🔗 Local notif tapped: ${resp.payload}");
//       },
//     );
//
//     final androidImpl = flutterLocalNotificationsPlugin
//         .resolvePlatformSpecificImplementation<
//           AndroidFlutterLocalNotificationsPlugin
//         >();
//
//     // Ensure the same channel exists (idempotent)
//     await androidImpl?.createNotificationChannel(
//       const AndroidNotificationChannel(
//         'default_channel',
//         'Default Channel',
//         description: 'Used for general notifications.',
//         importance: Importance.high,
//       ),
//     );
//
//     // Android 13+ POST_NOTIFICATIONS
//     await androidImpl?.requestNotificationsPermission();
//   }
//
//   // Foreground display helper
//   Future<void> _showFlutterNotification(RemoteMessage message) async {
//     final title = message.notification?.title ?? message.data['title'];
//     final body = message.notification?.body ?? message.data['body'];
//
//     const details = NotificationDetails(
//       android: AndroidNotificationDetails(
//         'default_channel',
//         'Default Channel',
//         channelDescription: 'Used for general notifications.',
//         importance: Importance.max,
//         priority: Priority.high,
//         icon: '@drawable/launcher_icon', // <-- FIXED
//         playSound: true,
//       ),
//     );
//
//     await flutterLocalNotificationsPlugin.show(
//       message.hashCode,
//       title,
//       body,
//       details,
//     );
//   }
//
//   void _handleMessageTap(RemoteMessage message) {
//     log("👉 Notification tapped with data: ${message.data}");
//     // TODO: route using message.data if needed
//     final target = HomeScreen();
//     Navigator.of(context).pushReplacement(
//       PageRouteBuilder(
//         pageBuilder: (_, a, __) => target,
//         transitionsBuilder: (_, a, __, child) =>
//             FadeTransition(opacity: a, child: child),
//       ),
//     );
//   }
//
//   Future<void> _getAndSaveDeviceInfo() async {
//     final deviceInfoPlugin = DeviceInfoPlugin();
//     String? deviceId;
//     String? deviceName;
//
//     try {
//       if (Platform.isAndroid) {
//         final androidInfo = await deviceInfoPlugin.androidInfo;
//         deviceId = androidInfo.id;
//         deviceName = androidInfo.model;
//       } else if (Platform.isIOS) {
//         final iosInfo = await deviceInfoPlugin.iosInfo;
//         deviceId = iosInfo.identifierForVendor;
//         deviceName = iosInfo.name;
//       }
//     } catch (e) {
//       log('Error getting device info: $e');
//     }
//
//     if (deviceId != null) await storage.write('deviceId', deviceId);
//     if (deviceName != null) await storage.write('deviceName', deviceName);
//   }
//
//   void _navigateToNextScreen() {
//     final target = PermissionScreen();
//     Navigator.of(context).pushReplacement(
//       PageRouteBuilder(
//         pageBuilder: (_, a, __) => target,
//         transitionsBuilder: (_, a, __, child) =>
//             FadeTransition(opacity: a, child: child),
//         transitionDuration: const Duration(milliseconds: 500),
//       ),
//     );
//   }
//
//   Future<bool> hasInternetConnection() async {
//     final result = await Connectivity().checkConnectivity();
//     return result != ConnectivityResult.none;
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Directionality(
//       textDirection: TextDirection.ltr,
//       child: Scaffold(
//         backgroundColor: Colors.white,
//         body: SafeArea(
//           child: SizedBox.expand(
//             child: Column(
//               children: [
//                 const SizedBox(height: 24),
//                 const Spacer(flex: 3),
//                 FadeTransition(
//                   opacity: _blinkAnim,
//                   child: Row(
//                     mainAxisAlignment: MainAxisAlignment.center,
//                     children: [
//                       Image.asset('assets/images/ic_funmatka.png', height: 100),
//                     ],
//                   ),
//                 ),
//                 const Spacer(flex: 4),
//                 Column(
//                   children: [
//                     SpiralLoader(size: 78, strokeWidth: 7),
//                     const SizedBox(height: 16),
//                     const Text(
//                       "Allow some permission for better experience",
//                       textAlign: TextAlign.center,
//                       style: TextStyle(
//                         fontSize: 14,
//                         color: Color(0xFFE35151),
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),
//                     const SizedBox(height: 24),
//                   ],
//                 ),
//                 Padding(
//                   padding: const EdgeInsets.only(bottom: 12.0),
//                   child: Text(
//                     "App Version : $appVersion",
//                     style: TextStyle(
//                       fontSize: 13,
//                       color: Colors.black.withOpacity(.55),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
