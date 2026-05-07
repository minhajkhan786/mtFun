import 'dart:convert';
import 'dart:developer' as dev;

import 'package:flutter/material.dart';
import 'package:funmatka/Bids/KingJackpotBidHis/KingJackpotHistoryScreen.dart';
import 'package:funmatka/KingStarline&Jackpot/JackpotJodiOptionsScreen.dart';
import 'package:funmatka/components/KingJackpotBiddingClosedDialog.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../Helper/TranslationHelper.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';

class KingJackpotDashboard extends StatefulWidget {
  const KingJackpotDashboard({super.key});

  @override
  State<KingJackpotDashboard> createState() => _KingJackpotDashboardState();
}

class _KingJackpotDashboardState extends State<KingJackpotDashboard> {
  bool isNotificationOn = true;
  late Future<JackpotGameData> futureGameData;

  final String toLang = GetStorage().read('language') ?? 'en';
  Map<String, String> _i18n = {};
  int _totalJodiElements = 0;

  @override
  void initState() {
    super.initState();
    futureGameData = fetchGameData();
    _fetchGameRates();
    _loadTranslations();
  }

  String tr(String key) => _i18n[key] ?? key;

  Future<void> _loadTranslations() async {
    final keys = <String>[
      'Fun Jodi Dashboard',
      'History',
      'Notifications',
      'Jodi',
      'Closed',
      'Running',
      'Play Game',
      'No data available.',
      'Error:',
      'Retry',
      'View History',
    ];
    try {
      final results = await Future.wait(
        keys.map((k) => TranslationHelper.translate(k, toLang)),
      );
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < keys.length; i++) {
          _i18n[keys[i]] = results[i];
        }
      });
    } catch (_) {}
  }

  Future<JackpotGameData> fetchGameData() async {
    final storage = GetStorage();
    final String accessToken = storage.read('accessToken') ?? '';
    final String registerId = storage.read('registerId') ?? '';
    final String deviceId =
        storage.read('deviceId')?.toString() ?? 'unknown_device';
    final String deviceName =
        storage.read('deviceName')?.toString() ?? 'unknown_model';
    final bool accountStatus = (storage.read('accountStatus') ?? true) == true;

    try {
      final now = DateTime.now();
      final uri = Uri.parse('${Constant.apiEndpoint}jackpot-game-list');
      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
              'deviceId': deviceId,
              'deviceName': deviceName,
              'accessStatus': accountStatus ? '1' : '0',
              'Authorization': 'Bearer $accessToken',
              'x-client-time': now.toIso8601String(),
              'x-tz-offset-mins': now.timeZoneOffset.inMinutes.toString(),
              'x-tz-name': now.timeZoneName,
            },
            body: json.encode({'registerId': registerId}),
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 200) {
        final data = jackpotGameDataFromJson(res.body);
        if (data.info != null) {
          if (mounted) setState(() => _totalJodiElements = data.info!.length);
        }
        return data;
      }
      throw Exception(
        'Failed to load jackpot game data: ${res.statusCode} - ${res.body}',
      );
    } catch (e) {
      dev.log('[Jackpot] Error: $e', name: 'KingJackpot');
      rethrow;
    }
  }

  Map<String, dynamic>? _jackpotRates;

  Future<void> _fetchGameRates() async {
    final storage = GetStorage();
    final token = (storage.read("accessToken") ?? "").toString();

    try {
      final url = Uri.parse('${Constant.apiEndpoint}game-rate');
      final res = await http.get(
        url,
        headers: {
          'deviceId': (storage.read('deviceId') ?? 'flutter_device').toString(),
          'deviceName':
              (storage.read('deviceName') ?? 'Flutter_App').toString(),
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (res.statusCode == 200) {
        final jsonData = jsonDecode(res.body);
        if (jsonData['info'] != null) {
          final allRates = (jsonData['info'] as Map).cast<String, dynamic>();
          if (mounted) {
            setState(() {
              _jackpotRates = (allRates['jackpotGameRate'] as Map?)
                  ?.cast<String, dynamic>();
            });
          }
        }
      }
    } catch (e) {
      dev.log("Error fetching rates: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color brandRed = ColorsR.appColorRed;
    const Color surface = Color(0xFFF9F9FB);

    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: surface,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 50,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: brandRed,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        title: Text(
          tr('Fun Jackpot'),
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => KingJackpotHistoryScreen()),
              ),
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: brandRed,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.calendar_month_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Jodi : 1-100 chip (white with thin black border)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF2B2B2B),
                      width: 1,
                    ),
                  ),
                  child: RichText(
                    text: TextSpan(
                      text: '${tr('Jodi')} : ',
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      children: [
                        TextSpan(
                          text: '${_jackpotRates?['jodi'] ?? '90'}',
                          style: TextStyle(
                            color: brandRed,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // History + Notifications
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 8,
              ),
              child: Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => KingJackpotHistoryScreen(),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            color: brandRed,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            tr('View History'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    tr('Notifications'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: isNotificationOn,
                    onChanged: (v) => setState(() => isNotificationOn = v),
                    activeColor: brandRed,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: RefreshIndicator(
                  color: brandRed,
                  backgroundColor: surface,
                  onRefresh: () async {
                    setState(() => futureGameData = fetchGameData());
                    await futureGameData;
                  },
                  child: FutureBuilder<JackpotGameData>(
                    future: futureGameData,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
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
                      }

                      if (snap.hasError) {
                        return _errorView(
                          context,
                          brandRed: brandRed,
                          message: '${tr("Error:")} ${snap.error}',
                          onRetry: () =>
                              setState(() => futureGameData = fetchGameData()),
                        );
                      }

                      final info = snap.data?.info;
                      if (info == null || info.isEmpty) {
                        return Center(
                          child: Text(
                            tr('No data available.'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        );
                      }

                      return GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: info.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisExtent: 190,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                        itemBuilder: (context, i) {
                          final g = info[i];
                          return _jodiCard(
                            brandRed: brandRed,
                            timeLabel: g.gameName,
                            result: g.result,
                            statusText: g.statusText,
                            closeTime: g.closeTime,
                            playStatus: g.playStatus,
                            gameId: g.gameId,
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- UI helpers ----------

  // single card matching screenshot
  Widget _jodiCard({
    required int gameId,
    required String timeLabel,
    required String result,
    required String statusText,
    required String closeTime,
    required bool playStatus,
    required Color brandRed,
  }) {
    final String remaining = _remainingUntil(closeTime, isClosed: !playStatus);
    final bool isZero = remaining == '00:00:00';
    final Color timerColor = isZero
        ? const Color(0xFFCC8B00)
        : const Color(0xFF2E7D32); // amber / green
    final bool marketOpen = playStatus && !isZero;
    final Color statusColor = marketOpen
        ? const Color(0xFF2E7D32)
        : const Color(0xFFCC8B00); // green / amber

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brandRed.withOpacity(.55), width: 1.4),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // top row: time + small red clock
          Row(
            children: [
              Expanded(
                child: Text(
                  timeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Color(0xFF0D1333),
                  ),
                ),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: brandRed, width: 2.2),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.access_time, size: 16, color: brandRed),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // result (under time) + remaining at right
          Row(
            children: [
              Expanded(
                child: Text(
                  (result.isEmpty ? '***-*' : result),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1C2A3A),
                  ),
                ),
              ),
              Text(
                remaining,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: timerColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // status (Market Open/closed)
          Text(
            marketOpen ? 'Market Open' : 'Market closed',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),

          const Spacer(),

          // bottom: play ring + "Play Game" grey text
          Row(
            children: [
              GestureDetector(
                onTap: () => _onPlayPressed(
                  canPlay: marketOpen || (playStatus && isZero == false),
                  timeLabel: timeLabel,
                  closeTime: closeTime,
                  gameId: gameId,
                ),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: brandRed, width: 3),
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
                      size: 26,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Play Game',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF8B8F97),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // remaining countdown till today's close time
  String _remainingUntil(String closeTime, {required bool isClosed}) {
    if (isClosed) return '00:00:00';
    try {
      final fmt = DateFormat('hh:mm a');
      final t = fmt.parse(closeTime);
      final now = DateTime.now();
      final target = DateTime(now.year, now.month, now.day, t.hour, t.minute);
      final diff = target.difference(now);
      if (diff.isNegative) return '00:00:00';
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(diff.inHours)}:${two(diff.inMinutes % 60)}:${two(diff.inSeconds % 60)}';
    } catch (_) {
      return '00:00:00';
    }
  }

  void _onPlayPressed({
    required bool canPlay,
    required String timeLabel,
    required String closeTime,
    required int gameId,
  }) {
    if (!canPlay) {
      showDialog(
        context: context,
        builder: (_) => KingJackpotBiddingClosedDialog(
          time: timeLabel,
          resultTime: closeTime,
          bidLastTime: closeTime,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JackpotJodiOptionsScreen(
          title: 'Fun Jackpot, $timeLabel',
          gameTime: timeLabel,
          gameId: gameId,
          digitJodiStatus: false,
          sessionSelection: true,
        ),
      ),
    );
  }

  Widget _errorView(
    BuildContext context, {
    required String message,
    required VoidCallback onRetry,
    required Color brandRed,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: brandRed),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: brandRed,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: Text(tr('Retry')),
            ),
          ],
        ),
      ),
    );
  }
}

// ======================= MODELS =======================

JackpotGameData jackpotGameDataFromJson(String str) =>
    JackpotGameData.fromJson(json.decode(str) as Map<String, dynamic>);

String jackpotGameDataToJson(JackpotGameData data) =>
    json.encode(data.toJson());

class JackpotGameData {
  final bool status;
  final String msg;
  final List<JackpotGameInfo>? info;

  JackpotGameData({required this.status, required this.msg, this.info});

  factory JackpotGameData.fromJson(Map<String, dynamic> json) {
    final rawInfo = json['info'];
    List<JackpotGameInfo>? parsedInfo;
    if (rawInfo is List) {
      parsedInfo = rawInfo
          .map(
            (x) => JackpotGameInfo.fromJson((x as Map).cast<String, dynamic>()),
          )
          .toList();
    }
    final s = json['status'];
    final status = s == true || s == 1 || s == '1';
    return JackpotGameData(
      status: status,
      msg: (json['msg'] ?? '').toString(),
      info: parsedInfo,
    );
  }

  Map<String, dynamic> toJson() => {
    'status': status,
    'msg': msg,
    'info': info?.map((x) => x.toJson()).toList(),
  };
}

class JackpotGameInfo {
  final int gameId;
  final String gameName;
  final String openTime;
  final String closeTime;
  final String result;
  final String statusText;
  final bool playStatus;

  JackpotGameInfo({
    required this.gameId,
    required this.gameName,
    required this.openTime,
    required this.closeTime,
    required this.result,
    required this.statusText,
    required this.playStatus,
  });

  factory JackpotGameInfo.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) {
      if (v is int) return v;
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    bool parseBool(dynamic v) {
      if (v is bool) return v;
      final s = v?.toString().toLowerCase().trim();
      return s == '1' ||
          s == 'true' ||
          s == 'yes' ||
          s == 'open' ||
          s == 'running';
    }

    return JackpotGameInfo(
      gameId: parseInt(json['gameId']),
      gameName: (json['gameName'] ?? '').toString(),
      openTime: (json['openTime'] ?? '').toString(),
      closeTime: (json['closeTime'] ?? '').toString(),
      result: (json['result'] ?? '').toString(),
      statusText: (json['statusText'] ?? '').toString(),
      playStatus: parseBool(json['playStatus']),
    );
  }

  Map<String, dynamic> toJson() => {
    'gameId': gameId,
    'gameName': gameName,
    'openTime': openTime,
    'closeTime': closeTime,
    'result': result,
    'statusText': statusText,
    'playStatus': playStatus,
  };
}
