// import 'dart:developer';
// import 'dart:io'; // <-- added
//
// import 'package:flutter/material.dart';
// import 'package:funmatka/Login/LoginScreen.dart';
// import 'package:funmatka/Login/LoginWithMpinScreen.dart';
// import 'package:get_storage/get_storage.dart';
// import 'package:permission_handler/permission_handler.dart';
//
// class PermissionScreen extends StatefulWidget {
//   const PermissionScreen({super.key});
//
//   @override
//   State<PermissionScreen> createState() => _PermissionScreenState();
// }
//
// class _PermissionScreenState extends State<PermissionScreen> {
//   final storage = GetStorage();
//
//   PermissionStatus micStatus = PermissionStatus.denied;
//   PermissionStatus callStatus = PermissionStatus.denied;
//   PermissionStatus storageStatus = PermissionStatus.denied; // aggregated
//   PermissionStatus notifStatus = PermissionStatus.denied;
//
//   final Color brandRed = const Color(0xFFD24A45);
//   final Color softGrey = const Color(0xFF8B8F97);
//
//   @override
//   void initState() {
//     super.initState();
//     _refreshStatuses().then((_) => _checkAndNavigateIfAllGranted());
//   }
//
//   bool get allGranted =>
//       micStatus.isGranted &&
//       callStatus.isGranted &&
//       storageStatus.isGranted &&
//       (notifStatus.isGranted ||
//           notifStatus.isLimited ||
//           notifStatus.isProvisional);
//
//   Future<void> _refreshStatuses() async {
//     micStatus = await Permission.microphone.status;
//     callStatus = await Permission.phone.status;
//
//     // ---- aggregate storage for Android 13+ ----
//     final s = await Permission.storage.status;
//     PermissionStatus photos = PermissionStatus.denied;
//     PermissionStatus videos = PermissionStatus.denied;
//     PermissionStatus audios = PermissionStatus.denied;
//     PermissionStatus allFiles = PermissionStatus.denied;
//
//     try {
//       photos = await Permission
//           .photos
//           .status; // maps to READ_MEDIA_IMAGES on Android
//       videos = await Permission.videos.status; // READ_MEDIA_VIDEO
//       audios = await Permission.audio.status; // READ_MEDIA_AUDIO
//     } catch (_) {}
//
//     // optional (Android 11+ All files access)
//     try {
//       allFiles = await Permission.manageExternalStorage.status;
//     } catch (_) {}
//
//     if (s.isGranted ||
//         photos.isGranted ||
//         videos.isGranted ||
//         audios.isGranted ||
//         allFiles.isGranted) {
//       storageStatus = PermissionStatus.granted;
//     } else if (s.isPermanentlyDenied ||
//         photos.isPermanentlyDenied ||
//         videos.isPermanentlyDenied ||
//         audios.isPermanentlyDenied ||
//         allFiles.isPermanentlyDenied) {
//       storageStatus = PermissionStatus.permanentlyDenied;
//     } else {
//       storageStatus = PermissionStatus.denied;
//     }
//
//     notifStatus = await Permission.notification.status;
//
//     if (mounted) setState(() {});
//   }
//
//   Future<void> _requestSequentially() async {
//     await _requestOne(Permission.microphone);
//     await _requestOne(Permission.phone);
//     await _requestStorageSmart(); // <-- changed
//     await _requestOne(Permission.notification);
//
//     await _refreshStatuses();
//     _checkAndNavigateIfAllGranted();
//   }
//
//   // Generic
//   Future<void> _requestOne(Permission p) async {
//     final before = await p.status;
//     log('Requesting $p, before=$before');
//
//     if (before.isPermanentlyDenied) {
//       await openAppSettings();
//       return;
//     }
//     if (await p.shouldShowRequestRationale) {
//       // optionally show rationale dialog
//     }
//
//     final after = await p.request();
//     log('After=$after');
//     if (mounted && after.isGranted && !before.isGranted) {
//       _snack('${_nameOf(p)} permission granted!', Colors.green);
//     }
//   }
//
//   // ---- Storage request that works across Android versions ----
//   Future<void> _requestStorageSmart() async {
//     if (Platform.isAndroid) {
//       // Android 13+: ask media-specific
//       final r1 = await Permission.photos.request(); // images
//       final r2 = await Permission.videos.request(); // videos
//       final r3 = await Permission.audio.request(); // audio
//
//       // Older Android: classic storage
//       final r4 = await Permission.storage.request();
//
//       // (Optional) All files access if you really need it
//       // final r5 = await Permission.manageExternalStorage.request();
//
//       if (r1.isGranted || r2.isGranted || r3.isGranted || r4.isGranted) {
//         _snack('Storage permission granted!', Colors.green);
//       } else if (r1.isPermanentlyDenied ||
//           r2.isPermanentlyDenied ||
//           r3.isPermanentlyDenied ||
//           r4.isPermanentlyDenied) {
//         await openAppSettings();
//       }
//     } else {
//       // iOS/macOS: photos = gallery access
//       final p = await Permission.photos.request();
//       if (p.isGranted) _snack('Photos permission granted!', Colors.green);
//     }
//   }
//
//   void _checkAndNavigateIfAllGranted() {
//     if (allGranted) _goNext();
//   }
//
//   void _goNext() {
//     final isLoggedIn = storage.read('isLoggedIn') ?? false;
//     log('isLoggedIn: $isLoggedIn');
//     // TODO: navigate to your next screen
//
//     if (isLoggedIn) {
//       // navigate to your next screen
//       Navigator.pushAndRemoveUntil(
//         context,
//         MaterialPageRoute(builder: (_) => const LoginWithMpinScreen()),
//         (Route<dynamic> route) => false,
//       );
//     } else {
//       // navigate to login screen
//       Navigator.pushAndRemoveUntil(
//         context,
//         MaterialPageRoute(builder: (_) => const EnterMobileScreen()),
//         (Route<dynamic> route) => false,
//       );
//     }
//   }
//
//   String _nameOf(Permission p) {
//     if (p == Permission.microphone) return 'Record Audio';
//     if (p == Permission.phone) return 'Call';
//     if (p == Permission.storage) return 'Storage';
//     if (p == Permission.notification) return 'Notifications';
//     if (p == Permission.photos) return 'Photos';
//     if (p == Permission.videos) return 'Videos';
//     if (p == Permission.audio) return 'Audio';
//     return p.toString();
//   }
//
//   void _snack(String msg, Color color) {
//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(msg),
//         backgroundColor: color,
//         duration: const Duration(seconds: 2),
//       ),
//     );
//   }
//
//   // --- UI (unchanged except storage tap) ---
//   Widget _permTile({
//     required IconData icon,
//     required String title,
//     required String subtitle,
//     required PermissionStatus status,
//     required VoidCallback onTap,
//   }) {
//     final granted =
//         status.isGranted || status.isLimited || status.isProvisional;
//
//     return Column(
//       children: [
//         Row(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Container(
//               width: 46,
//               height: 46,
//               decoration: BoxDecoration(
//                 color: brandRed,
//                 shape: BoxShape.circle,
//                 boxShadow: const [
//                   BoxShadow(
//                     color: Color(0x1A000000),
//                     blurRadius: 8,
//                     offset: Offset(0, 4),
//                   ),
//                 ],
//               ),
//               child: Icon(icon, color: Colors.white, size: 24),
//             ),
//             const SizedBox(width: 14),
//             Expanded(
//               child: InkWell(
//                 onTap: onTap,
//                 borderRadius: BorderRadius.circular(12),
//                 child: Padding(
//                   padding: const EdgeInsets.only(top: 2.0),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Wrap(
//                         crossAxisAlignment: WrapCrossAlignment.center,
//                         children: [
//                           Text(
//                             title,
//                             style: TextStyle(
//                               color: brandRed,
//                               fontSize: 16,
//                               fontWeight: FontWeight.w700,
//                               letterSpacing: .2,
//                             ),
//                           ),
//                           if (granted) ...[
//                             const SizedBox(width: 6),
//                             Icon(
//                               Icons.check_circle_rounded,
//                               color: brandRed,
//                               size: 18,
//                             ),
//                           ],
//                         ],
//                       ),
//                       const SizedBox(height: 6),
//                       Text(
//                         subtitle,
//                         style: TextStyle(
//                           color: softGrey,
//                           fontSize: 13,
//                           height: 1.35,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             ),
//           ],
//         ),
//         const SizedBox(height: 18),
//         Container(height: 1, color: const Color(0xFFEDEDED)),
//         const SizedBox(height: 18),
//       ],
//     );
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final btnText = allGranted ? 'CONTINUE' : 'ALLOW ALL ACCESS';
//
//     return Scaffold(
//       backgroundColor: const Color(0xFFF9F9FB),
//       body: SafeArea(
//         child: Padding(
//           padding: const EdgeInsets.symmetric(horizontal: 20.0),
//           child: ListView(
//             children: [
//               const SizedBox(height: 8),
//               Row(
//                 children: [
//                   Spacer(),
//                   IconButton(
//                     icon: Icon(
//                       Icons.arrow_back_ios_new_rounded,
//                       color: brandRed,
//                     ),
//                     padding: EdgeInsets.zero,
//                     constraints: const BoxConstraints(),
//                     onPressed: () => Navigator.of(context).maybePop(),
//                   ),
//                   const SizedBox(width: 6),
//                   Text(
//                     'BACK',
//                     style: TextStyle(
//                       color: brandRed,
//                       fontWeight: FontWeight.w700,
//                       letterSpacing: 1.2,
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 18),
//
//               Row(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Expanded(
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           'ALLOW ACCESS',
//                           style: TextStyle(
//                             color: brandRed,
//                             fontSize: 26,
//                             fontWeight: FontWeight.w800,
//                             letterSpacing: .3,
//                           ),
//                         ),
//                         const SizedBox(height: 6),
//                         Text(
//                           'We need some access',
//                           style: TextStyle(color: softGrey, fontSize: 14),
//                         ),
//                       ],
//                     ),
//                   ),
//                   Icon(
//                     Icons.phonelink_setup_rounded,
//                     color: brandRed.withOpacity(.9),
//                     size: 44,
//                   ),
//                 ],
//               ),
//
//               const SizedBox(height: 24),
//
//               _permTile(
//                 icon: Icons.mic_rounded,
//                 title: 'Record Permission',
//                 subtitle:
//                     'This permission is required for sending audio messages to customer support.',
//                 status: micStatus,
//                 onTap: () async {
//                   await _requestOne(Permission.microphone);
//                   await _refreshStatuses();
//                 },
//               ),
//               _permTile(
//                 icon: Icons.call_rounded,
//                 title: 'Call Permission',
//                 subtitle:
//                     'This permission is required for calling to customer support.',
//                 status: callStatus,
//                 onTap: () async {
//                   await _requestOne(Permission.phone);
//                   await _refreshStatuses();
//                 },
//               ),
//               _permTile(
//                 icon: Icons.storage_rounded,
//                 title: 'Storage Permission',
//                 subtitle: 'This permission is required to access storage.',
//                 status: storageStatus,
//                 onTap: () async {
//                   await _requestStorageSmart(); // <-- changed
//                   await _refreshStatuses();
//                 },
//               ),
//               _permTile(
//                 icon: Icons.notifications_none_rounded,
//                 title: 'Notification Permission',
//                 subtitle:
//                     'This permission is required to get notifications about updates.',
//                 status: notifStatus,
//                 onTap: () async {
//                   await _requestOne(Permission.notification);
//                   await _refreshStatuses();
//                 },
//               ),
//
//               const SizedBox(height: 24),
//
//               Padding(
//                 padding: const EdgeInsets.symmetric(vertical: 12.0),
//                 child: ElevatedButton(
//                   onPressed: () async {
//                     if (allGranted) {
//                       _goNext();
//                     } else {
//                       await _requestSequentially();
//                     }
//                   },
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: brandRed,
//                     foregroundColor: Colors.white,
//                     elevation: 0,
//                     minimumSize: const Size.fromHeight(54),
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(28),
//                     ),
//                   ),
//                   child: Text(
//                     btnText,
//                     style: const TextStyle(
//                       fontSize: 16,
//                       letterSpacing: 1.0,
//                       fontWeight: FontWeight.w700,
//                     ),
//                   ),
//                 ),
//               ),
//               const SizedBox(height: 10),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }
