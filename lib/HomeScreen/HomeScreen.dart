// File: lib/HomeScreen.dart
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:funmatka/Video/VideoScreen.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Bids/MyBidsPage.dart';
import '../ChartScreen/ChartScreen.dart';
import '../Helper/Toast.dart';
import '../Helper/UserController.dart';
import '../Login/LoginWithMpinScreen.dart';
import '../Navigation/FundsFragmentContainer.dart';
import '../Notice/WithdrawInfoScreen.dart';
import '../Notification/NotificationScreen.dart';
import '../Passbook/PassbookPage.dart';
import '../Fund/AddFundScreen.dart';
import '../SetMPIN/SetNewPinScreen.dart';
import '../SettingsScreen/SettingsScreen.dart';
import '../Support/ChatSupport/ChatSupport.dart';
import '../Support/SupportPage.dart';
import '../game/gameRates/GameRateScreen.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';
import 'HomePage.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController(), permanent: true);

  final GetStorage storage = GetStorage();

  int _selectedIndex = 2; // Default: Home tab

  // ---- UI Tokens (for pixel-match) ----
  static const _surface = Color(0xFFF9F9FB);
  static const _greyText = Color(0xFF8B8F97);
  Color get _brandRed => ColorsR.appColorRed;
  static const _appBarH = 64.0;
  static const _roundBtn = 42.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    log('HomeScreen sees UserController hash: ${userController.hashCode}');
    _bootstrapLoad();

    storage.write('isLoggedIn', true);
    userController.startLivePolling(interval: const Duration(seconds: 6));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    userController.stopLivePolling();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      userController.fetchAndUpdateUserDetails();
    }
  }

  Future<void> _bootstrapLoad() async {
    try {
      await userController.fetchAndUpdateUserDetails();
      await Future.wait([
        userController.fetchAndUpdateFeeSettings(),
        userController.fetchAndUpdateContactDetails(),
        userController.fetchPaymentDetails(),
      ]);
    } catch (e, st) {
      log('Warm-up error: $e', stackTrace: st);
    }
  }

  // ---------- WhatsApp Helpers ----------
  String _normalizePhone(String raw, {String defaultCountryCode = '91'}) {
    var p = raw.replaceAll(RegExp(r'[^0-9]'), '');
    p = p.replaceFirst(RegExp(r'^0+'), '');
    if (p.length == 10) p = '$defaultCountryCode$p';
    return p;
  }

  String? _getSupportNumber() {
    final w = userController.contactWhatsappNo.value.trim();
    if (w.isNotEmpty) return w;

    final c = userController.contactMobileNo.value.trim();
    if (c.isNotEmpty) return c;

    final s = (storage.read('whatsappNo') ?? '').toString().trim();
    if (s.isNotEmpty) return s;

    final u = userController.mobileNo.value.trim();
    if (u.isNotEmpty) return u;

    return null;
  }

  Future<void> launchWhatsAppChat({String? message}) async {
    try {
      final raw = _getSupportNumber();
      if (raw == null) {
        popToast("WhatsApp number not available", 4, Colors.white, _brandRed);
        log("❌ WhatsApp number missing (all sources empty)");
        return;
      }

      final phone = _normalizePhone(raw);
      final encoded = (message ?? '').trim().isEmpty
          ? ''
          : Uri.encodeComponent(message!.trim());

      final nativeUri = Uri.parse(
        'whatsapp://send?phone=$phone${encoded.isNotEmpty ? '&text=$encoded' : ''}',
      );
      if (await canLaunchUrl(nativeUri)) {
        final ok = await launchUrl(
          nativeUri,
          mode: LaunchMode.externalApplication,
        );
        if (ok) return;
      }

      final webUri = Uri.parse(
        'https://wa.me/$phone${encoded.isNotEmpty ? '?text=$encoded' : ''}',
      );
      if (await canLaunchUrl(webUri)) {
        final ok = await launchUrl(
          webUri,
          mode: LaunchMode.externalApplication,
        );
        if (ok) return;
      }

      popToast("Could not launch WhatsApp", 4, Colors.white, _brandRed);
    } catch (e, st) {
      log('❌ WhatsApp launch error: $e', stackTrace: st);
      popToast("Error launching WhatsApp", 4, Colors.white, _brandRed);
    }
  }
  // --------------------------------------

  final List<Widget> _screens = [
    BidScreen(), // 0
    PassbookPage(), // 1
    HomePage(), // 2
    FundsFragmentContainer(), // 3
    SupportPage(), // 4
    WithdrawInfoScreen(), // 5
    SettingsScreen(), // 6
    GameRateScreen(), // 7
    ChatScreen(), // 8
  ];

  void _onItemTapped(int index) {
    if (index >= 0 && index < _screens.length) {
      setState(() => _selectedIndex = index);
    } else {
      log("Error: Attempted to select invalid index: $index");
    }
  }

  void _navigateToNewScreen(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _navigateToDrawerScreenAndPush(Widget screen) {
    Navigator.pop(context);
    _navigateToNewScreen(screen);
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_selectedIndex != 2) {
          _onItemTapped(2);
          return false;
        }
        return true;
      },
      child: Scaffold(
        backgroundColor: _surface,
        resizeToAvoidBottomInset: false,
        drawer: _buildDrawer(_brandRed, _greyText, _surface),
        appBar: _buildAppBar(context),
        body: SafeArea(
          child: (_selectedIndex >= 0 && _selectedIndex < _screens.length)
              ? _screens[_selectedIndex]
              : const Center(child: Text("Error: Screen not found")),
        ),
        bottomNavigationBar: SafeArea(child: _buildBottomAppBar(_brandRed)),
      ),
    );
  }

  // ---------------- TOP BAR: pixel‑perfect like screenshot ----------------
  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: _surface,
      elevation: 0,
      automaticallyImplyLeading: false,
      toolbarHeight: _appBarH,
      titleSpacing: 0,
      title: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            // Left: Hamburger
            Builder(
              builder: (ctx) => SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  splashRadius: 22,
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.menu_rounded, color: _brandRed, size: 24),
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
            ),

            // Center: Logo + tiny count
            SizedBox(
              height: 26,
              child: Image.asset(
                "assets/images/ic_funmatka.png",
                fit: BoxFit.contain,
              ),
            ),

            const Spacer(),

            // wallet balance
            Obx(
              () => userController.accountStatus.value
                  ? Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text(
                        "₹ ${userController.walletBalance.value}",
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w500,
                          fontSize: 16,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            // Right: Wallet round red button
            Obx(
              () => userController.accountStatus.value
                  ? Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _roundAction(
                        icon: Icons.account_balance_wallet_outlined,
                        onTap: () => _navigateToNewScreen(
                          const AddFundScreen(),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Right: Bell round red button
            Obx(
              () => userController.accountStatus.value
                  ? _roundAction(
                      icon: Icons.notifications_none_rounded,
                      onTap: () => _navigateToNewScreen(NoticeHistoryScreen()),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  // Red circular action (white border + light shadow)
  Widget _roundAction({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(_roundBtn),
      child: Container(
        width: _roundBtn,
        height: _roundBtn,
        decoration: BoxDecoration(
          color: _brandRed,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
  // -----------------------------------------------------------------------

  Drawer _buildDrawer(Color brandRed, Color softGrey, Color surface) {
    return Drawer(
      backgroundColor: surface,
      child: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
              ),
              height: 110,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.white.withOpacity(.15),
                    child: const Icon(
                      Icons.person_outline_rounded,
                      size: 50,
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Obx(
                      () => Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userController.fullName.value,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            userController.mobileNoEnc.value,
                            style: const TextStyle(color: Colors.black),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Items
            Expanded(
              child: Obx(() {
                final bool isActive = userController.accountStatus.value;

                // 👉 menu widgets ko yahan assemble karo
                final List<Widget> activeItems = [
                  _buildDrawerItem(
                    Icons.home_rounded,
                    "Home",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(2);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.receipt_long_outlined,
                    "My Bids",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(0);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.password_outlined,
                    "M-PIN",
                    () {
                      Navigator.pop(context);
                      _handleMpin();
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.receipt_outlined,
                    "Passbook",
                    () => _navigateToDrawerScreenAndPush(const PassbookPage()),
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.account_balance_wallet_outlined,
                    "Funds",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(3);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.ondemand_video_outlined,
                    "Videos",
                    () => _navigateToDrawerScreenAndPush(VideoScreen()),
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.stars_outlined,
                    "Game Rates",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(7);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.bar_chart_rounded,
                    "Charts",
                    () => _navigateToDrawerScreenAndPush(const ChartScreen()),
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.settings_outlined,
                    "Settings",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(6);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.share_outlined,
                    "Share Application",
                    () {
                      Navigator.pop(context);
                      Share.share(
                        "Download MTFun - Online play Games Matka App\n\nFrom:-\nhttps://matkafunapk.com/",
                        subject: "Check out the MtFun App!",
                      );
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.power_settings_new_rounded,
                    "LOGOUT",
                    () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LoginWithMpinScreen(),
                        ),
                      );
                    },
                    true,
                    brandRed,
                  ),
                ];

                // ❗ inactive state: sirf Home + Logout
                final List<Widget> inactiveItems = [
                  _buildDrawerItem(
                    Icons.home_rounded,
                    "Home",
                    () {
                      Navigator.pop(context);
                      _onItemTapped(2);
                    },
                    true,
                    brandRed,
                  ),
                  _buildDrawerItem(
                    Icons.power_settings_new_rounded,
                    "LOGOUT",
                    () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LoginWithMpinScreen(),
                        ),
                      );
                    },
                    true,
                    brandRed,
                  ),
                ];

                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  children: isActive ? activeItems : inactiveItems,
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerItem(
    IconData icon,
    String title,
    VoidCallback onTap,
    bool isEnabled,
    Color brandRed,
  ) {
    return Opacity(
      opacity: isEnabled ? 1.0 : 0.5,
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              // Red circular icon background
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: brandRed,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleMpin() async {
    final String mobile = userController.mobileNo.value;
    if (mobile.isEmpty) {
      log("Mobile number is not available.");
      popToast("Mobile number is not available", 4, Colors.white, _brandRed);
      return;
    }

    log("Mobile number: $mobile");
    
    // Navigate directly to SetNewPinScreen without sending OTP
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SetNewPinScreen(mobile: mobile)),
    );
  }

  // -------------------- Bottom Navigation (normal 5 items) --------------------
  Widget _buildBottomAppBar(Color brandRed) {
    return Obx(() {
      final accountStatus = userController.accountStatus.value;

      return Container(
        height: 70,
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildNavItem(
              Icons.history_rounded,
              "History",
              0,
              visible: accountStatus,
              brandRed: brandRed,
            ),
            _buildNavItem(
              Icons.list_alt_rounded,
              "PassBook",
              1,
              visible: accountStatus,
              brandRed: brandRed,
            ),
            _buildNavItem(
              Icons.home_rounded,
              "Home",
              2,
              visible: true,
              brandRed: brandRed,
            ),
            _buildNavItem(
              Icons.account_balance_wallet_outlined,
              "Wallet",
              3,
              visible: accountStatus,
              brandRed: brandRed,
            ),
            _buildNavItem(
              Icons.chat_bubble_outline_rounded,
              "Chat",
              8,
              visible: accountStatus,
              brandRed: brandRed,
            ),
          ],
        ),
      );
    });
  }
  // ---------------------------------------------------------------------------

  Widget _buildNavItem(
    IconData icon,
    String label,
    int index, {
    bool visible = true,
    required Color brandRed,
  }) {
    if (!visible) return const SizedBox.shrink();

    final isSelected = _selectedIndex == index;
    final color = isSelected ? brandRed : Colors.black87;

    return GestureDetector(
      onTap: () {
        if (index == 8) {
          launchWhatsAppChat();
        } else if (index == 1) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PassbookPage()),
          );
        } else {
          _onItemTapped(index);
        }
      },
      child: SizedBox(
        width: 70,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? brandRed : _greyText,
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}