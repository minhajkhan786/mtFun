import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:funmatka/Fund/AddFundScreen.dart';
import 'package:funmatka/Fund/WithdrawScreen.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:marquee/marquee.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Helper/UserController.dart';
import '../KingStarline&Jackpot/KingJackpotDashboard.dart';
import '../KingStarline&Jackpot/KingStarlineDashboard.dart';
import '../components/closeBidDialogue.dart';
import '../game/GameScreen.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';
import 'CricketQuizWidget.dart';

// ---------- Translation placeholder ----------
class TranslationHelper {
  static Future<String> translate(String text, String lang) async {
    await Future.delayed(const Duration(milliseconds: 5));
    return text;
  }
}

// ---------- Data Models ----------
class HomeData {
  final bool status;
  final String msg;
  final List<Info>? result;

  HomeData({required this.status, required this.msg, this.result});

  factory HomeData.fromJson(Map<String, dynamic> json) => HomeData(
    status: _b(json["status"]),
    msg: json["msg"]?.toString() ?? '',
    result: json["info"] == null
        ? null
        : List<Info>.from(
            (json["info"] as List).map(
              (x) => Info.fromJson(x as Map<String, dynamic>),
            ),
          ),
  );
}

class Info {
  final int gameId;
  final String gameName;
  final String openTime;
  final String closeTime;
  final String result;
  final String statusText;
  final bool playStatus;
  final bool openSessionStatus;
  final bool closeSessionStatus;

  Info({
    required this.gameId,
    required this.gameName,
    required this.openTime,
    required this.closeTime,
    required this.result,
    required this.statusText,
    required this.playStatus,
    required this.openSessionStatus,
    required this.closeSessionStatus,
  });

  factory Info.fromJson(Map<String, dynamic> json) => Info(
    gameId: int.tryParse(json["gameId"].toString()) ?? 0,
    gameName: json["gameName"]?.toString() ?? '',
    openTime: json["openTime"]?.toString() ?? '',
    closeTime: json["closeTime"]?.toString() ?? '',
    result: json["result"]?.toString() ?? '',
    statusText: json["statusText"]?.toString() ?? '',
    playStatus: _b(json["playStatus"]),
    openSessionStatus: _b(json["openSessionStatus"]),
    closeSessionStatus: _b(json["closeSessionStatus"]),
  );
}

bool _b(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'yes' || s == 'y';
  }
  return false;
}

class ContactDetails {
  final String? mobileNo;
  final String? whatsappNo;
  final String? appLink;
  final String? homepageContent;
  final String? videoDescription;

  ContactDetails({
    this.mobileNo,
    this.whatsappNo,
    this.appLink,
    this.homepageContent,
    this.videoDescription,
  });
}

HomeData homeDataFromJson(String str) =>
    HomeData.fromJson(json.decode(str) as Map<String, dynamic>);

// ---------- HomePage ----------
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<HomeData> _futureHomeData;
  late Future<ContactDetails?> _futureContactDetails;
  late String _preferredLanguage;

  final Map<String, String> _translatedUiStrings = {};
  final GetStorage _storage = GetStorage();

  late final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController(), permanent: true);

  static const List<String> _uiKeysToTranslate = [
    "KING STARLINE",
    "King Jackpot",
    "Play Game",
    "Open Bid",
    "Close Bid",
    "24X7 Helpline: +919649115777. Available Languages: English • Hindi • Telugu • Kannada",
    "Market Closed",
  ];

  @override
  void initState() {
    super.initState();
    log('HomePage sees UserController hash: ${userController.hashCode}');

    _preferredLanguage = _storage.read('selectedLanguage') ?? 'en';

    _preTranslateUI();
    _futureHomeData = _fetchDashboardData();
    _futureContactDetails = fetchContactDetail();

    everAll([userController.accessToken, userController.registerId], (_) {
      setState(() {
        _futureHomeData = _fetchDashboardData();
        _futureContactDetails = fetchContactDetail();
      });
    });
  }

  Future<void> _preTranslateUI() async {
    for (final key in _uiKeysToTranslate) {
      if (!_translatedUiStrings.containsKey(key) ||
          _translatedUiStrings[key] == key) {
        _translatedUiStrings[key] = await TranslationHelper.translate(
          key,
          _preferredLanguage,
        );
      }
    }
    if (mounted) setState(() {});
  }

  String _t(String key) => _translatedUiStrings[key] ?? key;

  Future<void> _handleRefresh() async {
    try {
      await userController.refreshEverything();
      setState(() {
        _futureHomeData = _fetchDashboardData();
        _futureContactDetails = fetchContactDetail();
      });
    } catch (e) {
      log("Error during refresh: $e");
    }
  }

  Future<ContactDetails?> fetchContactDetail() async {
    final url = Uri.parse('${Constant.apiEndpoint}contact-detail');
    final headers = {
      'deviceId': 'qwert',
      'deviceName': 'sm2233',
      'accessStatus': '1',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'Authorization': 'Bearer ${_storage.read('accessToken') ?? ''}',
    };

    try {
      final response = await http.get(url, headers: headers);
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        log('✅ Contact details fetched: $data');

        final contactInfo =
            (data['info'] as Map?)?['contactInfo'] as Map<String, dynamic>?;
        final videosInfo =
            (data['info'] as Map?)?['videosInfo'] as Map<String, dynamic>?;

        return ContactDetails(
          mobileNo: contactInfo?['mobileNo']?.toString(),
          whatsappNo: contactInfo?['whatsappNo']?.toString(),
          appLink: contactInfo?['appLink']?.toString(),
          homepageContent: contactInfo?['homepageContent']?.toString(),
          videoDescription: videosInfo?['description']?.toString(),
        );
      } else {
        log('❌ contact-detail ${response.statusCode} ${response.body}');
        return null;
      }
    } catch (e) {
      log('❗ Error fetching contact details: $e');
      return null;
    }
  }

  Future<HomeData> _fetchDashboardData() async {
    final String token = _storage.read('accessToken') ?? '';
    final String regId = _storage.read('registerId') ?? '';

    // 🔍 DEBUG LOGS
    log("🔍 _fetchDashboardData called");
    log("📦 Storage accessToken: ${token.isEmpty ? 'EMPTY ❌' : token}");
    log("📦 Storage registerId: ${regId.isEmpty ? 'EMPTY ❌' : regId}");

    if (token.isEmpty || regId.isEmpty) {
      log("❌ Aborting game-list: Missing access token or register ID.");
      return HomeData(
        status: false,
        msg: "User not logged in",
        result: const [],
      );
    }

    log("🚀 Calling game-list API with valid auth");

    final response = await http.post(
      Uri.parse("${Constant.apiEndpoint}game-list"),
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Accept": "application/json",
        "deviceId": "qwert",
        "deviceName": "sm2233",
        "accessStatus": "1",
        "Authorization": "Bearer $token",
      },
      body: json.encode({"registerId": regId}),
    );

    log("📡 game-list statusCode: ${response.statusCode}");

    if (response.statusCode == 200) {
      log("✅ Game List Response: ${response.body}");
      return homeDataFromJson(response.body);
    } else {
      log(
        "❌ Failed to load dashboard data: ${response.statusCode} - ${response.body}",
      );
      throw Exception(
        "Failed to load dashboard data: ${response.statusCode} - ${response.body}",
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    final Color brandRed = ColorsR.appColorRed;
    const Color softGrey = Color(0xFF8B8F97);
    const Color surface = Color(0xFFF9F9FB);
    const Color brandPurple = Color(0xFF5E3FC4);

    return Scaffold(
      backgroundColor: surface,
      body: Container(
        color: surface,
        child: RefreshIndicator(
          color: brandRed,
          backgroundColor: Colors.white,
          onRefresh: _handleRefresh,
          child: FutureBuilder<HomeData>(
            future: _futureHomeData,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: brandRed,
                    ),
                  ),
                );
              } else if (snapshot.hasError) {
                log("FutureBuilder Error: ${snapshot.error}");
                return const Center(
                  child: Text(
                    "Error loading data. Please try again.",
                    style: TextStyle(color: Colors.red),
                  ),
                );
              } else if (!snapshot.hasData ||
                  snapshot.data!.result == null ||
                  snapshot.data!.result!.isEmpty) {
                return const Center(child: Text("No game data available."));
              }

              final results = snapshot.data!.result!;

              return Obx(() {
                final acc = userController.accountStatus.value;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  children: [
                    // Notice / Marquee box (white + black border like screenshot)
                    if (acc)
                      FutureBuilder<ContactDetails?>(
                        future: _futureContactDetails,
                        builder: (context, snapshot) {
                          if (snapshot.hasData && snapshot.data != null) {
                            final homepageContent =
                                snapshot.data!.homepageContent ?? '';
                            if (homepageContent.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Container(
                              height: 70,
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF2B2B2B),
                                  width: 1,
                                ),
                              ),
                              child: Marquee(
                                text: "Welcome to MatkaFun, 24x7 service available contact on whatsApp",
                                style: GoogleFonts.poppins(
                                  color: Colors.black87,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                blankSpace: 80,
                                velocity: 30,
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),

                    if (!acc) ...[
                      const CricketQuizWidget(),
                    ] else ...[
                      // ---------------- Add Money + Withdrawal Buttons ----------------
                      Row(
                        children: [
                          TopActionButton(
                            title: "Add Money",
                            icon: Icons.add_circle_outline,
                            bgColor: brandPurple,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddFundScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          TopActionButton(
                            title: "Withdrawal",
                            icon: Icons.account_balance_wallet_outlined,
                            bgColor: brandPurple,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => WithdrawScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Category Buttons (left red, right purple)
                      Row(
                        children: [
                          Expanded(
                            child: _CategoryPill(
                              title: _t(
                                "FUN STARLINE",
                              ).replaceAll("FUN STARLINE", "FUN STARLINE"),
                              bgColor: brandRed,
                              playColor: brandRed,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const KingStarlineDashboardScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _CategoryPill(
                              title: _t(
                                "FUN JACKPOT",
                              ).replaceAll("King Jackpot", "FUN JACKPOT"),
                              bgColor: brandPurple,
                              playColor: brandPurple,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => KingJackpotDashboard(),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Contact row (WhatsApp icon + number in brandRed)
                      FutureBuilder<ContactDetails?>(
                        future: _futureContactDetails,
                        builder: (context, contactSnapshot) {
                          if (contactSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: brandRed,
                              ),
                            );
                          }
                          if (contactSnapshot.hasData &&
                              contactSnapshot.data != null) {
                            final c = contactSnapshot.data!;
                            if ((c.whatsappNo ?? '').isNotEmpty) {
                              _storage.write('whatsappNo', c.whatsappNo);
                            }
                            return Row(
                              children: [
                                _ContactItem(
                                  number: c.whatsappNo ?? 'N/A',
                                  brandRed: brandRed,
                                ),
                                const Spacer(),
                                _ContactItem(
                                  number: c.mobileNo ?? 'N/A',
                                  brandRed: brandRed,
                                ),
                              ],
                            );
                          }
                          return const Center(
                            child: Text("Contact info unavailable."),
                          );
                        },
                      ),

                      const SizedBox(height: 16),

                      // Game Cards
                      ...results.map(
                        (g) => _GameCard(
                          id: g.gameId,
                          title: g.gameName,
                          result: g.result,
                          open: g.openTime,
                          close: g.closeTime,
                          openBidLastTime: g.openTime,
                          closeBidLastTime: g.closeTime,
                          status: g.statusText,
                          statusColor: g.statusText.toLowerCase().contains("open")
                              ? Colors.green
                              : brandRed,
                          accountStatus: acc,
                          openSessionStatus: g.openSessionStatus,
                          closeSessionStatus: g.closeSessionStatus,
                          getTranslatedString: _t,
                          brandRed: brandRed,
                          softGrey: softGrey,
                        ),
                      ),
                    ],
                  ],
                );
              });
            },
          ),
        ),
      ),
    );
  }
}

// ---------- Themed Widgets ----------
class _CategoryPill extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  final Color bgColor;
  final Color playColor;

  const _CategoryPill({
    required this.title,
    required this.onTap,
    required this.bgColor,
    required this.playColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Colors.white,
                    letterSpacing: .4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 18,
                  color: playColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactItem extends StatelessWidget {
  final String number;
  final Color brandRed;

  const _ContactItem({required this.number, required this.brandRed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final clean = number.replaceAll('+', '').replaceAll(' ', '').trim();
        final url = Uri.parse("https://wa.me/$clean");
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        }
      },
      child: Row(
        children: [
          Image.asset('assets/images/whatsapp_figma.png', height: 28),
          const SizedBox(width: 8),
          Text(
            number,
            style: GoogleFonts.poppins(
              color: brandRed,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final int id;
  final String title;
  final String result;
  final String open;
  final String close;
  final String openBidLastTime;
  final String closeBidLastTime;
  final String status;
  final Color statusColor;
  final bool accountStatus;
  final bool openSessionStatus;
  final bool closeSessionStatus;
  final String Function(String) getTranslatedString;
  final Color brandRed;
  final Color softGrey;

  const _GameCard({
    required this.id,
    required this.title,
    required this.result,
    required this.open,
    required this.close,
    required this.openBidLastTime,
    required this.closeBidLastTime,
    required this.status,
    required this.statusColor,
    required this.accountStatus,
    required this.openSessionStatus,
    required this.closeSessionStatus,
    required this.getTranslatedString,
    required this.brandRed,
    required this.softGrey,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // left: main info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: GoogleFonts.poppins(
                          fontSize: 16.5,
                          color: Colors.black,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  result,
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    color: brandRed,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  status,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    RichText(
                      text: TextSpan(
                        text: "${getTranslatedString("Last Bids")}\n",
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: softGrey,
                        ),
                        children: [
                          TextSpan(
                            text: "${getTranslatedString("Time Open")}: $open",
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: Colors.black87,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    RichText(
                      text: TextSpan(
                        text: "${getTranslatedString("Last Bids")}\n",
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: softGrey,
                        ),
                        children: [
                          TextSpan(
                            text:
                                "${getTranslatedString("Time Close")}: $close",
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: Colors.black87,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // right: calendar always visible; play only if accountStatus == true
          Column(
            children: [
              // GestureDetector(
              //   onTap: () {
              //     // calendar action (जैसा पहले था)
              //   },
              //   child: Container(
              //     width: 45,
              //     height: 45,
              //     decoration: BoxDecoration(
              //       color: Colors.white,
              //       borderRadius: BorderRadius.circular(8),
              //       border: Border.all(color: brandRed, width: 1.5),
              //     ),
              //     child: Icon(
              //       Icons.calendar_month_rounded,
              //       color: brandRed,
              //       size: 30,
              //     ),
              //   ),
              // ),

              // Play button — केवल accountStatus=true पर
              if (accountStatus) ...[
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: () {
                    final s = status.toLowerCase();
                    if (s.contains("closed for today") ||
                        s.contains("holiday for today")) {
                      closeBidDialogue(
                        context: context,
                        gameName: title,
                        openResultTime: open,
                        openBidLastTime: openBidLastTime,
                        closeResultTime: close,
                        closeBidLastTime: closeBidLastTime,
                      );
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GameMenuScreen(
                            title: title,
                            gameId: id,
                            openSessionStatus: openSessionStatus,
                            closeSessionStatus: closeSessionStatus,
                          ),
                        ),
                      );
                    }
                  },
                  child: Container(
                    width: 45,
                    height: 45,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: brandRed, width: 3),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 6,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Container(
                      margin: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: brandRed,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
class TopActionButton extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final Color bgColor;

  const TopActionButton({
    required this.title,
    required this.icon,
    required this.onTap,
    required this.bgColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(width: 8),
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
