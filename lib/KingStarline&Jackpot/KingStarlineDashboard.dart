import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:funmatka/Bids/KingStartlineBidHis/KingStarlineBidHistoryScreen.dart';
import 'package:funmatka/KingStarline&Jackpot/KingStarlineOptionScreen.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../components/KingJackpotBiddingClosedDialog.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';

/// ---- Data Model ----
class StarlineGame {
  final int id; // from gameId
  final String time; // from gameName (e.g., "09:30 PM")
  final String status; // from statusText
  final String result; // from result
  final bool isClosed; // !playStatus
  final String openTime; // from openTime
  final String closeTime; // from closeTime
  final String additionalInfo; // "Bid closed at <closeTime>" when closed

  StarlineGame({
    required this.id,
    required this.time,
    required this.status,
    required this.result,
    required this.isClosed,
    required this.openTime,
    required this.closeTime,
    this.additionalInfo = '',
  });

  static bool _toBool(dynamic v) {
    if (v is bool) return v;
    if (v is int) return v != 0;
    if (v is String) {
      final s = v.trim().toLowerCase();
      return s == 'true' ||
          s == '1' ||
          s == 'open' ||
          s == 'active' ||
          s == 'running';
    }
    return false;
  }

  factory StarlineGame.fromJson(Map<String, dynamic> json) {
    final int gameId = () {
      final v = json['gameId'];
      if (v is int) return v;
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }();

    final String gameName = (json['gameName'] ?? 'N/A').toString();
    final String result = (json['result'] ?? '***-*').toString();
    final String statusText = (json['statusText'] ?? '').toString();
    final bool playStatus = _toBool(json['playStatus']); // true => open
    final String closeTime = (json['closeTime'] ?? '--:--').toString();
    final String openTime = (json['openTime'] ?? '--:--').toString();

    final bool closed = !playStatus;
    final String displayStatus = statusText.isEmpty
        ? (closed ? 'Market closed' : 'Market Open')
        : statusText;
    final String displayAdditionalInfo = closed
        ? 'Bid closed at $closeTime'
        : '';

    return StarlineGame(
      id: gameId,
      time: gameName,
      status: displayStatus,
      result: result,
      isClosed: closed,
      openTime: openTime,
      closeTime: closeTime,
      additionalInfo: displayAdditionalInfo,
    );
  }
}

/// ---- Screen ----
class KingStarlineDashboardScreen extends StatefulWidget {
  const KingStarlineDashboardScreen({super.key});

  @override
  State<KingStarlineDashboardScreen> createState() =>
      _KingStarlineDashboardScreenState();
}

class _KingStarlineDashboardScreenState
    extends State<KingStarlineDashboardScreen> {
  bool _notificationsEnabled = true;
  List<StarlineGame> _gameTimes = [];
  bool _isLoading = true;
  String _errorMessage = '';
  final GetStorage _storage = GetStorage();

  String _registeredId = '';

  @override
  void initState() {
    super.initState();
    _loadAuthData();
    _fetchGameList();
    _fetchGameRates();
  }

  void _loadAuthData() {
    _registeredId = _storage.read('registerId')?.toString() ?? '';
    log(
      'RegisteredId loaded: ${_registeredId.isEmpty ? "(empty)" : _registeredId}',
    );
  }

  Map<String, String> _buildHeaders(
    String accessToken, {
    String? deviceId,
    String? deviceName,
    bool accountStatus = true,
  }) {
    final now = DateTime.now();
    return {
      'deviceId':
          deviceId ??
          (_storage.read('deviceId')?.toString() ?? 'unknown_device'),
      'deviceName':
          deviceName ??
          (_storage.read('deviceName')?.toString() ?? 'unknown_model'),
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'Authorization': 'Bearer $accessToken',
      'x-client-time': now.toIso8601String(),
      'x-tz-offset-mins': now.timeZoneOffset.inMinutes.toString(),
      'x-tz-name': now.timeZoneName,
    };
  }

  Map<String, dynamic>? _starlineRates;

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
              _starlineRates = (allRates['starlineGameRate'] as Map?)
                  ?.cast<String, dynamic>();
            });
          }
        }
      }
    } catch (e) {
      log("Error fetching rates: $e");
    }
  }

  Future<void> _fetchGameList() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    final String? accessToken = _storage.read('accessToken');
    final String? registerId = _storage.read('registerId');
    final bool accountStatus = (_storage.read('accountStatus') ?? true) == true;

    if ((accessToken ?? '').isEmpty || (registerId ?? '').isEmpty) {
      setState(() {
        _errorMessage = 'Auth missing. Please log in again.';
        _isLoading = false;
      });
      return;
    }

    final url = Uri.parse('${Constant.apiEndpoint}starline-game-list');
    final headers = _buildHeaders(accessToken!, accountStatus: accountStatus);
    final body = jsonEncode({'registerId': registerId});

    try {
      final response = await http.post(url, headers: headers, body: body);
      log('Starline Game List API ${response.statusCode}: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData =
            json.decode(response.body) as Map<String, dynamic>;

        if (responseData['status'] == true && responseData['info'] is List) {
          final List rawList = responseData['info'] as List;
          final games = rawList
              .map(
                (e) =>
                    StarlineGame.fromJson((e as Map).cast<String, dynamic>()),
              )
              .toList();

          // sort by time like 01:25 PM
          final fmt = DateFormat('hh:mm a');
          games.sort((a, b) {
            DateTime? ta, tb;
            try {
              final pa = fmt.parse(a.time);
              ta = DateTime(1970, 1, 1, pa.hour, pa.minute);
            } catch (_) {}
            try {
              final pb = fmt.parse(b.time);
              tb = DateTime(1970, 1, 1, pb.hour, pb.minute);
            } catch (_) {}
            if (ta == null && tb == null) return 0;
            if (ta == null) return 1;
            if (tb == null) return -1;
            return ta.compareTo(tb);
          });

          if (!mounted) return;
          setState(() {
            _gameTimes = games;
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage = (responseData['msg'] ?? 'Failed to load game data.')
                .toString();
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _errorMessage =
              'Error ${response.statusCode}: ${response.reasonPhrase ?? 'Unknown error'}';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'An error occurred: $e';
        _isLoading = false;
      });
    }
  }

  void _onPlayTap(StarlineGame game) {
    if (game.isClosed) {
      showDialog(
        context: context,
        builder: (_) => KingJackpotBiddingClosedDialog(
          time: game.time,
          resultTime: game.openTime,
          bidLastTime: game.closeTime,
        ),
      );
      return;
    }
    if (_registeredId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Register ID missing. Please log in again.'),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KingStarlineOptionScreen(
          title: 'Fun Starline',
          gameTime: game.time,
          starlineGameId: game.id,
          paanaStatus: !game.isClosed,
          registeredId: _registeredId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color brandRed = ColorsR.appColorRed;
    const Color surface = Color(0xFFF9F9FB);
    const Color softGrey = Color(0xFF8B8F97);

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
              width: 25,
              height: 25,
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
                size: 18,
                color: Colors.white,
              ),
            ),
          ),
        ),
        title: const Text(
          'Fun Starline',
          style: TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => KingStarlineBidHistoryScreen(),
                  ),
                );
              },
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
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // payout info cards (thin black border like screenshot)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 4,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _payoutCard(
                        'Single Digit :',
                        '${_starlineRates?['singleDigit'] ?? '10'}',
                      ),
                      const SizedBox(width: 10),
                      _payoutCard(
                        'Double Pana :',
                        '${_starlineRates?['doublePanna'] ?? '320'}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _payoutCard(
                        'Single Pana :',
                        '${_starlineRates?['singlePanna'] ?? '160'}',
                      ),
                      const SizedBox(width: 10),
                      _payoutCard(
                        'Triple Pana :',
                        '${_starlineRates?['triplePanna'] ?? '1000'}',
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // History & Notifications row
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 6,
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => KingStarlineBidHistoryScreen(),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            color: Colors.red,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'View History',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Notifications',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: _notificationsEnabled,
                    onChanged: (v) => setState(() => _notificationsEnabled = v),
                    activeColor: brandRed,
                  ),
                ],
              ),
            ),

            // list
            if (_isLoading)
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: brandRed,
                    ),
                  ),
                ),
              )
            else if (_errorMessage.isNotEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    _errorMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red.shade700, fontSize: 16),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  itemCount: _gameTimes.length,
                  itemBuilder: (_, i) {
                    final g = _gameTimes[i];
                    return _gameCard(g, brandRed, softGrey);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  // payout card with black border & red value
  Widget _payoutCard(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFF2B2B2B), width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            text: '$label ',
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black87,
              fontWeight: FontWeight.w600,
            ),
            children: [
              TextSpan(
                text: value,
                style: TextStyle(
                  fontSize: 14.5,
                  color: ColorsR.appColorRed,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // single list item card — red bordered + play ring + REMAINING timer under button
  Widget _gameCard(StarlineGame game, Color brandRed, Color softGrey) {
    // helper: remaining time until today's closeTime
    String remainingText() {
      if (game.isClosed) return '00:00:00';
      try {
        final fmt = DateFormat('hh:mm a');
        final parsed = fmt.parse(game.closeTime); // 03:25 PM
        final now = DateTime.now();
        final closeDt = DateTime(
          now.year,
          now.month,
          now.day,
          parsed.hour,
          parsed.minute,
        );
        final diff = closeDt.difference(now);
        if (diff.isNegative) return '00:00:00';

        String two(int n) => n.toString().padLeft(2, '0');
        final h = diff.inHours;
        final m = diff.inMinutes % 60;
        final s = diff.inSeconds % 60;
        return '${two(h)}:${two(m)}:${two(s)}';
      } catch (_) {
        return '00:00:00';
      }
    }

    final remaining = remainingText();
    final bool isOpen = !game.isClosed;
    final Color timerColor = remaining == '00:00:00'
        ? const Color(0xFFCC8B00)
        : const Color(0xFF2E7D32);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: brandRed.withOpacity(.6), width: 1.5),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // time + status (left)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.time,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  game.status,
                  style: TextStyle(
                    fontSize: 13,
                    color: isOpen
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFFCC8B00),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          // result (center)
          Text(
            game.result,
            style: TextStyle(
              color: brandRed,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
            ),
          ),
          const SizedBox(width: 10),

          // right: play ring + remaining time just below it
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => _onPlayTap(game),
                child: Container(
                  width: 54,
                  height: 54,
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
                      size: 28,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                remaining, // <-- remaining time here
                style: TextStyle(
                  fontSize: 12.5,
                  color: timerColor, // 00:00:00 => amber, else green
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
